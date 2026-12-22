const fs = require('node:fs');
const path = require('node:path');
const os = require('node:os');
const crypto = require('node:crypto');
const { work, root } = require('./targeted-release.cjs');
const { makePatch, hash } = require('./update_patches.cjs');
try {
  const dir = path.join(work, 'release');
  const report = JSON.parse(fs.readFileSync(path.join(dir, 'targeted.json')));
  const target = fs.readFileSync(path.join(dir, 'TyrantsOfTheUnderdark.pck'));
  if (hash(target) !== report.target_sha) throw Error('Target changed after smoke tests');
  const privateKey = fs.readFileSync(path.join(os.homedir(), '.ssh/tyrants_update.key'));
  const publicKey = fs.readFileSync(path.join(root, 'engine/godot/scenes/update_key.gd'), 'utf8').match(/-----BEGIN PUBLIC KEY-----[\s\S]*?-----END PUBLIC KEY-----/)[0];
  function sign(digest) {
    const text = Buffer.from(report.build + ' ' + digest);
    const signature = crypto.sign('sha256', text, privateKey);
    if (!crypto.verify('sha256', text, publicKey, signature)) throw Error('Signing key does not match installed clients');
    return signature.toString('base64');
  }
  const out = path.join(dir, 'patches', String(report.build)); fs.mkdirSync(out, { recursive: true });
  const bases = [{ build: report.base_build, file: path.join(root, 'engine/build/TyrantsOfTheUnderdark.pck'), sha: report.base_sha }];
  const history = path.join(root, 'engine/build/releases');
  for (const name of fs.readdirSync(history).filter(n => /^\d+$/.test(n)).sort((a,b) => Number(b)-Number(a))) {
    const version = fs.readFileSync(path.join(history, name, 'version.txt'), 'utf8').trim().split(/\s+/);
    if (bases.some(b => b.sha === version[1]) || Number(name) >= report.build) continue;
    const text = Buffer.from(version[0] + ' ' + version[1]);
    if (!crypto.verify('sha256', text, publicKey, Buffer.from(version[2], 'base64'))) throw Error('Invalid archived base signature');
    bases.push({ build: Number(name), file: path.join(history, name, 'game.pck'), sha: version[1] });
    if (bases.length === 5) break;
  }
  const patches = [];
  for (const base of bases) {
    const bytes = fs.readFileSync(base.file);
    if (hash(bytes) !== base.sha) throw Error('Invalid patch base');
    const patch = makePatch(bytes, target, report.build);
    if (patch.length > 32 * 1024 * 1024 || patch.length >= target.length * 0.9) {
      const stale = path.join(out, base.sha + '.tdpatch');
      if (fs.existsSync(stale)) fs.unlinkSync(stale);
      console.log('SKIP OLD LARGE DELTA base=' + base.build + '; full-pack fallback remains available');
      continue;
    }
    fs.writeFileSync(path.join(out, base.sha + '.tdpatch'), patch);
    patches.push({ from_sha: base.sha, sha256: hash(patch), size: patch.length });
    console.log('DELTA base=' + base.build + ' bytes=' + patch.length);
  }
  if (!patches.some(p => p.from_sha === report.base_sha)) throw Error('Current published base delta is missing');
  const index = Buffer.from(JSON.stringify({ format: 1, build: report.build, target_sha: report.target_sha, target_size: target.length, patches }));
  fs.writeFileSync(path.join(out, 'index.json'), index);
  fs.writeFileSync(path.join(dir, 'version.txt'), [report.build, report.target_sha, sign(report.target_sha), hash(index), sign(hash(index))].join(' ') + '\n');
  report.patch_size = patches.find(p => p.from_sha === report.base_sha).size;
  fs.writeFileSync(path.join(dir, 'targeted.json'), JSON.stringify(report, null, 2));
  console.log('SIGNED TARGETED RELEASE ' + report.build);
} catch (error) { console.error(error.stack); process.exitCode = 1; }
