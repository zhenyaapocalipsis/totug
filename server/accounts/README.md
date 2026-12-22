# Accounts-1 — login and progress-preserving account link

Accounts-2 now owns all collection changes and rewards on the server. See
`ECONOMY.md` for the one-time preserved-progress migration and current API.
The historical description below documents the first transition to accounts.

This stage adds registration, login/logout, automatic cloud profile snapshots,
and HTTPS tickets for the existing Godot game server. Passwords never enter
ENet. Node 24 LTS, built-in `crypto.scrypt` (N=32768, r=8, p=1), and SQLite
provide the service without npm dependencies. SQLite is sufficient for this
single-VPS stage; PostgreSQL can replace the storage later without changing
player identities. Existing ratings/friends/replays are not rewritten.

## Migration contract

- Register **on the PC containing the player's current progress**. Ownership
  is proven by the existing secret key, never by knowing a nickname.
- The account retains that exact key internally. Its SHA-256 rating ID,
  server ratings, friends, records, histories and saved-room claims stay intact.
- Before registration the complete local file is copied once to
  `profile.cfg.before_accounts` (or the selected legacy profile's equivalent).
  The original remains untouched. Each account gets a separate cache under
  `user://accounts/<uuid>/`; the cloud stores the complete ConfigFile snapshot.
- Unregistered players continue using their existing profiles. Once linked,
  the old key alone no longer grants game access: a valid account ticket is
  required. Tickets bind to one ENet connection and must first be redeemed
  within 60 seconds. Sessions last 12 hours, are memory-only on the client,
  and a new login revokes the previous session and tickets.
- Profile updates use revision checks and atomic SQLite transactions. Lost
  replies can safely retry the same snapshot. The original migration snapshot
  and 20 recent cloud versions are retained. Unsynced local changes are never
  overwritten automatically. A conflict keeps local and remote copies and
  blocks import; resolve explicitly with the owner before resuming sync.
- This stage syncs the **existing client-managed economy**. Server-side box
  rolls, crafting, reward accounting and ownership checks are Accounts-2.
  Historical local dust/collection cannot be independently audited retrospectively.
- Replays already on the server remain there; local replay movie files are
  not uploaded as part of the ConfigFile snapshot. Existing protocols 49/50
  remain readable. Network protocol is 51, requiring a full server/client release.
- No bulk registration, deletion, reset or rewrite of existing player data.
  Players who have lost their old key need owner-assisted recovery; a nickname
  is not sufficient. Password recovery/email verification is a later stage.

## Tests

`node server/accounts/test.cjs` runs the service tests, generates an ephemeral
test certificate, and drives the real Godot client over pinned HTTPS. It checks
linking, exact profile preservation, a second PC, collection sync, conflicts,
ticket binding/revocation, original rating identity in actual ENet, database
restart, duplicate links, incorrect passwords, and stale profile revisions.
All data/certificates are temporary and removed after the process exits.

`server\accounts\check-godot.cmd res://tests/run_tests.gd` and the same command
with `res://tests/net_loopback.gd` give the existing suites isolated, normalized
APPDATA paths inside `engine/test_appdata`. No real player profile is used.

## Deployment over IP (no domain required)

Keep `account_config.gd` disabled until the private service, HTTPS certificate
and game bridge are installed. Never send account passwords over plain HTTP.
The account listener is loopback-only; nginx is its only public entry point.

1. Make a consistent backup of **the entire existing Godot user-data directory**
   on the VPS, including ratings, names, friends, profiles, records, games and
   saves. Keep a second copy off the VPS. Retain the current PCK for rollback.
   Take the backup during the planned game-server stop so JSON files agree.
2. Ensure Node 24 LTS at `/opt/tyrants/accounts/node/bin/node`
   (`require('node:sqlite')` must work). This app-specific runtime does not
   replace system packages. Only one password KDF runs at a time to bound RAM.
   Copy `service.cjs` to `/opt/tyrants/accounts/service.cjs` as root-owned code.
   Run `prepare-ip-tls.sh` on the VPS as root. It creates private storage and
   the TLS identity without replacing existing keys or restarting the game.
3. Retrieve **only** `/opt/tyrants/accounts/tls/server.crt` using the already
   trusted SSH connection. Run
   `node server/accounts/configure-client.cjs <public-certificate-path>`.
   This pins the certificate in the signed game package, avoiding a domain
   purchase and the platform root certificate store. Private keys never leave VPS.
4. Install `tyrants-accounts.service` in `/etc/systemd/system/` and start it.
   Confirm it listens only on `127.0.0.1:7790`, creates `accounts.sqlite` and
   `game-bridge.json`, and both are readable by `tyrants` only. Install
   `nginx-accounts.conf` as `/etc/nginx/conf.d/tyrants-accounts.conf`, run
   `nginx -t`, reload nginx, and allow TCP 4433. Test HTTPS using the pinned cert.
5. Install `game-accounts.conf` as
   `/etc/systemd/system/tyrants.service.d/accounts.conf`. This separate drop-in
   survives the normal game deploy script. A configured missing/malformed bridge
   refuses protected access instead of treating accounts as guests.
6. Build and validate a **full** server/client release, then publish the tested
   artifacts together. This stage requires a planned game restart. Do not use
   `--client-only`. Before advertising the release, verify actual registration,
   login and matching on the VPS, then login with a separate test PC/profile.
   Use synthetic accounts for smoke tests, never a real player's secret key.

The account data and TLS directories are **outside `/opt/tyrants/www`**. Existing
HTTP update hosting is unchanged; credentials use only the separate HTTPS port.
Do not regenerate the pinned identity during normal deployments. Renew it by
distributing a client that trusts the new public certificate before switching
the server certificate. Monitor its expiry; never disable TLS validation.

## Backups and rollback

Back up SQLite through its online backup API (or stop the account service first
and copy its database plus WAL/SHM together), the TLS identity, and the original
game user-data. Store encrypted backups off the VPS and rehearse restoration.
Copying only a live `accounts.sqlite` can miss recent progress in its WAL.

After the first real account is linked, never roll the game back to a build
that ignores the bridge. That would restore legacy-key-only access. Keep the
account-aware game build and disable registration if maintenance is needed.
Do not remove the bridge drop-in or restore an older account DB over newer
profiles without reconciling changes. The migration snapshot is a recovery
source, not permission to reset someone's later progress.
