// Generate a NEW owner recovery key locally; never exports the account database
// or any server secret. Only the public age recipient is sent to the VPS.
const fs=require('node:fs');
const path=require('node:path');
const https=require('node:https');
const crypto=require('node:crypto');
const os=require('node:os');
const {root,run}=require('../targeted-release.cjs');
function get(url,depth=0){
 if(depth>6)throw Error('Too many release redirects');
 const allowed=['api.github.com','github.com','release-assets.githubusercontent.com','objects.githubusercontent.com'];
 if(!allowed.includes(new URL(url).hostname))throw Error('Unexpected release host');
 return new Promise((resolve,reject)=>{
  https.get(url,{headers:{'User-Agent':'Tyrants-Backup-Setup','Accept':'application/vnd.github+json'}},res=>{
   if(res.statusCode>=300&&res.statusCode<400){res.resume();resolve(get(new URL(res.headers.location,url).href,depth+1));return;}
   if(res.statusCode!==200){res.resume();reject(Error('Release download HTTP '+res.statusCode));return;}
   const chunks=[];let total=0;
   res.on('data',data=>{total+=data.length;if(total>32*1024*1024)res.destroy(Error('Release asset too large'));else chunks.push(data);});
   res.on('end',()=>resolve(Buffer.concat(chunks)));res.on('error',reject);
  }).on('error',reject);
 });
}
async function main(){
 const privateDir=path.join(root,'server/backups/private');
 const recovery=path.join(root,'Codex outputs/backup_recovery');
 fs.mkdirSync(privateDir,{recursive:true});fs.mkdirSync(recovery,{recursive:true});
 const keyFile=path.join(recovery,'tyrants-backup-owner.key');
 let keygen=path.join(privateDir,'age/age-keygen.exe');
 if(!fs.existsSync(keygen)){
  const release=JSON.parse((await get('https://api.github.com/repos/FiloSottile/age/releases/latest')).toString());
  const asset=release.assets.find(item=>/^age-v[0-9.]+-windows-amd64\.zip$/.test(item.name));
  if(!asset||!asset.browser_download_url.startsWith('https://github.com/FiloSottile/age/releases/download/'))throw Error('Official Windows age asset missing');
  const bytes=await get(asset.browser_download_url);
  const digest=crypto.createHash('sha256').update(bytes).digest('hex');
  if(asset.digest&&asset.digest!=='sha256:'+digest)throw Error('Official age asset digest mismatch');
  const zip=path.join(privateDir,'age.zip');fs.writeFileSync(zip,bytes);
  const quote=value=>"'"+value.replaceAll("'","''")+"'";
  run('C:/Windows/System32/WindowsPowerShell/v1.0/powershell.exe',['-NoLogo','-NoProfile','-NonInteractive','-Command','Expand-Archive -LiteralPath '+quote(zip)+' -DestinationPath '+quote(privateDir)+' -Force -ErrorAction Stop'],{log:'backup-age-extract'});
  fs.writeFileSync(path.join(privateDir,'age-release.json'),JSON.stringify({tag:release.tag_name,asset:asset.name,sha256:digest},null,2));
 }
 // Restrict the new key directory to the current Windows user and SYSTEM.
 run('C:/Windows/System32/icacls.exe',[recovery,'/inheritance:r','/grant:r',os.userInfo().username+':(OI)(CI)F','*S-1-5-18:(OI)(CI)F'],{log:'backup-key-acl'});
 if(!fs.existsSync(keyFile))run(keygen,['-o',keyFile],{log:'backup-owner-keygen'});
 const recipient=run(keygen,['-y',keyFile],{log:'backup-owner-recipient'}).trim();
 if(!/^age1(?:pq1)?[a-z0-9]{50,2500}$/.test(recipient))throw Error('Unexpected owner recovery recipient');
 fs.writeFileSync(path.join(privateDir,'owner-recipient.txt'),recipient+'\n');
 // Only synthetic bytes are used for the owner's local recovery round-trip.
 const input=path.join(privateDir,'owner-test.txt');fs.writeFileSync(input,'Tyrants synthetic backup recovery test\n');
 const encrypted=path.join(privateDir,'owner-test.age');
 const restored=path.join(privateDir,'owner-test-restored.txt');
 for(const name of [encrypted,restored])if(fs.existsSync(name))fs.unlinkSync(name);
 run(path.join(privateDir,'age/age.exe'),['-r',recipient,'-o',encrypted,input],{log:'backup-owner-encrypt-test'});
 run(path.join(privateDir,'age/age.exe'),['-d','-i',keyFile,'-o',restored,encrypted],{log:'backup-owner-decrypt-test'});
 if(!fs.readFileSync(input).equals(fs.readFileSync(restored)))throw Error('Owner recovery round-trip failed');
 fs.writeFileSync(path.join(recovery,'READ_ME.txt'),'Tyrants backup recovery key\r\n\r\nKeep tyrants-backup-owner.key in a password manager or another safe place.\r\nIt decrypts encrypted backup archives in the Google Drive folder you selected.\r\nThis key was generated on your PC. No account database was downloaded.\r\nDo not upload this private key to the backup Drive folder or commit it to Git.\r\n\r\nPublic recipient: '+recipient+'\r\n');
 console.log('OWNER RECOVERY KEY READY; synthetic encrypt/decrypt test passed.');
 console.log('Private key file: '+keyFile);
 const linuxZip=path.join(privateDir,'age-linux.tar.gz');
 if(!fs.existsSync(linuxZip)){
  const metadata=JSON.parse(fs.readFileSync(path.join(privateDir,'age-release.json')));
  const release=JSON.parse((await get('https://api.github.com/repos/FiloSottile/age/releases/tags/'+encodeURIComponent(metadata.tag))).toString());
  const asset=release.assets.find(item=>/^age-v[0-9.]+-linux-amd64\.tar\.gz$/.test(item.name));
  if(!asset||!asset.browser_download_url.startsWith('https://github.com/FiloSottile/age/releases/download/'))throw Error('Matching Linux age asset missing');
  const bytes=await get(asset.browser_download_url);
  const digest=crypto.createHash('sha256').update(bytes).digest('hex');
  if(asset.digest&&asset.digest!=='sha256:'+digest)throw Error('Linux age asset digest mismatch');
  fs.writeFileSync(linuxZip,bytes);
  fs.writeFileSync(path.join(privateDir,'age-linux.sha256'),digest+'  age-linux.tar.gz\n');
 }
 console.log('Public recipient and matching Linux runtime saved privately.');
}
main().catch(error=>{console.error(error.message);process.exitCode=1;});
