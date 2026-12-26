# Persistent world chat

World chat uses `world-chat.sqlite` in the private account data directory,
separate from `accounts.sqlite` and all downloadable game packages. Private
correspondence uses separate tables in this database; see [private chat](PRIVATE_CHAT.md). SQLite WAL
with synchronous FULL commits each message before the game broadcasts it. The
archive has no automatic message deletion. The game caches the latest 100;
older messages load automatically in pages when scrolling upward, through the
authenticated account API. Prepending a page preserves the current reading
position. New live messages retain already displayed history.

The existing Node account backend owns SQLite; no extra service or npm package
is needed. Install `world-chat.cjs` beside `service.cjs` before restarting the
account service. Preserve its data directory during all upgrades.

The game service needs this drop-in:

```ini
[Service]
Environment=TYRANTS_CHAT_STORAGE_URL=http://127.0.0.1:7790/internal/world-chat
Environment=TYRANTS_CHAT_STORAGE_KEY_FILE=/opt/tyrants/accounts/data/world-chat.key
```

The backend creates the shared key with private file permissions. Internal
routes require the key, direct loopback access and no proxy header. Existing
nginx routes do not forward `/internal/`. Clients never receive this key and
can only read history using their ordinary account session. Message authors
are still derived by the game server from authenticated profiles.

Failed writes leave the draft intact and do not broadcast an uncommitted
message. Repeated internal write attempts reuse the same request ID. A game
server restart reloads the committed history and continues SQLite message IDs.

`world-chat-backups/YYYY-MM-DD.sqlite` holds consistent daily snapshots. Seven
snapshots are retained; this does not remove any messages from the live archive.
Snapshots are also taken at backend startup and graceful shutdown. Include
the SQLite file and its WAL in ordinary off-host backups, or use SQLite's
online backup API. Never copy just a live main file while omitting its WAL.

Before the first rollout, capture the current server's available in-memory
messages without posting anything, then import that trusted capture while
the game is stopped. Messages lost before capture cannot be reconstructed.
Migration must preserve original IDs/timestamps and reject conflicting rows.

Checks: `node server/accounts/world-chat-test.cjs` and
`node server/accounts/world-chat-godot-test.cjs`, plus the existing account,
online-network and menu suites. All test databases/profiles are isolated.
