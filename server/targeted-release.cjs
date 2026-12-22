// Targeted publication helpers: no exporter and no full distribution ZIP.
const fs = require('node:fs');
const path = require('node:path');
const os = require('node:os');
const crypto = require('node:crypto');
const { spawnSync } = require('node:child_process');
const root = path.resolve(__dirname, '..');
const work = path.join(root, 'engine/test_appdata/targeted-release');
fs.mkdirSync(work, { recursive: true });
const ssh = 'C:/Windows/System32/OpenSSH/ssh.exe';
const scp = 'C:/Windows/System32/OpenSSH/scp.exe';
const key = path.join(os.homedir(), '.ssh/tyrants_vps');
const sshArgs = ['-o', 'BatchMode=yes', '-o', 'StrictHostKeyChecking=yes', '-o', 'ConnectTimeout=15', '-i', key];
function run(exe, args, { inputFile, log = 'command', env, timeout = 120000 } = {}) {
  const out = path.join(work, log + '.log');
  const fd = fs.openSync(out, 'w');
  const input = inputFile ? fs.openSync(inputFile, 'r') : null;
  let result;
  try { result = spawnSync(exe, args, { cwd: root, windowsHide: true, stdio: [input ?? 'ignore', fd, fd], env: env || process.env, timeout }); }
  finally { if (input !== null) fs.closeSync(input); fs.closeSync(fd); }
  const text = fs.readFileSync(out, 'utf8');
  if (result.error || result.status !== 0) throw new Error(log + ': ' + (result.error?.message || result.status) + '\n' + text.slice(-12000));
  return text;
}
function remote(script, log) {
  const inputFile = path.join(work, log + '.sh');
  fs.writeFileSync(inputFile, 'set -euo pipefail\n' + script.replaceAll('\r\n', '\n') + '\n');
  return run(ssh, [...sshArgs, 'root@129.101.123.70', 'bash', '-s'], { inputFile, log, timeout: 180000 });
}
function upload(local, target) {
  return run(scp, [...sshArgs, local, 'root@129.101.123.70:' + target], { log: 'upload-' + path.basename(local), timeout: 180000 });
}
function uploadMany(files, targetDirectory) {
  return run(scp, [...sshArgs, ...files, 'root@129.101.123.70:' + targetDirectory + '/'], { log: 'upload-batch', timeout: 180000 });
}
function download(remotePath, local) {
  return run(scp, [...sshArgs, 'root@129.101.123.70:' + remotePath, local], { log: 'download-' + path.basename(local), timeout: 180000 });
}
if (require.main === module) {
  try {
    if (process.argv[2] === 'recover-game') {
      console.log(remote('cd /opt/tyrants\nsystemctl start tyrants\nsystemctl is-active tyrants', 'recover-game'));
    } else if (process.argv[2] === 'account-status') {
      console.log(remote(`
systemctl status --no-pager tyrants-accounts
journalctl -u tyrants-accounts -n 12 --no-pager -o cat
ss -lntp '( sport = :7790 )'
curl --silent --show-error --cacert /opt/tyrants/accounts/tls/server.crt -X POST https://129.101.123.70:4433/v1/ticket
printf '\\n'
du -sh '/opt/tyrants/.local/share/godot/app_userdata/Tyrants of the Underdark'
`, 'account-status'));
    } else if (process.argv[2] === 'inspect') console.log(remote(`
uname -a
df -h /opt/tyrants
free -m
node --version 2>/dev/null || true
command -v node || true
systemctl show tyrants -p MainPID -p ActiveState -p ExecStart
cat /opt/tyrants/www/version.txt
sha256sum /opt/tyrants/tyrants_server.pck /opt/tyrants/www/game.pck
ls -lh /opt/tyrants/tyrants_server.pck /opt/tyrants/www/game.pck
test ! -d /opt/tyrants/accounts || find /opt/tyrants/accounts -maxdepth 2 -type f -printf '%P %s bytes\\n'
`, 'inspect'));
    else throw new Error('Supported actions: inspect, account-status, recover-game');
  } catch (error) { console.error(error.message); process.exitCode = 1; }
}
module.exports = { root, work, run, remote, upload, uploadMany, download };
