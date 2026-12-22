// Additive account-service upgrade. No game restart and no private DB export.
const fs = require('node:fs');
const path = require('node:path');
const {root,work,remote,uploadMany}=require('./targeted-release.cjs');
try {
  const report=JSON.parse(fs.readFileSync(path.join(work,'release/targeted.json')));
  if(!report.client_only || !Number.isSafeInteger(report.build)) throw Error('Expected a reviewed client-only release');
  const stage='/opt/tyrants/releases/'+report.build;
  const backup='/opt/tyrants/release-backups/'+report.build;
  if(process.argv[2]==='capacity') {
    console.log(remote(`
# Only regenerable downloaded package metadata/cache; no game or backup files.
apt-get clean
find /var/lib/apt/lists -maxdepth 1 -type f ! -name lock -delete
python3 - <<'PY'
import shutil
assert shutil.disk_usage('/opt/tyrants').free > ${report.target_size} + 256*1024*1024, 'Insufficient space for a safely staged package'
print('STAGING CAPACITY VERIFIED')
PY
df -h /opt/tyrants
`, 'account-ui-capacity'));
  } else if(process.argv[2]==='service') {
    uploadMany([path.join(root,'server/accounts/service.cjs')],stage);
    console.log(remote(`
install -d -m 700 ${backup}
sha256sum /opt/tyrants/tyrants_server.pck > ${backup}/server.sha256
sha256sum /opt/tyrants/www/TyrantsOfTheUnderdark.zip > ${backup}/zip.sha256
systemctl show tyrants -p MainPID --value > ${backup}/game.pid
cp -p /opt/tyrants/www/version.txt ${backup}/version.txt
cp -p /opt/tyrants/accounts/service.cjs ${backup}/service-before.cjs
# The former service uses positional INSERT; make its rollback compatible with
# the added defaulted column, without reversing any database/profile changes.
python3 - <<'PY'
from pathlib import Path
p=Path('${backup}/service-before.cjs')
p.write_text(p.read_text().replace('INSERT INTO sessions VALUES (?,?,?)','INSERT INTO sessions (digest,account,expires) VALUES (?,?,?)'))
PY
rollback() {
 trap - ERR
 install -m 644 ${backup}/service-before.cjs /opt/tyrants/accounts/service.cjs
 systemctl restart tyrants-accounts
}
trap rollback ERR
systemctl stop tyrants-accounts
python3 - <<'PY'
import sqlite3,hashlib,json,os
from pathlib import Path
src=sqlite3.connect('file:/opt/tyrants/accounts/data/accounts.sqlite?mode=ro',uri=True)
dest=sqlite3.connect('${backup}/accounts-before.sqlite')
src.backup(dest)
assert dest.execute('pragma integrity_check').fetchone()[0]=='ok'
rows={table:src.execute('select * from '+table+' order by 1').fetchall() for table in ['accounts','economies','economy_migrations','economy_operations','match_rewards','profile_history']}
Path('${backup}/progress.sha256').write_text(hashlib.sha256(json.dumps(rows,sort_keys=True).encode()).hexdigest())
dest.close(); src.close()
os.chmod('${backup}/accounts-before.sqlite',0o600)
print('SERVER-LOCAL ACCOUNT BACKUP VERIFIED')
PY
install -m 644 -o root -g root ${stage}/service.cjs /opt/tyrants/accounts/service.cjs
systemctl start tyrants-accounts
for attempt in $(seq 1 15); do
 if test "$(curl --silent --output /dev/null --write-out '%{http_code}' -H 'X-Tyrants-Economy: 2' http://127.0.0.1:7790/v1/me)" = 401; then break; fi
 sleep 1
done
test "$(curl --silent --output /dev/null --write-out '%{http_code}' -H 'X-Tyrants-Economy: 2' http://127.0.0.1:7790/v1/me)" = 401
python3 - <<'PY'
import sqlite3,hashlib,json
from pathlib import Path
src=sqlite3.connect('file:/opt/tyrants/accounts/data/accounts.sqlite?mode=ro',uri=True)
rows={table:src.execute('select * from '+table+' order by 1').fetchall() for table in ['accounts','economies','economy_migrations','economy_operations','match_rewards','profile_history']}
assert hashlib.sha256(json.dumps(rows,sort_keys=True).encode()).hexdigest()==Path('${backup}/progress.sha256').read_text()
assert any(c[1]=='remember' for c in src.execute('pragma table_info(sessions)'))
print('EXISTING ACCOUNT PROGRESS UNCHANGED; accounts=',len(rows['accounts']))
src.close()
PY
sha256sum --check ${backup}/server.sha256 ${backup}/zip.sha256
test "$(systemctl show tyrants -p MainPID --value)" = "$(cat ${backup}/game.pid)"
systemctl is-active tyrants tyrants-accounts tyrants-backup.timer
trap - ERR
echo 'ACCOUNT UI SERVICE DEPLOYED; game process unchanged'
`, 'account-ui-service'));
  } else throw Error('Use capacity or service');
} catch(error) {console.error(error.stack);process.exitCode=1;}
