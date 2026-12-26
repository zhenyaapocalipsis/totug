# Game server (VPS)

- Accounts-1 implementation and migration/deployment procedure: `server/accounts/README.md`.
  The new client/server protocol is 51; existing replay protocols 49/50 remain
  readable. Account login stays disabled until the HTTPS service and pinned
  public certificate are installed. Registration links the existing player key
  and backs up the whole local profile; it does not reset server progress.

- Export dependency note: runtime card rendering uses `res://tools/pixel_cards.gd`; do not exclude the whole `tools/` directory. `Board Source Provenance` is an enabled export plugin that adds the genuine `board_frame_router.gd` source beside its normal compiled remap. This preserves the existing source-checksum assertion on the VPS's editor-capable Godot binary without substituting a digest or changing geometry rules.
- `deploy.sh` tests the actual packaged runtime before publication (`release-smoke.gd`): both ready starter boards, their full geometry audit, cold constructor calls, timer constants and server reserve. Checks use ordinary conditions, so they also run on release engines where GDScript assertions are disabled. Script errors or a missing success marker stop publication.

- Host: `129.101.123.70` (Ubuntu 24.04), SSH as root with key `~/.ssh/tyrants_vps` (no password login needed).
- Game: `/opt/tyrants/godot` (official Godot 4.7.2 Linux build) + `/opt/tyrants/tyrants_server.pck`, run as user `tyrants`.
- Service: `tyrants` (systemd, file `server/tyrants.service`), restarts itself and starts on boot. UDP port 7780 open in ufw.
- Update after any network/rules change: `bash server/deploy.sh` (Git Bash). Bump `NetSession.PROTOCOL` when old clients must not join.
- UI/updater-only release: `bash server/deploy.sh --client-only`. Publishes the client and download ZIP without replacing the server pack or restarting rooms. Do not use for rules/network changes. The updater downloads on a worker thread with a 1 MiB buffer, independent of the client's FPS, and shows MiB/s. Existing clients acquire this fix through one final update using the old downloader.
- Local updater speed regression: `node engine/godot/tests/updater_download_test.cjs` (optional second argument: Godot console executable). Downloads and verifies a 4 MiB fixture at 10 FPS using both old defaults and the current updater; no internet required.
- **Binary patches (Stage Upd-2):** deploy requires Node.js on the build PC. Before export, `update_patches.cjs archive` preserves the exact previous signed PCK in `engine/build/releases/<build>/`. After export, `generate` produces direct deltas from up to five retained versions in `engine/build/patches/<new-build>/`. Content-defined blocks reuse unchanged bytes even when offsets move. Patches larger than 90% of the full package are omitted. Do not delete release history if you want those clients to receive small patches.
- Prepare without publishing: `bash server/deploy.sh --client-only --build-only`. Verify the real delta with `Godot --headless --path engine/godot --script res://tests/patch_release.gd -- <absolute-build-dir> <absolute-archived-base.pck>`, then publish the exact prepared artifacts with `bash server/deploy.sh --client-only --publish-only`. This validates signatures/hashes, retains `.previous` rollback files on the VPS and checks that the game server PID stays unchanged. Full deployment remains `bash server/deploy.sh` for rules/network changes.
- `version.txt` keeps its original first three fields and appends `<index-sha256> <index-signature>`. The immutable `patches/<build>/index.json` lists base hashes, patch hashes/sizes, target hash/size and build. The client verifies both RSA signatures, the index, patch and reconstructed package. A failed or unavailable patch falls back to the full package once; interrupted patch transfers retry once, and a 30-second transfer stall stops indefinite waiting. The original PCK remains intact until the verified replacement is ready. No patch chain or extra software on player PCs is required. A client predating Upd-2 needs one full migration download.
- Patch integration tests: `node engine/godot/tests/updater_patches_test.cjs`. Uses a local HTTP server, temporary RSA keys and real Godot clients to check small patches, skipped versions, reparenting, interruption/stall handling, signatures, damaged deltas and full fallback. Temporary fixtures never touch the owner's keys or game files.
- Logs: `ssh -i ~/.ssh/tyrants_vps root@129.101.123.70 journalctl -u tyrants -f`
- Ratings (Elo of online games): `/opt/tyrants/.local/share/godot/app_userdata/Tyrants of the Underdark/ratings.json` (appears after the first rated game). `deploy.sh` only replaces the .pck, so ratings survive updates; back the file up now and then.
- Bug reports (Stage Bug-1, the BUG REPORT button): one folder per report in `.../app_userdata/Tyrants of the Underdark/bug_reports/` (report.txt, screen.jpg, log.txt, game.replay; the newest 300 are kept). `bash server/fetch-bugs.sh` downloads them to `Claude outputs/bug_reports/`.
- Auto-update: nginx (config `server/nginx-tyrants.conf`) serves `/opt/tyrants/www` at `http://129.101.123.70/tyrants/` — `game.pck` and `version.txt` ("<build> <sha256> <signature>") plus `TyrantsOfTheUnderdark.zip` (download link for new players: http://129.101.123.70/tyrants/TyrantsOfTheUnderdark.zip). `deploy.sh` stamps the build number (`engine/godot/build_info.gd`, not in git), uploads the new game and refreshes `GAME online/`. Clients: `scenes/updater.gd`.
- GitHub download (2026-10-24): the same zip is a release asset, permanent link https://github.com/zhenyaapocalipsis/totug/releases/download/client/TyrantsOfTheUnderdark.zip (release tag `client`, the asset is replaced each time). `bash server/github-release.sh` uploads it; `deploy.sh` runs it at the end when GitHub CLI (`gh`) is installed and logged in (`gh auth login`, once).
- Update signing key (Stage Sec-1): clients install an update only if `version.txt` carries a valid RSA signature of "<build> <sha256>" (`scenes/update_sign.gd`). The private key is `~/.ssh/tyrants_update.key` on the owner's PC only — never in git, keep a backup copy (USB stick). If it is lost, installed games can no longer be updated (players re-download the zip). The public half is `engine/godot/scenes/update_key.gd`. Create once: `"C:\godot\Godot_v4.7.2-stable_win64_console.exe" --headless --path engine/godot --script res://tools/sign_update.gd -- --genkey` (refuses to overwrite an existing key). `deploy.sh` signs automatically and stops if the key is missing.
# Online menu, casual games and world chat (protocol 57)

PLAY > ONLINE has world chat and population counts on the left, and player
count, match type and half-deck preferences on the right. Ranked and casual
matchmaking use separate queues. Casual games have no turn/decision timer,
half-deck exclusions or card-ban phase, and do not change ratings, rated game
counts, rated wins or world records. The match type survives reconnects and
server save/restore. Existing matchmaking rewards still apply.

World chat shares the authenticated menu presence connection. Production stores
the complete archive in a separate private SQLite database, commits each message
before broadcasting it, and reloads the latest 100 after server restarts. Clients
automatically load older pages when scrolling upward, preserving the visible
message position without deleting archived messages. It accepts up to 300
characters per message and limits sends to one per 1.5 seconds per connection.
See [persistent world-chat setup and backups](accounts/WORLD_CHAT.md). Without
configured storage, isolated development/test servers use an in-memory cache.
Names come from the server's player profile. Message bodies are displayed as
literal text. Recent messages and their translations are reused on reopening
the menu, and changing the client language rerenders the history immediately.

To enable automatic translation, configure the **game server** environment:

```ini
TYRANTS_CHAT_TRANSLATE_URL=https://your-translation-host/translate
TYRANTS_CHAT_TRANSLATE_KEY=your-api-key-if-required
```

The endpoint follows [LibreTranslate's translate API](https://docs.libretranslate.com/guides/api_usage/):
JSON POST with `q`, `source: "auto"`, `target: "en"` or `"ru"`, `format: "text"`,
and optional `api_key`; response `{ "translatedText": "..." }`. A self-hosted
instance on loopback is supported. Only message bodies are sent for translation;
player names, account keys and game data are omitted. Credentials stay on the
game server and are never included in client RPCs.

No external translation endpoint is enabled by default. Without configuration,
the client shows messages in each sender's original language. The owner chose
to keep chat without automatic translation for now (2026-12-25); leave the URL
unset for this setup. Failed, malformed or timed-out translations retain the original
message. Requests run sequentially outside the game loop, with a five-second
timeout per language and a bounded queue of 32 messages. A saturated queue keeps
new messages in their original language.

Checks: `res://tests/online_menu.gd` (both layouts, localized chat and selection),
`res://tests/online_network.gd` (real ENet casual queue, reconnect, chat and rating
isolation), and `node engine/godot/tests/online_translation_test.cjs` (loopback
translation success, HTTP failure and invalid response). In an environment that
disallows child process creation, run the fixture with `--serve`, then launch
`world_chat_translation.gd` and `online_network.gd` directly with
`TYRANTS_CHAT_TRANSLATE_URL=http://127.0.0.1:17796/translate` and
`TYRANTS_CHAT_TRANSLATE_KEY=local-fixture-key`. The fixture exits after eight
requests. Protocol 55 requires a matching client and server update. Saved games
and replays from protocol 54 remain compatible because the seeded game rules
have not changed.

# Reusable board bank

The owner-approved bank (2026-12-21) contains eight bundled boards:
one A1/A2/A3/A9 for two players and the same for four. The server and local
game use the same `data/board/fixed_bank/manifest.json` provider. Selection
is random with replacement, and completed games do not consume boards.
When this manifest is installed there is no background replenishment;
legacy reserve targets do not apply. See `tools/board/BANK.md` for the
inventory and validation.

Every build runs `node server/run-tests.cjs`: the complete core and network
suites, fixed-bank contracts/audit, actual local game startup, and both
updater integration suites. Failure or a script error prevents export and
publication. Logs and counts are replaced in `engine/build/release_checks`.
The actual dedicated-server launcher is tested as well, both on source and
on the installed Linux pack. The live service must announce the complete
4+4 bank without script errors before publication is accepted. Previously
saved drawings are retained even for games predating independent map seeds.
`--build-only` also supports the full server/client build; a subsequent
`--publish-only` publishes those exact tested artifacts without rebuilding.

Private correspondence is stored in separate SQLite tables with durable unread
counters; see [private-chat migration and backups](accounts/PRIVATE_CHAT.md).
