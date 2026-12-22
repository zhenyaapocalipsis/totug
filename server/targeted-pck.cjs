// Reuse the published PCK resource bytes; replace only reviewed source entries.
// Directory-at-end PCK v4. No asset import, compression or executable export.
const fs = require('node:fs');
const path = require('node:path');
const crypto = require('node:crypto');
const { root, work, run } = require('./targeted-release.cjs');
const hash = data => crypto.createHash('sha256').update(data).digest('hex');
function parse(bytes) {
  if (bytes.toString('ascii', 0, 4) !== 'GDPC' || bytes.readUInt32LE(4) !== 4 || bytes.readUInt32LE(20) !== 2) throw Error('Expected unencrypted directory-at-end PCK v4');
  const base = Number(bytes.readBigUInt64LE(24));
  const directory = Number(bytes.readBigUInt64LE(32));
  let cursor = directory;
  const count = bytes.readUInt32LE(cursor); cursor += 4;
  const entries = new Map();
  for (let i = 0; i < count; ++i) {
    const length = bytes.readUInt32LE(cursor); cursor += 4;
    const name = bytes.toString('utf8', cursor, cursor + length).replace(/\0+$/, ''); cursor += length;
    const offset = Number(bytes.readBigUInt64LE(cursor));
    const size = Number(bytes.readBigUInt64LE(cursor + 8));
    const md5 = Buffer.from(bytes.subarray(cursor + 16, cursor + 32));
    const flags = bytes.readUInt32LE(cursor + 32); cursor += 36;
    if (flags !== 0 || !Number.isSafeInteger(offset) || offset + base + size > directory || entries.has(name)) throw Error('Unsupported PCK entry: ' + name);
    entries.set(name, { name, offset, size, md5, flags });
  }
  return { entries, base, directory };
}
function rebuild(baseBytes, replacements) {
  const { entries, base, directory } = parse(baseBytes);
  const parts = [Buffer.from(baseBytes.subarray(0, directory))];
  let position = directory;
  for (const [name, data] of replacements) {
    if (name.startsWith('/') || name.includes('..') || name.includes('\\')) throw Error('Unsafe resource path');
    const pad = (16 - position % 16) % 16;
    if (pad) { parts.push(Buffer.alloc(pad)); position += pad; }
    entries.delete(name + '.remap'); // Raw GDScript replaces its former compiled remap.
    entries.set(name, { name, offset: position - base, size: data.length, md5: crypto.createHash('md5').update(data).digest(), flags: 0 });
    parts.push(data); position += data.length;
  }
  const newDirectory = position;
  const count = Buffer.alloc(4); count.writeUInt32LE(entries.size);
  parts.push(count);
  for (const entry of [...entries.values()].sort((a, b) => Buffer.compare(Buffer.from(a.name), Buffer.from(b.name)))) {
    const nameBytes = Buffer.from(entry.name);
    const paddedLength = Math.ceil((nameBytes.length + 1) / 4) * 4;
    const record = Buffer.alloc(4 + paddedLength + 36);
    record.writeUInt32LE(paddedLength, 0); nameBytes.copy(record, 4);
    const meta = 4 + paddedLength;
    record.writeBigUInt64LE(BigInt(entry.offset), meta);
    record.writeBigUInt64LE(BigInt(entry.size), meta + 8);
    entry.md5.copy(record, meta + 16);
    record.writeUInt32LE(entry.flags, meta + 32);
    parts.push(record);
  }
  const result = Buffer.concat(parts);
  result.writeBigUInt64LE(BigInt(newDirectory), 32);
  const parsed = parse(result);
  for (const [name, data] of replacements) {
    const entry = parsed.entries.get(name);
    if (!result.subarray(entry.offset + parsed.base, entry.offset + parsed.base + entry.size).equals(data)) throw Error('PCK verification failed: ' + name);
  }
  // Every unrelated entry still points to precisely its original bytes/MD5.
  const original = parse(baseBytes);
  for (const [name, entry] of original.entries) {
    if (replacements.has(name) || (name.endsWith('.remap') && replacements.has(name.slice(0, -6)))) continue;
    const after = parsed.entries.get(name);
    if (!after || after.offset !== entry.offset || after.size !== entry.size || !after.md5.equals(entry.md5)) throw Error('Unrelated resource changed: ' + name);
  }
  return result;
}
if (require.main === module) {
  try {
    const baseFile = path.join(root, 'engine/build/TyrantsOfTheUnderdark.pck');
    const baseBytes = fs.readFileSync(baseFile);
    const version = fs.readFileSync(path.join(root, 'engine/build/version.txt'), 'utf8').trim().split(/\s+/);
    if (hash(baseBytes) !== version[1]) throw Error('Local base differs from the signed published base');
    const build = Math.floor(Date.now() / 1000);
    const baseRevision = process.argv[2];
    if (!baseRevision || !/^[0-9a-f]{7,40}$/.test(baseRevision)) throw Error('Pass the Git revision of the published base explicitly');
    const changed = run('git', ['diff', '--name-only', baseRevision, 'HEAD', '--', 'engine/godot'], { log: 'changed-resources' }).trim().split(/\r?\n/).filter(name => (name.endsWith('.gd') || /^engine\/godot\/data\/localization\/[^/]+\.json$/.test(name)) && !name.includes('/tests/'));
    // These otherwise unchanged scripts embed the network protocol constant.
    for (const name of ['engine/godot/scenes/launcher.gd', 'engine/godot/net/bug_report.gd']) if (!changed.includes(name)) changed.push(name);
    const replacements = new Map();
    for (const name of changed) replacements.set(name.slice('engine/godot/'.length), Buffer.from(run('git', ['show', 'HEAD:' + name], { log: 'source-' + path.basename(name) })));
    replacements.set('net/account_config.gd', fs.readFileSync(path.join(root, 'engine/godot/net/account_config.gd')));
    if (!replacements.get('net/account_config.gd').includes(Buffer.from('BEGIN CERTIFICATE'))) throw Error('Account certificate is not configured');
    replacements.set('build_info.gd', Buffer.from('extends RefCounted\nconst BUILD := ' + build + '\n'));
    const parsed = parse(baseBytes);
    const cacheEntry = parsed.entries.get('.godot/global_script_class_cache.cfg');
    let cache = baseBytes.toString('utf8', cacheEntry.offset + parsed.base, cacheEntry.offset + parsed.base + cacheEntry.size);
    if (!cache.includes('"class": &"AccountClient"')) {
      cache = cache.trimEnd().replace(/\]$/, '') + ', {\n"base": &"Node",\n"class": &"AccountClient",\n"icon": "",\n"is_abstract": false,\n"is_tool": false,\n"language": &"GDScript",\n"path": "res://net/account_client.gd"\n}]\n';
    }
    replacements.set('.godot/global_script_class_cache.cfg', Buffer.from(cache));
    const target = rebuild(baseBytes, replacements);
    const out = path.join(work, 'release'); fs.mkdirSync(out, { recursive: true });
    fs.writeFileSync(path.join(out, 'TyrantsOfTheUnderdark.pck'), target);
    const report = { build, client_only: process.argv.includes('--client-only'), base_build: Number(version[0]), base_sha: hash(baseBytes), target_sha: hash(target), target_size: target.length, resources: [...replacements.keys()], source: run('git', ['rev-parse', 'HEAD'], { log: 'source-head' }).trim() };
    fs.writeFileSync(path.join(out, 'targeted.json'), JSON.stringify(report, null, 2));
    console.log(JSON.stringify(report, null, 2));
  } catch (error) { console.error(error.stack); process.exitCode = 1; }
}
module.exports = { parse, rebuild };
