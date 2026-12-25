// Bind a build-only result to the exact tested artifacts before publish-only.
const fs = require('node:fs');
const path = require('node:path');
const crypto = require('node:crypto');
const root = path.resolve(__dirname, '..');
const build = path.join(root, 'engine/build');
const mode = process.argv[2];
const clientOnly = process.argv[3] === 'client-only';
async function digest(name) {
  const hash = crypto.createHash('sha256');
  for await (const chunk of fs.createReadStream(path.join(root, name))) hash.update(chunk);
  return hash.digest('hex');
}
(async () => {
  const tests = JSON.parse(fs.readFileSync(path.join(build, 'release_checks/tests.json')));
  if (tests.passed !== true || tests.suites.length !== 13 || tests.suites.some(row => !row.passed)) throw Error('Complete release tests have not passed');
  const names = ['engine/build/version.txt', 'engine/build/TyrantsOfTheUnderdark.pck', 'engine/build/TyrantsOfTheUnderdark.exe', 'GAME online/TyrantsOfTheUnderdark.zip', 'engine/build/release_checks/tests.json'];
  if (!clientOnly) names.push('engine/build/tyrants_server.pck');
  const files = {};
  for (const name of names) files[name] = await digest(name);
  const reportPath = path.join(build, 'release_checks/artifacts.json');
  const report = { clientOnly, version: fs.readFileSync(path.join(build, 'version.txt'), 'utf8').trim().split(/\s+/)[0], files };
  if (mode === 'record') fs.writeFileSync(reportPath, JSON.stringify(report, null, 2));
  else if (mode !== 'check' || JSON.stringify(report) !== JSON.stringify(JSON.parse(fs.readFileSync(reportPath)))) throw Error('Artifacts differ from the tested build-only result');
  console.log('VERIFIED RELEASE ARTIFACTS ' + report.version);
})().catch(error => { console.error(error.message); process.exitCode = 1; });
