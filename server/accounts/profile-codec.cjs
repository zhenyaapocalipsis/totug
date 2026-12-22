// Only ConfigFile data, never evaluated as code. Unknown profile sections are
// retained byte for byte; the economy section has an intentionally small grammar.
function withoutCollection(text) {
  return text.replace(/^\[collection\][ \t]*\r?\n[\s\S]*?(?=^\[[^\]\r\n]+\][ \t]*\r?$|(?![\s\S]))/gm, '').trimEnd() + '\n';
}
function collectionFromProfile(text) {
  const section = text.match(/^\[collection\][ \t]*\r?\n([\s\S]*?)(?=^\[[^\]\r\n]+\][ \t]*\r?$|(?![\s\S]))/m)?.[1] || '';
  const values = {};
  const lines = section.split(/\r?\n/);
  for (let index = 0; index < lines.length; ++index) {
    const line = lines[index].trim();
    if (!line || line.startsWith(';') || line.startsWith('#')) continue;
    const match = line.match(/^([a-z_]+)\s*=\s*(.*)$/);
    if (!match) throw Error('Unsupported collection field encoding; original snapshot retained');
    const name = match[1];
    let value = match[2];
    let parsed;
    for (;;) {
      let json = value.trim();
      if (/^Array\[String\]\(/.test(json)) json = json.slice('Array[String]('.length, -1);
      else if (/^PackedStringArray\(/.test(json)) json = '[' + json.slice('PackedStringArray('.length, -1) + ']';
      try { parsed = JSON.parse(json); break; } catch {
        if (++index >= lines.length) throw Error('Unsupported collection value; original snapshot retained');
        value += '\n' + lines[index];
      }
    }
    if (Object.hasOwn(values, name)) throw Error('Duplicate collection field; original snapshot retained');
    values[name] = parsed;
  }
  return values;
}
function withCollection(text, data, revision) {
  const fields = { dust: data.dust, boxes: data.boxes, owned: data.owned, shader: data.shader,
    arts: data.arts, refunded_retired_arts: data.refunded_retired_arts || [], economy_version: 2, economy_revision: revision };
  return withoutCollection(text) + '\n[collection]\n' + Object.entries(fields).map(([key,value])=>key+'='+JSON.stringify(value)).join('\n') + '\n';
}
module.exports = { collectionFromProfile, withoutCollection, withCollection };
