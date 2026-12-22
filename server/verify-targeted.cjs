const fs = require('node:fs');
const path = require('node:path');
const crypto = require('node:crypto');
const { root, work, remote, run } = require('./targeted-release.cjs');
const { hash } = require('./update_patches.cjs');
async function main() {
  const report = JSON.parse(fs.readFileSync(path.join(work,'release/targeted.json')));
  const publicKey = fs.readFileSync(path.join(root,'engine/godot/scenes/update_key.gd'),'utf8').match(/-----BEGIN PUBLIC KEY-----[\s\S]*?-----END PUBLIC KEY-----/)[0];
  const origin = 'http://129.101.123.70/tyrants/';
  async function get(name) {
    const response = await fetch(origin+name, { signal: AbortSignal.timeout(60000) });
    if (!response.ok) throw Error('HTTP '+response.status+' for '+name);
    return Buffer.from(await response.arrayBuffer());
  }
  const versionBytes = await get('version.txt');
  const version = versionBytes.toString().trim().split(/\s+/);
  if (Number(version[0]) !== report.build || version[1] !== report.target_sha) throw Error('Public version differs');
  for (const [digest, signature] of [[version[1],version[2]],[version[3],version[4]]]) if (!crypto.verify('sha256',Buffer.from(version[0]+' '+digest),publicKey,Buffer.from(signature,'base64'))) throw Error('Invalid public signature');
  const indexBytes = await get('patches/'+report.build+'/index.json');
  if (hash(indexBytes) !== version[3]) throw Error('Public index differs');
  const index = JSON.parse(indexBytes);
  const entry = index.patches.find(row=>row.from_sha===report.base_sha);
  const patch = await get('patches/'+report.build+'/'+report.base_sha+'.tdpatch');
  if (hash(patch)!==entry.sha256 || patch.length!==entry.size) throw Error('Public delta differs');
  const headerSize = patch.readUInt32LE(8);
  const header = JSON.parse(patch.toString('utf8',12,12+headerSize));
  const base = fs.readFileSync(path.join(root,'engine/build/TyrantsOfTheUnderdark.pck'));
  if (hash(base)!==report.base_sha) throw Error('Local base changed before public updater verification');
  const pieces = header.ops.map(([kind,offset,size])=>kind===0?base.subarray(offset,offset+size):patch.subarray(12+headerSize+offset,12+headerSize+offset+size));
  const rebuilt = Buffer.concat(pieces);
  if (rebuilt.length!==report.target_size || hash(rebuilt)!==report.target_sha) throw Error('Public updater delta reconstructed a different pack');
  console.log('PUBLIC SIGNED UPDATE VERIFIED build='+report.build+' delta_bytes='+patch.length);
  console.log(remote(`
systemctl is-active tyrants tyrants-accounts
systemctl show tyrants -p MainPID -p NRestarts
test "$(cut -d' ' -f1 /opt/tyrants/www/version.txt)" = ${report.build}
if test /opt/tyrants/rollback-server.pck -ef /opt/tyrants/release-backups/${report.build}/tyrants_server.pck; then rm -f /opt/tyrants/rollback-server.pck; fi
`, 'final-services'));
  // Preserve the signed previous base before advancing the local build files.
  console.log(run(process.execPath,[path.join(root,'server/update_patches.cjs'),'archive',path.join(root,'engine/build')],{log:'archive-base'}));
  fs.copyFileSync(path.join(work,'release/TyrantsOfTheUnderdark.pck'),path.join(root,'engine/build/TyrantsOfTheUnderdark.pck'));
  if (!report.client_only) fs.copyFileSync(path.join(work,'release/TyrantsOfTheUnderdark.pck'),path.join(root,'engine/build/tyrants_server.pck'));
  fs.copyFileSync(path.join(work,'release/version.txt'),path.join(root,'engine/build/version.txt'));
  fs.writeFileSync(path.join(root,'engine/godot/build_info.gd'),'extends RefCounted\nconst BUILD := '+report.build+'\n');
  report.public_verified = true;
  if (!report.client_only) report.progress_books_preserved = 7;
  report.game_service_restarted = !report.client_only;
  report.zip_repacked = false;
  report.configuration_revision = report.source;
  report.verified_at = new Date().toISOString();
  fs.writeFileSync(path.join(root,'engine/build/targeted-published.json'),JSON.stringify(report,null,2));
  console.log('LOCAL BUILD METADATA UPDATED');
}
main().catch(error=>{console.error(error.stack);process.exitCode=1;});
