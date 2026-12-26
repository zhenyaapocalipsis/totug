#!/usr/bin/env bash
# Выложить текущую версию игры на сервер и перезапустить его.
# Запуск из Git Bash:  bash server/deploy.sh
# Нужен ключ ~/.ssh/tyrants_vps (см. server/README.md).
#
# Заодно: новая игра для автообновления (game.pck + version.txt по адресу
# http://129.101.123.70/tyrants/, см. scenes/updater.gd) и свежий exe с архивом
# в "GAME online" — для тех, у кого игры ещё нет.
set -euo pipefail
# Исправления интерфейса/обновлятора не требуют остановки игровых комнат.
CLIENT_ONLY=false
BUILD_ONLY=false
PUBLISH_ONLY=false
for arg in "$@"; do
  case "$arg" in
    --client-only) CLIENT_ONLY=true ;;
    --build-only) BUILD_ONLY=true ;;
    --publish-only) PUBLISH_ONLY=true ;;
    *) echo "Usage: bash server/deploy.sh [--client-only] [--build-only | --publish-only]" >&2; exit 1 ;;
  esac
done
if [ "$PUBLISH_ONLY" = true ] && [ "$BUILD_ONLY" = true ]; then
  echo "--publish-only cannot be combined with --build-only" >&2; exit 1
fi
HOST=root@129.101.123.70
KEY=~/.ssh/tyrants_vps
GODOT="/c/godot/Godot_v4.7.2-stable_win64_console.exe"
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
BUILD_DIR="$ROOT/engine/build"
OUT="$ROOT/GAME online"
# Закрытый ключ подписи обновлений — только на этом ПК, не в git (этап Sec-1).
# Без него не выкладываем: игра не примет неподписанную версию.
UPDATE_KEY=~/.ssh/tyrants_update.key
if [ "$PUBLISH_ONLY" = false ] && [ ! -f "$UPDATE_KEY" ]; then
  echo "No update signing key $UPDATE_KEY (see server/README.md, 'Update signing key')." >&2
  exit 1
fi
command -v node >/dev/null || { echo "Node.js is required to build update patches." >&2; exit 1; }
if [ "$PUBLISH_ONLY" = false ]; then
echo "== complete test suites"
node "$ROOT/server/run-tests.cjs" "$(cygpath -m "$GODOT")"
# Keep exact exported bytes: patches also work for players who skipped releases.
node "$ROOT/server/update_patches.cjs" archive "$(cygpath -m "$BUILD_DIR")"

echo "== build number"
BUILD=$(date +%s)
printf 'extends RefCounted\n## Номер версии для автообновления. Пишет server/deploy.sh, в git не хранится.\nconst BUILD := %s\n' "$BUILD" > "$ROOT/engine/godot/build_info.gd"
echo "$BUILD"

echo "== export"
mkdir -p "$BUILD_DIR"
cd "$ROOT/engine/godot"
if [ "$CLIENT_ONLY" = false ]; then
  if ! "$GODOT" --headless --path . --export-pack "Linux Game" ../build/tyrants_server.pck >"$BUILD_DIR/release_checks/export-linux.log" 2>&1; then
    tail -n 80 "$BUILD_DIR/release_checks/export-linux.log"; exit 1
  fi
fi
# Игра для Windows — два файла: exe (движок) и .pck рядом (сама игра). Этот
# же .pck и скачивают игроки при автообновлении.
if ! "$GODOT" --headless --path . --export-release "Windows Game" ../build/TyrantsOfTheUnderdark.exe >"$BUILD_DIR/release_checks/export-windows.log" 2>&1; then
  tail -n 80 "$BUILD_DIR/release_checks/export-windows.log"; exit 1
