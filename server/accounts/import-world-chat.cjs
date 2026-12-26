const fs=require('node:fs');
const crypto=require('node:crypto');
const {createWorldChat}=require('./world-chat.cjs');
function importHistory(chat,rows) {
  if(!Array.isArray(rows)||rows.length>100000)throw Error('Invalid captured history');
  chat.db.exec('BEGIN IMMEDIATE');
  let inserted=0;
  try {
    let previous=0;
    for(const row of rows) {
      if(!Number.isSafeInteger(row.id)||row.id<=previous||!Number.isSafeInteger(row.time)||row.time<0
        ||typeof row.name!=='string'||!row.name.trim()||Array.from(row.name).length>64
        ||typeof row.text!=='string'||!row.text.trim()||Array.from(row.text).length>300)throw Error('Invalid captured message');
      previous=row.id;
      const old=chat.db.prepare('SELECT * FROM messages WHERE id=?').get(row.id);
      if(old){if(old.name!==row.name||old.text!==row.text||old.time!==row.time)throw Error('Captured history conflicts with storage');continue;}
      const request=crypto.createHash('sha256').update(JSON.stringify(['migration',row.id,row.name,row.text,row.time])).digest('hex');
      chat.db.prepare('INSERT INTO messages(id,request_id,name,text,time) VALUES (?,?,?,?,?)').run(row.id,request,row.name,row.text,row.time);
      inserted++;
    }
    chat.db.exec('COMMIT');
    return inserted;
  } catch(error){chat.db.exec('ROLLBACK');throw error;}
}
module.exports={importHistory};
if(require.main===module)(async()=>{
  const [directory,capture]=process.argv.slice(2);
  if(!directory||!capture||fs.statSync(capture).size>5000000)throw Error('Pass private storage directory and trusted capture file');
  const chat=createWorldChat(directory);
  try {const count=importHistory(chat,JSON.parse(fs.readFileSync(capture,'utf8')));console.log('WORLD CHAT MIGRATION PASSED imported='+count);}
  finally {await chat.close();}
})().catch(error=>{console.error(error.message);process.exitCode=1;});
