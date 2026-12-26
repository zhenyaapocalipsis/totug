#!/usr/bin/env python3
"""Private encrypted snapshots; online SQLite backup; bounded restore drills."""
import argparse
from contextlib import closing
import datetime as dt
import fcntl
import hashlib
import json
import os
from pathlib import Path, PurePosixPath
import re
import shutil
import sqlite3
import subprocess
import sys
import tarfile
import tempfile
import time
import uuid

MIB = 1024 * 1024
ARCHIVE = re.compile(r'^backup-(\d{8}T\d{6}Z)-[a-f0-9]{8}\.tar\.gz\.age$')
PROGRESS_DIRS = ('saves', 'game_records', 'replays', 'bot_games')


class BackupError(Exception):
    pass


def encoded(value):
    return (json.dumps(value, ensure_ascii=False, sort_keys=True, indent=2) + '\n').encode()


def sha(path):
    with Path(path).open('rb') as stream:
        return hashlib.file_digest(stream, 'sha256').hexdigest()


def atomic(path, value):
    path = Path(path)
    temporary = path.with_name(path.name + '.tmp')
    with temporary.open('wb') as stream:
        stream.write(encoded(value))
        stream.flush()
        os.fsync(stream.fileno())
    temporary.replace(path)


def inventory(config):
    """Only persisted progress, outbox, server identity and restore configuration."""
    result = {}
    godot = Path(config['godot_data'])
    accounts = Path(config['accounts_root'])

    def add(source, destination):
        if source.is_symlink():
            raise BackupError('source_symlink_refused')
        if source.is_file():
            result[destination] = source

    for source in godot.iterdir():
        if source.suffix in ('.json', '.cfg', '.replay'):
            add(source, 'godot/' + source.name)
    for name in PROGRESS_DIRS:
        base = godot / name
        if base.is_symlink():
            raise BackupError('source_symlink_refused')
        if base.is_dir():
            for source in base.rglob('*'):
                if source.is_symlink():
                    raise BackupError('source_symlink_refused')
                if source.suffix in ('.json', '.cfg', '.replay'):
                    add(source, 'godot/' + source.relative_to(godot).as_posix())
    outbox = accounts / 'data/reward-outbox'
    if outbox.is_symlink():
        raise BackupError('source_symlink_refused')
    if outbox.is_dir():
        for source in outbox.glob('*.json'):
            add(source, 'accounts/reward-outbox/' + source.name)
    for name in ('service.cjs', 'economy.cjs', 'profile-codec.cjs', 'catalog.json', 'world-chat.cjs', 'import-world-chat.cjs', 'private-chat.cjs', 'import-private-chat.cjs'):
        add(accounts / name, 'runtime/accounts/' + name)
    add(accounts / 'data/world-chat.key', 'config/accounts/data/world-chat.key')
    for name in ('server.crt', 'server.key'):
        add(accounts / 'tls' / name, 'config/accounts/tls/' + name)
    for number, name in enumerate(config.get('restore_configs', [])):
        source = Path(name)
        add(source, 'config/services/' + str(number) + '-' + source.name)
    version = Path(config['version_file'])
    add(version, 'runtime/version.txt')
    if not result or 'godot/ratings_names.json' not in result:
        raise BackupError('player_books_missing')
    if len(result) > config.get('max_files', 12000):
        raise BackupError('too_many_source_files')
    return dict(sorted(result.items()))


def copy_sources(sources, destination, maximum):
    entries = {}
    total = 0
    for name, source in sources.items():
        total += source.stat().st_size
        if total > maximum:
            raise BackupError('snapshot_size_limit')
        target = destination / name
        target.parent.mkdir(parents=True, exist_ok=True, mode=0o700)
        with source.open('rb') as original, target.open('xb') as copied:
            shutil.copyfileobj(original, copied, MIB)
        if target.stat().st_size > maximum:
            raise BackupError('source_grew_during_copy')
        # A writer interrupted in a JSON store is retried, never archived as good.
        if source.suffix == '.json':
            json.loads(target.read_text(encoding='utf-8-sig'))
        entries[name] = {'sha256': sha(target), 'bytes': target.stat().st_size}
    return entries


