const fs=require('node:fs');
const path=require('node:path');
const {spawn}=require('node:child_process');
const {createAccounts}=require('./service.cjs');
const root=path.resolve(__dirname,'../..');
(async()=>{
 const directory=fs.mkdtempSync(path.join(root,'engine/chat-sqlite-fixture-'));
 const app=createAccounts({directory});
 await new Promise(resolve=>app.server.listen(0,'127.0.0.1',resolve));
 try{
  const text=await new Promise((resolve,reject)=>{
   const child=spawn(process.argv[2]||'C:/godot/Godot_v4.7.2-stable_win64_console.exe',[
    '--headless','--path',path.join(root,'engine/godot'),...(process.env.TYRANTS_TEST_PCK?['--main-pack',process.env.TYRANTS_TEST_PCK]:[]),'--script',path.join(root,'engine/godot/tests/world_chat_persistence.gd')],{
     cwd:root,windowsHide:true,env:{...process.env,APPDATA:path.join(directory,'appdata'),TYRANTS_CHAT_STORAGE_URL:'http://127.0.0.1:'+app.server.address().port+'/internal/world-chat',TYRANTS_CHAT_STORAGE_KEY_FILE:path.join(directory,'world-chat.key'),TYRANTS_CHAT_TRANSLATE_URL:''}});
   let output='';child.stdout.on('data',d=>output+=d);child.stderr.on('data',d=>output+=d);
   const timer=setTimeout(()=>{child.kill();reject(Error('Chat storage test timed out'));},45000);
   child.on('error',e=>{clearTimeout(timer);reject(e);});
   child.on('close',code=>{clearTimeout(timer);code===0&&!output.includes('SCRIPT ERROR')&&!output.includes("ERROR: Object '")&&output.includes('WORLD CHAT PERSISTENCE PASSED checks=9 failures=0')?resolve(output):reject(Error(output));});
  });
  console.log(text.trim());
 }finally{await app.close();fs.rmSync(directory,{recursive:true});}
})().catch(e=>{console.error(e);process.exitCode=1;});
