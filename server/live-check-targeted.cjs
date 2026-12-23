const fs = require('node:fs');
const path = require('node:path');
const { root, work, run } = require('./targeted-release.cjs');
try {
  const text = run('C:/godot/Godot_v4.7.2-stable_win64_console.exe', [
    '--headless', '--path', path.join(root,'engine/godot'),
    '--main-pack', path.join(work,'release/TyrantsOfTheUnderdark.pck'),
    '--script', path.join(root,'server/accounts/live-smoke.gd'),
    ...(process.env.TYRANTS_LIVE_FIXTURE ? ['--','--fixture='+process.env.TYRANTS_LIVE_FIXTURE] : [])
  ], { log: 'live-smoke', timeout: 90000, env: { ...process.env, APPDATA: path.join(work,'live-client-appdata') } });
  const unexpected = text.split(/\r?\n/).some(line => line.startsWith('ERROR:') && !/^ERROR: [0-9]+ resources still in use at exit/.test(line));
  if (unexpected || text.includes('SCRIPT ERROR') || !text.includes('LIVE ACCOUNTS PASSED')) throw Error(text);
  console.log(text);
} catch (error) { console.error(error.stack); process.exitCode = 1; }