def sqlite_snapshot(source, target, timeout=20):
    deadline = time.monotonic() + timeout

    def progress(_status, _remaining, _pages):
        if time.monotonic() > deadline:
            raise BackupError('sqlite_snapshot_timeout')

    with closing(sqlite3.connect(Path(source).resolve().as_uri() + '?mode=ro', uri=True, timeout=5)) as original:
        original.execute('PRAGMA query_only=ON')
        with closing(sqlite3.connect(target)) as copied:
            original.backup(copied, pages=256, progress=progress, sleep=0.05)
            copied.execute('PRAGMA journal_mode=DELETE')


def validate_database(path):
    with closing(sqlite3.connect(Path(path).resolve().as_uri() + '?mode=ro', uri=True)) as db:
        db.execute('PRAGMA query_only=ON')
        if db.execute('PRAGMA integrity_check').fetchall() != [('ok',)]:
            raise BackupError('sqlite_integrity_failed')
        if db.execute('PRAGMA foreign_key_check').fetchall():
            raise BackupError('sqlite_foreign_keys_failed')
        tables = {row[0] for row in db.execute("SELECT name FROM sqlite_master WHERE type='table'")}
        expected = {'accounts', 'sessions', 'tickets', 'profile_history', 'economies',
                    'economy_migrations', 'economy_operations', 'match_rewards'}
        if not expected.issubset(tables):
            raise BackupError('account_schema_incomplete')
        identities = set()
        for legacy_id, legacy_key, profile in db.execute('SELECT legacy_id,legacy_key,profile FROM accounts'):
            if hashlib.sha256(legacy_key.encode()).hexdigest() != legacy_id or not profile:
                raise BackupError('account_identity_invalid')
            identities.add(legacy_id)
        for identity, data, revision in db.execute('SELECT legacy_id,data,revision FROM economies'):
            data = json.loads(data)
            if identity not in identities or not isinstance(revision, int) or revision < 1:
                raise BackupError('economy_identity_invalid')
            for field in ('dust', 'boxes'):
                if type(data.get(field)) is not int or data[field] < 0:
                    raise BackupError('economy_balance_invalid')
            if not isinstance(data.get('owned'), list) or not isinstance(data.get('arts'), dict):
                raise BackupError('economy_inventory_invalid')
        return {name: db.execute('SELECT count(*) FROM ' + name).fetchone()[0]
                for name in ('accounts', 'economies', 'match_rewards', 'economy_operations')}


def snapshot(config, target):
    maximum = config.get('max_snapshot_bytes', 128 * MIB)
    # Compare persisted game files/outbox before and after the online DB snapshot.
    # Active writes cause a retry. The services are never stopped or paused.
    for attempt in range(config.get('snapshot_attempts', 5)):
        if target.exists():
            shutil.rmtree(target)
        target.mkdir(mode=0o700)
        try:
            sources = inventory(config)
            estimated = sum(source.stat().st_size for source in sources.values())
            estimated += (Path(config['accounts_root']) / 'data/accounts.sqlite').stat().st_size
            chat_source = Path(config['accounts_root']) / 'data/world-chat.sqlite'
            if chat_source.exists():
                estimated += chat_source.stat().st_size
            if shutil.disk_usage(target).free < config.get('min_free_bytes', 192 * MIB) + 3 * estimated:
                raise BackupError('insufficient_free_space')
            entries = copy_sources(sources, target, maximum)
            database = target / 'accounts/accounts.sqlite'
            database.parent.mkdir(parents=True, exist_ok=True, mode=0o700)
            sqlite_snapshot(Path(config['accounts_root']) / 'data/accounts.sqlite', database)
            chat_source = Path(config['accounts_root']) / 'data/world-chat.sqlite'
            chat_database = target / 'accounts/world-chat.sqlite'
            if chat_source.exists():
                sqlite_snapshot(chat_source, chat_database)
            if sum(value['bytes'] for value in entries.values()) + database.stat().st_size + (chat_database.stat().st_size if chat_database.exists() else 0) > maximum:
                raise BackupError('snapshot_size_limit')
            after = inventory(config)
            if sources != after or any(sha(after[name]) != value['sha256'] for name, value in entries.items()):
                raise BackupError('game_files_changed')
            summary = validate_database(database)
            if chat_database.exists():
                summary.update(validate_chat_summary(chat_database))
                entries['accounts/world-chat.sqlite'] = {'sha256': sha(chat_database), 'bytes': chat_database.stat().st_size}
            entries['accounts/accounts.sqlite'] = {'sha256': sha(database), 'bytes': database.stat().st_size}
            manifest = {'format': 1, 'created_utc': dt.datetime.now(dt.timezone.utc).isoformat(),
                        'files': entries, 'summary': summary,
                        'scope': 'accounts, economy, ratings, friends, histories, saved games, replays, world and private chat, reward outbox, TLS identity, restore configuration',
                        'excluded': 'logs, bug-report media, generated board caches, full PCK/exe assets'}
            (target / 'manifest.json').write_bytes(encoded(manifest))
            return manifest
        except (FileNotFoundError, json.JSONDecodeError, BackupError) as error:
            if isinstance(error, BackupError) and str(error) not in ('game_files_changed',):
                raise
            if attempt + 1 == config.get('snapshot_attempts', 5):
                raise BackupError('no_stable_snapshot_window') from error
            time.sleep(0.25)


