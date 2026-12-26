const fs=require('node:fs');const crypto=require('node:crypto');const{createWorldChat}=require('./world-chat.cjs');const{createPrivateChat}=require('./private-chat.cjs');
function canonical(value){if(Array.isArray(value))return value.map(canonical);if(value&&typeof value==='object')return Object.fromEntries(Object.keys(value).sort().map(key=>[key,canonical(value[key])]));return value;}
function importPrivateChat(chat,source){
  if(!source||typeof source.threads!=='object'||Array.isArray(source.threads)||!source.threads||typeof source.unread!=='object'||Array.isArray(source.unread)||!source.unread)throw Error('Invalid legacy private chat');
  const digest=crypto.createHash('sha256').update(JSON.stringify(canonical({threads:source.threads,unread:source.unread}))).digest('hex');
  return chat.transaction(()=>{
    const old=chat.db.prepare("SELECT value FROM private_chat_meta WHERE name='legacy_import'").get();
    if(old){if(old.value!==digest)throw Error('Legacy import changed; existing SQLite archive retained');return {messages:0,unread:0,repeated:true};}
    if(chat.db.prepare('SELECT count(*) AS n FROM private_messages').get().n||chat.db.prepare('SELECT count(*) AS n FROM private_unread').get().n)throw Error('Import requires a new private-chat archive');
    let messages=0,unread=0;
    for(const[key,rows]of Object.entries(source.threads)){
      const parts=key.split('|');if(parts.length!==2||parts[0]>=parts[1]||!Array.isArray(rows))throw Error('Invalid legacy conversation');
      const[a,b]=chat.pair(...parts);
      for(const[index,row]of rows.entries()){
        if(!row||![a,b].includes(row.from)||typeof row.text!=='string'||!row.text.trim()||Array.from(row.text).length>120||!Number.isSafeInteger(row.time)||row.time<0)throw Error('Invalid legacy private message');
        const request=crypto.createHash('sha256').update(JSON.stringify(['legacy-private',key,index,row])).digest('hex');
        chat.db.prepare('INSERT INTO private_messages(request_id,a,b,sender,text,time) VALUES (?,?,?,?,?,?)').run(request,a,b,row.from,row.text,row.time);messages++;
      }
    }
    for(const[owner,peers]of Object.entries(source.unread)){
      if(!peers||typeof peers!=='object'||Array.isArray(peers))throw Error('Invalid legacy unread state');
      for(const[peer,count]of Object.entries(peers)){
        chat.pair(owner,peer);if(!Number.isSafeInteger(count)||count<0)throw Error('Invalid legacy unread count');
        if(count){chat.db.prepare('INSERT INTO private_unread VALUES (?,?,?)').run(owner,peer,count);unread+=count;}
      }
    }
    chat.db.prepare("INSERT INTO private_chat_meta VALUES ('legacy_import',?)").run(digest);
    return {messages,unread,repeated:false};
  });
}
module.exports={importPrivateChat};
if(require.main===module)(async()=>{
  const[directory,filename]=process.argv.slice(2);if(!directory||!filename||fs.statSync(filename).size>50000000)throw Error('Pass private storage directory and trusted legacy friends file');
  const storage=createWorldChat(directory);try{const result=importPrivateChat(createPrivateChat(storage.db),JSON.parse(fs.readFileSync(filename,'utf8')));console.log('PRIVATE CHAT MIGRATION PASSED '+JSON.stringify(result));}finally{await storage.close();}
})().catch(e=>{console.error(e.message);process.exitCode=1;});
