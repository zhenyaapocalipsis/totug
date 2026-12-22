const assert=require('node:assert/strict');
const fs=require('node:fs');
const os=require('node:os');
const path=require('node:path');
const {createAccounts,hash}=require('./service.cjs');
const {collectionFromProfile,withoutCollection}=require('./profile-codec.cjs');
async function main(){
 const directory=fs.mkdtempSync(path.join(os.tmpdir(),'tyrants-economy-'));
 const rolls=[];
 const next=max=>{const value=rolls.shift()??0;if(value<0||value>=max)throw Error('Invalid deterministic test roll');return value;};
 let app=createAccounts({directory,randomInt:next});
 let count=0;
 let origin;
 const start=async()=>{await new Promise(resolve=>app.server.listen(0,'127.0.0.1',resolve));origin='http://127.0.0.1:'+app.server.address().port;};
 const check=(actual,expected)=>{assert.deepEqual(actual,expected);++count;};
 const request=async(endpoint,body,token,method='POST',status=200,version='2')=>{
  const res=await fetch(origin+endpoint,{method,headers:{'Content-Type':'application/json','X-Tyrants-Economy':version,...(token?{Authorization:'Bearer '+token}:{})},...(method==='GET'?{}:{body:JSON.stringify(body)})});
  const data=await res.json();assert.equal(res.status,status,JSON.stringify(data));++count;return data;
 };
 try{
  const catalog=require('./catalog.json');
  const sourceFile=name=>fs.readFileSync(path.resolve(__dirname,'../../engine/godot/net',name),'utf8');
  const literal=(source,name)=>{
   const encoded=source.match(new RegExp('const '+name+'[^=\\n]*=\\s*(\\{[\\s\\S]*?\\}|\\[[^\\n]*\\])'))?.[1];
   if(!encoded)throw Error('Catalog constant missing: '+name);
   return JSON.parse(encoded.replace(/([{,]\s*)(\d+)\s*:/g,'$1"$2":').replace(/,\s*([}\]])/g,'$1'));
  };
  for(const [key,name] of [['arts','TIER_OF'],['retired_arts','RETIRED_COST']])check(catalog[key],literal(sourceFile('alt_arts.gd'),name));
  for(const [key,name] of [['shaders','SHADERS'],['retired_shaders','RETIRED_SHADERS'],['cost','CRAFT_COST'],['duplicate_dust','DUPLICATE_DUST'],['odds','BOX_ODDS'],['dust_by_place','DUST_BY_PLACE']])check(catalog[key],literal(sourceFile('skin_collection.gd'),name));
  await start();
  const key='e'.repeat(32), id=hash(key), pass='economy testing password';
  const profile='[profile]\nname="Economy"\n\n[rating]\nkey="'+key+'"\nvalue=1742\n\n[collection]\ndust=2000\nboxes=4\nowned=Array[String](["alt:48310_1","shader:faerie","shader:magma","alt:49804_1"])\nshader="faerie"\narts={\n"48310":"48310_1"\n}\n';
  check(collectionFromProfile(profile).dust,2000);
  check(withoutCollection(profile).includes('value=1742'),true);
  let login=await request('/v1/register',{login:'economy',password:pass,legacy_key:key,profile});
  check(login.collection.dust,2200); // Existing retired-art refund, exactly once.
  check(login.collection.owned.includes('shader:magma'),true);
  check(login.collection.arts,{'48310':'48310_1'});
  check(app.db.prepare('SELECT profile FROM economy_migrations WHERE legacy_id=?').get(id).profile,profile);
  await request('/v1/ticket',{},login.token,'POST',426,'');
  const op=(n,body)=>({id:n.toString(16).padStart(32,'0'),...body});
  const open=op(1,{action:'open',count:2});
  let opened=await request('/v2/economy',open,login.token);
  check(opened.result.results.length,2);
  check(opened.collection.boxes,2);
  const firstResults=opened.result.results;
  const firstDust=opened.collection.dust;
  const repeated=await request('/v2/economy',open,login.token);
  check(repeated.result.results,firstResults);check(repeated.collection.dust,firstDust);check(repeated.collection.boxes,2);
  await request('/v2/economy',{...open,count:1},login.token,'POST',409);
  const purchase=op(2,{action:'purchase',item:'shader:prism',equip:true,cost:0,dust:999999});
  const responses=await Promise.all([request('/v2/economy',purchase,login.token),request('/v2/economy',purchase,login.token)]);
  check(responses[0].collection.dust,firstDust-1600);check(responses[1].collection.dust,firstDust-1600);
  check(responses[0].collection.shader,'prism');
  const denied=await request('/v2/economy',op(3,{action:'shader',item:'eclipse'}),login.token);
  check(denied.result.ok,false);check(denied.collection.shader,'prism');
  const unknown=await request('/v2/economy',op(4,{action:'purchase',item:'alt:__proto__'}),login.token,'POST',400);
  check(typeof unknown.error,'string');
  await request('/v2/economy',op(5,{action:'purchase',item:123}),login.token,'POST',400);
  const beforeTamper=(await request('/v2/collection',{},login.token,'GET')).collection;
  const changed=profile.replace('dust=2000','dust=999999999').replace('boxes=4','boxes=99999');
  const saved=await request('/v1/profile',{profile:changed,revision:login.revision},login.token,'PUT');
  check(saved.collection,beforeTamper);
  check(collectionFromProfile(saved.profile).dust,beforeTamper.dust);
  const event={id:'1'.repeat(32),players:[{legacy_id:id,place:1},{legacy_id:hash('f'.repeat(32)),place:2}]};
  const eventFile=path.join(directory,'reward-outbox',event.id+'.json');
  fs.writeFileSync(eventFile,JSON.stringify(event));app.processRewards();
  check(app.economy.get(id).collection.boxes,3);check(fs.existsSync(eventFile),false);
  fs.writeFileSync(eventFile,JSON.stringify(event));app.processRewards();check(app.economy.get(id).collection.boxes,3);
  check(app.db.prepare('SELECT count(*) n FROM match_rewards').get().n,2);
  await app.close();
  app=createAccounts({directory,randomInt:next});await start();
  login=await request('/v1/login',{login:'economy',password:pass});
  check(login.collection.boxes,3);check(login.collection.shader,'prism');
  const afterRestart=await request('/v2/economy',open,login.token);
  check(afterRestart.result.results,firstResults);check(afterRestart.collection.boxes,3);
  // A pre-account player receives a reward while disconnected, then links.
  const guestKey='f'.repeat(32);
  const guestProfile=profile.replace(key,guestKey).replace('dust=2000','dust=10').replace('boxes=4','boxes=0').replace('"alt:49804_1",','').replace(',"alt:49804_1"','');
  const guest=await request('/v1/register',{login:'guest',password:pass,legacy_key:guestKey,profile:guestProfile});
  check(guest.collection.dust,50); // 10 existing + 40 match reward.
  // Simulate an existing Accounts-1 row whose local cache is newer than cloud.
  const oldKey='b'.repeat(32), oldId=hash(oldKey), oldUuid='12345678-1234-1234-1234-123456789abc';
  const oldProfile=guestProfile.replace(guestKey,oldKey);
  const passwordRow=app.db.prepare('SELECT password FROM accounts WHERE id=?').get(login.id);
  app.db.prepare('INSERT INTO accounts VALUES (?,?,?,?,?,?,?,?)').run(oldUuid,'old_account',passwordRow.password,oldKey,oldId,oldProfile,7,Date.now());
  const migration={legacy_key:oldKey,base_revision:7,profile:oldProfile.replace('dust=10','dust=321'),collection:{dust:321,boxes:9,owned:['shader:faerie'],shader:'faerie',arts:{}}};
  const old=await request('/v1/login',{login:'old_account',password:pass,migration});
  check(old.collection.dust,321);check(old.collection.boxes,9);
  const again=await request('/v1/login',{login:'old_account',password:pass,migration:{...migration,collection:{...migration.collection,dust:9999999}}});
  check(again.collection.dust,321);
  check(app.db.prepare('SELECT count(*) n FROM economy_migrations WHERE legacy_id=?').get(oldId).n,1);
  const bridge=JSON.parse(fs.readFileSync(path.join(directory,'game-bridge.json')));
  check(bridge.cosmetics[id].shader,'prism');check(bridge.economy_version,2);
  // Tied team winners get one box each; both losing teammates get second-place dust.
  const teamEvent={id:'2'.repeat(32),players:[{legacy_id:id,place:1},{legacy_id:oldId,place:1},{legacy_id:hash(guestKey),place:2},{legacy_id:'a'.repeat(64),place:2}]};
  const beforeTeams={boxes:app.economy.get(id).collection.boxes,guest:app.economy.get(hash(guestKey)).collection.dust};
  fs.writeFileSync(path.join(directory,'reward-outbox',teamEvent.id+'.json'),JSON.stringify(teamEvent));app.processRewards();
  check(app.economy.get(id).collection.boxes,beforeTeams.boxes+1);check(app.economy.get(oldId).collection.boxes,10);check(app.economy.get(hash(guestKey)).collection.dust,beforeTeams.guest+40);
  // A stale local upload may change editable profile fields but never inventory.
  const minted=await request('/v1/profile',{profile:oldProfile.replace('dust=10','dust=900000'),revision:again.revision},again.token,'PUT');
  check(minted.collection.dust,321);check(minted.collection.boxes,10);
  const boundaryKey='7'.repeat(32);
  const boundaryProfile='[rating]\nkey="'+boundaryKey+'"\n[collection]\ndust=10\nboxes=5\nowned=["alt:48310_1","alt:48400_1","shader:faerie"]\n';
  const boundary=await request('/v1/register',{login:'boundary',password:pass,legacy_key:boundaryKey,profile:boundaryProfile});
  rolls.push(74,0,75,0,95,0,96,0,99,0);
  const batch=await request('/v2/economy',op(100,{action:'open',count:5}),boundary.token);
  check(batch.result.results.map(row=>row.tier),['epic','legendary','legendary','ultra','ultra']);
  check(batch.result.results.every(row=>row.duplicate),true);
  check(batch.collection.dust,1160);check(batch.collection.boxes,0);
  console.log('ECONOMY SERVICE PASSED checks='+count);
 }finally{await app.close();fs.rmSync(directory,{recursive:true,force:true});}
}
main().catch(error=>{console.error(error);process.exitCode=1;});