def pack(source, target):
    names = sorted(json.loads((source / 'manifest.json').read_text())['files']) + ['manifest.json']
    with tarfile.open(target, 'w:gz', compresslevel=6) as archive:
        for relative in names:
            name = source / relative
            info = archive.gettarinfo(str(name), name.relative_to(source).as_posix())
            info.uid = info.gid = 0
            info.uname = info.gname = ''
            info.mode = 0o600
            with name.open('rb') as stream:
                archive.addfile(info, stream)


def verify_tar(archive_path, destination, maximum=128 * MIB, max_files=12000):
    if destination.exists():
        raise BackupError('restore_target_must_be_new')
    destination.mkdir(mode=0o700)
    names = set()
    total = 0
    with tarfile.open(archive_path, 'r:gz') as archive:
        for info in archive:
            relative = PurePosixPath(info.name)
            if (not info.isfile() or relative.is_absolute() or '..' in relative.parts or
                    '\\' in info.name or ':' in info.name or info.name in names):
                raise BackupError('unsafe_archive_member')
            if relative.parts[0] not in ('accounts', 'godot', 'config', 'runtime', 'manifest.json'):
                raise BackupError('unexpected_archive_member')
            names.add(info.name)
            total += info.size
            if len(names) > max_files + 1 or total > maximum + 4 * MIB:
                raise BackupError('archive_size_limit')
            target = destination / relative
            target.parent.mkdir(parents=True, exist_ok=True, mode=0o700)
            with archive.extractfile(info) as source, target.open('xb') as copied:
                shutil.copyfileobj(source, copied, MIB)
    manifest_path = destination / 'manifest.json'
    if not manifest_path.is_file() or manifest_path.stat().st_size > 4 * MIB:
        raise BackupError('manifest_missing_or_too_large')
    manifest = json.loads(manifest_path.read_text())
    if manifest.get('format') != 1 or not isinstance(manifest.get('files'), dict):
        raise BackupError('manifest_format_invalid')
    if set(manifest['files']) != names - {'manifest.json'}:
        raise BackupError('manifest_file_set_mismatch')
    for name, expected in manifest['files'].items():
        target = destination / name
        if target.stat().st_size != expected['bytes'] or sha(target) != expected['sha256']:
            raise BackupError('restored_file_checksum_mismatch')
        if target.suffix == '.json':
            json.loads(target.read_text(encoding='utf-8-sig'))
    summary = validate_database(destination / 'accounts/accounts.sqlite')
    chat_database = destination / 'accounts/world-chat.sqlite'
    if chat_database.exists():
        summary.update(validate_chat_summary(chat_database))
    if summary != manifest.get('summary'):
        raise BackupError('restored_database_summary_mismatch')
    return manifest


def validate_chat_database(filename):
    with closing(sqlite3.connect(Path(filename).resolve().as_uri() + '?mode=ro', uri=True)) as db:
        if db.execute('PRAGMA integrity_check').fetchone()[0] != 'ok':
            raise BackupError('world_chat_integrity_failed')
        return db.execute('SELECT count(*) FROM messages').fetchone()[0]


def validate_chat_summary(filename):
    summary = {'world_chat_messages': validate_chat_database(filename)}
    with closing(sqlite3.connect(Path(filename).resolve().as_uri() + '?mode=ro', uri=True)) as db:
        tables = {row[0] for row in db.execute("SELECT name FROM sqlite_master WHERE type='table'")}
        if 'private_messages' in tables:
            if not {'private_unread', 'private_chat_meta'}.issubset(tables):
                raise BackupError('private_chat_schema_incomplete')
            summary['private_chat_messages'] = db.execute('SELECT count(*) FROM private_messages').fetchone()[0]
            summary['private_chat_unread'] = db.execute('SELECT coalesce(sum(count),0) FROM private_unread').fetchone()[0]
    return summary


