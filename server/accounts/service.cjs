// Account service, Node 24 LTS. No npm dependencies; passwords use Node's scrypt.
// SQLite and the private game bridge MUST live outside the web download root.
const http = require('node:http');
const fs = require('node:fs');
const path = require('node:path');
const crypto = require('node:crypto');
const { promisify } = require('node:util');
const { DatabaseSync } = require('node:sqlite');
const { createEconomy } = require('./economy.cjs');
const { withoutCollection } = require('./profile-codec.cjs');
const { createWorldChat } = require('./world-chat.cjs');
const { createPrivateChat } = require('./private-chat.cjs');
const scrypt = promisify(crypto.scrypt);
const hash = text => crypto.createHash('sha256').update(text).digest('hex');
const random = () => crypto.randomBytes(32).toString('hex');
const SESSION_MS = 12 * 60 * 60 * 1000;
const REMEMBER_MS = 30 * 24 * 60 * 60 * 1000;
const PROFILE_MAX = 512 * 1024;

function createAccounts({ directory, clock = Date.now, trustProxy = false, randomInt }) {
  fs.mkdirSync(directory, { recursive: true, mode: 0o700 });
  const db = new DatabaseSync(path.join(directory, 'accounts.sqlite'));
  db.exec(`PRAGMA journal_mode=WAL; PRAGMA synchronous=FULL; PRAGMA foreign_keys=ON;
    CREATE TABLE IF NOT EXISTS accounts (
      id TEXT PRIMARY KEY, login TEXT NOT NULL UNIQUE, password TEXT NOT NULL,
      legacy_key TEXT NOT NULL, legacy_id TEXT NOT NULL UNIQUE,
      profile TEXT NOT NULL, revision INTEGER NOT NULL DEFAULT 1, created INTEGER NOT NULL);
    CREATE TABLE IF NOT EXISTS sessions (digest TEXT PRIMARY KEY, account TEXT NOT NULL REFERENCES accounts(id), expires INTEGER NOT NULL);
    CREATE TABLE IF NOT EXISTS tickets (digest TEXT PRIMARY KEY, account TEXT NOT NULL REFERENCES accounts(id), redeem_before INTEGER NOT NULL, expires INTEGER NOT NULL);
    CREATE TABLE IF NOT EXISTS profile_history (account TEXT NOT NULL, revision INTEGER NOT NULL, profile TEXT NOT NULL, PRIMARY KEY(account, revision));
    CREATE TABLE IF NOT EXISTS limits (bucket TEXT PRIMARY KEY, count INTEGER NOT NULL, expires INTEGER NOT NULL);`);
  if (!db.prepare('PRAGMA table_info(sessions)').all().some(column => column.name === 'remember'))
    db.exec('ALTER TABLE sessions ADD COLUMN remember INTEGER NOT NULL DEFAULT 0');
  const economy = createEconomy(db, {clock, ...(randomInt ? {randomInt} : {})});
  const chat = createWorldChat(directory, { clock });
  const privateChat = createPrivateChat(chat.db, { clock });
  chat.snapshot();
  const outbox = path.join(directory, 'reward-outbox');
  fs.mkdirSync(outbox, {recursive:true, mode:0o700});
  let kdfs = 0;
  let unhealthy = false;
  const dummy = '0'.repeat(64);
  function bridge() {
    const now = clock();
    const protectedIds = db.prepare('SELECT legacy_id FROM accounts').all().map(row => row.legacy_id);
    const tickets = {};
    for (const row of db.prepare(`SELECT t.*, a.legacy_key FROM tickets t JOIN accounts a ON a.id=t.account WHERE t.expires>?`).all(now)) {
      tickets[row.digest] = { key: row.legacy_key, redeem_before: row.redeem_before / 1000, expires: row.expires / 1000 };
    }
    const target = path.join(directory, 'game-bridge.json');
    const temp = target + '.tmp';
    fs.writeFileSync(temp, JSON.stringify({ version: 1, economy_version:2, protected: protectedIds, tickets, cosmetics:economy.cosmetics() }), { mode: 0o600 });
    // Same filesystem: readers see either complete version, never partial JSON.
    fs.renameSync(temp, target);
  }
  bridge();
  function transaction(fn) {
    db.exec('BEGIN IMMEDIATE');
    try { const result = fn(); db.exec('COMMIT'); return result; }
    catch (error) { db.exec('ROLLBACK'); throw error; }
  }
  function fail(status, message) { throw Object.assign(new Error(message), { status }); }
  function limit(bucket, count, window) {
    const now = clock();
    db.prepare('DELETE FROM limits WHERE expires<=?').run(now);
    const row = db.prepare('SELECT * FROM limits WHERE bucket=?').get(bucket);
    if (row && row.count >= count) fail(429, bucket.startsWith('register-success:') ? 'Daily account creation limit reached. Try again tomorrow.' : 'Too many attempts. Try again later.');
    db.prepare(`INSERT INTO limits VALUES (?,1,?) ON CONFLICT(bucket) DO UPDATE SET count=count+1`).run(bucket, now + window);
  }
  function credentials(body, register = false) {
    if (typeof body.login !== 'string' || typeof body.password !== 'string') fail(400, 'Enter a login and password.');
    const login = body.login.trim().toLowerCase();
    if (!/^[\x21-\x7e]{3,32}$/.test(login)) fail(400, 'Login: 3-32 Latin letters, digits or symbols, without spaces.');
    if (body.password.length < 12 || body.password.length > 128) fail(400, 'Password: 12-128 characters.');
    if (register && !/^[\x20-\x7e]+$/.test(body.password)) fail(400, 'Use Latin letters, digits and symbols in the password.');
    return login;
  }
  function profile(text) {
    if (typeof text !== 'string' || !text.length || Buffer.byteLength(text) > PROFILE_MAX || text.includes('\0')) fail(400, 'Invalid profile backup.');
    return text;
  }
  async function passwordKey(password, salt) {
    // Keep peak account-service memory bounded on the shared 1 GiB game VPS.
    if (kdfs >= 1) fail(503, 'Server busy. Try again shortly.');
    ++kdfs;
    try { return await scrypt(password, salt, 32, { N: 32768, r: 8, p: 1, maxmem: 64 * 1024 * 1024 }); }
    finally { --kdfs; }
  }
  function issue(account, remember = false) {
    const token = random();
    db.prepare('DELETE FROM sessions WHERE account=? OR expires<=?').run(account, clock());
    db.prepare('DELETE FROM tickets WHERE account=? OR expires<=?').run(account, clock());
    db.prepare('INSERT INTO sessions (digest,account,expires,remember) VALUES (?,?,?,?)').run(hash(token), account, clock() + (remember ? REMEMBER_MS : SESSION_MS), remember ? 1 : 0);
    return token;
  }
  function session(req) {
    const token = (req.headers.authorization || '').replace(/^Bearer /, '');
    if (!/^[a-f0-9]{64}$/.test(token)) fail(401, 'Please sign in again.');
    const row = db.prepare(`SELECT a.* FROM sessions s JOIN accounts a ON a.id=s.account WHERE s.digest=? AND s.expires>?`).get(hash(token), clock());
    if (!row) fail(401, 'Please sign in again.');
    db.prepare('UPDATE sessions SET expires=? WHERE digest=? AND remember=1 AND expires<?')
      .run(clock() + REMEMBER_MS, hash(token), clock() + REMEMBER_MS / 2);
    return row;
  }
  function result(row, token) {
    return { id: row.id, login: row.login, legacy_id: row.legacy_id, profile: economy.profile(row), revision: row.revision, token, ...economy.get(row.legacy_id) };
  }
  async function route(req, body, ip) {
    let parsedUrl;
    try { parsedUrl = new URL(req.url, 'http://localhost'); }
    catch { fail(400, 'Invalid request URL.'); }
    if (parsedUrl.pathname.startsWith('/internal/private-chat/')) {
      try {
        chat.authorize(req);
        if (req.method === 'GET' && parsedUrl.pathname === '/internal/private-chat/state') return privateChat.state();
        if (req.method === 'POST' && parsedUrl.pathname === '/internal/private-chat/append') return privateChat.append(body);
        if (req.method === 'POST' && parsedUrl.pathname === '/internal/private-chat/thread') return privateChat.thread(body);
        fail(404, 'Not found.');
      } catch (error) { if (!error.status) error.status = 503; throw error; }
    }
    if (parsedUrl.pathname.startsWith('/internal/world-chat/')) {
      try {
        chat.authorize(req);
        if (req.method === 'GET' && parsedUrl.pathname === '/internal/world-chat/history')
          return chat.list(Number(parsedUrl.searchParams.get('before') || 0));
        if (req.method === 'POST' && parsedUrl.pathname === '/internal/world-chat/append')
          return { message: chat.append(body) };
        fail(404, 'Not found.');
      } catch (error) { if (!error.status) error.status = 503; throw error; }
    }
    if (unhealthy) fail(503, 'Account service requires maintenance.');
    if(req.headers['x-tyrants-economy']!=='2')fail(426,'Update the game to use the server collection. Your local progress was kept.');
    const url = req.url;
    if (req.method === 'POST' && ['/v1/register', '/v1/login'].includes(url)) {
      limit('auth:' + ip, 20, 15 * 60 * 1000);
      const login = credentials(body, url === '/v1/register');
      if (url === '/v1/register') {
        if (typeof body.legacy_key !== 'string' || !/^[a-f0-9]{32,128}$/.test(body.legacy_key)) fail(400, 'Invalid existing player key.');
        const snapshot = profile(body.profile);
        const salt = random();
        const encoded = (await passwordKey(body.password, salt)).toString('hex');
        const id = crypto.randomUUID();
        const token = transaction(() => {
          if (db.prepare('SELECT id FROM accounts WHERE login=? OR legacy_id=?').get(login, hash(body.legacy_key))) fail(409, 'Login or player profile is already linked. Sign in to the existing account.');
          // Failed requests must not consume the daily creation quota.
          // Account creation and this counter commit or roll back together.
          limit('register-success:' + ip, 5, 24 * 60 * 60 * 1000);
          db.prepare('INSERT INTO accounts VALUES (?,?,?,?,?,?,1,?)').run(id, login, salt + ':' + encoded, body.legacy_key, hash(body.legacy_key), snapshot, clock());
          db.prepare('INSERT INTO profile_history VALUES (?,1,?)').run(id, snapshot);
          economy.initialize(db.prepare('SELECT * FROM accounts WHERE id=?').get(id));
          return issue(id, body.remember === true);
        });
        bridge();
        return result(db.prepare('SELECT * FROM accounts WHERE id=?').get(id), token);
      }
      const row = db.prepare('SELECT * FROM accounts WHERE login=?').get(login);
      const [salt, encoded] = row ? row.password.split(':') : [dummy, dummy];
      const actual = await passwordKey(body.password, salt);
      if (!crypto.timingSafeEqual(actual, Buffer.from(encoded, 'hex')) || !row) fail(401, 'Incorrect login or password.');
      const token = transaction(() => {
        const latest=db.prepare('SELECT * FROM accounts WHERE id=?').get(row.id);
        if(body.migration?.profile)profile(body.migration.profile);
        economy.initialize(latest,body.migration);
        return issue(row.id, body.remember === true);
      });
      bridge();
      // The scrypt await may have overlapped the old session's final profile save.
      return result(db.prepare('SELECT * FROM accounts WHERE id=?').get(row.id), token);
    }
    const row = session(req);
    if (req.method === 'GET' && parsedUrl.pathname === '/v2/world-chat') {
      try { return chat.list(Number(parsedUrl.searchParams.get('before') || 0)); }
      catch (error) { if (!error.status) error.status = 503; throw error; }
    }
    if (req.method === 'GET' && url === '/v1/me') return result(row);
    if(req.method==='GET' && url==='/v2/collection')return economy.get(row.legacy_id) || {error:'Sign in again to migrate your collection.'};
    if(req.method==='POST' && url==='/v2/economy') {
      limit('economy:'+row.id,120,60000);
      const answer=transaction(()=>economy.action(row.legacy_id,body));
      bridge();
      return answer;
    }
    if (req.method === 'POST' && url === '/v1/logout') {
      transaction(() => {
        db.prepare('DELETE FROM sessions WHERE account=?').run(row.id);
        db.prepare('DELETE FROM tickets WHERE account=?').run(row.id);
      });
      bridge();
      return { ok: true };
    }
    if (req.method === 'POST' && url === '/v1/ticket') {
      limit('tickets:' + row.id, 60, 60 * 1000);
      const ticket = random();
      db.prepare('DELETE FROM tickets WHERE expires<=?').run(clock());
      db.prepare('INSERT INTO tickets VALUES (?,?,?,?)').run(hash(ticket), row.id, clock() + 60000, clock() + SESSION_MS);
      db.prepare(`DELETE FROM tickets WHERE account=? AND digest NOT IN
        (SELECT digest FROM tickets WHERE account=? ORDER BY redeem_before DESC, rowid DESC LIMIT 8)`).run(row.id, row.id);
      bridge();
      return { ticket: 'ticket:' + ticket };
    }
    if (req.method === 'PUT' && url === '/v1/profile') {
      limit('profile:' + row.id, 120, 60 * 1000);
      const snapshot = withoutCollection(profile(body.profile));
      if (Number.isSafeInteger(body.revision) && body.revision === row.revision - 1 && snapshot === withoutCollection(row.profile)) return {revision:row.revision,profile:economy.profile(row),...economy.get(row.legacy_id)};
      if (!Number.isSafeInteger(body.revision) || body.revision !== row.revision) fail(409, 'Profile changed on another PC. Local progress has been kept.');
      const revision = transaction(() => {
        const updated = db.prepare('UPDATE accounts SET profile=?, revision=revision+1 WHERE id=? AND revision=?').run(snapshot, row.id, body.revision);
        if (updated.changes !== 1) fail(409, 'Profile changed. Local progress has been kept.');
        db.prepare('INSERT INTO profile_history VALUES (?,?,?)').run(row.id, row.revision + 1, snapshot);
        // Keep the original migration snapshot and 20 recent versions.
        db.prepare('DELETE FROM profile_history WHERE account=? AND revision>1 AND revision<?').run(row.id, row.revision - 18);
        return row.revision + 1;
      });
      return { revision,profile:economy.profile({...row,profile:snapshot}),...economy.get(row.legacy_id) };
    }
    fail(404, 'Not found.');
  }
  const server = http.createServer(async (req, res) => {
    res.setHeader('Content-Type', 'application/json');
    res.setHeader('Cache-Control', 'no-store');
    res.setHeader('X-Content-Type-Options', 'nosniff');
    try {
      // Public listener is nginx HTTPS. It overwrites, rather than appends, this header.
      const ip = trustProxy ? req.headers['x-real-ip'] || req.socket.remoteAddress : req.socket.remoteAddress;
      if (!req.url.startsWith('/internal/world-chat/') && !req.url.startsWith('/internal/private-chat/')) limit('requests:' + ip, 240, 60 * 1000);
      const chunks = [];
      let bytes = 0;
      for await (const chunk of req) {
        bytes += chunk.length;
        if (bytes > PROFILE_MAX * 2 + 4096) fail(413, 'Request too large.');
        chunks.push(chunk);
      }
      let body;
      try { body = chunks.length ? JSON.parse(Buffer.concat(chunks).toString('utf8')) : {}; } catch { fail(400, 'Invalid JSON.'); }
      if (!body || typeof body !== 'object' || Array.isArray(body)) fail(400, 'Invalid request.');
      const data = await route(req, body, ip);
      res.end(JSON.stringify(data));
    } catch (error) {
      if (!error.status) {
        // Bridge failure must fail closed until restart; never silently unlock a migrated account.
        unhealthy = true;
        console.error('Account storage failure; service locked.');
      }
      res.statusCode = error.status || 503;
      res.end(JSON.stringify({ error: error.status ? error.message : 'Account storage unavailable. Try again later.' }));
    }
  });
  server.requestTimeout = 15000;
  server.headersTimeout = 10000;
  const reported=new Set();
  function processRewards() {
    let changed=false;
    for(const name of fs.readdirSync(outbox).filter(name=>/^[a-f0-9]{32,64}\.json$/.test(name)).sort().slice(0,100)) {
      try {
        const filename=path.join(outbox,name);
        if(fs.statSync(filename).size>32768)throw Error('Reward event too large');
        const event=JSON.parse(fs.readFileSync(filename,'utf8'));
        if(name!==event.id+'.json')throw Error('Reward event filename mismatch');
        transaction(()=>economy.reward(event));
        fs.unlinkSync(filename);
        changed=true;
      } catch(error) {
        if(!reported.has(name)){reported.add(name);console.error('Reward event retained for recovery: '+name);}
      }
    }
    if(changed)bridge();
  }
  processRewards();
  const rewardTimer=setInterval(processRewards,1000);
  rewardTimer.unref();
  return { server, db, economy, chat, privateChat, processRewards, close: async () => {clearInterval(rewardTimer); await new Promise(resolve => server.close(resolve)); await chat.close(); db.close(); } };
}
module.exports = { createAccounts, hash };
if (require.main === module) {
  process.umask(0o077);
  const directory = process.env.TYRANTS_ACCOUNTS_DIR;
  if (!directory) throw new Error('Set TYRANTS_ACCOUNTS_DIR to a private persistent directory.');
  const app = createAccounts({ directory, trustProxy: true });
  app.server.listen(Number(process.env.TYRANTS_ACCOUNTS_PORT || 7790), '127.0.0.1', () => console.log('Tyrants accounts ready (loopback only).'));
  for (const signal of ['SIGTERM', 'SIGINT']) process.once(signal, () => app.close().then(() => process.exit(0), () => process.exit(1)));
}
