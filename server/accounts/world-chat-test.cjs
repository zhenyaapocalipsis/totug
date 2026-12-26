const fs = require('node:fs');
const os = require('node:os');
const path = require('node:path');
const assert = require('node:assert/strict');
const { spawnSync } = require('node:child_process');
const { DatabaseSync } = require('node:sqlite');
const { createWorldChat } = require('./world-chat.cjs');
const { createAccounts } = require('./service.cjs');
const { importHistory } = require('./import-world-chat.cjs');
(async () => {
  const directory = fs.mkdtempSync(path.join(os.tmpdir(), 'tyrants-chat-'));
  let checks = 0;
  let chat = createWorldChat(directory);
  try {
    for (let i=1;i<=251;i++) chat.append({request_id:i.toString(16).padStart(32,'0'),name:'Tyrant',text:'Сообщение '+i});
    assert.equal(chat.list().messages.length,100); checks++;
    assert.equal(chat.list().messages[0].id,152); checks++;
    assert.equal(chat.list(152).messages[0].id,52); checks++;
    assert.equal(chat.list(52).messages.length,51); checks++;
    assert.equal(chat.list(52).has_more,false); checks++;
    assert.equal(chat.append({request_id:(251).toString(16).padStart(32,'0'),name:'Tyrant',text:'Сообщение 251'}).id,251); checks++;
    assert.throws(()=>chat.append({request_id:(251).toString(16).padStart(32,'0'),name:'Tyrant',text:'different'}));checks++;
    await chat.close();
    chat=createWorldChat(directory);
    assert.equal(chat.list().messages.at(-1).id,251);checks++;
    assert.equal(chat.append({request_id:'f'.repeat(32),name:'Tyrant',text:'after restart'}).id,252);checks++;
    assert.equal(importHistory(chat,chat.list().messages),0);checks++;
    assert.throws(()=>importHistory(chat,[{id:1,name:'Tyrant',text:'conflict',time:1}]));checks++;
    const migrationDirectory=path.join(directory,'migration');fs.mkdirSync(migrationDirectory);
    const migrated=createWorldChat(migrationDirectory);
    try {assert.equal(importHistory(migrated,[{id:45,name:'Tyrant',text:'original',time:123456}]),1);checks++;
      assert.equal(migrated.append({request_id:'e'.repeat(32),name:'Next',text:'next'}).id,46);checks++;
    } finally {await migrated.close();}
    const crashDirectory=path.join(directory,'crash');fs.mkdirSync(crashDirectory);
    const child=spawnSync(process.execPath,['-e',"const {createWorldChat}=require(process.argv[1]);const c=createWorldChat(process.argv[2]);c.append({request_id:'c'.repeat(32),name:'Crash test',text:'committed before exit'});process.exit(0)",require.resolve('./world-chat.cjs'),crashDirectory],{windowsHide:true});
    assert.equal(child.status,0,child.error?.message);checks++;
    const afterCrash=createWorldChat(crashDirectory);
    try {assert.equal(afterCrash.list().messages[0].text,'committed before exit');checks++;}finally{await afterCrash.close();}
    await chat.snapshot();
    const backupFile=fs.readdirSync(path.join(directory,'world-chat-backups')).find(n=>n.endsWith('.sqlite'));
    const copy=new DatabaseSync(path.join(directory,'world-chat-backups',backupFile),{readOnly:true});
    assert.equal(copy.prepare('SELECT count(*) AS n FROM messages').get().n,252);checks++;copy.close();
    await chat.close();chat=null;
    const app=createAccounts({directory});
    await new Promise(resolve=>app.server.listen(0,'127.0.0.1',resolve));
    try {
      const url='http://127.0.0.1:'+app.server.address().port;
      let r=await fetch(url+'/internal/world-chat/history');assert.equal(r.status,403);checks++;
      const key=fs.readFileSync(path.join(directory,'world-chat.key'),'utf8');
      r=await fetch(url+'/internal/world-chat/history',{headers:{'X-Tyrants-Chat-Key':key}});
      assert.equal(r.status,200);assert.equal((await r.json()).messages.at(-1).id,252);checks+=2;
      r=await fetch(url+'/internal/world-chat/history',{headers:{'X-Tyrants-Chat-Key':key,'X-Real-IP':'127.0.0.1'}});assert.equal(r.status,403);checks++;
      r=await fetch(url+'/v2/world-chat',{headers:{'X-Tyrants-Economy':'2'}});assert.equal(r.status,401);checks++;
      r=await fetch(url+'/v1/register',{method:'POST',headers:{'Content-Type':'application/json','X-Tyrants-Economy':'2'},body:JSON.stringify({login:'chat-reader',password:'isolated-test-password',legacy_key:'b'.repeat(32),profile:'[profile]\nname="Reader"\n'})});
      assert.equal(r.status,200);const account=await r.json();checks++;
      r=await fetch(url+'/v2/world-chat?before=152',{headers:{'X-Tyrants-Economy':'2',Authorization:'Bearer '+account.token}});
      assert.equal(r.status,200);assert.equal((await r.json()).messages[0].id,52);checks+=2;
    } finally {await app.close();}
    console.log('WORLD CHAT SQLITE PASSED checks='+checks);
  } finally { if(chat)await chat.close();fs.rmSync(directory,{recursive:true}); }
})().catch(error=>{console.error(error);process.exitCode=1;});
