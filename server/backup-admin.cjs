const path = require('node:path');
const { root, remote, uploadMany } = require('./targeted-release.cjs');
try {
  if (process.argv[2] === 'refresh') {
    const files=['backup.py','test_backup.py','verify_restore.gd','drive_auth.py','tyrants-backup.service','tyrants-backup.timer'];
    uploadMany(files.map(name=>path.join(root,'server/backups',name)),'/opt/tyrants/backup-staging');
    console.log(remote(`
systemctl stop tyrants-backup.service || true
for file in backup.py verify_restore.gd drive_auth.py; do install -m 600 /opt/tyrants/backup-staging/$file /opt/tyrants/backup/$file; done
install -m 644 /opt/tyrants/backup-staging/tyrants-backup.service /etc/systemd/system/tyrants-backup.service
install -m 644 /opt/tyrants/backup-staging/tyrants-backup.timer /etc/systemd/system/tyrants-backup.timer
cd /opt/tyrants/backup-staging
export PATH=/opt/tyrants/backup/tools/age:$PATH
if ! python3 -m unittest -v test_backup > /opt/tyrants/backups/tests.log 2>&1; then tail -n 80 /opt/tyrants/backups/tests.log; exit 1; fi
tail -n 5 /opt/tyrants/backups/tests.log
systemctl daemon-reload
systemctl reset-failed tyrants-backup.service || true
systemctl start --no-block tyrants-backup.service
echo 'ISOLATED RESTORE CHECK STARTED; no game-service restart'
`, 'backup-refresh'));
  } else if (process.argv[2] === 'install') {
    const fs=require('node:fs');
    const recipient=fs.readFileSync(path.join(root,'server/backups/private/owner-recipient.txt'),'utf8').trim();
    const driveFolder=fs.readFileSync(path.join(root,'server/backups/private/drive-folder.txt'),'utf8').trim();
    if(!/^age1(?:pq1)?[a-z0-9]{50,2500}$/.test(recipient))throw Error('Owner recovery recipient missing');
    if(!/^[a-zA-Z0-9_-]{10,100}$/.test(driveFolder))throw Error('Drive destination missing');
    uploadMany([path.join(root,'server/backups/private/owner-recipient.txt')],'/opt/tyrants/backup-staging');
    console.log(remote(`
cd /opt/tyrants
test -x /opt/tyrants/backup/tools/age/age
if test ! -f /etc/tyrants-backup/server-recovery.key; then /opt/tyrants/backup/tools/age/age-keygen -o /etc/tyrants-backup/server-recovery.key >/dev/null 2>&1; fi
chmod 600 /etc/tyrants-backup/server-recovery.key
python3 - <<'CONFIG'
import json,subprocess,os
from pathlib import Path
os.umask(0o077)
config_path=Path('/etc/tyrants-backup/config.json')
config=json.loads(config_path.read_text()) if config_path.exists() else {}
owner=Path('/opt/tyrants/backup-staging/owner-recipient.txt').read_text().strip()
server=subprocess.check_output(['/opt/tyrants/backup/tools/age/age-keygen','-y','/etc/tyrants-backup/server-recovery.key']).decode().strip()
config.update({
 'godot_data':'/opt/tyrants/.local/share/godot/app_userdata/Tyrants of the Underdark',
 'accounts_root':'/opt/tyrants/accounts','backup_root':'/opt/tyrants/backups',
 'version_file':'/opt/tyrants/www/version.txt','age':'/opt/tyrants/backup/tools/age/age',
 'recipients':[owner,server],'verification_key':'/etc/tyrants-backup/server-recovery.key',
 'godot':'/opt/tyrants/godot','pack':'/opt/tyrants/tyrants_server.pck',
 'restore_probe':'/opt/tyrants/backup/verify_restore.gd',
 'restore_configs':['/etc/systemd/system/tyrants.service','/etc/systemd/system/tyrants-accounts.service','/etc/systemd/system/tyrants.service.d/accounts.conf','/etc/nginx/conf.d/tyrants-accounts.conf'],
 'max_snapshot_bytes':134217728,'max_files':12000,'snapshot_attempts':5,
 'local_budget_bytes':268435456,'min_free_bytes':201326592,'drive_folder_id':'${driveFolder}'
})
temporary=config_path.with_suffix('.tmp')
temporary.write_text(json.dumps(config,indent=2)+'\\n')
temporary.chmod(0o600)
temporary.replace(config_path)
print('BACKUP CONFIGURED; dual recovery recipients; Drive connection pending' if not config.get('drive_remote') else 'BACKUP CONFIGURED; Drive connection retained')
CONFIG
install -m 644 /opt/tyrants/backup-staging/tyrants-backup.service /etc/systemd/system/tyrants-backup.service
install -m 644 /opt/tyrants/backup-staging/tyrants-backup.timer /etc/systemd/system/tyrants-backup.timer
systemd-analyze verify /etc/systemd/system/tyrants-backup.service /etc/systemd/system/tyrants-backup.timer
systemctl daemon-reload
systemctl start --no-block tyrants-backup.service
echo 'FIRST BACKUP STARTED; game services remain running'
`, 'backup-install'));
  } else if (process.argv[2] === 'authorize') {
    uploadMany([path.join(root,'server/backups/drive_auth.py')],'/opt/tyrants/backup-staging');
    console.log(remote(`
install -m 600 /opt/tyrants/backup-staging/drive_auth.py /opt/tyrants/backup/drive_auth.py
systemd-run --unit=tyrants-drive-authorize --collect --property=RuntimeMaxSec=15min --property=UMask=0077 /usr/bin/python3 /opt/tyrants/backup/drive_auth.py
echo 'GOOGLE DRIVE AUTHORIZATION STARTED; no tokens will be printed'
`, 'backup-authorize'));
  } else if (process.argv[2] === 'auth-status') {
    console.log(remote(`
test ! -f /etc/tyrants-backup/authorization.json || cat /etc/tyrants-backup/authorization.json
systemctl show tyrants-drive-authorize.service -p ActiveState -p SubState -p Result 2>/dev/null || true
`, 'backup-auth-status'));
  } else if (process.argv[2] === 'run') {
    console.log(remote('systemctl start --no-block tyrants-backup.service\necho BACKUP_RUN_STARTED','backup-run'));
  } else if (process.argv[2] === 'status') {
    console.log(remote(`
systemctl show tyrants-backup.service -p ActiveState -p SubState -p Result -p ExecMainStatus
test ! -f /opt/tyrants/backups/health.json || cat /opt/tyrants/backups/health.json
journalctl -u tyrants-backup.service -n 8 --no-pager -o cat
systemctl is-active tyrants tyrants-accounts
df -h /opt/tyrants
`, 'backup-status'));
  } else if (process.argv[2] === 'enable') {
    console.log(remote(`
python3 - <<'READY'
import json
from pathlib import Path
health=json.loads(Path('/opt/tyrants/backups/health.json').read_text())
assert health['verified_restore'] and health['last_success_utc']
print('FIRST RESTORE DRILL VERIFIED')
READY
systemctl enable --now tyrants-backup.timer
systemctl list-timers tyrants-backup.timer --no-pager
`, 'backup-enable'));
  } else if (process.argv[2] === 'prepare') {
    console.log(remote('install -d -m 700 /opt/tyrants/backup-staging /opt/tyrants/backup /opt/tyrants/backups /etc/tyrants-backup', 'backup-prepare-dirs'));
    const files=['backup.py','test_backup.py','verify_restore.gd','drive_auth.py','tyrants-backup.service','tyrants-backup.timer'];
    uploadMany(files.map(name=>path.join(root,'server/backups',name)),'/opt/tyrants/backup-staging');
    const fs=require('node:fs');
    const linux=path.join(root,'server/backups/private/age-linux.tar.gz');
    if(fs.existsSync(linux))uploadMany([linux,path.join(root,'server/backups/private/age-linux.sha256')],'/opt/tyrants/backup-staging');
    console.log(remote(`
cd /opt/tyrants
export DEBIAN_FRONTEND=noninteractive
if ! command -v age >/dev/null || ! command -v rclone >/dev/null; then
 apt-get update -qq
 apt-get install -y --no-install-recommends age rclone
fi
if test -f /opt/tyrants/backup-staging/age-linux.tar.gz; then
 cd /opt/tyrants/backup-staging
 sha256sum --check --status age-linux.sha256
 install -d -m 700 /opt/tyrants/backup/tools
 tar -xzf age-linux.tar.gz --no-same-owner -C /opt/tyrants/backup/tools
 export PATH=/opt/tyrants/backup/tools/age:$PATH
fi
install -m 600 /opt/tyrants/backup-staging/backup.py /opt/tyrants/backup/backup.py
install -m 600 /opt/tyrants/backup-staging/verify_restore.gd /opt/tyrants/backup/verify_restore.gd
install -m 600 /opt/tyrants/backup-staging/drive_auth.py /opt/tyrants/backup/drive_auth.py
cd /opt/tyrants/backup-staging
if ! python3 -m unittest -v test_backup > /opt/tyrants/backups/tests.log 2>&1; then tail -n 80 /opt/tyrants/backups/tests.log; exit 1; fi
tail -n 25 /opt/tyrants/backups/tests.log
age --version
rclone version | head -n 3
systemctl is-active tyrants tyrants-accounts
`, 'backup-prepare'));
  } else {
  if (process.argv[2] !== 'inspect') throw Error('Supported actions: inspect, prepare, install, status, enable, authorize, auth-status, run');
  console.log(remote(`
cd /opt/tyrants
df -h /opt/tyrants
findmnt -no FSTYPE,TARGET /opt/tyrants || true
free -m
systemctl is-active tyrants tyrants-accounts
systemctl list-timers --all --no-pager | head -n 25
python3 --version
for tool in restic rclone borg aws age openssl; do command -v "$tool" || true; done
test ! -x /usr/bin/rclone || rclone listremotes 2>/dev/null
for config in /root/.config/rclone/rclone.conf /root/.aws/config /root/.aws/credentials /etc/tyrants-backup.env /etc/tyrants-backup/remote.json; do
 if test -f "$config"; then stat -c '%n mode=%a bytes=%s' "$config"; fi
done
du -sh /opt/tyrants/accounts/data '/opt/tyrants/.local/share/godot/app_userdata/Tyrants of the Underdark' /opt/tyrants/release-backups
find /opt/tyrants -maxdepth 2 -type d -iname '*backup*' -print
`, 'backup-inspect'));
  }
} catch (error) { console.error(error.stack); process.exitCode = 1; }
