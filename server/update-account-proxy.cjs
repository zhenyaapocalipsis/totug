const path=require('node:path');
const {root,remote,upload}=require('./targeted-release.cjs');
try{
 upload(path.join(root,'server/accounts/nginx-accounts.conf'),'/opt/tyrants/accounts-staging/nginx-accounts.conf');
 console.log(remote(`
cp -p /etc/nginx/conf.d/tyrants-accounts.conf /opt/tyrants/accounts-staging/nginx-accounts.previous.conf
install -m 644 /opt/tyrants/accounts-staging/nginx-accounts.conf /etc/nginx/conf.d/tyrants-accounts.conf
if ! nginx -t; then cp -p /opt/tyrants/accounts-staging/nginx-accounts.previous.conf /etc/nginx/conf.d/tyrants-accounts.conf; exit 1; fi
systemctl reload nginx
for endpoint in /v1/ticket /v2/collection; do
 test "$(curl --silent --cacert /opt/tyrants/accounts/tls/server.crt --output /dev/null --write-out '%{http_code}' -H 'X-Tyrants-Economy: 2' -X POST https://129.101.123.70:4433$endpoint)" = 401
done
echo 'PUBLIC ACCOUNT API V1 AND V2 ROUTING VERIFIED'
`,'proxy-v2'));
}catch(error){console.error(error.stack);process.exitCode=1;}
