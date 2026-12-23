# Accounts-5 — minimal aligned forms and successful-creation quota

Startup sign-in and registration use one fixed 420 x 326 content area, matching
field, message and button columns. The game title is the only heading. Login has
Login, Password, Remember me, Sign in, Registration and Exit game. Registration
has Login, Password, Repeat password, Create account and Back; Back returns to
login. Game/account status and import/onboarding explanations are omitted here.
The Profile / Account page retains account identity, save status and sign-out.

A permanently reserved 40-pixel message area below the fields accommodates
localized errors. It remains in the layout when empty. Short and long errors,
both modes and language changes are checked against the same outer/input/button
bounds. Exit remains available during restoration or a network request.

New credentials allow printable ASCII Latin letters, digits and symbols. Login
accepts 3–32 non-whitespace characters, passwords 12–128 characters (including
spaces). Existing passwords continue to authenticate without the new ASCII
registration restriction. Password hashing, session expiry and pinned HTTPS are
unchanged. Field labels are short; validation requirements appear only on errors.

The old register:<IP> counter counted failed requests and deployment probes as
well as successes. A production metadata check confirmed a saturated 5-attempt
daily counter. New register-success:<IP> counters count only committed account
creations, atomically in the registration transaction. Duplicate logins/identities,
invalid credentials and failed imports cannot consume the daily quota. Five
successful creations per IP per day remain allowed; excess creation gets a
specific localized message. The independent 20-attempt/15-minute authentication
limit and 240-request/minute limit remain unchanged. Versioned counter names stop
applying the old mixed-attempt counters; no credentials or player progress reset.

Tests cover failed-request accounting, quota saturation/reset, symbol-containing
credentials, existing Unicode-password login and unchanged login throttling,
actual HTTPS migration/autologin/economy, aligned minimal forms, reserved error
space and no button motion, core and network regressions. Production probes use
locally provisioned synthetic accounts, avoiding the owner's public registration
quota. No player database is exported to the PC.

`live-check-targeted.cjs` now requires `TYRANTS_LIVE_FIXTURE` (a private synthetic
fixture JSON with login/password/key/name) by default. Deliberately testing public
registration requires explicit `TYRANTS_LIVE_ALLOW_REGISTER=1`; routine deployment
checks no longer silently consume the owner's public registration quota.

Public game package history can be compacted with
`node server/compact-package-history.cjs OLD_BUILD ROLLBACK_DIRECTORY_BUILD`.
It uses the established updater delta format, preserves a hard-linked base,
checks every reconstructed byte against the signed original SHA-256 by streaming,
and only then replaces obsolete full public copies with lossless archive data.
Restoration instructions and receipts live under /opt/tyrants/package-history/.
This compaction touches no player/database backups and excludes active packages.

Published build 1798034710 uses a 562,589-byte current-client delta. Its real
package/UI tests, public symbol-containing login/password, remembered resume,
server collection and live game ticket passed, as did signed public updater
reconstruction. Seven pre-existing account snapshots were unchanged. Game PID
621572 remained active without restart; the account service alone was updated.
Release evidence: `../releases/2026-12-23-accounts-5.json`.
