# Persistent private messages

Private messages and unread counters use the existing private chat SQLite file
(data/world-chat.sqlite), in private_messages and private_unread tables. World
chat reads only its own messages table. No private-message HTTP route is exposed
to clients; the game resolves the authenticated sender and checks friendship.

New sends commit both the message and the recipient's unread count in one FULL
WAL transaction before acknowledgement. Internal retries share a request ID and
do not duplicate messages or unread counts. Opening a conversation durably
clears only that reader's counter. The archive is never automatically pruned;
the current friends UI continues to display its latest 50 messages.

Enable only after importing the existing JSON while the game is stopped:

~~~sh
/opt/tyrants/accounts/node/bin/node accounts/import-private-chat.cjs \
  /opt/tyrants/accounts/data '/private/path/ratings_friends.json'
~~~

The importer preserves the order, text and timestamps of every available
legacy message, including identical messages, and imports unread counts as-is.
It runs atomically. Repeating the same import does not reset subsequently read
counters; a changed source is rejected. Existing private history cannot be
silently replaced. The storage API refuses writes until migration is recorded.

The game needs this service environment, alongside its world-chat settings:

~~~ini
Environment=TYRANTS_PRIVATE_CHAT_STORAGE_URL=http://127.0.0.1:7790/internal/private-chat
~~~

The existing TYRANTS_CHAT_STORAGE_KEY_FILE authenticates direct loopback
requests. The key stays on the server. Install private-chat.cjs and
import-private-chat.cjs beside the account backend's service.cjs. Existing
accounts, sessions, friendships and profiles retain their identities.

After confirming the import, the game keeps only links/people metadata in
ratings_friends.json. SQLite owns all private messages and unread state. Keep
a protected original JSON backup for rollback; messages already pruned before
migration are absent from this source. With no private storage URL, isolated
local/test servers retain the original JSON implementation.

Private tables are included automatically in the shared daily SQLite snapshots
and encrypted scheduled progress backups. Restore validation checks message
and unread counts, including committed WAL data. A failed save keeps the
client draft and reports a storage error rather than confirming delivery.

Checks: private-chat-test.cjs, private-chat-godot-test.cjs, the latter with
--network for the complete loopback flow, and the Linux backup restore suite.
