const fs = require('node:fs');
const path = require('node:path');
const crypto = require('node:crypto');
const { DatabaseSync, backup } = require('node:sqlite');

function createWorldChat(directory, { clock = Date.now } = {}) {
  const filename = path.join(directory, 'world-chat.sqlite');
  const db = new DatabaseSync(filename);
  db.exec(`PRAGMA journal_mode=WAL; PRAGMA synchronous=FULL; PRAGMA busy_timeout=3000;
    CREATE TABLE IF NOT EXISTS messages (
      id INTEGER PRIMARY KEY AUTOINCREMENT, request_id TEXT NOT NULL UNIQUE,
      name TEXT NOT NULL, text TEXT NOT NULL, time INTEGER NOT NULL);`);
  const keyFile = path.join(directory, 'world-chat.key');
  if (!fs.existsSync(keyFile)) fs.writeFileSync(keyFile, crypto.randomBytes(32).toString('hex'), { flag: 'wx', mode: 0o600 });
  const key = fs.readFileSync(keyFile, 'utf8').trim();
  if (!/^[a-f0-9]{64}$/.test(key)) throw Error('Invalid world-chat storage credential');
  const fail = (status, message) => { throw Object.assign(new Error(message), { status }); };
  const present = row => ({ id: row.id, name: row.name, text: row.text, time: row.time, translations: {}, pending: false });
  function list(before = 0, limit = 100) {
    if (!Number.isSafeInteger(before) || before < 0 || !Number.isInteger(limit) || limit < 1 || limit > 100) fail(400, 'Invalid history cursor.');
    const rows = before
      ? db.prepare('SELECT * FROM messages WHERE id<? ORDER BY id DESC LIMIT ?').all(before, limit + 1)
      : db.prepare('SELECT * FROM messages ORDER BY id DESC LIMIT ?').all(limit + 1);
    const has_more = rows.length > limit;
    return { messages: rows.slice(0, limit).reverse().map(present), has_more };
  }
  function append(body) {
    if (!body || !/^[a-f0-9]{32,64}$/.test(body.request_id || '') || typeof body.name !== 'string'
      || !body.name.trim() || Array.from(body.name).length > 64 || typeof body.text !== 'string'
      || !body.text.trim() || Array.from(body.text).length > 300 || /[\x00-\x1f\x7f]/.test(body.text)) fail(400, 'Invalid chat message.');
    const old = db.prepare('SELECT * FROM messages WHERE request_id=?').get(body.request_id);
    if (old) {
      if (old.name !== body.name || old.text !== body.text) fail(409, 'Conflicting message retry.');
      return present(old);
    }
    const result = db.prepare('INSERT INTO messages(request_id,name,text,time) VALUES (?,?,?,?)')
      .run(body.request_id, body.name, body.text, Math.floor(clock() / 1000));
    return present(db.prepare('SELECT * FROM messages WHERE id=?').get(Number(result.lastInsertRowid)));
  }
  function authorize(req) {
    const supplied = Buffer.from(req.headers['x-tyrants-chat-key'] || '');
    const expected = Buffer.from(key);
    if (!['127.0.0.1', '::1', '::ffff:127.0.0.1'].includes(req.socket.remoteAddress)
      || req.headers['x-real-ip'] || supplied.length !== expected.length || !crypto.timingSafeEqual(supplied, expected)) fail(403, 'Forbidden.');
  }
  async function snapshot() {
    const folder = path.join(directory, 'world-chat-backups');
    fs.mkdirSync(folder, { recursive: true, mode: 0o700 });
    const target = path.join(folder, new Date(clock()).toISOString().slice(0, 10) + '.sqlite');
    await backup(db, target + '.tmp');
    fs.renameSync(target + '.tmp', target);
    for (const name of fs.readdirSync(folder).filter(n => /^\d{4}-\d{2}-\d{2}\.sqlite$/.test(n)).sort().slice(0, -7))
      fs.unlinkSync(path.join(folder, name));
  }
  let runningBackup = Promise.resolve();
  function scheduleBackup() {
    runningBackup = runningBackup.then(snapshot).catch(() => console.error('World-chat backup failed; live database retained.'));
    return runningBackup;
  }
  const timer = setInterval(scheduleBackup, 24 * 60 * 60 * 1000);
  timer.unref();
  return { db, list, append, authorize, snapshot: scheduleBackup, close: async () => {
    clearInterval(timer); await scheduleBackup(); db.close();
  }};
}
module.exports = { createWorldChat };