def command(args, timeout=90):
    result = subprocess.run(args, stdin=subprocess.DEVNULL, stdout=subprocess.PIPE,
                            stderr=subprocess.PIPE, timeout=timeout, check=False)
    if result.returncode:
        raise BackupError('external_tool_failed_' + Path(args[0]).name)
    return result.stdout


def encrypt(config, source, destination):
    recipients = config.get('recipients', [])
    if len(recipients) < 2 or not all(re.fullmatch(r'age1(?:pq1)?[a-z0-9]{50,2500}', value) for value in recipients):
        raise BackupError('owner_and_server_recipients_required')
    args = [config.get('age', '/usr/bin/age')]
    for recipient in recipients:
        args += ['-r', recipient]
    command(args + ['-o', str(destination), str(source)])


def restore_drill(config, archive, working):
    decrypted = working / 'restore.tar.gz'
    command([config.get('age', '/usr/bin/age'), '-d', '-i', config['verification_key'],
             '-o', str(decrypted), str(archive)])
    restored = working / 'restored'
    manifest = verify_tar(decrypted, restored, config.get('max_snapshot_bytes', 128 * MIB), config.get('max_files', 12000))
    if config.get('godot'):
        project = working / 'runtime-project'
        project.mkdir()
        (project / 'project.godot').write_text('config_version=5\n[application]\nconfig/name="Tyrants Backup Restore Check"\n')
        environment = dict(os.environ, XDG_DATA_HOME=str(working / 'runtime-data'),
                           XDG_CONFIG_HOME=str(working / 'runtime-config'))
        result = subprocess.run([config['godot'], '--headless', '--path', str(project),
                                 '--script', config['restore_probe'],
                                 '--', '--backup-root=' + str(restored)],
                                stdout=subprocess.PIPE, stderr=subprocess.STDOUT, stdin=subprocess.DEVNULL,
                                env=environment, timeout=60, check=False)
        output = result.stdout.decode('utf-8', errors='replace')
        errors = [line for line in output.splitlines() if line.startswith(('SCRIPT ERROR', 'ERROR:'))
                  and not re.fullmatch(r'ERROR: \d+ resources still in use at exit.*', line)]
        if result.returncode or errors or 'BACKUP GAME RESTORE PASSED' not in output:
            raise BackupError('godot_restore_drill_failed')
    # Restore checks must not rewrite the backed-up profile or economy.
    for name, expected in manifest['files'].items():
        if sha(restored / name) != expected['sha256']:
            raise BackupError('restore_drill_changed_source_copy')
    return manifest


def retention_names(names, recent=12, days=14, weeks=4):
    ordered = sorted((name for name in names if ARCHIVE.fullmatch(name)), reverse=True)
    keep = set(ordered[:recent])
    daily = set()
    weekly = set()
    for name in ordered:
        date = dt.datetime.strptime(ARCHIVE.fullmatch(name)[1], '%Y%m%dT%H%M%SZ')
        day = date.date().isoformat()
        week = date.isocalendar()[:2]
        if day not in daily and len(daily) < days:
            keep.add(name)
            daily.add(day)
        if week not in weekly and len(weekly) < weeks:
            keep.add(name)
            weekly.add(week)
    return keep


def rotate(config, directory):
    files = sorted((path for path in directory.iterdir() if ARCHIVE.fullmatch(path.name)), reverse=True)
    keep = retention_names([path.name for path in files])
    budget = config.get('local_budget_bytes', 256 * MIB)
    total = 0
    for index, file in enumerate(files):
        if file.is_symlink() or file.resolve().parent != directory.resolve():
            raise BackupError('unsafe_rotation_path')
        chosen = file.name in keep and (total + file.stat().st_size <= budget or index < 2)
        if chosen:
            total += file.stat().st_size
        else:
            file.unlink()
    return {'archives': sum(1 for path in directory.iterdir() if ARCHIVE.fullmatch(path.name)), 'bytes': total}


