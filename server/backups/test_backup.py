import io
import json
import os
from pathlib import Path
import shutil
import sqlite3
import subprocess
import tarfile
import tempfile
from contextlib import redirect_stdout
from types import SimpleNamespace
import unittest
from unittest.mock import patch

import backup
import drive_auth


class BackupTests(unittest.TestCase):
    def setUp(self):
        self.temporary = tempfile.TemporaryDirectory(prefix='tyrants-backup-test-')
        self.root = Path(self.temporary.name)
        self.godot = self.root / 'game'
        self.accounts = self.root / 'account'
        self.godot.mkdir()
        (self.accounts / 'data/reward-outbox').mkdir(parents=True)
        (self.godot / 'ratings_names.json').write_text('{"player":"existing"}')
        (self.godot / 'ratings.json').write_text('{"existing":{"rating":1742}}')
        (self.godot / 'saves').mkdir()
        (self.godot / 'saves/ROOM.json').write_text('{"header":{"code":"ROOM"},"intents":[]}')
        (self.accounts / 'service.cjs').write_text('// synthetic service fixture')
        (self.root / 'version.txt').write_text('123 abc signature\n')
        self.database = self.accounts / 'data/accounts.sqlite'
        self.db = sqlite3.connect(self.database)
        self.db.executescript('''PRAGMA journal_mode=WAL;
          CREATE TABLE accounts (id TEXT PRIMARY KEY,legacy_id TEXT,legacy_key TEXT,profile TEXT);
          CREATE TABLE sessions (account TEXT REFERENCES accounts(id));
          CREATE TABLE tickets (account TEXT REFERENCES accounts(id));
          CREATE TABLE profile_history (account TEXT REFERENCES accounts(id));
          CREATE TABLE economies (legacy_id TEXT,data TEXT,revision INTEGER);
          CREATE TABLE economy_migrations (legacy_id TEXT,profile TEXT);
          CREATE TABLE economy_operations (legacy_id TEXT,id TEXT);
          CREATE TABLE match_rewards (legacy_id TEXT,id TEXT);
        ''')
        self.identity = backup.hashlib.sha256(b'existing-player-key').hexdigest()
        self.db.execute('INSERT INTO accounts VALUES (?,?,?,?)', ('one', self.identity, 'existing-player-key', '[profile]\nname="Existing"'))
        self.db.execute('INSERT INTO economies VALUES (?,?,?)', (self.identity, json.dumps({'dust': 321, 'boxes': 7, 'owned': ['shader:faerie'], 'arts': {}}), 5))
        self.db.commit()
        self.config = {'godot_data': str(self.godot), 'accounts_root': str(self.accounts),
                       'version_file': str(self.root / 'version.txt'), 'backup_root': str(self.root / 'backups'),
                       'min_free_bytes': 0, 'max_snapshot_bytes': 8 * backup.MIB}

    def tearDown(self):
        self.db.close()
        self.temporary.cleanup()

    def make_archive(self, name='fixture.tar.gz'):
        source = self.root / ('snapshot-' + name)
        manifest = backup.snapshot(self.config, source)
        archive = self.root / name
        backup.pack(source, archive)
        return source, archive, manifest

    def test_online_snapshot_restores_wal_and_complete_progress(self):
        before = backup.sha(self.godot / 'ratings.json')
        _, archive, manifest = self.make_archive()
        target = self.root / 'restored'
        result = backup.verify_tar(archive, target)
        self.assertEqual(result['summary']['accounts'], 1)
        self.assertEqual(manifest['summary']['economies'], 1)
        with sqlite3.connect(target / 'accounts/accounts.sqlite') as restored:
            data = json.loads(restored.execute('SELECT data FROM economies').fetchone()[0])
            self.assertEqual((data['dust'], data['boxes'], data['owned']), (321, 7, ['shader:faerie']))
        self.assertEqual(backup.sha(self.godot / 'ratings.json'), before)
        self.assertEqual((target / 'godot/saves/ROOM.json').read_text(), (self.godot / 'saves/ROOM.json').read_text())
        self.assertFalse((target / 'accounts/accounts.sqlite-wal').stat().st_size if (target / 'accounts/accounts.sqlite-wal').exists() else 0)

    def test_pending_reward_event_is_included(self):
        event = self.accounts / 'data/reward-outbox' / ('a' * 32 + '.json')
        event.write_text(json.dumps({'id': 'a' * 32, 'players': [{'legacy_id': self.identity, 'place': 1}]}))
        source, _, _ = self.make_archive()
        self.assertEqual((source / 'accounts/reward-outbox' / event.name).read_bytes(), event.read_bytes())

    def test_world_chat_snapshot_preserves_wal_and_key(self):
        key = self.accounts / 'data/world-chat.key'
        key.write_text('a' * 64)
        with sqlite3.connect(self.accounts / 'data/world-chat.sqlite') as chat:
            chat.execute('PRAGMA journal_mode=WAL')
            chat.execute('CREATE TABLE messages(id INTEGER PRIMARY KEY,text TEXT)')
            chat.execute('INSERT INTO messages VALUES(1,?)', ('persistent world chat',))
            chat.commit()
            _, archive, manifest = self.make_archive('chat.tar.gz')
            result = backup.verify_tar(archive, self.root / 'restored-chat')
            self.assertEqual(result['summary']['world_chat_messages'], 1)
            self.assertEqual(manifest['summary']['world_chat_messages'], 1)
            self.assertEqual((self.root / 'restored-chat/config/accounts/data/world-chat.key').read_text(), 'a' * 64)

    def test_private_chat_snapshot_preserves_messages_and_unread_wal(self):
        with sqlite3.connect(self.accounts / 'data/world-chat.sqlite') as chat:
            chat.executescript('''PRAGMA journal_mode=WAL;
              CREATE TABLE messages(id INTEGER PRIMARY KEY,text TEXT);
              CREATE TABLE private_messages(id INTEGER PRIMARY KEY,text TEXT);
              CREATE TABLE private_unread(owner TEXT,peer TEXT,count INTEGER);
              CREATE TABLE private_chat_meta(name TEXT,value TEXT);''')
            chat.execute('INSERT INTO private_messages VALUES(1,?)', ('private archive',))
            chat.execute('INSERT INTO private_unread VALUES(?,?,?)', ('a', 'b', 75))
            chat.commit()
            _, archive, manifest = self.make_archive('private-chat.tar.gz')
            result = backup.verify_tar(archive, self.root / 'restored-private-chat')
            self.assertEqual(result['summary']['private_chat_messages'], 1)
            self.assertEqual(manifest['summary']['private_chat_unread'], 75)
            with sqlite3.connect(self.root / 'restored-private-chat/accounts/world-chat.sqlite') as restored:
                self.assertEqual(restored.execute('SELECT text FROM private_messages').fetchone()[0], 'private archive')
                self.assertEqual(restored.execute('SELECT count FROM private_unread').fetchone()[0], 75)

    def test_retries_changed_game_books_without_stopping_services(self):
        original = backup.sqlite_snapshot
        calls = []

        def mutate(source, destination):
            original(source, destination)
            calls.append(1)
            if len(calls) == 1:
                (self.godot / 'ratings.json').write_text('{"existing":{"rating":1800}}')

        with patch.object(backup, 'sqlite_snapshot', mutate):
            source, _, _ = self.make_archive()
        self.assertEqual(len(calls), 2)
        self.assertIn('1800', (source / 'godot/ratings.json').read_text())

    def test_game_write_never_stabilizes_keeps_prior_backups(self):
        self.config['snapshot_attempts'] = 2
        old = self.root / 'old-backup.age'
        old.write_bytes(b'old good archive')
        original = backup.sqlite_snapshot
        counter = []

        def mutate(source, destination):
            original(source, destination)
            counter.append(1)
            (self.godot / 'ratings.json').write_text(json.dumps({'changed': len(counter)}))

        with patch.object(backup, 'sqlite_snapshot', mutate), self.assertRaisesRegex(backup.BackupError, 'no_stable_snapshot_window'):
            self.make_archive()
        self.assertEqual(old.read_bytes(), b'old good archive')

    def test_live_json_partially_written_is_not_accepted(self):
        self.config['snapshot_attempts'] = 1
        (self.godot / 'ratings.json').write_text('{"unfinished":')
        with self.assertRaisesRegex(backup.BackupError, 'no_stable_snapshot_window'):
            self.make_archive()

    def test_symlink_source_refused(self):
        (self.godot / 'secret.json').symlink_to(self.root / 'version.txt')
        with self.assertRaisesRegex(backup.BackupError, 'symlink'):
            self.make_archive()

    def test_missing_books_fail_closed(self):
        (self.godot / 'ratings_names.json').unlink()
        with self.assertRaisesRegex(backup.BackupError, 'player_books_missing'):
            self.make_archive()

    def test_free_space_and_snapshot_limits(self):
        self.config['min_free_bytes'] = 10 ** 30
        with self.assertRaisesRegex(backup.BackupError, 'insufficient_free_space'):
            self.make_archive()
        self.config['min_free_bytes'] = 0
        self.config['max_snapshot_bytes'] = 1
        with self.assertRaisesRegex(backup.BackupError, 'snapshot_size_limit'):
            self.make_archive('second.tar.gz')

    def test_negative_inventory_fails_restore_validation(self):
        self.db.execute('UPDATE economies SET data=?', (json.dumps({'dust': -1, 'boxes': 0, 'owned': [], 'arts': {}}),))
        self.db.commit()
        with self.assertRaisesRegex(backup.BackupError, 'balance'):
            self.make_archive()

    def test_tampered_archived_book_is_rejected(self):
        source, _, _ = self.make_archive()
        (source / 'godot/ratings.json').write_text('{"tampered":true}')
        archive = self.root / 'tampered.tar.gz'
        backup.pack(source, archive)
        with self.assertRaisesRegex(backup.BackupError, 'checksum'):
            backup.verify_tar(archive, self.root / 'tampered-restored')

    def test_unsafe_archive_paths_links_and_duplicates(self):
        for index, name in enumerate(('../escape', '/absolute', 'godot/../../escape')):
            archive = self.root / ('unsafe' + str(index) + '.tar.gz')
            with tarfile.open(archive, 'w:gz') as tar:
                info = tarfile.TarInfo(name)
                info.size = 1
                tar.addfile(info, io.BytesIO(b'x'))
            with self.assertRaisesRegex(backup.BackupError, 'unsafe_archive_member'):
                backup.verify_tar(archive, self.root / ('out' + str(index)))
        archive = self.root / 'link.tar.gz'
        with tarfile.open(archive, 'w:gz') as tar:
            info = tarfile.TarInfo('godot/link')
            info.type = tarfile.SYMTYPE
            info.linkname = '/etc/passwd'
            tar.addfile(info)
        with self.assertRaisesRegex(backup.BackupError, 'unsafe_archive_member'):
            backup.verify_tar(archive, self.root / 'link-out')

    def test_retention_and_budget_only_touch_owned_archive_names(self):
        directory = self.root / 'rotation'
        directory.mkdir()
        special = directory / 'manual-important.age'
        special.write_bytes(b'keep')
        for day in range(1, 21):
            for hour in (0, 6, 12, 18):
                (directory / f'backup-202612{day:02d}T{hour:02d}0000Z-12345678.tar.gz.age').write_bytes(b'x' * 10)
        self.config['local_budget_bytes'] = 60
        result = backup.rotate(self.config, directory)
        self.assertLessEqual(result['bytes'], 60)
        self.assertGreaterEqual(result['archives'], 2)
        self.assertEqual(special.read_bytes(), b'keep')
        self.assertTrue((directory / 'backup-20261220T180000Z-12345678.tar.gz.age').exists())

    def test_oauth_tokens_remain_in_private_server_config(self):
        root = self.root / 'oauth'
        root.mkdir()
        (root / 'config.json').write_text(json.dumps({'drive_folder_id': 'synthetic-folder-12345'}))
        token = {'access_token': 'synthetic-private-access', 'refresh_token': 'synthetic-private-refresh', 'token_type': 'Bearer'}
        process = SimpleNamespace(stdout=iter(['http://127.0.0.1:53682/auth?state=synthetic\n', json.dumps(token) + '\n']),
                                  wait=lambda timeout: 0, poll=lambda: 0)
        output = io.StringIO()
        with patch.object(drive_auth, 'ROOT', root), patch.object(drive_auth, 'CONFIG', root / 'rclone.conf'), patch.object(drive_auth, 'STATUS', root / 'authorization.json'), patch.object(drive_auth.subprocess, 'Popen', return_value=process), patch.object(drive_auth.subprocess, 'run', return_value=SimpleNamespace(returncode=0)), redirect_stdout(output):
            drive_auth.run()
        self.assertNotIn(token['access_token'], output.getvalue())
        self.assertNotIn(token['refresh_token'], output.getvalue())
        self.assertEqual((root / 'rclone.conf').stat().st_mode & 0o777, 0o600)
        status = json.loads((root / 'authorization.json').read_text())
        self.assertEqual(status['state'], 'authorized')
        self.assertNotIn('token', status)
        self.assertEqual(json.loads((root / 'config.json').read_text())['drive_remote'], 'tyrants-drive:tyrants-progress-v1')

    def test_oauth_without_refresh_token_never_enables_cloud_backup(self):
        root = self.root / 'oauth-failed'
        root.mkdir()
        (root / 'config.json').write_text(json.dumps({'drive_folder_id': 'synthetic-folder-12345'}))
        process = SimpleNamespace(stdout=iter([json.dumps({'access_token': 'synthetic-access-only'}) + '\n']),
                                  wait=lambda timeout: 0, poll=lambda: 0)
        with patch.object(drive_auth, 'ROOT', root), patch.object(drive_auth, 'CONFIG', root / 'rclone.conf'), patch.object(drive_auth, 'STATUS', root / 'authorization.json'), patch.object(drive_auth.subprocess, 'Popen', return_value=process), self.assertRaises(SystemExit):
            drive_auth.run()
        self.assertFalse((root / 'rclone.conf').exists())
        self.assertNotIn('drive_remote', json.loads((root / 'config.json').read_text()))
        self.assertEqual(json.loads((root / 'authorization.json').read_text())['state'], 'failed')

    @unittest.skipUnless(shutil.which('age') and shutil.which('age-keygen'), 'age CLI required')
    def test_real_encryption_both_recovery_keys_and_restore(self):
        keys = []
        recipients = []
        for name in ('owner', 'server'):
            key = self.root / (name + '.key')
            subprocess.run(['age-keygen', '-o', str(key)], check=True, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
            recipient = subprocess.check_output(['age-keygen', '-y', str(key)]).decode().strip()
            keys.append(key)
            recipients.append(recipient)
        self.config.update({'age': shutil.which('age'), 'recipients': recipients, 'verification_key': str(keys[1])})
        result = backup.run(self.config)
        self.assertTrue(result['verified_restore'])
        archive = Path(self.config['backup_root']) / 'archives' / result['last_archive']
        self.assertNotIn(b'existing-player-key', archive.read_bytes())
        self.config['verification_key'] = str(keys[0])
        with tempfile.TemporaryDirectory(prefix='.work-', dir=self.root) as temporary:
            restored = backup.restore_drill(self.config, archive, Path(temporary))
            self.assertEqual(restored['summary']['accounts'], 1)
        self.assertEqual(len(list(Path(self.config['backup_root']).glob('.work-*'))), 0)


if __name__ == '__main__':
    unittest.main(verbosity=2)
