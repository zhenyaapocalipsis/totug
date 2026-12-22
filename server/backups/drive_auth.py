#!/usr/bin/env python3
"""One-time OAuth broker. Tokens stay root-only on VPS, never in tool output."""
import json
import os
from pathlib import Path
import re
import subprocess
import time

from backup import atomic

ROOT = Path('/etc/tyrants-backup')
CONFIG = ROOT / 'rclone.conf'
STATUS = ROOT / 'authorization.json'


def run():
    os.umask(0o077)
    settings = json.loads((ROOT / 'config.json').read_text())
    folder = settings.get('drive_folder_id', '')
    if not re.fullmatch(r'[a-zA-Z0-9_-]{10,100}', folder):
        raise SystemExit('Drive folder must be configured privately.')
    atomic(STATUS, {'state': 'starting'})
    command = ['/usr/bin/rclone', 'authorize', 'drive', '--auth-no-open-browser', '--config', str(CONFIG)]
    environment = dict(os.environ, RCLONE_DRIVE_SCOPE='drive')
    process = subprocess.Popen(command, stdout=subprocess.PIPE, stderr=subprocess.STDOUT,
                               stdin=subprocess.DEVNULL, env=environment, text=True, bufsize=1)
    token = None
    output = []
    try:
        for line in process.stdout:
            output.append(line)
            if len(output) > 200:
                output.pop(0)
            match = re.search(r'http://127\.0\.0\.1:53682/auth\?[^\s"<>]+', line)
            if match:
                atomic(STATUS, {'state': 'waiting_google', 'url': match[0]})
            # rclone's authorize output is machine-local. Never echo it.
            start = line.find('{')
            if start >= 0:
                try:
                    candidate = json.loads(line[start:])
                    if candidate.get('access_token'):
                        token = candidate
                except (json.JSONDecodeError, AttributeError):
                    pass
        if process.wait(timeout=10) != 0:
            raise RuntimeError('oauth_process_failed')
        if token is None:
            text = ''.join(output)
            for match in re.finditer(r'\{[^{}]*"access_token"[^{}]*\}', text, re.S):
                candidate = json.loads(match[0])
                if candidate.get('access_token'):
                    token = candidate
                    break
        if not token or not token.get('refresh_token'):
            raise RuntimeError('offline_authorization_missing')
        temporary = ROOT / 'rclone.conf.tmp'
        temporary.write_text('[tyrants-drive]\ntype = drive\nscope = drive\nroot_folder_id = ' + folder + '\ntoken = ' + json.dumps(token, separators=(',', ':')) + '\n')
        temporary.chmod(0o600)
        temporary.replace(CONFIG)
        base = ['/usr/bin/rclone', '--config', str(CONFIG), '--contimeout', '15s', '--timeout', '30s']
        # All actual file operations are confined to the folder supplied by the owner.
        result = subprocess.run(base + ['mkdir', 'tyrants-drive:tyrants-progress-v1'],
                                stdout=subprocess.DEVNULL, stderr=subprocess.PIPE, timeout=60)
        if result.returncode:
            raise RuntimeError('drive_folder_write_access_failed')
        config_path = ROOT / 'config.json'
        config = json.loads(config_path.read_text())
        config['drive_remote'] = 'tyrants-drive:tyrants-progress-v1'
        config['rclone_config'] = str(CONFIG)
        atomic(config_path, config)
        atomic(STATUS, {'state': 'authorized', 'folder_id': folder,
                        'subfolder': 'tyrants-progress-v1', 'authorized_utc': time.strftime('%Y-%m-%dT%H:%M:%SZ', time.gmtime())})
        print('GOOGLE DRIVE BACKUP AUTHORIZED; tokens retained on VPS only.')
    except Exception as error:
        process.kill() if process.poll() is None else None
        atomic(STATUS, {'state': 'failed', 'code': str(error) if isinstance(error, RuntimeError) else type(error).__name__})
        raise SystemExit(1)


if __name__ == '__main__':
    run()
