const fs = require('node:fs');
const path = require('node:path');
const { work, remote, download } = require('./targeted-release.cjs');
try {
  const report = JSON.parse(fs.readFileSync(path.join(work, 'release/targeted.json')));
  if (!Number.isSafeInteger(report.build) || !/^[a-f0-9]{64}$/.test(report.target_sha)) throw Error('Invalid release report');
  const stage = '/opt/tyrants/releases/' + report.build;
  const backup = '/opt/tyrants/release-backups/' + report.build;
  console.log(remote(`
cd /opt/tyrants
test "$(cut -d' ' -f1 /opt/tyrants/www/version.txt)" = ${report.base_build}
test "$(sha256sum ${stage}/game.pck.next | cut -d' ' -f1)" = ${report.target_sha}
systemctl is-active tyrants-accounts
install -d -m 700 ${backup}
test -e ${backup}/tyrants_server.pck || ln /opt/tyrants/tyrants_server.pck ${backup}/tyrants_server.pck
test -e ${backup}/game.pck || ln /opt/tyrants/www/game.pck ${backup}/game.pck
test -e ${backup}/version.txt || cp -p /opt/tyrants/www/version.txt ${backup}/version.txt
sha256sum /opt/tyrants/www/TyrantsOfTheUnderdark.zip > ${backup}/zip.sha256
if test -f /etc/systemd/system/tyrants.service.d/accounts.conf; then cp -p /etc/systemd/system/tyrants.service.d/accounts.conf ${backup}/accounts.conf; fi
rollback() {
  trap - ERR
  echo 'Cutover failed; checking whether legacy rollback remains safe' >&2
  COUNT=$(/opt/tyrants/accounts/node/bin/node -e 'const {DatabaseSync}=require("node:sqlite");const db=new DatabaseSync("/opt/tyrants/accounts/data/accounts.sqlite");console.log(db.prepare("SELECT count(*) AS n FROM accounts").get().n);db.close()')
  if test "$COUNT" != 0; then echo 'Linked accounts exist: retaining account-aware package for recovery' >&2; systemctl start tyrants; return 1; fi
  if ! test ${backup}/tyrants_server.pck -ef /opt/tyrants/tyrants_server.pck; then
    rm -f /opt/tyrants/rollback-server.pck
    ln ${backup}/tyrants_server.pck /opt/tyrants/rollback-server.pck
    mv -f /opt/tyrants/rollback-server.pck /opt/tyrants/tyrants_server.pck
  fi
  if test -f ${backup}/accounts.conf; then cp -p ${backup}/accounts.conf /etc/systemd/system/tyrants.service.d/accounts.conf; else rm -f /etc/systemd/system/tyrants.service.d/accounts.conf; fi
  systemctl daemon-reload
  systemctl restart tyrants
}
trap rollback ERR
systemctl stop tyrants
if test -f ${backup}/player-data.tar.gz && ! test -f ${backup}/player-data-initial.tar.gz; then cp -p ${backup}/player-data.tar.gz ${backup}/player-data-initial.tar.gz; fi
tar -C /opt/tyrants/.local/share/godot/app_userdata -czf ${backup}/player-data.next.tar.gz 'Tyrants of the Underdark'
mv -f ${backup}/player-data.next.tar.gz ${backup}/player-data.tar.gz
python3 - <<'SNAPSHOT'
import hashlib,json
from pathlib import Path
data=Path('/opt/tyrants/.local/share/godot/app_userdata/Tyrants of the Underdark')
out={p.name:hashlib.sha256(p.read_bytes()).hexdigest() for p in data.glob('ratings*.json')}
Path('${backup}/progress.json').write_text(json.dumps(out,sort_keys=True))
print('PLAYER DATA BACKED UP; persistent books=',len(out))
SNAPSHOT
install -d -o tyrants -g tyrants ${stage}/smoke-home
for test in targeted-smoke launcher-smoke fixed_bank_audit; do
  runuser -u tyrants -- env XDG_DATA_HOME=${stage}/smoke-home/share XDG_CONFIG_HOME=${stage}/smoke-home/config /opt/tyrants/godot --headless --path /opt/tyrants --main-pack ${stage}/game.pck.next --script ${stage}/$test.gd >${stage}/$test.log 2>&1
  # Godot's editor-capable Linux binary reports retained script resources at
  # shutdown (also seen in source tests). Keep all runtime/parser errors fatal.
  if grep -E '^SCRIPT ERROR|^ERROR:' ${stage}/$test.log | grep -v -E '^ERROR: [0-9]+ resources still in use at exit'; then cat ${stage}/$test.log; false; fi
done
grep 'TARGETED PACKAGE PASSED' ${stage}/targeted-smoke.log
grep 'SERVER LAUNCHER PASSED' ${stage}/launcher-smoke.log
grep 'FIXED BANK FULL AUDIT boards=8 failures=0' ${stage}/fixed_bank_audit.log
if test -f ${stage}/upgrade-economy.sh; then bash ${stage}/upgrade-economy.sh; fi
ln ${stage}/game.pck.next /opt/tyrants/targeted-server.pck
mv -f /opt/tyrants/targeted-server.pck /opt/tyrants/tyrants_server.pck
install -d /etc/systemd/system/tyrants.service.d
install -m 644 /opt/tyrants/accounts-staging/game-accounts.conf /etc/systemd/system/tyrants.service.d/accounts.conf
systemctl daemon-reload
STARTED_AT=$(date +%s)
systemctl start tyrants
for attempt in $(seq 1 30); do
  journalctl -u tyrants --since "@$STARTED_AT" --no-pager -o cat >${stage}/startup.log
  if grep -q 'Tyrants server: reusable bank 4 two-player / 4 four-player boards; generation disabled' ${stage}/startup.log; then break; fi
  sleep 1
done
systemctl is-active tyrants
grep 'protocol 52' ${stage}/startup.log
grep 'Tyrants server: reusable bank 4 two-player / 4 four-player boards; generation disabled' ${stage}/startup.log
if grep -q -E '^SCRIPT ERROR|^ERROR:' ${stage}/startup.log; then cat ${stage}/startup.log; false; fi
python3 - <<'VERIFY_PROGRESS'
import hashlib,json
from pathlib import Path
data=Path('/opt/tyrants/.local/share/godot/app_userdata/Tyrants of the Underdark')
before=json.loads(Path('${backup}/progress.json').read_text())
for name,digest in before.items():
    assert hashlib.sha256((data/name).read_bytes()).hexdigest()==digest,name
print('EXISTING PLAYER PROGRESS UNCHANGED; books=',len(before))
VERIFY_PROGRESS
trap - ERR
echo 'GAME CUTOVER PASSED; client version is still unadvertised'
`, 'cutover'));
  download(backup + '/player-data.tar.gz', path.join(work, 'player-data-before-' + report.build + '.tar.gz'));
  console.log('Off-VPS player-data backup saved locally.');
} catch (error) { console.error(error.stack); process.exitCode = 1; }
