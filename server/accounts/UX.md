# Accounts-3 — authentication inside Profile and remembered Windows login

Historical presentation: superseded by [Accounts-4 flow](FLOW.md).

The main menu has a single Profile destination. Its account header offers
separate sign-in and registration forms; existing local account caches offer
sign-in only. Registration explains that the current progress is retained.
Signing in/out rebuilds the menu and presence connection for the selected
identity. A restored session refreshes an open menu without interrupting play.
Passwords are masked and cleared after submission, cancellation or mode change.
English and Russian use the existing language setting, including service errors.

Manual Sync now is removed. Profile updates, collection commands and lost-reply
journals retain the existing automatic background synchronization. The header
shows saved, pending, reconnecting or sign-in-required status. Network failures
retain the local profile and retry remembered authentication every 15 seconds.
Conflicting profile revisions still retain both copies rather than overwrite
unsynced changes.

Remember me defaults on for Windows. The password is never persisted. A session
is protected with Windows DPAPI CurrentUser through the built-in Windows
PowerShell/.NET implementation; input travels over stdin, not command arguments,
environment variables, logs or plaintext temporary files. The protected payload
binds the session to its account, HTTPS origin and pinned certificate. Other
platforms do not persist a bearer token until a native credential store exists.

Remembered sessions expire after 30 days of inactivity; active use extends their
expiry. Ordinary sessions retain the previous 12-hour limit. The database adds
one defaulted sessions.remember column; account identities, profile history,
inventory, ratings and pending rewards are unchanged. Only a token digest is
stored on the server. GET /v1/me validates a remembered token and returns the
current authoritative profile. A new login or explicit logout still revokes the
old session and game tickets. Logout removes the local remembered session;
an unauthorized response also removes it. No authentication requirement or TLS
verification is bypassed.

Validation uses synthetic profiles and isolated APPDATA directories:

- `node server/accounts/test.cjs`: service expiry, renewal, restart/revocation,
  actual pinned-HTTPS Godot client recreation with DPAPI, original progress,
  second PC, authoritative collection and network rewards.
- `node server/accounts/economy-test.cjs`: existing economy regression checks.
- `server/accounts/check-godot.cmd res://tests/accounts_ui.gd`: profile integration,
  separate forms, Russian errors, preserved typed input and cleared passwords.
  Without --headless it captures Profile, sign-in, registration and signed-in UI.
- Existing core, network and profile-localization suites remain required.

Deployment changes only the account service and reviewed script/catalog package
entries. Keep encrypted server-local backups and the previous service code.
No complete distribution ZIP, graphics export or account database export is needed.

Published build 1797966539 uses a 688,393-byte delta from the prior client.
The public updater reconstruction/signatures and real HTTPS remembered login
passed. All five pre-existing account snapshots were unchanged. The game PID
remained 621572. A new encrypted server-local backup was restored successfully.
Release evidence is in `../releases/2026-12-23-accounts-3.json`.
