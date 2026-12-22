#!/usr/bin/env bash
# VPS preparation only: game pack, player data and game process stay untouched.
set -euo pipefail
BASE=/opt/tyrants/accounts
test -d "$BASE/data" && test -d "$BASE/tls"
if [[ ! -x "$BASE/node/bin/node" ]]; then
  TMP=$(mktemp -d /opt/tyrants/accounts/node-install.XXXXXX)
  trap 'rm -rf -- "$TMP"' EXIT
  cd "$TMP"
  curl --fail --silent --show-error --location https://nodejs.org/dist/latest-v24.x/SHASUMS256.txt -o SHASUMS256.txt
  ENTRY=$(awk '$2 ~ /^node-v24\.[0-9]+\.[0-9]+-linux-x64\.tar\.xz$/ {print; exit}' SHASUMS256.txt)
  test -n "$ENTRY"
  FILE=${ENTRY##* }
  curl --fail --silent --show-error --location "https://nodejs.org/dist/latest-v24.x/$FILE" -o "$FILE"
  printf '%s\n' "$ENTRY" | sha256sum --check --status
  mkdir "$BASE/node"
  tar -xJf "$FILE" --strip-components=1 -C "$BASE/node"
  chown -R root:root "$BASE/node"
fi
"$BASE/node/bin/node" -e 'require("node:sqlite"); console.log("Account runtime ready:",process.version)'
