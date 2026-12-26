const fs=require('node:fs');const os=require('node:os');const path=require('node:path');const assert=require('node:assert/strict');const{spawnSync}=require('node:child_process');const{DatabaseSync}=require('node:sqlite');const{createWorldChat}=require('./world-chat.cjs');const{createPrivateChat}=require('./private-chat.cjs');const{importPrivateChat}=require('./import-private-chat.cjs');const{createAccounts}=require('./service.cjs');
(async()=>{
const directory=fs.mkdtempSync(path.join(os.tmpdir(),'tyrants-private-'));const a='a'.repeat(64),b='b'.repeat(64),c='c'.repeat(64);let storage=createWorldChat(directory);let checks=0;
try{
let chat=createPrivateChat(storage.db);assert.throws(()=>chat.append({sender:a,recipient:b,request_id:'0'.repeat(32),text:'must wait for migration'}));checks++;
const source={threads:{[a+'|'+b]:[{from:a,text:'Старое личное',time:12345},{from:a,text:'Старое личное',time:12345}]},unread:{[b]:{[a]:75}}};
assert.deepEqual(importPrivateChat(chat,source),{messages:2,unread:75,repeated:false});checks++;
assert.equal(chat.state().unread[b][a],75);checks++;
assert.equal(chat.thread({owner:a,peer:b}).messages.length,2);checks++;
assert.equal(chat.thread({owner:a,peer:b}).messages[0].time,12345);checks++;
assert.equal(chat.state().unread[b][a],75);checks++;
const read=chat.thread({owner:b,peer:a});assert.equal(read.messages[0].mine,false);checks++;
assert.deepEqual(read.unread,{});checks++;
assert.equal(importPrivateChat(chat,source).repeated,true);checks++;
assert.deepEqual(chat.state().unread,{});checks++;
const changed=structuredClone(source);changed.threads[a+'|'+b][0].text='conflict';assert.throws(()=>importPrivateChat(chat,changed));checks++;
for(let i=1;i<=251;i++)chat.append({sender:b,recipient:a,request_id:i.toString(16).padStart(32,'0'),text:'Личное '+i});
assert.equal(chat.state().unread[a][b],251);checks++;
const latest=chat.thread({owner:b,peer:a});assert.equal(latest.messages.length,50);checks++;
assert.equal(latest.messages.at(-1).text,'Личное 251');checks++;
assert.equal(chat.thread({owner:b,peer:a,before:latest.messages[0].id}).messages.length,50);checks++;
assert.equal(storage.db.prepare('SELECT count(*) AS n FROM private_messages').get().n,253);checks++;
assert.equal(chat.append({sender:b,recipient:a,request_id:(251).toString(16).padStart(32,'0'),text:'Личное 251'}).id,253);checks++;
assert.equal(chat.state().unread[a][b],251);checks++;
assert.throws(()=>chat.append({sender:b,recipient:a,request_id:(251).toString(16).padStart(32,'0'),text:'different'}));checks++;
assert.deepEqual(chat.thread({owner:c,peer:b}).messages,[]);checks++;
assert.throws(()=>chat.thread({owner:a,peer:a}));checks++;
assert.throws(()=>chat.append({sender:a,recipient:b,request_id:'f'.repeat(32),text:'bad\ncontrol'}));checks++;
assert.equal(storage.list().messages.length,0);checks++;
await storage.close();storage=createWorldChat(directory);chat=createPrivateChat(storage.db);
assert.equal(chat.state().unread[a][b],251);checks++;
assert.equal(chat.thread({owner:b,peer:a}).messages.at(-1).id,253);checks++;
await storage.snapshot();const file=fs.readdirSync(path.join(directory,'world-chat-backups')).find(n=>n.endsWith('.sqlite'));const restored=new DatabaseSync(path.join(directory,'world-chat-backups',file),{readOnly:true});assert.equal(restored.prepare('SELECT count(*) AS n FROM private_messages').get().n,253);checks++;restored.close();
const crashDir=path.join(directory,'crash');fs.mkdirSync(crashDir);const child=spawnSync(process.execPath,['-e',"const {createWorldChat}=require(process.argv[1]);const {createPrivateChat}=require(process.argv[2]);const {importPrivateChat}=require(process.argv[3]);const s=createWorldChat(process.argv[4]);const c=createPrivateChat(s.db);importPrivateChat(c,{threads:{},unread:{}});c.append({sender:'a'.repeat(64),recipient:'b'.repeat(64),request_id:'f'.repeat(32),text:'committed before crash'});process.exit(0)",require.resolve('./world-chat.cjs'),require.resolve('./private-chat.cjs'),require.resolve('./import-private-chat.cjs'),crashDir],{windowsHide:true});assert.equal(child.status,0);checks++;
const afterCrash=createWorldChat(crashDir);try{const recovered=createPrivateChat(afterCrash.db);assert.equal(recovered.state().unread[b][a],1);checks++;assert.equal(recovered.thread({owner:b,peer:a}).messages[0].text,'committed before crash');checks++;}finally{await afterCrash.close();}
const badDir=path.join(directory,'invalid');fs.mkdirSync(badDir);const badStorage=createWorldChat(badDir);try{const badChat=createPrivateChat(badStorage.db);assert.throws(()=>importPrivateChat(badChat,{threads:{[a+'|'+b]:[{from:a,text:'valid',time:1},{from:c,text:'invalid',time:2}]},unread:{}}));checks++;assert.equal(badChat.db.prepare('SELECT count(*) AS n FROM private_messages').get().n,0);checks++;}finally{await badStorage.close();}
await storage.close();storage=null;const app=createAccounts({directory});await new Promise(r=>app.server.listen(0,'127.0.0.1',r));try{
const url='http://127.0.0.1:'+app.server.address().port,key=fs.readFileSync(path.join(directory,'world-chat.key'),'utf8');
for(const headers of [{},{'X-Tyrants-Chat-Key':'wrong'},{'X-Tyrants-Chat-Key':key,'X-Real-IP':'127.0.0.1'}]){assert.equal((await fetch(url+'/internal/private-chat/state',{headers})).status,403);checks++;}
let r=await fetch(url+'/internal/private-chat/state',{headers:{'X-Tyrants-Chat-Key':key}});assert.equal(r.status,200);checks++;assert.equal((await r.json()).unread[a][b],251);checks++;
r=await fetch(url+'/v2/private-chat',{headers:{'X-Tyrants-Economy':'2'}});assert.equal(r.status,401);checks++;
r=await fetch(url+'/internal/world-chat/history',{headers:{'X-Tyrants-Chat-Key':key}});assert.deepEqual((await r.json()).messages,[]);checks++;
}finally{await app.close();}
console.log('PRIVATE CHAT SQLITE PASSED checks='+checks);
}finally{if(storage)await storage.close();fs.rmSync(directory,{recursive:true});}
})().catch(e=>{console.error(e);process.exitCode=1;});
