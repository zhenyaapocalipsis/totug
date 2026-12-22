const fs = require('node:fs');
const path = require('node:path');
const { root, work, remote, upload, download, run } = require('./targeted-release.cjs');
try {
  // Upload preparation files to a fixed private staging directory, then run
  // reviewed scripts. No existing game-service restart or data migration here.
  console.log(remote('install -d -m 700 /opt/tyrants/accounts-staging', 'prepare-staging'));
  const files = ['prepare-ip-tls.sh', 'install-runtime.sh', 'service.cjs', 'tyrants-accounts.service', 'nginx-accounts.conf', 'game-accounts.conf'];
  require('./targeted-release.cjs').uploadMany(files.map(name => path.join(root, 'server/accounts', name)), '/opt/tyrants/accounts-staging');
  console.log(remote(`
bash /opt/tyrants/accounts-staging/prepare-ip-tls.sh
bash /opt/tyrants/accounts-staging/install-runtime.sh
install -m 644 -o root -g root /opt/tyrants/accounts-staging/service.cjs /opt/tyrants/accounts/service.cjs
install -m 644 /opt/tyrants/accounts-staging/tyrants-accounts.service /etc/systemd/system/tyrants-accounts.service
install -m 644 /opt/tyrants/accounts-staging/nginx-accounts.conf /etc/nginx/conf.d/tyrants-accounts.conf
nginx -t
systemctl daemon-reload
systemctl enable --now tyrants-accounts
for attempt in $(seq 1 15); do
  if curl --silent --output /dev/null --write-out '%{http_code}' -X POST http://127.0.0.1:7790/v1/ticket | grep -q '^401$'; then break; fi
  sleep 1
done
test "$(curl --silent --output /dev/null --write-out '%{http_code}' -X POST http://127.0.0.1:7790/v1/ticket)" = 401
systemctl reload nginx
ufw allow 4433/tcp >/dev/null
systemctl is-active tyrants-accounts
ss -lntp '( sport = :4433 or sport = :7790 )'
curl --silent --cacert /opt/tyrants/accounts/tls/server.crt -X POST https://129.101.123.70:4433/v1/ticket
printf '\\n'
`, 'prepare-accounts'));
  const certificate = path.join(work, 'server.crt');
  download('/opt/tyrants/accounts/tls/server.crt', certificate);
  console.log(run(process.execPath, [path.join(root, 'server/accounts/configure-client.cjs'), certificate], { log: 'configure-client' }));
} catch (error) { console.error(error.message); process.exitCode = 1; }
