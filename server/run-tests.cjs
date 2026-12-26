// Publication gate: run the complete suites sequentially and retain bounded logs.
const fs = require('node:fs');
const path = require('node:path');
const { spawnSync } = require('node:child_process');
const root = path.resolve(__dirname, '..');
const project = path.join(root, 'engine/godot');
const output = path.join(root, 'engine/build/release_checks');
const godot = process.argv[2] || 'C:/godot/Godot_v4.7.2-stable_win64_console.exe';
fs.mkdirSync(output, { recursive: true });
const suites = [
  ['economy', process.execPath, [path.join(root, 'server/accounts/economy-test.cjs')], /ECONOMY SERVICE PASSED checks=(\d+)/],
  ['accounts', process.execPath, [path.join(root, 'server/accounts/test.cjs'), godot], /ACCOUNT SERVICE PASSED checks=(\d+)/],
  ['core', godot, ['--headless', '--path', project, '--script', 'res://tests/run_tests.gd'], /пройдено: (\d+), провалено: 0/],
  ['network', godot, ['--headless', '--path', project, '--script', 'res://tests/net_loopback.gd'], /сеть: пройдено (\d+), провалено 0/],
  ['online-menu', godot, ['--headless', '--path', project, '--script', 'res://tests/online_menu.gd'], /ONLINE MENU PASSED checks=(\d+) failures=0/],
  ['online-network', godot, ['--headless', '--path', project, '--script', 'res://tests/online_network.gd'], /ONLINE NETWORK PASSED checks=(\d+) failures=0/],
  ['world-translation', process.execPath, [path.join(project, 'tests/online_translation_test.cjs'), godot], /ONLINE TRANSLATION FIXTURE PASSED requests=(\d+)/],
  ['world-chat-sqlite', process.execPath, [path.join(root, 'server/accounts/world-chat-test.cjs')], /WORLD CHAT SQLITE PASSED checks=(\d+)/],
  ['world-chat-persistence', process.execPath, [path.join(root, 'server/accounts/world-chat-godot-test.cjs'), godot], /WORLD CHAT PERSISTENCE PASSED checks=(\d+) failures=0/],
  ['private-chat-sqlite', process.execPath, [path.join(root, 'server/accounts/private-chat-test.cjs')], /PRIVATE CHAT SQLITE PASSED checks=(\d+)/],
  ['private-chat-persistence', process.execPath, [path.join(root, 'server/accounts/private-chat-godot-test.cjs'), godot], /PRIVATE CHAT PERSISTENCE PASSED checks=(\d+) failures=0/],
  ['private-chat-network', process.execPath, [path.join(root, 'server/accounts/private-chat-godot-test.cjs'), godot, '--network'], /сеть: пройдено (\d+), провалено 0/],
  ['server-launcher', godot, ['--headless', '--path', project, '--script', path.join(root, 'server/launcher-smoke.gd')], /SERVER LAUNCHER PASSED/],
  ['bank-contract', godot, ['--headless', '--path', project, '--script', path.join(root, 'tools/board/fixed_bank_contract.gd')], /FIXED BANK CONTRACT/],
  ['bank-audit', godot, ['--headless', '--path', project, '--script', path.join(root, 'tools/board/fixed_bank_audit.gd')], /FIXED BANK FULL AUDIT boards=8 failures=0/],
  ['local-startup', godot, ['--headless', '--path', project, '--script', path.join(root, 'tools/board/fixed_bank_local_contract.gd')], /LOCAL BANK STARTUP PASSED/],
  ['updater-download', process.execPath, [path.join(project, 'tests/updater_download_test.cjs'), godot]],
  ['updater-patches', process.execPath, [path.join(project, 'tests/updater_patches_test.cjs'), godot]],
];
const report = { started: new Date().toISOString(), passed: false, suites: [] };
for (const [name, executable, args, marker] of suites) {
  const began = Date.now();
  const log = path.join(output, name + '.log');
  const fd = fs.openSync(log, 'w');
  console.log('TEST START ' + name);
  let result;
  try {
    result = spawnSync(executable, args, { cwd: root, stdio: ['ignore', fd, fd], windowsHide: true, timeout: 1800000 });
  } finally { fs.closeSync(fd); }
  const text = fs.readFileSync(log, 'utf8');
  const match = marker && text.match(marker);
  const passed = result.status === 0 && !result.error && !text.includes('SCRIPT ERROR') && (!marker || match);
  const row = { name, passed: Boolean(passed), exit: result.status, seconds: (Date.now() - began) / 1000 };
  if (match && match[1]) row.checks = Number(match[1]);
  report.suites.push(row);
  fs.writeFileSync(path.join(output, 'tests.json'), JSON.stringify(report, null, 2));
  console.log('TEST ' + JSON.stringify(row));
  if (!passed) {
    console.error(text.split(/\r?\n/).slice(-100).join('\n'));
    if (result.error) console.error(result.error.message);
    process.exit(1);
  }
}
report.passed = true;
report.finished = new Date().toISOString();
report.counted_checks = report.suites.reduce((sum, row) => sum + (row.checks || 0), 0);
fs.writeFileSync(path.join(output, 'tests.json'), JSON.stringify(report, null, 2));
console.log('ALL RELEASE TESTS PASSED; counted checks=' + report.counted_checks);
