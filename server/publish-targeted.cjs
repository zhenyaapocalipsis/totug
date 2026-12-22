const fs = require('node:fs');
const path = require('node:path');
const { work, remote } = require('./targeted-release.cjs');
try {
  const report = JSON.parse(fs.readFileSync(path.join(work, 'release/targeted.json')));
  if (!Number.isSafeInteger(report.build) || !/^[a-f0-9]{64}$/.test(report.target_sha)) throw Error('Invalid release report');
  const log = fs.readFileSync(path.join(work, 'live-smoke.log'), 'utf8');
  if (!log.includes('LIVE ACCOUNTS PASSED build=' + report.build) || log.includes('SCRIPT ERROR')) throw Error('Actual public account login has not passed');
  console.log(remote(`
test "$(cut -d' ' -f1 /opt/tyrants/www/version.txt)" = ${report.base_build}
${report.client_only ? `sha256sum --check /opt/tyrants/release-backups/${report.build}/server.sha256` : `test "$(sha256sum /opt/tyrants/tyrants_server.pck | cut -d' ' -f1)" = ${report.target_sha}`}
systemctl is-active tyrants
systemctl is-active tyrants-accounts
STAGE=/opt/tyrants/releases/${report.build}
test -s /opt/tyrants/www/patches/${report.build}/index.json
ln "$STAGE/game.pck.next" /opt/tyrants/www/targeted-game.pck
mv -f /opt/tyrants/www/targeted-game.pck /opt/tyrants/www/game.pck
install -m 644 -o tyrants -g tyrants "$STAGE/version.txt" /opt/tyrants/www/version.txt.new
mv -f /opt/tyrants/www/version.txt.new /opt/tyrants/www/version.txt
sha256sum --check /opt/tyrants/release-backups/${report.build}/zip.sha256
test "$(curl --fail --silent http://127.0.0.1/tyrants/version.txt | cut -d' ' -f1)" = ${report.build}
${report.client_only ? `test "$(systemctl show tyrants -p MainPID --value)" = "$(cat /opt/tyrants/release-backups/${report.build}/game.pid)"` : `test "$(stat -c '%i' /opt/tyrants/tyrants_server.pck)" = "$(stat -c '%i' /opt/tyrants/www/game.pck)"`}
echo 'TARGETED RELEASE PUBLISHED build=${report.build} delta_bytes=${report.patch_size}; full ZIP unchanged'
df -h /opt/tyrants
`, 'publish'));
} catch (error) { console.error(error.stack); process.exitCode = 1; }