fi
SHA=$(sha256sum "$BUILD_DIR/TyrantsOfTheUnderdark.pck" | cut -d' ' -f1)
# Подпись "<номер> <sha256>"; старые клиенты третье поле не читают.
SIG=$("$GODOT" --headless --path . --script res://tools/sign_update.gd -- --sign "$(cygpath -m "$UPDATE_KEY")" "$BUILD" "$SHA" | sed -n 's/^SIG://p' | tr -d '\r')
if [ -z "$SIG" ]; then
  echo "Signing the update failed." >&2
  exit 1
fi
echo "$BUILD $SHA $SIG" > "$BUILD_DIR/version.txt"
node "$ROOT/server/update_patches.cjs" generate "$(cygpath -m "$BUILD_DIR")" "$(cygpath -m "$UPDATE_KEY")"
ls -la "$BUILD_DIR/TyrantsOfTheUnderdark.pck" "$BUILD_DIR/TyrantsOfTheUnderdark.exe"
if [ "$CLIENT_ONLY" = false ]; then
  ls -la "$BUILD_DIR/tyrants_server.pck"
fi

echo "== GAME online"
cp "$BUILD_DIR/TyrantsOfTheUnderdark.exe" "$BUILD_DIR/TyrantsOfTheUnderdark.pck" "$OUT/"
powershell.exe -NoProfile -Command "Compress-Archive -Force -Path '$(cygpath -w "$OUT/TyrantsOfTheUnderdark.exe")','$(cygpath -w "$OUT/TyrantsOfTheUnderdark.pck")','$(cygpath -w "$OUT/README.txt")' -DestinationPath '$(cygpath -w "$OUT/TyrantsOfTheUnderdark.zip")'"
else
  read -r BUILD SHA REST < "$BUILD_DIR/version.txt"
  node "$ROOT/server/release-verification.cjs" check "$([ "$CLIENT_ONLY" = true ] && echo client-only || echo full)"
fi
node "$ROOT/server/update_patches.cjs" validate "$(cygpath -m "$BUILD_DIR")"
echo "== packaged runtime smoke"
SMOKE_LOG="$BUILD_DIR/packaged-smoke.log"
if ! "$GODOT" --headless --path "$(cygpath -m "$BUILD_DIR")" --main-pack "$(cygpath -m "$BUILD_DIR/TyrantsOfTheUnderdark.pck")" --script "$(cygpath -m "$ROOT/server/release-smoke.gd")" --log-file "$(cygpath -m "$SMOKE_LOG")" --quit-after 1 >"$SMOKE_LOG.stdout" 2>&1; then
  tail -n 80 "$SMOKE_LOG.stdout"; exit 1
fi
if ! grep -q '^RELEASE SMOKE PASSED' "$SMOKE_LOG" || grep -q 'SCRIPT ERROR' "$SMOKE_LOG"; then
  tail -n 80 "$SMOKE_LOG"; exit 1
fi
BANK_LOG="$BUILD_DIR/release_checks/packaged-bank.log"
if ! "$GODOT" --headless --path "$(cygpath -m "$BUILD_DIR")" --main-pack "$(cygpath -m "$BUILD_DIR/TyrantsOfTheUnderdark.pck")" --script "$(cygpath -m "$ROOT/tools/board/fixed_bank_audit.gd")" >"$BANK_LOG" 2>&1; then
  tail -n 80 "$BANK_LOG"; exit 1
fi
if ! grep -q '^FIXED BANK FULL AUDIT boards=8 failures=0' "$BANK_LOG" || grep -q 'SCRIPT ERROR' "$BANK_LOG"; then
  tail -n 80 "$BANK_LOG"; exit 1
fi
if [ "$PUBLISH_ONLY" = false ]; then
  node "$ROOT/server/release-verification.cjs" record "$([ "$CLIENT_ONLY" = true ] && echo client-only || echo full)"
fi
if [ "$BUILD_ONLY" = true ]; then
  echo "== local build ready: $BUILD (no server changes)"
  exit 0
fi

echo "== upload"
# Versioned patch files must be present before version.txt advertises them.
ssh -i $KEY $HOST 'mkdir -p /opt/tyrants/www/patches'
scp -i $KEY -q -r "$BUILD_DIR/patches/$BUILD" "$HOST:/opt/tyrants/www/patches/"
if [ "$CLIENT_ONLY" = false ]; then
  scp -i $KEY -q "$BUILD_DIR/tyrants_server.pck" "$HOST:/opt/tyrants/tyrants_server.pck.new"
  ssh -i $KEY $HOST 'mkdir -p /opt/tyrants/release-checks'
  scp -i $KEY -q "$ROOT/server/release-smoke.gd" "$HOST:/opt/tyrants/release-checks/release-smoke.gd"
  scp -i $KEY -q "$ROOT/server/launcher-smoke.gd" "$HOST:/opt/tyrants/release-checks/launcher-smoke.gd"
  scp -i $KEY -q "$ROOT/tools/board/fixed_bank_audit.gd" "$HOST:/opt/tyrants/release-checks/fixed_bank_audit.gd"
  scp -i $KEY -q "$BUILD_DIR/release_checks/artifacts.json" "$HOST:/opt/tyrants/release-checks/artifacts.json"
  scp -i $KEY -q "$BUILD_DIR/release_checks/tests.json" "$HOST:/opt/tyrants/release-checks/tests.json"
fi
scp -i $KEY -q "$BUILD_DIR/TyrantsOfTheUnderdark.pck" "$HOST:/opt/tyrants/www/game.pck.new"
scp -i $KEY -q "$BUILD_DIR/version.txt" "$HOST:/opt/tyrants/www/version.txt.new"
# Архив целиком — ссылка для новых игроков: http://129.101.123.70/tyrants/TyrantsOfTheUnderdark.zip
scp -i $KEY -q "$OUT/TyrantsOfTheUnderdark.zip" "$HOST:/opt/tyrants/www/TyrantsOfTheUnderdark.zip.new"
if [ "$CLIENT_ONLY" = false ]; then
  scp -i $KEY -q "$ROOT/server/tyrants.service" "$HOST:/etc/systemd/system/tyrants.service"
fi
scp -i $KEY -q "$ROOT/server/nginx-tyrants.conf" "$HOST:/etc/nginx/sites-available/tyrants"

echo "== restart"
if [ "$CLIENT_ONLY" = true ]; then
  ssh -i $KEY $HOST bash -s <<'REMOTE_CLIENT'
set -e
cd /opt/tyrants
OLD_BUILD=$(cut -d' ' -f1 www/version.txt)
NEW_BUILD=$(cut -d' ' -f1 www/version.txt.new)
test "$OLD_BUILD" -le "$NEW_BUILD" || { echo "Refusing to replace a newer client" >&2; exit 1; }
test "$(sha256sum www/game.pck.new | cut -d' ' -f1)" = "$(cut -d' ' -f2 www/version.txt.new)"
PID_BEFORE=$(systemctl show tyrants -p MainPID --value)
cp -p www/game.pck www/game.pck.previous
cp -p www/version.txt www/version.txt.previous
cp -p www/TyrantsOfTheUnderdark.zip www/TyrantsOfTheUnderdark.zip.previous
mv www/game.pck.new www/game.pck
mv www/TyrantsOfTheUnderdark.zip.new www/TyrantsOfTheUnderdark.zip
mv www/version.txt.new www/version.txt
chown -R tyrants:tyrants /opt/tyrants/www
nginx -t -q && systemctl reload nginx
systemctl is-active tyrants
test "$(systemctl show tyrants -p MainPID --value)" = "$PID_BEFORE"
echo "Game server PID unchanged: $PID_BEFORE"
REMOTE_CLIENT
else
ssh -i $KEY $HOST bash -s <<'REMOTE_SERVER'
set -euo pipefail
cd /opt/tyrants
OLD_BUILD=$(cut -d' ' -f1 www/version.txt)
NEW_BUILD=$(cut -d' ' -f1 www/version.txt.new)
test "$OLD_BUILD" -lt "$NEW_BUILD" || { echo "Refusing to replace an equal or newer release" >&2; exit 1; }
python3 - <<'VERIFY_UPLOAD'
import hashlib,json
from pathlib import Path
report=json.loads(Path('release-checks/artifacts.json').read_text())
tests=json.loads(Path('release-checks/tests.json').read_text())
assert tests['passed'] and len(tests['suites'])==18 and all(row['passed'] for row in tests['suites'])
paths={
 'engine/build/tyrants_server.pck':'tyrants_server.pck.new',
 'engine/build/TyrantsOfTheUnderdark.pck':'www/game.pck.new',
 'engine/build/version.txt':'www/version.txt.new',
 'GAME online/TyrantsOfTheUnderdark.zip':'www/TyrantsOfTheUnderdark.zip.new',
 'engine/build/release_checks/tests.json':'release-checks/tests.json'}
for source,destination in paths.items():
    with open(destination,'rb') as stream:actual=hashlib.file_digest(stream,'sha256').hexdigest()
    assert actual==report['files'][source],destination
print('Uploaded artifacts match the fully tested build',report['version'])
VERIFY_UPLOAD
ROLLBACK=".rollback-$NEW_BUILD"
mkdir "$ROLLBACK"
# Packs are immutable and replaced by rename. Hard links retain the old
# bytes for rollback without allocating another full set on the small VPS.
ln tyrants_server.pck "$ROLLBACK/tyrants_server.pck"
ln www/game.pck "$ROLLBACK/game.pck"
ln www/TyrantsOfTheUnderdark.zip "$ROLLBACK/TyrantsOfTheUnderdark.zip"
cp -p www/version.txt "$ROLLBACK/version.txt"
cp -p /etc/systemd/system/tyrants.service "$ROLLBACK/tyrants.service"
rollback_release() {
  echo 'Publication failed; restoring previous release' >&2
  if [ ! "$ROLLBACK/tyrants_server.pck" -ef tyrants_server.pck ]; then cp -p "$ROLLBACK/tyrants_server.pck" tyrants_server.pck; fi
  if [ ! "$ROLLBACK/game.pck" -ef www/game.pck ]; then cp -p "$ROLLBACK/game.pck" www/game.pck; fi
  cp -p "$ROLLBACK/version.txt" www/version.txt
  if [ ! "$ROLLBACK/TyrantsOfTheUnderdark.zip" -ef www/TyrantsOfTheUnderdark.zip ]; then cp -p "$ROLLBACK/TyrantsOfTheUnderdark.zip" www/TyrantsOfTheUnderdark.zip; fi
  cp -p "$ROLLBACK/tyrants.service" /etc/systemd/system/tyrants.service
  chown tyrants:tyrants tyrants_server.pck www/game.pck www/version.txt www/TyrantsOfTheUnderdark.zip
  systemctl daemon-reload
  systemctl restart tyrants
}
trap rollback_release ERR
systemctl stop tyrants
mv tyrants_server.pck.new tyrants_server.pck
chown -R tyrants:tyrants tyrants_server.pck release-checks
# Verify the actual installed Linux pack while the old service is stopped;
# never run two resource-heavy Godot processes concurrently on this VPS.
runuser -u tyrants -- env HOME=/opt/tyrants ./godot --headless --path /opt/tyrants --main-pack /opt/tyrants/tyrants_server.pck --script /opt/tyrants/release-checks/release-smoke.gd >release-checks/installed-smoke.log 2>&1
grep -q '^RELEASE SMOKE PASSED' release-checks/installed-smoke.log
if grep -q 'SCRIPT ERROR' release-checks/installed-smoke.log; then cat release-checks/installed-smoke.log; false; fi
runuser -u tyrants -- env HOME=/opt/tyrants ./godot --headless --path /opt/tyrants --main-pack /opt/tyrants/tyrants_server.pck --script /opt/tyrants/release-checks/fixed_bank_audit.gd >release-checks/installed-bank.log 2>&1
grep -q '^FIXED BANK FULL AUDIT boards=8 failures=0' release-checks/installed-bank.log
if grep -q 'SCRIPT ERROR' release-checks/installed-bank.log; then cat release-checks/installed-bank.log; false; fi
runuser -u tyrants -- env HOME=/opt/tyrants ./godot --headless --path /opt/tyrants --main-pack /opt/tyrants/tyrants_server.pck --script /opt/tyrants/release-checks/launcher-smoke.gd >release-checks/installed-launcher.log 2>&1
grep -q '^SERVER LAUNCHER PASSED' release-checks/installed-launcher.log
if grep -q 'SCRIPT ERROR' release-checks/installed-launcher.log; then cat release-checks/installed-launcher.log; false; fi
# Сначала игра, потом номер версии: клиент не должен увидеть новый номер
# раньше, чем появится файл.
mv www/game.pck.new www/game.pck
mv www/version.txt.new www/version.txt
mv www/TyrantsOfTheUnderdark.zip.new www/TyrantsOfTheUnderdark.zip
chown -R tyrants:tyrants /opt/tyrants
ufw allow 7780/udp >/dev/null
ufw allow 80/tcp >/dev/null
nginx -t -q && systemctl reload nginx
systemctl daemon-reload
systemctl enable tyrants >/dev/null 2>&1
STARTED_AT=$(date +%s)
systemctl start tyrants
for attempt in $(seq 1 30); do
  journalctl -u tyrants --since "@$STARTED_AT" --no-pager -o cat >release-checks/service-startup.log
  if grep -q '^Tyrants server: reusable bank 4 two-player / 4 four-player boards; generation disabled' release-checks/service-startup.log; then break; fi
  sleep 1
done
systemctl is-active tyrants
grep -q '^Tyrants server: reusable bank 4 two-player / 4 four-player boards; generation disabled' release-checks/service-startup.log
if grep -q -E '^SCRIPT ERROR|^ERROR:' release-checks/service-startup.log; then cat release-checks/service-startup.log; false; fi
trap - ERR
grep '^RELEASE SMOKE PASSED' release-checks/installed-smoke.log
grep '^FIXED BANK FULL AUDIT' release-checks/installed-bank.log
grep '^SERVER LAUNCHER PASSED' release-checks/installed-launcher.log
journalctl -u tyrants -n 5 --no-pager -o cat
REMOTE_SERVER
fi

# Тот же архив — на GitHub (постоянная ссылка, см. server/github-release.sh).
if command -v gh >/dev/null 2>&1 && gh auth status >/dev/null 2>&1; then
  echo "== GitHub"
  bash "$ROOT/server/github-release.sh"
else
  echo "== GitHub: skipped (no gh or not logged in: gh auth login)"
fi
