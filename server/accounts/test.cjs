const assert = require('node:assert/strict');
const fs = require('node:fs');
const os = require('node:os');
const path = require('node:path');
const { spawn } = require('node:child_process');
const https = require('node:https');
const { createAccounts, hash } = require('./service.cjs');

async function main() {
  const directory = fs.mkdtempSync(path.join(os.tmpdir(), 'tyrants-accounts-'));
  let now = Date.now();
  let app = createAccounts({ directory, clock: () => now });
  const start = () => new Promise(resolve => app.server.listen(0, '127.0.0.1', resolve));
  await start();
  let origin = 'http://127.0.0.1:' + app.server.address().port;
  let count = 0;
  let tlsServer;
  const godot = process.argv[2] || 'C:/godot/Godot_v4.7.2-stable_win64_console.exe';
  const project = path.resolve(__dirname, '../../engine/godot');
  async function runGodot(script, args, marker) {
    const log = path.join(directory, path.basename(script) + '.log');
    return new Promise((resolve, reject) => {
      const fd = fs.openSync(log, 'w');
      const child = spawn(godot, ['--headless', '--path', project, '--script', script, '--', ...args], { windowsHide: true, stdio: ['ignore', fd, fd], env: { ...process.env, APPDATA: directory } });
      const timer = setTimeout(() => { child.kill(); reject(new Error('Godot account tests timed out.\n' + fs.readFileSync(log, 'utf8'))); }, 90000);
      child.on('error', error => { clearTimeout(timer); fs.closeSync(fd); reject(error); });
      child.on('close', code => {
        clearTimeout(timer); fs.closeSync(fd);
        const text = fs.readFileSync(log, 'utf8');
        if (code !== 0 || text.includes('SCRIPT ERROR') || !text.includes(marker)) reject(new Error(text)); else resolve(text);
      });
    });
  }
  async function request(endpoint, body, token, method = 'POST', status = 200) {
    const res = await fetch(origin + '/v1/' + endpoint, { method, headers: { 'Content-Type': 'application/json', 'X-Tyrants-Economy':'2', ...(token ? { Authorization: 'Bearer ' + token } : {}) }, ...(method === 'GET' ? {} : {body: JSON.stringify(body)}) });
    const data = await res.json();
    assert.equal(res.status, status, endpoint + ': ' + JSON.stringify(data));
    assert.equal(res.headers.get('cache-control'), 'no-store');
    ++count;
    return data;
  }
  try {
    const key = 'a'.repeat(32);
    const password = 'correct horse test password';
    const snapshot = '[profile]\nname="Existing"\n\n[rating]\nkey="' + key + '"\nvalue=1450\n\n[collection]\ndust=987\nboxes=3\nowned=["shader:faerie"]\n';
    app.db.prepare('INSERT INTO limits VALUES (?,?,?)').run('register:127.0.0.1',5,now+24*60*60*1000);
    const first = await request('register', { login: 'Owner_1', password, legacy_key: key, profile: snapshot });
    assert.equal(app.db.prepare('SELECT count FROM limits WHERE bucket=?').get('register:127.0.0.1').count,5); ++count;
    assert.equal(first.legacy_id, hash(key)); ++count;
    const stored = app.db.prepare('SELECT * FROM accounts').get();
    assert(!stored.password.includes(password)); ++count;
    assert.equal(stored.profile, snapshot); ++count;
    await request('register', { login: 'other', password, legacy_key: key, profile: snapshot }, null, 'POST', 409);
    await request('register', { login: 'owner_1', password, legacy_key: 'b'.repeat(32), profile: snapshot }, null, 'POST', 409);
    assert.equal(app.db.prepare("SELECT count FROM limits WHERE bucket LIKE 'register-success:%'").get().count,1); ++count;
    for(let i=0;i<4;i++) await request('register',{login:'owner_1',password,legacy_key:'b'.repeat(32),profile:snapshot},null,'POST',409);
    assert.equal(app.db.prepare("SELECT count FROM limits WHERE bucket LIKE 'register-success:%'").get().count,1); ++count;
    await request('register',{login:'new_user',password:'достаточно длинный пароль',legacy_key:'b'.repeat(32),profile:snapshot},null,'POST',400);
    await request('login', { login: 'owner_1', password: 'a wrong password' }, null, 'POST', 401);
    const signed = await request('login', { login: 'OWNER_1', password });
    assert.equal(signed.collection.dust,987); assert.equal(signed.id, first.id); count += 2;
    await request('ticket', {}, first.token, 'POST', 401);
    const ticket = await request('ticket', {}, signed.token);
    let bridge = JSON.parse(fs.readFileSync(path.join(directory, 'game-bridge.json')));
    assert(bridge.protected.includes(hash(key))); assert.equal(bridge.tickets[hash(ticket.ticket.slice(7))].key, key); count += 2;
    const updated = snapshot.replace('dust=987', 'dust=900');
    await request('profile', { profile: updated, revision: 1 }, signed.token, 'PUT');
    await request('profile', { profile: updated, revision: 1 }, signed.token, 'PUT'); // Lost-reply retry is idempotent.
    await request('profile', { profile: snapshot.replace('name="Existing"','name="Other"'), revision: 1 }, signed.token, 'PUT', 409);
    assert.equal(app.db.prepare('SELECT profile FROM profile_history WHERE revision=1').get().profile, snapshot); ++count;
    await app.close();
    app = createAccounts({ directory, clock: () => now });
    await start();
    origin = 'http://127.0.0.1:' + app.server.address().port;
    const afterRestart = await request('login', { login: 'owner_1', password });
    assert.equal(afterRestart.collection.dust,987); assert.equal(afterRestart.legacy_id, hash(key)); count += 2;
    await request('logout', {}, afterRestart.token);
    await request('ticket', {}, afterRestart.token, 'POST', 401);
    const remembered = await request('login', { login: 'owner_1', password, remember: true });
    now += 13 * 60 * 60 * 1000;
    assert.equal((await request('me', {}, remembered.token, 'GET')).legacy_id, hash(key)); ++count;
    await app.close();
    app = createAccounts({ directory, clock: () => now });
    await start();
    origin = 'http://127.0.0.1:' + app.server.address().port;
    assert.equal((await request('me', {}, remembered.token, 'GET')).collection.dust, 987); ++count;
    now += 16 * 24 * 60 * 60 * 1000;
    await request('me', {}, remembered.token, 'GET'); // Active remembered sessions slide.
    now += 16 * 24 * 60 * 60 * 1000;
    await request('me', {}, remembered.token, 'GET');
    now += 31 * 24 * 60 * 60 * 1000;
    await request('me', {}, remembered.token, 'GET', 401);
    const revoked = await request('login', {login:'owner_1', password, remember:true});
    await request('logout', {}, revoked.token);
    await request('me', {}, revoked.token, 'GET', 401);
    now += 24 * 60 * 60 * 1000;
    // Run the real Godot client against the service. Synthetic data only.
    await runGodot('res://tests/account_certificate.gd', ['--test-certificate-dir=' + directory], 'TEST CERTIFICATE READY');
    tlsServer = https.createServer({ key: fs.readFileSync(path.join(directory, 'test.key')), cert: fs.readFileSync(path.join(directory, 'test.crt')) }, (req, res) => app.server.emit('request', req, res));
    await new Promise(resolve => tlsServer.listen(0, '127.0.0.1', resolve));
    const tlsOrigin = 'https://127.0.0.1:' + tlsServer.address().port;
    const args = ['--account-test-url=' + tlsOrigin, '--account-test-cert=' + path.join(directory, 'test.crt'), '--account-test-bridge=' + path.join(directory, 'game-bridge.json')];
    const output = await runGodot('res://tests/accounts.gd', args, 'ACCOUNTS PASSED');
    console.log(output);
    now += 16*60*1000;
    let quota=app.db.prepare("SELECT count FROM limits WHERE bucket LIKE 'register-success:%'").get()?.count || 0;
    for(let i=quota;i<5;i++) {
      const newKey=hash('quota-profile-'+i);
      await request('register',{login:'quota+user!'+i,password:'Correct.Password123!',legacy_key:newKey,profile:snapshot.replace(key,newKey)});
    }
    const beforeLimit=app.db.prepare('SELECT count(*) AS n FROM accounts').get().n;
    const limited=await request('register',{login:'quota+overflow!',password:'Correct.Password123!',legacy_key:hash('overflow'),profile:snapshot.replace(key,hash('overflow'))},null,'POST',429);
    assert(limited.error.includes('Daily account creation limit')); ++count;
    assert.equal(app.db.prepare('SELECT count(*) AS n FROM accounts').get().n,beforeLimit); ++count;
    await request('login',{login:'quota+user!4',password:'Correct.Password123!'});
    await request('register',{login:'owner_1',password,legacy_key:key,profile:snapshot},null,'POST',409);
    assert.equal(app.db.prepare("SELECT count FROM limits WHERE bucket LIKE 'register-success:%'").get().count,5); ++count;
    now += 16*60*1000;
    for(let i=0;i<20;i++) await request('login',{login:'owner_1',password:'a wrong password'},null,'POST',401);
    await request('login',{login:'owner_1',password},null,'POST',429);
    now += 24*60*60*1000;
    const newKey=hash('next-day-profile');
    await request('register',{login:'next+day!',password:'Correct.Password123!',legacy_key:newKey,profile:snapshot.replace(key,newKey)});
    const crypto=require('node:crypto');
    const legacyPassword='старый пароль аккаунта';
    const salt=crypto.randomBytes(32).toString('hex');
    const encoded=crypto.scryptSync(legacyPassword,salt,32,{N:32768,r:8,p:1,maxmem:64*1024*1024}).toString('hex');
    app.db.prepare('UPDATE accounts SET password=? WHERE login=?').run(salt+':'+encoded,'next+day!');
    await request('login',{login:'next+day!',password:legacyPassword});
    console.log('ACCOUNT SERVICE PASSED checks=' + count);
  } finally {
    if (tlsServer) await new Promise(resolve => tlsServer.close(resolve));
    await app.close();
    fs.rmSync(directory, { recursive: true, force: true });
  }
}
main().catch(error => { console.error(error); process.exitCode = 1; });
