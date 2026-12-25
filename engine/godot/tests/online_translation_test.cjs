// Runs real Godot clients against a loopback-only translation fixture.
const http = require('node:http');
const fs = require('node:fs');
const path = require('node:path');
const { spawn } = require('node:child_process');
const root = path.resolve(__dirname, '../../..');
const project = path.join(root, 'engine/godot');
const godot = process.argv[2] || 'C:/godot/Godot_v4.7.2-stable_win64_console.exe';
const received = [];
const fixture = http.createServer((request, response) => {
  let body = '';
  request.on('data', chunk => body += chunk);
  request.on('end', () => {
    const data = JSON.parse(body);
    received.push(data);
    if (request.url !== '/translate' || request.method !== 'POST' || data.source !== 'auto' || data.format !== 'text'
      || data.api_key !== 'local-fixture-key' || !['en', 'ru'].includes(data.target)
      || Object.keys(data).some(key => !['q', 'source', 'target', 'format', 'api_key'].includes(key))) {
      response.writeHead(400).end('{}');
      return;
    }
    response.setHeader('Content-Type', 'application/json');
    if (data.q === 'unavailable') response.writeHead(503).end('{}');
    else if (data.q === 'invalid') response.end(JSON.stringify({ translatedText: 7 }));
    else response.end(JSON.stringify({ translatedText: data.target === 'ru' ? 'Привет, тираны!' : 'Hello, tyrants!' }));
    if (process.argv.includes('--serve') && received.length === 8) {
      console.log('ONLINE TRANSLATION FIXTURE PASSED requests=' + received.length);
      fixture.close();
    }
  });
});

async function run(script, marker) {
  const env = { ...process.env,
    APPDATA: path.join(root, 'engine/online_translation_appdata'),
    TYRANTS_CHAT_TRANSLATE_URL: `http://127.0.0.1:${fixture.address().port}/translate`,
    TYRANTS_CHAT_TRANSLATE_KEY: 'local-fixture-key',
  };
  const output = await new Promise((resolve, reject) => {
    const child = spawn(godot, ['--headless', '--path', project, '--script', `res://tests/${script}.gd`],
      { cwd: root, env, windowsHide: true, stdio: ['ignore', 'pipe', 'pipe'] });
    let text = '';
    const timer = setTimeout(() => { child.kill(); reject(new Error('Godot fixture timed out')); }, 90000);
    child.stdout.on('data', data => text += data);
    child.stderr.on('data', data => text += data);
    child.on('error', error => { clearTimeout(timer); reject(error); });
    child.on('close', code => {
      clearTimeout(timer);
      fs.writeFileSync(path.join(root, `engine/${script}-translation.log`), text);
      if (code !== 0 || text.includes('SCRIPT ERROR') || !marker.test(text)) reject(new Error(text));
      else resolve(text);
    });
  });
  console.log(output.match(marker)[0]);
}

(async () => {
  const serveOnly = process.argv.includes('--serve');
  await new Promise(resolve => fixture.listen(serveOnly ? 17796 : 0, '127.0.0.1', resolve));
  if (serveOnly) {
    console.log('Translation fixture listening on 127.0.0.1:17796');
    setTimeout(() => { fixture.close(); process.exitCode = 1; }, 120000).unref();
    return;
  }
  try {
    await run('world_chat_translation', /WORLD TRANSLATION PASSED checks=\d+ failures=0/);
    await run('online_network', /ONLINE NETWORK PASSED checks=\d+ failures=0/);
    if (received.length !== 8 || received.some(row => row.q.includes('Secret nickname'))) throw new Error('Unexpected translation request data');
    console.log('ONLINE TRANSLATION FIXTURE PASSED requests=' + received.length);
  } finally { fixture.close(); }
})().catch(error => { console.error(error); process.exitCode = 1; });
