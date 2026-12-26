# Backup-1 — encrypted progress backups and isolated restore checks

This changes VPS infrastructure only. It does not rebuild the game, repack the
ZIP, reset progress, or restart the game/account services. Sensitive archives,
private keys, OAuth tokens and the owner's Drive folder ID are never committed.

## Snapshot and restore contract

`backup.py` uses SQLite's online backup API, including committed WAL data, to
produce standalone account and world-chat databases. World-chat snapshots include
all archived world/private messages and unread counters, and are checked with
SQLite integrity validation. It captures the persistent Godot books,
saved-game journals, replay files, pending reward outbox, account service source,
catalog, pinned TLS identity, service configuration and signed build metadata.
Logs, bug-report images, generated boards and full PCK/exe assets are excluded.

Godot files and the reward outbox are checked before/after the DB snapshot.
Changes or partially written JSON cause a retry. If no stable window is found,
the job fails and retains all prior successful archives. Running services are
never stopped, SIGSTOP'ed or asked to accept writes from the backup job.

Every archive is encrypted using official `age` with two recipients: the
owner's new recovery key and a separate server verification key. Owner key
generation occurs on the owner's PC; only its public recipient reaches VPS.
Use the same age release on Windows/Linux for key-format interoperability.
The private owner key stays under the ignored `Codex outputs/backup_recovery/`
directory with a restricted Windows ACL. Keep a second copy of this key in a
password manager or another safe place, separate from the backup Drive folder.

Each job decrypts its archive **on VPS**, extracts into a private disposable
sandbox, checks all file hashes, SQLite integrity/foreign keys, account identity
links, balances/inventory, and record counts. A lightweight isolated Godot process
opens the restored native compressed replay files and JSON/ConfigFile saves.
It loads no game UI/autoloads and opens no network game port. Verified source
copies are checked again for accidental modifications; temporary plaintext is
removed after the job. No actual account database is downloaded to the PC.

## Schedule and retention

`tyrants-backup.timer` runs every six hours at 00:15, 06:15, 12:15 and 18:15 UTC,
plus up to five minutes of random delay; missed runs execute after boot. This
does not depend on Codex or the owner's PC being online. Failed jobs retry after
ten minutes, with a ten-minute execution limit and a 256 MiB memory limit.

Retention keeps 12 recent snapshots, one per day for 14 days and one per week
for four weeks. Local archives have a 256 MiB budget, retaining at least the two
newest snapshots. Free-space and source-size guards refuse new work before disk
exhaustion. Rotation touches only this job's strict archive filename pattern.
Existing manual/release backups are not deleted. Logs and `health.json` are
bounded/latest-status reports; they contain counts and dates, not player secrets.

## Google Drive

The owner supplies a Drive folder privately in
`server/backups/private/drive-folder.txt`. `drive_auth.py` performs one-time
rclone OAuth. Access/refresh tokens remain root-only in
`/etc/tyrants-backup/rclone.conf`; they are not printed to chat, terminal logs,
Git or browser JavaScript. rclone requires its standard Drive OAuth scope to
access an existing folder. The owner personally signs in and approves Google
consent. All actual operations are confined to the configured root folder and
the new child `tyrants-progress-v1`; existing sharing settings are unchanged.

Only encrypted `.tar.gz.age` files are uploaded. Each uploaded object is read
back **to VPS**, hashed, decrypted and restore-tested before offsite success is
reported. Cloud rotation lists only that child and only removes old archives
with this job's exact name pattern; rclone's Drive trash behavior is retained.
Other folder contents are not modified. A failed upload still leaves the new
verified local backup, rotates local space safely and reports a failed job.

The temporary SSH callback tunnel binds `127.0.0.1:53682` on the owner's PC,
forwards only to the same loopback port on VPS, disables agent forwarding and
expires after 15 minutes. It is needed for first authorization only. It carries
no database files. OAuth refresh afterwards runs directly on VPS.

## Operator commands (Windows, cmd.exe)

1. `node server/backups/owner-key.cjs` creates the new owner recovery identity
   using the official age Windows release, checks its published asset digest
   where supplied, and verifies a synthetic encrypt/decrypt round-trip. It also
   obtains the matching Linux release. Existing owner keys are never replaced.
2. `node server/backup-admin.cjs prepare` uploads code/tools and runs isolated
   synthetic tests on VPS. `refresh` updates code/tests without reinstalling tools.
3. `node server/backup-admin.cjs install` preserves existing keys, installs the
   private configuration and starts the first backup. `status` prints health.
4. `node server/backup-admin.cjs enable` enables the timer only after a successful
   first restore check. Local copies work before Google is authorized; status
   explicitly says offsite verification is false until Drive is connected.
5. `node server/backup-admin.cjs authorize` starts the time-limited OAuth broker.
   `auth-status` shows only the state and local browser URL. Run
   `node server/backups/tunnel.cjs`, open that URL in the owner's browser and
   hand over Google sign-in/consent to the owner. Never copy a token into chat.
6. After consent, `node server/backup-admin.cjs run` starts an immediate job;
   `status` must show `drive_verified: true`. Stop the temporary tunnel.

The first successful snapshot/restore must be verified before enabling the
timer. A Drive folder link by itself does not grant background OAuth access.
Do not claim offsite protection until upload, read-back and restore all pass.

## Disaster recovery

Obtain an encrypted archive from the specified Drive child folder. Decrypt it
with `age -d -i <owner-recovery-key> -o <private-output.tar.gz> <archive.age>`
in a private location. Keep the key and plaintext out of public/shared folders.
Use `verify_tar()` to extract/verify to a NEW sandbox, not over production.
Review its manifest and identify the compatible game build from `runtime/version.txt`.

Restore production only during an explicit recovery operation: stop both game
and account services, retain the current data for rollback, and restore the
account DB, persistent Godot files and pending reward outbox from the SAME
verified snapshot. Remove stale WAL/SHM only with both services stopped and
after preserving the old DB; never mix a restored DB with a newer WAL. Revoke
sessions/tickets in the RESTORED copy before starting it, so old sessions are
not reactivated. The account service regenerates its bridge from that DB.
Preserve legacy keys/match-operation IDs; they prevent duplicate rewards/debits.
Restore the pinned TLS identity or deployed clients cannot authenticate HTTPS.

The game binary/assets are not in these small archives. Use the compatible
published game build or the owner's local exported PCK. After loss of VPS,
generate a new server verification key, retain the owner's public recipient,
reconnect Drive and run a complete restore check before re-enabling schedules.

Tests: `python3 -m unittest -v test_backup` in the staged backup code on Linux,
with age/age-keygen on PATH. It checks WAL restoration, progress preservation,
partial/concurrent game writes, pending rewards, encryption with both recovery
keys, tampering, traversal/symlinks, size limits and retention safety.
