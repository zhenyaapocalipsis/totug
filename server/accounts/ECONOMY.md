# Accounts-2 — authoritative collection and economy

Network protocol 52 retains replay compatibility with protocols 49–51. The
account API requires `X-Tyrants-Economy: 2`; older clients must update before
they can use account endpoints. This prevents continued local spending by a
previous client once its account collection has moved to server authority.

## Progress migration

The first successful sign-in/registration creates `economies` exactly once,
under the original legacy rating ID. Dust, boxes, owned cosmetics, selected
shader/arts and prior retired-art refunds are imported. Existing retired shader
ownership is retained, and retired-art refunds are applied once. Unknown or
unreadable inventory fails migration with its original snapshot retained.

An existing Accounts-1 client cache can supply more recent unsynced progress
at this one-time transition only if its profile revision matches the server's
saved revision and its existing key proves the same identity. A later sign-in
cannot re-import or mint items. `economy_migrations` retains the exact original
snapshot permanently; the existing first profile snapshot/history is unchanged.
Each PC also retains `profile.cfg.before_accounts`, and account caches get
`profile.cfg.before_economy` before replacing a legacy collection.

After import, PUT `/v1/profile` strips all client-supplied collection fields.
Responses reconstruct the collection from SQLite; non-collection profile
fields retain the existing revision/conflict behavior. Collection revisions
are independent of editable profile revisions so reward delivery cannot reset
an emblem or cause conflicting non-economy edits to be silently discarded.

## Commands

- GET `/v2/collection` reads the authenticated player's server collection.
- POST `/v2/economy` accepts `open`, `purchase`, `shader` and `art` commands.
  The server chooses all rolls, prices, balances and ownership checks. Clients
  cannot choose the reward, cost, balance or recipient.
- Every command has a random 32-hex operation ID. The client writes it to
  `economy-pending.json` before sending. A retry or restart resends the same
  command and ID; SQLite returns the original result, with current inventory.
  Reusing the ID for different parameters is rejected. This includes failed
  purchases, which never become successful unexpectedly on retry.
- Results and debit/credit commit together in one immediate transaction.
  Operation records are retained to preserve exactly-once semantics across
  long client outages. Box results are never re-rolled on a retry.
- Without a login, collection viewing remains available from local cache;
  economic mutations require sign-in. Ordinary offline game play remains.

## Match rewards

The dedicated game process writes a private durable `reward-outbox/<match>.json`
event before deleting a completed-match journal. The match ID is saved with
the game and survives restarts; writing failure retains the final game journal
for retry. The event lists legacy IDs and places, derived on the game server.
The HTTPS service consumes events every second, recording `(match, recipient)`
uniquely and applying the reward in the same SQLite transaction. Re-delivery
after a crash/restart does not issue another reward. Client `_rating` packets
only trigger a refresh; they cannot award inventory.

Rewards for unregistered players remain pending under their legacy IDs and
are applied when they link an account. Disconnected players receive their
rewards without a client acknowledgment. Only matched games qualify; the
existing abandonment rule gives no reward. Team winners each receive a box,
and both losing teammates receive second-place dust. Game-server profiles
read equipped cosmetics from the private bridge, overriding unowned claims.

`catalog.json` is generated from maintained Godot constants by
`res://tools/export_economy_catalog.gd`. Update and test it when changing art
availability, prices, probabilities or rewards. No npm dependencies were added.

## Deployment and restoration

Back up the whole account directory with the account service stopped (or use
SQLite's online backup API), including WAL/SHM and the private reward outbox.
Also back up the complete Godot data directory with the game service stopped.
Keep an off-VPS backup. The migration is additive; no rating/friend/history
records are reset or renamed. Do not copy an old inventory snapshot over an
already migrated economy or roll back to a game that awards local inventory.

Stop both services during the protocol/service cutover, deploy `service.cjs`,
`economy.cjs`, `profile-codec.cjs` and `catalog.json` together, then start the
account-aware game and service. Preserve the existing HTTPS identity and DB.
Validate the new PCK and synthetic public transactions before advertising the
client version. Reuse the targeted release pipeline; no graphics export or ZIP
rebuild is required for this stage. Old clients are asked to update.
The HTTPS proxy must route **both `/v1/` and `/v2/`**; `prepare-economy.cjs`
installs and verifies the updated nginx configuration during the cutover.
`update-account-proxy.cjs` can validate/reload that proxy independently without
changing any account data. Exporting the full private account DB to another
machine requires specific user authorization; server-local backup is separate.

Tests: `node server/accounts/economy-test.cjs` covers migration, refunds,
server-side balances, operation replay/concurrent retries, unknown items,
unowned cosmetics, client profile tampering, durable rewards and DB restart.
`node server/accounts/test.cjs` drives the real pinned-HTTPS Godot client,
including a second PC, a lost-reply journal and real ENet cosmetic/reward
delivery. Run existing core/network suites as well.