def drive_upload(config, archive, working):
    remote = config.get('drive_remote')
    if not remote:
        return False
    if not re.fullmatch(r'tyrants-drive:[a-zA-Z0-9_/-]*', remote):
        raise BackupError('unexpected_drive_destination')
    base = [config.get('rclone', '/usr/bin/rclone'), '--config', config['rclone_config'],
            '--retries', '2', '--low-level-retries', '2', '--contimeout', '15s', '--timeout', '60s']
    target = remote.rstrip('/') + '/' + archive.name
    command(base + ['copyto', str(archive), target], timeout=120)
    # Read back the encrypted object to the VPS, never to the owner's PC.
    returned = working / 'drive-readback.age'
    command(base + ['copyto', target, str(returned)], timeout=120)
    if sha(returned) != sha(archive):
        raise BackupError('drive_readback_checksum_failed')
    with tempfile.TemporaryDirectory(prefix='drive-restore-', dir=working) as temporary:
        restore_drill(config, returned, Path(temporary))
    listed = json.loads(command(base + ['lsjson', remote, '--files-only'], timeout=60))
    names = [entry['Name'] for entry in listed if ARCHIVE.fullmatch(entry.get('Name', ''))]
    keep = retention_names(names)
    for name in names:
        if name not in keep:
            command(base + ['deletefile', remote.rstrip('/') + '/' + name], timeout=60)
    return True


def run(config):
    os.umask(0o077)
    root = Path(config['backup_root']).resolve()
    for source in (Path(config['godot_data']).resolve(), Path(config['accounts_root']).resolve()):
        if root == source or root in source.parents or source in root.parents:
            raise BackupError('backup_directory_must_be_separate')
    root.mkdir(parents=True, exist_ok=True, mode=0o700)
    directory = root / 'archives'
    directory.mkdir(mode=0o700, exist_ok=True)
    with (root / 'backup.lock').open('a') as lock:
        try:
            fcntl.flock(lock, fcntl.LOCK_EX | fcntl.LOCK_NB)
        except BlockingIOError as error:
            raise BackupError('another_backup_is_running') from error
        for stale in root.glob('.work-*'):
            if stale.is_symlink() or stale.resolve().parent != root:
                raise BackupError('unsafe_temporary_path')
            if stale.is_dir():
                shutil.rmtree(stale)
        before = {}
        status_file = root / 'health.json'
        if status_file.exists():
            before = json.loads(status_file.read_text())
        try:
            with tempfile.TemporaryDirectory(prefix='.work-', dir=root) as temporary:
                working = Path(temporary)
                manifest = snapshot(config, working / 'snapshot')
                plain = working / 'snapshot.tar.gz'
                pack(working / 'snapshot', plain)
                name = 'backup-' + dt.datetime.now(dt.timezone.utc).strftime('%Y%m%dT%H%M%SZ') + '-' + uuid.uuid4().hex[:8] + '.tar.gz.age'
                encrypted = working / name
                encrypt(config, plain, encrypted)
                with tempfile.TemporaryDirectory(prefix='check-', dir=working) as checking:
                    restore_drill(config, encrypted, Path(checking))
                destination = directory / name
                encrypted.replace(destination)
                with destination.open('rb') as stream:
                    os.fsync(stream.fileno())
                rotation = rotate(config, directory)
                before = dict(before, last_local_success_utc=dt.datetime.now(dt.timezone.utc).isoformat(),
                              last_archive=name, verified_restore=True, drive_verified=False,
                              local_retention=rotation)
                atomic(status_file, before)
                offsite = drive_upload(config, destination, working)
                result = {'last_success_utc': dt.datetime.now(dt.timezone.utc).isoformat(),
                          'last_archive': name, 'archive_bytes': destination.stat().st_size,
                          'verified_restore': True, 'drive_verified': offsite,
                          'summary': manifest['summary'], 'local_retention': rotation}
                atomic(status_file, result)
                print('BACKUP VERIFIED ' + json.dumps(result, sort_keys=True))
                return result
        except Exception as error:
            # Keep previous successful backups/status; no secret values in journal.
            result = dict(before, last_failure_utc=dt.datetime.now(dt.timezone.utc).isoformat(),
                          failure_code=str(error) if isinstance(error, BackupError) else type(error).__name__)
            atomic(status_file, result)
            raise


if __name__ == '__main__':
    parser = argparse.ArgumentParser()
    parser.add_argument('--config', required=True)
    options = parser.parse_args()
    try:
        run(json.loads(Path(options.config).read_text()))
    except Exception as error:
        print('BACKUP FAILED code=' + (str(error) if isinstance(error, BackupError) else type(error).__name__), file=sys.stderr)
        sys.exit(1)
