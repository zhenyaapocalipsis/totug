// Private correspondence shares the durable chat DB, in separate tables.
function createPrivateChat(db, {clock=Date.now}={}) {
  db.exec('CREATE TABLE IF NOT EXISTS private_messages (id INTEGER PRIMARY KEY AUTOINCREMENT, request_id TEXT NOT NULL UNIQUE, a TEXT NOT NULL, b TEXT NOT NULL, sender TEXT NOT NULL, text TEXT NOT NULL, time INTEGER NOT NULL); CREATE INDEX IF NOT EXISTS private_pair ON private_messages(a,b,id); CREATE TABLE IF NOT EXISTS private_unread (owner TEXT NOT NULL, peer TEXT NOT NULL, count INTEGER NOT NULL CHECK(count>=0), PRIMARY KEY(owner,peer)); CREATE TABLE IF NOT EXISTS private_chat_meta (name TEXT PRIMARY KEY, value TEXT NOT NULL);');
  const fail=(status,message)=>{throw Object.assign(Error(message),{status});};
  const identity=value=>typeof value==='string'&&/^[a-f0-9]{64}$/.test(value);
  function pair(owner,peer){if(!identity(owner)||!identity(peer)||owner===peer)fail(400,'Invalid conversation.');return [owner,peer].sort();}
  function transaction(fn){db.exec('BEGIN IMMEDIATE');try{const result=fn();db.exec('COMMIT');return result;}catch(e){db.exec('ROLLBACK');throw e;}}
  function ready(){if(!db.prepare("SELECT value FROM private_chat_meta WHERE name='legacy_import'").get())fail(503,'Private chat migration is required.');}
  function state(){ready();const unread={};for(const row of db.prepare('SELECT * FROM private_unread WHERE count>0').all())(unread[row.owner]??={})[row.peer]=row.count;return {unread};}
  function append(body){
    ready();
    const [a,b]=pair(body.sender,body.recipient);
    if(!/^[a-f0-9]{32,64}$/.test(body.request_id||'')||typeof body.text!=='string'||!body.text.trim()||Array.from(body.text).length>120||/[\x00-\x1f\x7f]/.test(body.text))fail(400,'Invalid private message.');
    return transaction(()=>{
      const old=db.prepare('SELECT * FROM private_messages WHERE request_id=?').get(body.request_id);
      if(old){if(old.a!==a||old.b!==b||old.sender!==body.sender||old.text!==body.text)fail(409,'Conflicting private-message retry.');return {id:old.id,...state()};}
      const result=db.prepare('INSERT INTO private_messages(request_id,a,b,sender,text,time) VALUES (?,?,?,?,?,?)').run(body.request_id,a,b,body.sender,body.text,Math.floor(clock()/1000));
      db.prepare('INSERT INTO private_unread VALUES (?,?,1) ON CONFLICT(owner,peer) DO UPDATE SET count=count+1').run(body.recipient,body.sender);
      return {id:Number(result.lastInsertRowid),...state()};
    });
  }
  function thread(body){
    ready();
    const [a,b]=pair(body.owner,body.peer),before=body.before??0;
    if(!Number.isSafeInteger(before)||before<0)fail(400,'Invalid history cursor.');
    return transaction(()=>{
      const rows=before?db.prepare('SELECT * FROM private_messages WHERE a=? AND b=? AND id<? ORDER BY id DESC LIMIT 51').all(a,b,before):db.prepare('SELECT * FROM private_messages WHERE a=? AND b=? ORDER BY id DESC LIMIT 51').all(a,b);
      if(!before)db.prepare('DELETE FROM private_unread WHERE owner=? AND peer=?').run(body.owner,body.peer);
      return {messages:rows.slice(0,50).reverse().map(row=>({id:row.id,mine:row.sender===body.owner,text:row.text,time:row.time})),has_more:rows.length>50,...state()};
    });
  }
  return {db,state,append,thread,transaction,pair};
}
module.exports={createPrivateChat};
