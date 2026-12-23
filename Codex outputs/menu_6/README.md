# Menu-6: compact menu and complete favourite cards

The account page's wrapping labels used a zero-width rectangle during the menu's
initial hidden-page measurement. The measured height (1151 in the RU fixture)
was then retained by the shared panel. Giving labels an initial wrapping width
restores compact measurement without changing the authentication form geometry.

Favourite mini cards now shrink/centre horizontally within their caption box.
The wider Russian caption can no longer stretch a 58 x 84 face and trigger the
card renderer's deliberate wide-slot cropping mode. Card rendering, art, skins
and hover preview behavior are unchanged.

The shop reserves its actual 460-pixel settled content height up front. The menu
therefore remains 464 pixels high including its border when entering the shop,
refreshing inventory, switching art/shader categories or showing an empty list.
Width still follows the existing localized layout and player data.

Validation: 126 menu geometry checks across RU/EN and four frames after every
transition, 25 authentication UI checks and 24 profile-localization checks.
Vulkan-rendered screenshots are profile_ru.png, profile_en.png, shop_ru.png,
shop_en.png. All test profiles use isolated APPDATA directories.

Package-history compaction can reuse an existing immutable anchor:
`node server/compact-package-history.cjs OLD_BUILD ROLLBACK_BUILD ANCHOR_BUILD`.
Matching obsolete public server-package copies are included when present; active
packages and player/database backups are excluded. This retains exact restoration
while preventing full resource copies from accumulating with each UI release.

Published build 1798036771 from source 65719ea919: the signed public update was
downloaded and reconstructed successfully (601549-byte delta). The packaged menu
passed all 126 geometry checks and the public account smoke test passed. The full
ZIP and both service processes were left unchanged. Release evidence is recorded
in server/releases/2026-12-23-menu-6.json.
