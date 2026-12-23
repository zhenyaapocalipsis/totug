// Client-only release: preserve current artifacts and leave both services running.
const fs=require('node:fs');
const path=require('node:path');
const {work,remote}=require('./targeted-release.cjs');
try {
 const r=JSON.parse(fs.readFileSync(path.join(work,'release/targeted.json')));
 if(!r.client_only || !Number.isSafeInteger(r.build) || !/^[a-f0-9]{64}$/.test(r.target_sha)) throw Error('Expected client-only release');
 const stage='/opt/tyrants/releases/'+r.build;
 const backup='/opt/tyrants/release-backups/'+r.build;
 console.log(remote(`
test "$(cut -d' ' -f1 /opt/tyrants/www/version.txt)" = ${r.base_build}
test "$(sha256sum ${stage}/game.pck.next | cut -d' ' -f1)" = ${r.target_sha}
install -d -m 700 ${backup}
sha256sum /opt/tyrants/tyrants_server.pck > ${backup}/server.sha256
sha256sum /opt/tyrants/www/TyrantsOfTheUnderdark.zip > ${backup}/zip.sha256
systemctl show tyrants -p MainPID --value > ${backup}/game.pid
test -e ${backup}/game.pck || ln /opt/tyrants/www/game.pck ${backup}/game.pck
cp -p /opt/tyrants/www/version.txt ${backup}/version.txt
systemctl is-active tyrants tyrants-accounts tyrants-backup.timer
echo 'CLIENT-ONLY RELEASE PREPARED; live services unchanged'
`, 'client-ui-prepare'));
} catch(e) {console.error(e.stack);process.exitCode=1;}
