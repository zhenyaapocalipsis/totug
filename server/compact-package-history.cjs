// Lossless storage compaction for two obsolete PUBLIC package copies only.
// Every byte is verified by streamed reconstruction before removing full copies.
const fs=require('node:fs');
const path=require('node:path');
const crypto=require('node:crypto');
const {root,work,remote,uploadMany}=require('./targeted-release.cjs');
const {makePatch,hash}=require('./update_patches.cjs');
try {
 const [oldBuild,rollbackBuild,anchorBuild]=process.argv.slice(2);
 if(!/^\d{10}$/.test(oldBuild||'') || !/^\d{10}$/.test(rollbackBuild||'')) throw Error('Pass old package build and rollback directory build');
 if(anchorBuild && !/^\d{10}$/.test(anchorBuild)) throw Error('Invalid anchor build');
 const oldDir=path.join(root,'engine/build/releases',oldBuild);
 const oldVersion=fs.readFileSync(path.join(oldDir,'version.txt'),'utf8').trim().split(/\s+/);
 const baseDir=anchorBuild ? path.join(root,'engine/build/releases',anchorBuild) : path.join(root,'engine/build');
 const currentVersion=fs.readFileSync(path.join(baseDir,'version.txt'),'utf8').trim().split(/\s+/);
 const pub=fs.readFileSync(path.join(root,'engine/godot/scenes/update_key.gd'),'utf8').match(/-----BEGIN PUBLIC KEY-----[\s\S]*?-----END PUBLIC KEY-----/)[0];
 for(const v of [oldVersion,currentVersion]) if(!crypto.verify('sha256',Buffer.from(v[0]+' '+v[1]),pub,Buffer.from(v[2],'base64'))) throw Error('Unverified package version');
 const base=fs.readFileSync(path.join(baseDir,anchorBuild ? 'game.pck' : 'TyrantsOfTheUnderdark.pck'));
 const old=fs.readFileSync(path.join(oldDir,'game.pck'));
 if(hash(base)!==currentVersion[1] || hash(old)!==oldVersion[1]) throw Error('Local package differs from signed version');
 const dir=path.join(work,'compact-'+oldBuild);fs.mkdirSync(dir,{recursive:true});
 const patch=makePatch(base,old,Number(oldBuild));
 if(patch.length>32*1024*1024) throw Error('Reverse delta is unexpectedly large');
 fs.writeFileSync(path.join(dir,'restore.tdpatch'),patch);
 const archive='/opt/tyrants/package-history/'+oldBuild;
 const anchor='/opt/tyrants/package-history/anchors/'+currentVersion[1]+'.pck';
 console.log(remote(`install -d -m 700 ${archive} /opt/tyrants/package-history/anchors`,'compact-package-dirs'));
 uploadMany([path.join(dir,'restore.tdpatch'),path.join(root,'server/apply-targeted.py')],archive);
 console.log(remote(`
if ! test -e ${anchor}; then
 test "$(sha256sum /opt/tyrants/www/game.pck | cut -d' ' -f1)" = ${currentVersion[1]}
 ln /opt/tyrants/www/game.pck ${anchor}
fi
python3 - <<'PY'
import hashlib,json,os,struct
from pathlib import Path
anchor=Path('${anchor}')
patch=Path('${archive}/restore.tdpatch')
targets=[Path('/opt/tyrants/releases/${oldBuild}/game.pck.next'),Path('/opt/tyrants/release-backups/${rollbackBuild}/game.pck')]
def sha(p):
 with p.open('rb') as f: return hashlib.file_digest(f,'sha256').hexdigest()
server_copy=Path('/opt/tyrants/release-backups/${rollbackBuild}/tyrants_server.pck')
if server_copy.exists() and not server_copy.is_symlink() and sha(server_copy)=='${oldVersion[1]}': targets.append(server_copy)
assert sha(patch)=='${hash(patch)}'
assert sha(anchor)=='${currentVersion[1]}'
with anchor.open('rb') as base, patch.open('rb') as delta:
 assert delta.read(8)==b'TYRDELTA'
 n=struct.unpack('<I',delta.read(4))[0]; assert n<=16*1024*1024
 h=json.loads(delta.read(n)); payload=delta.tell()
 assert h['format']==1 and h['from_sha']=='${currentVersion[1]}' and h['target_sha']=='${oldVersion[1]}'
 total=0; digest=hashlib.sha256()
 for kind,offset,size in h['ops']:
  assert kind in (0,1) and offset>=0 and size>0 and total+size<=h['target_size']
  src=base if kind==0 else delta; start=offset if kind==0 else payload+offset
  assert start+size<=(anchor.stat().st_size if kind==0 else patch.stat().st_size)
  src.seek(start); left=size
  while left:
   b=src.read(min(left,1024*1024)); assert b
   digest.update(b);left-=len(b)
  total+=size
 assert total==h['target_size'] and digest.hexdigest()==h['target_sha']
for p in targets:
 if p.exists():
  assert not p.is_symlink() and sha(p)==h['target_sha']
  assert all(p.stat().st_ino!=q.stat().st_ino for q in [Path('/opt/tyrants/www/game.pck'),Path('/opt/tyrants/tyrants_server.pck'),anchor])
receipt={'format':1,'original_sha':h['target_sha'],'original_bytes':total,'anchor':str(anchor),'delta':str(patch),'verified_stream_restore':True,'original_paths':[str(p) for p in targets]}
Path('${archive}/receipt.json').write_text(json.dumps(receipt,indent=2))
command='python3 ${archive}/apply-targeted.py ${anchor} ${archive}/restore.tdpatch /ABSOLUTE/PATH/TO/RESTORED.pck'
Path('${archive}/RESTORE.txt').write_text('Losslessly compacted public package backup. Original SHA256: '+h['target_sha']+'\\nRestore with: '+command+'\\nNo player files or database backups were changed.\\n')
for p in targets:
 p.with_name(p.name+'.RESTORE.txt').write_text('Public package preserved losslessly in ${archive}.\\n'+command.replace('/ABSOLUTE/PATH/TO/RESTORED.pck',str(p))+'\\nExpected SHA256: '+h['target_sha']+'\\n')
 if p.exists(): p.unlink()
print('PUBLIC PACKAGE HISTORY COMPACTED; exact restore verified; delta_bytes=',patch.stat().st_size)
PY
df -h /opt/tyrants
`, 'compact-package-verify'));
} catch(e) {console.error(e.stack);process.exitCode=1;}
