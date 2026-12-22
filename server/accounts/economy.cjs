const crypto = require('node:crypto');
const catalog = require('./catalog.json');
const { collectionFromProfile, withCollection } = require('./profile-codec.cjs');
const sha = value => crypto.createHash('sha256').update(value).digest('hex');
const empty = () => ({dust:0, boxes:0, owned:[], shader:'', arts:{}, refunded_retired_arts:[]});
const failure = message => Object.assign(new Error(message), { status: 400 });
function natural(value, label) {
  if (!Number.isSafeInteger(value) || value < 0) throw failure('Invalid '+label+'. Original progress was kept.');
  return value;
}
function normalize(input) {
  const data = empty();
  data.dust = natural(input.dust ?? 0, 'dust balance');
  data.boxes = natural(input.boxes ?? 0, 'box balance');
  if (input.owned !== undefined && !Array.isArray(input.owned)) throw failure('Invalid owned collection.');
  if ((input.owned || []).length > 10000) throw failure('Collection is too large.');
  if(input.refunded_retired_arts!==undefined&&!Array.isArray(input.refunded_retired_arts))throw failure('Invalid refund history.');
  if(input.arts!==undefined&&(!input.arts||typeof input.arts!=='object'||Array.isArray(input.arts)))throw failure('Invalid selected arts.');
  data.refunded_retired_arts = [...new Set((input.refunded_retired_arts || []).filter(id=>Object.hasOwn(catalog.retired_arts,id)))];
  for (const key of new Set(input.owned || [])) {
    if (typeof key !== 'string') throw failure('Invalid collection item.');
    if (key.startsWith('shader:') && [...catalog.shaders,...catalog.retired_shaders].includes(key.slice(7))) data.owned.push(key);
    else if (key.startsWith('alt:') && Object.hasOwn(catalog.arts,key.slice(4))) data.owned.push(key);
    else if (key.startsWith('alt:') && Object.hasOwn(catalog.retired_arts,key.slice(4))) {
      const art = key.slice(4);
      if (!data.refunded_retired_arts.includes(art)) { data.dust = natural(data.dust + catalog.retired_arts[art], 'dust balance'); data.refunded_retired_arts.push(art); }
    } else throw failure('Unknown collection item. Original snapshot was kept for recovery.');
  }
  if (catalog.shaders.includes(input.shader) && data.owned.includes('shader:'+input.shader)) data.shader = input.shader;
  for (const [card,art] of Object.entries(input.arts || {})) if (typeof art==='string' && art.split('_')[0]===card && data.owned.includes('alt:'+art)) data.arts[card]=art;
  return data;
}
function createEconomy(db, { clock = Date.now, randomInt = crypto.randomInt } = {}) {
  db.exec(`CREATE TABLE IF NOT EXISTS economies (legacy_id TEXT PRIMARY KEY, data TEXT NOT NULL, revision INTEGER NOT NULL);
    CREATE TABLE IF NOT EXISTS economy_migrations (legacy_id TEXT PRIMARY KEY, profile TEXT NOT NULL, source_sha TEXT NOT NULL, created INTEGER NOT NULL);
    CREATE TABLE IF NOT EXISTS economy_operations (legacy_id TEXT NOT NULL, id TEXT NOT NULL, request TEXT NOT NULL, result TEXT NOT NULL, created INTEGER NOT NULL, PRIMARY KEY(legacy_id,id));
    CREATE TABLE IF NOT EXISTS match_rewards (id TEXT NOT NULL, legacy_id TEXT NOT NULL, place INTEGER NOT NULL, applied INTEGER NOT NULL DEFAULT 0, PRIMARY KEY(id,legacy_id));`);
  function get(legacyId) {
    const row = db.prepare('SELECT * FROM economies WHERE legacy_id=?').get(legacyId);
    return row ? {collection:JSON.parse(row.data), economy_revision:row.revision} : null;
  }
  function write(legacyId, data) {
    db.prepare('UPDATE economies SET data=?,revision=revision+1 WHERE legacy_id=?').run(JSON.stringify(data),legacyId);
  }
  function applyPending(legacyId) {
    const state=get(legacyId);
    if (!state) return;
    const pending=db.prepare('SELECT * FROM match_rewards WHERE legacy_id=? AND applied=0').all(legacyId);
    if (!pending.length) return;
    for(const row of pending) {
      if(row.place===1) state.collection.boxes=natural(state.collection.boxes+1,'box balance');
      else state.collection.dust=natural(state.collection.dust+Number(catalog.dust_by_place[row.place] ?? catalog.dust_by_place[4]),'dust balance');
      db.prepare('UPDATE match_rewards SET applied=1 WHERE id=? AND legacy_id=?').run(row.id,legacyId);
    }
    write(legacyId,state.collection);
  }
  function initialize(account, migration) {
    if(get(account.legacy_id)) {applyPending(account.legacy_id); return get(account.legacy_id);}
    let snapshot=account.profile;
    let collection;
    if(migration) {
      if(migration.base_revision!==account.revision || typeof migration.legacy_key!=='string' || sha(migration.legacy_key)!==account.legacy_id) throw Object.assign(new Error('Local progress and server snapshot differ. Both copies were kept; resolve migration on your usual PC.'),{status:409});
      collection=normalize(migration.collection || {});
      snapshot=typeof migration.profile==='string'?migration.profile:snapshot;
    } else {
      try {collection=normalize(collectionFromProfile(snapshot));}
      catch(error){if(!error.status)error.status=400;throw error;}
    }
    db.prepare('INSERT INTO economy_migrations VALUES (?,?,?,?)').run(account.legacy_id,snapshot,sha(snapshot),clock());
    db.prepare('INSERT INTO economies VALUES (?,?,1)').run(account.legacy_id,JSON.stringify(collection));
    applyPending(account.legacy_id);
    return get(account.legacy_id);
  }
  function profile(account) {const state=get(account.legacy_id);return state?withCollection(account.profile,state.collection,state.economy_revision):account.profile;}
  function action(legacyId, request) {
    if(typeof request.id!=='string'||!/^[a-f0-9]{32}$/.test(request.id))throw failure('Invalid operation ID.');
    for(const field of ['action','item','card'])if(request[field]!==undefined&&(typeof request[field]!=='string'||request[field].length>100))throw failure('Invalid action field.');
    const args = {action:request.action,item:request.item || '',card:request.card || '',count:request.count ?? 1,equip:request.equip===true};
    const canonical=JSON.stringify(args);
    const old=db.prepare('SELECT * FROM economy_operations WHERE legacy_id=? AND id=?').get(legacyId,request.id);
    if(old) {
      if(old.request!==canonical)throw Object.assign(new Error('Operation ID already belongs to a different action.'),{status:409});
      return {...get(legacyId),result:JSON.parse(old.result),replayed:true};
    }
    const state=get(legacyId);
    if(!state)throw Object.assign(new Error('Sign in to migrate your collection first.'),{status:409});
    const data=state.collection;
    const result={ok:true};
    const deny=message=>{result.ok=false;result.error=message;};
    if(args.action==='open') {
      if(!Number.isInteger(args.count)||args.count<1||args.count>1000)throw failure('Invalid box count.');
      if(data.boxes<args.count)deny('Not enough boxes.');
      else {
        result.results=[];
        for(let i=0;i<args.count;++i) {
          const roll=randomInt(100);
          const tier=roll<catalog.odds.epic?'epic':roll<catalog.odds.epic+catalog.odds.legendary?'legendary':'ultra';
          let shader='',art='';
          if(tier==='ultra')shader=catalog.shaders[randomInt(catalog.shaders.length)];
          else {const pool=Object.keys(catalog.arts).filter(id=>catalog.arts[id]===tier).sort();art=pool[randomInt(pool.length)];}
          const key=shader?'shader:'+shader:'alt:'+art;
          const duplicate=data.owned.includes(key);
          const dust=duplicate?catalog.duplicate_dust[tier]:0;
          if(duplicate)data.dust=natural(data.dust+dust,'dust balance');
          else {data.owned.push(key);if(shader&&!data.shader)data.shader=shader;if(art&&!data.arts[art.split('_')[0]])data.arts[art.split('_')[0]]=art;}
          --data.boxes;
          result.results.push({tier,shader,art,duplicate,dust});
        }
      }
    } else if(args.action==='purchase') {
      const shader=args.item.startsWith('shader:')?args.item.slice(7):'';
      const art=args.item.startsWith('alt:')?args.item.slice(4):'';
      const tier=shader&&catalog.shaders.includes(shader)?'ultra':Object.hasOwn(catalog.arts,art)?catalog.arts[art]:null;
      if(!tier)throw failure('Unknown shop item.');
      if(data.owned.includes(args.item))deny('Already owned.');
      else if(data.dust<catalog.cost[tier])deny('Not enough dust.');
      else {data.dust-=catalog.cost[tier];data.owned.push(args.item);if(args.equip){if(shader)data.shader=shader;else data.arts[art.split('_')[0]]=art;}}
    } else if(args.action==='shader') {
      if(args.item!==''&&(!catalog.shaders.includes(args.item)||!data.owned.includes('shader:'+args.item)))deny('This shader is not owned.');
      else data.shader=args.item;
    } else if(args.action==='art') {
      if(!/^\d+$/.test(args.card))throw failure('Invalid card.');
      if(args.item!==''&&(!Object.hasOwn(catalog.arts,args.item)||args.item.split('_')[0]!==args.card||!data.owned.includes('alt:'+args.item)))deny('This art is not owned for this card.');
      else if(args.item)data.arts[args.card]=args.item;
      else delete data.arts[args.card];
    } else throw failure('Unknown collection action.');
    if(result.ok)write(legacyId,data);
    db.prepare('INSERT INTO economy_operations VALUES (?,?,?,?,?)').run(legacyId,request.id,canonical,JSON.stringify(result),clock());
    return {...get(legacyId),result};
  }
  function reward(event) {
    if(!event||typeof event.id!=='string'||!/^[a-f0-9]{32,64}$/.test(event.id)||!Array.isArray(event.players)||event.players.length<2||event.players.length>4)throw failure('Invalid match reward event.');
    const seen=new Set();
    for(const player of event.players) {
      if(!/^[a-f0-9]{64}$/.test(player.legacy_id)||!Number.isInteger(player.place)||player.place<1||player.place>4||seen.has(player.legacy_id))throw failure('Invalid reward recipient.');
      seen.add(player.legacy_id);
      const old=db.prepare('SELECT place FROM match_rewards WHERE id=? AND legacy_id=?').get(event.id,player.legacy_id);
      if(old&&old.place!==player.place)throw failure('Conflicting match reward replay.');
      db.prepare('INSERT OR IGNORE INTO match_rewards(id,legacy_id,place) VALUES (?,?,?)').run(event.id,player.legacy_id,player.place);
    }
    for(const id of seen)applyPending(id);
  }
  function cosmetics() {
    return Object.fromEntries(db.prepare('SELECT * FROM economies').all().map(row=>{const data=JSON.parse(row.data);return [row.legacy_id,{shader:data.shader,arts:Object.values(data.arts).sort().join(',')}];}));
  }
  return {get,initialize,profile,action,reward,cosmetics};
}
module.exports={createEconomy,normalize};
