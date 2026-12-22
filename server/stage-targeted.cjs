const fs = require('node:fs');
const path = require('node:path');
const crypto = require('node:crypto');
const { root, work, remote, uploadMany } = require('./targeted-release.cjs');
try {
  const dir = path.join(work, 'release');
  const report = JSON.parse(fs.readFileSync(path.join(dir, 'targeted.json')));
  if (!Number.isSafeInteger(report.build) || !/^[a-f0-9]{64}$/.test(report.base_sha)) throw Error('Invalid release report');
  const parts = fs.readFileSync(path.join(dir, 'version.txt'), 'utf8').trim().split(/\s+/);
  const publicKey = fs.readFileSync(path.join(root, 'engine/godot/scenes/update_key.gd'), 'utf8').match(/-----BEGIN PUBLIC KEY-----[\s\S]*?-----END PUBLIC KEY-----/)[0];
  for (const [digest, signature] of [[parts[1],parts[2]],[parts[3],parts[4]]]) if (!crypto.verify('sha256', Buffer.from(parts[0]+' '+digest), publicKey, Buffer.from(signature,'base64'))) throw Error('Release signature is invalid');
  const stage = '/opt/tyrants/releases/' + report.build;
  const patchDir = path.join(dir, 'patches', String(report.build));
  const patches = fs.readdirSync(patchDir).filter(name => /^[a-f0-9]{64}\.tdpatch$/.test(name));
  const index = fs.readFileSync(path.join(patchDir, 'index.json'));
  if (crypto.createHash('sha256').update(index).digest('hex') !== parts[3]) throw Error('Signed index changed');
  const parsed = JSON.parse(index);
  for (const entry of parsed.patches) {
    const data = fs.readFileSync(path.join(patchDir, entry.from_sha + '.tdpatch'));
    if (crypto.createHash('sha256').update(data).digest('hex') !== entry.sha256 || data.length !== entry.size) throw Error('Patch changed');
  }
  console.log(remote(`install -d -m 755 ${stage} /opt/tyrants/www/patches/${report.build}`, 'stage-directories'));
  uploadMany([path.join(root,'server/apply-targeted.py'), path.join(root,'server/targeted-smoke.gd'), path.join(root,'server/launcher-smoke.gd'), path.join(root,'tools/board/fixed_bank_audit.gd'), path.join(dir,'targeted.json'), path.join(dir,'version.txt')], stage);
  uploadMany([...patches.map(name=>path.join(patchDir,name)),path.join(patchDir,'index.json')], '/opt/tyrants/www/patches/' + report.build);
  console.log(remote(`
test "$(cut -d' ' -f1 /opt/tyrants/www/version.txt)" = ${report.base_build}
test "$(sha256sum /opt/tyrants/tyrants_server.pck | cut -d' ' -f1)" = ${report.base_sha}
python3 ${stage}/apply-targeted.py /opt/tyrants/tyrants_server.pck /opt/tyrants/www/patches/${report.build}/${report.base_sha}.tdpatch ${stage}/game.pck.next
test "$(sha256sum ${stage}/game.pck.next | cut -d' ' -f1)" = ${report.target_sha}
chown -R tyrants:tyrants ${stage} /opt/tyrants/www/patches/${report.build}
df -h /opt/tyrants
`, 'stage-reconstruct'));
  console.log('TARGETED STAGE READY ' + report.build);
} catch (error) { console.error(error.stack); process.exitCode = 1; }
