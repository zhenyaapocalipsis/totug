# Accounts-4 — startup authentication and account-owned profiles

This document supersedes the Accounts-3 presentation described in UX.md.
Normal startup opens AuthenticationScreen before connecting menu presence.
Remembered sessions must finish server validation before opening the main menu.
Sign-in and registration are separate forms. A signed-in player's sidebar is
Profile / Statistics, Emblem, Chat, Collection, Account. Account shows identity,
save status and sign-out; authentication forms never appear over statistics.
Signing out closes presence and returns to the standalone authentication screen.
Developer --players CLI scenarios remain available for isolated game tests.

A genuinely unbound legacy profile is imported during registration. Only after
the server confirms its identity and the account cache/selection are saved does
the client write an import receipt and retire the unbound profile source and its
old .before_accounts copy. Their bytes are preserved under the proven account's
cache for recovery; pending offline progress is not discarded. An existing newer
account reconnect journal is never overwritten by an older legacy journal.
Failure/lost registration responses retain the source for retry or sign-in.
The server already enforces unique legacy identity ownership.

Import receipts and known account caches prevent offering that same profile for
another registration. A second account on the same PC receives a new identity
and an empty profile/collection. Account caches are never used as migration input.
Successful sign-in or remembered resume also retires a matching source left by
an older client. Unrelated legacy profiles are not removed.

New accounts without legacy progress register first, then choose a name and draw
an emblem. Their onboarding stage is part of their server profile: profile,
tutorial, complete. Profile creation and the tutorial choice are saved to the
server before continuing; retries keep the same account and progress. Existing
imported accounts do not repeat onboarding. Tutorial completion survives restart
and sign-in from another PC. Windows DPAPI remembered login remains unchanged.

Graphics, audio, language and key bindings already live in the independent client
GameSettings file, user://settings.cfg. They are never uploaded with a profile or
removed when retiring a legacy profile. state.cfg in an account cache contains
sync revision/hash metadata, not game settings. Local account cache retention was
explicitly approved by the owner for recovery after connectivity interruptions.

Validation: actual HTTPS account migration, source retirement after confirmation,
second-account isolation, remembered login, collection/reward tests; startup UI
gate (including an unvalidated cached token), onboarding destinations, account
sidebar, Russian forms; existing core, network and profile localization suites.
Only client scripts/catalogs change. Protocol 52 and the account service schema
are unchanged; deployment uses the signed delta pipeline without a game restart
or a full distribution ZIP rebuild.

Published build 1798032506 passed the real package/UI checks, public pinned-HTTPS
sign-in and remembered resume, server collection transactions, live game-ticket
acceptance, and signed public updater reconstruction. The current-client delta
is 646,789 bytes. Game PID 621572 and both running services were retained.
Release evidence: `../releases/2026-12-23-accounts-4.json`.
