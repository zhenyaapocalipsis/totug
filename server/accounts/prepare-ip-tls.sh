#!/usr/bin/env bash
# Run ON THE VPS as root, before building the account-enabled client.
# Does not restart the game or publish a client. Never replaces existing keys.
set -euo pipefail
IP=${1:-129.101.123.70}
[[ "$IP" =~ ^[0-9]+\.[0-9]+\.[0-9]+\.[0-9]+$ ]] || { echo 'Expected IPv4 address' >&2; exit 1; }
BASE=/opt/tyrants/accounts
install -d -m 750 -o root -g tyrants "$BASE" "$BASE/tls"
install -d -m 700 -o tyrants -g tyrants "$BASE/data"
umask 077
if [[ -f "$BASE/tls/server.key" || -f "$BASE/tls/server.crt" ]]; then
  test -s "$BASE/tls/server.key" && test -s "$BASE/tls/server.crt"
  openssl x509 -in "$BASE/tls/server.crt" -noout -checkend 2592000
  echo 'Existing account certificate retained.'
else
  openssl req -x509 -newkey rsa:3072 -sha256 -nodes -days 1825 \
    -keyout "$BASE/tls/server.key" -out "$BASE/tls/server.crt" \
    -subj '/CN=accounts.tyrants.invalid/O=Tyrants of the Underdark' \
    -addext "subjectAltName=DNS:accounts.tyrants.invalid,IP:$IP" \
    -addext 'basicConstraints=critical,CA:TRUE' \
    -addext 'keyUsage=critical,digitalSignature,keyEncipherment,keyCertSign' \
    -addext 'extendedKeyUsage=serverAuth'
fi
chmod 600 "$BASE/tls/server.key"
chmod 644 "$BASE/tls/server.crt"
echo 'Public certificate for client configuration:'
openssl x509 -in "$BASE/tls/server.crt" -noout -fingerprint -sha256 -dates
