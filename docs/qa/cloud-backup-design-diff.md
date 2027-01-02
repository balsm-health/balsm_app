# Cloud Backup: design vs app visual diff

Design source: claude.ai canvas artifact `101891dd-3027-43a1-928e-4105c4c1e25d`, page `project/Cloud Backup.html`
(board `backup-board.jsx`, screens `backup.jsx`, `storage.jsx`, shared rows `home-base-mc.jsx`).
Design renders: `docs/qa/evidence/cloud-backup/design-ref/` (Android board, `?lang=en|ar&phone=android`, light).
App captures: `docs/qa/evidence/cloud-backup/design-check/`.
Both folders are local only, not in git: the design canvas above is the reference.

The design is the source of truth for look, copy and motion. The repo is the source of truth for data and state.
**Sample data is not a difference:** names (Layla, `layla.sample@gmail.com`), sizes (1.6 GB, 412 MB...), dates
(Today 9:14 am, 29 Nov), device names (iPhone 15 (sample)), category counts (214 records...) and the sync state
of each category ("This device only" vs "Device + Google Drive") come from sample data. Only the *structure*
that shows them counts.

## Design tokens used below (from the design CSS)

| Token | Value |
|---|---|
| `--app-accent` / `--balsm-primary` (board) | `#8350DE` (hover / `-600` `#6A3DBB`, `-50` / `--balsm-primary-bg` `#EEE7FB`) |
| Section header (`SettingsSection`) | flex, gap 8, padding `18px 0 10px`, text `--fg2`, weight 700, `--pt-sm`; icon 16px, colour `--app-accent` (#8350DE) |
| Action row (`SettingsActionRow`) | gap 14, padding `14px 16px`, divider `1px --balsm-ink-100`; icon tile 38×38, radius `--radius-md`, bg `--balsm-ink-50` (danger `#FBEBE7`), icon 18px `--fg2` (danger `--balsm-danger`); title 600 `--pt-md` `--fg1`; desc `--pt-xs` `--fg3`, margin-top 2; chevron 18px `--fg3` (`chevron-left` in ar) |
| `.b-badge` | inline-flex, radius pill, padding `3px 10px`, 12px / 600, line-height 1.4, no background unless a tone class is added |
| `.b-badge--info` | bg `--petal-blue-50`, text `#08407a` |
| `.success-mark` | 64×64 **circle**, bg `--petal-mint-50`, colour `--petal-mint-600`, check drawn with stroke 2.6 + ring pulse (`smDraw .38s`, `smRing .9s`) |
| Buttons | primary filled `#8350DE`, white text; Cancel / text buttons `#8350DE`; danger filled `--balsm-danger` |
| Brand marks | Google Drive = multicolour Drive triangle (`brand-gdrive` SVG, `base.jsx`); Balsm Cloud = Balsm petal mark `assets/icon.svg` on aqua tile |
| Fonts | headings Montserrat (Cairo in ar), body IBM Plex Sans (IBM Plex Sans Arabic in ar), sizes MB/GB in IBM Plex Mono |

## Cross-cutting (applies to every screen)

- [x] D1 all: section header icon colour — design: `--app-accent` #8350DE, 16px / app: `AppColors.textTertiary` grey — file: modules/account/lib/src/presentation/widgets/backup_ui.dart:81 — **fixed: header icon uses the app accent; the backup host's nested app now publishes `AccentScope` (it fell back to blue)**
- [x] D2 all: section header icons are Material icons, design uses Lucide — design: `upload-cloud`/`cloud`/`smartphone`/`refresh-cw`/`rotate-ccw`(Restore)/`calendar-clock`/`key-round`/`hard-drive`/`triangle-alert` / app: `Icons.cloud_upload_outlined`, `Icons.cloud_outlined`, `Icons.settings_backup_restore`, `Icons.event_repeat_outlined`, `Icons.key_outlined`, `Icons.warning_amber_rounded`, `Icons.sync` — file: modules/account/lib/src/presentation/screens/backup_settings_screen.dart:118,162,235; backup_cloud_screen.dart:247,295,307,364,401 — **fixed: Lucide icons (cloud-upload, cloud, smartphone, refresh-cw, rotate-ccw, calendar-clock, key-round, hard-drive, triangle-alert) in backup_ui/settings/cloud/actions/status section**
- [x] D3 all: Google Drive mark — design: multicolour Google Drive logo (`brand-gdrive`) on a light tile / app: `Icons.folder_open_outlined`, emerald600 on emerald50 — file: modules/account/lib/src/presentation/widgets/backup_ui.dart:178 (also restore cards, consent Where, disconnect sheet) — **fixed: `BackupCloudIcon` draws the Drive (and iCloud) brand SVG on its light tile; reusable `BackupBrandTile`**
- [x] D4 all: Balsm Cloud mark — design: Balsm petal logo (`assets/icon.svg`, multicolour) on aqua-50 tile / app: `Icons.local_florist_outlined` aqua600 on aqua50 — file: modules/account/lib/src/presentation/screens/backup_cloud_screen.dart:127 — **fixed: `BackupBalsmCloudIcon` draws the Balsm mark on aqua-50**
- [x] D5 all: action-row icon tiles — design: neutral tile `--balsm-ink-50`, icon `--fg2` grey / app: blue tinted tiles (`BackupTone.accent` = hueBlue50 / hueBlue600) on Restore, Change password, Back up over mobile data — file: modules/account/lib/src/presentation/widgets/backup_ui.dart:8 — **fixed: `BackupRowCard` now uses `BackupActionRow` (SettingsActionRow port: ink-50 38px tile, grey 18px icon, danger wash)**
- [x] D6 all: text-button and Cancel colour — design: #8350DE violet / app: blue (password sheet "Cancel") — file: modules/account/lib/src/presentation/widgets/backup_password_sheet.dart — **fixed: ghost/primary buttons follow `AccentScope`, now provided in the backup host (app accent, violet by default)**

## 1. Storage & sync hub — `en|ar-storage-sync-hub.png` (design 2.1) vs app `storage-sync-hub{,-2,-3}.png`

- [x] D7 hub: back button missing — design: 44px round back button (`.round-btn`, `arrow-left`/`arrow-right` in ar) left of the "Storage & sync" title / app: title only, no back button — file: app/lib/balsm_app/screens/storage_sheet.dart — **fixed: round back button (`BalsmAppBar.withBack`)**
- [x] D8 hub: "Backup" badge colour — design: violet badge (bg #EEE7FB, text #6A3DBB, 12px/600, padding 3px 10px) / app: blue (hueBlue50 / hueBlue600) — file: modules/account/lib/src/presentation/screens/backup_cloud_screen.dart:146-154 — **fixed: badge uses the accent wash/ink, 3×10 padding, 12/600**
- [x] D9 hub: Google Drive row subtitle — design: `Backup · 1.6 GB · Today, 9:14 am` (ar `النسخة · 1.6 جيجابايت · اليوم، 9:14 ص`), one line / app: appends `· Syncs 9 categories` (ar `مزامنة $n فئات`), wrapping to 2 lines — file: modules/account/lib/src/i18n/messages.i69n.jsonc:194-195, used in backup_settings_screen.dart (clouds rows ~235-350) — **fixed: row line is `Backup · size · date` only**
- [x] D10 hub: Balsm Cloud row subtitle — design: `Backup coming soon · sync available` / ar `النسخ قريباً · المزامنة متاحة` / app: `Backup coming soon` / `النسخ قريباً` — file: modules/account/lib/src/i18n/messages.i69n.jsonc:198 (+ messages_ar.i69n.jsonc:198) — **fixed: `Backup coming soon · sync available` when the care-team mirror to Balsm Cloud is available on this account (new `BackupCloudSlots.balsmCloudSync`), else `Backup coming soon`**
- [x] D11 hub: space card has no stacked category bar — design: 8px stacked bar of category colours under "1.8 GB / used by Balsm", then a legend row per category (colour dot + Lucide icon + name + mono size) / app: a blank gap where the bar should be — file: app/lib/balsm_app/widgets/storage_overview.dart (`_Meter`) — **fixed: root cause was layout, not data: each segment is a childless `ColoredBox` in a `Row`, which takes the smallest height a loose-height Row allows (0), so the bar drew only its gap. The Row now stretches its children to the 8px bar (`storage_sheet_test` checks each segment is 8 high). The same fix draws the Drive-space bar (D24)**
- [~] D12 hub: "Sync all" action missing — design: right-aligned `refresh-cw` 13px + `Sync all` / ar `مزامنة الكل`, accent violet, on the "What syncs, and where" header row / app: no action — file: app/lib/balsm_app/widgets/storage_overview.dart:70 (`StorageSyncSection`) — **can't match because nothing syncs per category: the whole journal is backed up together, and `Back up now` on the status card is that action**
- [x] D13 hub: per-category location chips — design: a single phone glyph chip per row when local only / app: phone + Drive glyph pair (state-driven; verify chip style matches: design chip is a small ink-50 pill) — file: app/lib/balsm_app/widgets/data_loc_pill.dart, app/lib/balsm_app/widgets/storage_locations.dart:48-56 — **matches: same `LocIcons` structure; phone-only vs phone+Drive is state**
- [~] D14 hub: Restore card subtitle — design: `Adds to what’s on this phone and never deletes anything` / ar `يُضاف إلى ما على هذا الهاتف، ولا يحذف شيئاً` / app: `Asks before changing anything on this phone` / ar `يسأل قبل تغيير أي شيء على هذا الهاتف` — file: modules/account/lib/src/i18n/messages.i69n.jsonc:162 (+ ar :162). (App behaviour can replace data, see D44; agree copy with product before changing.) — **can't match because the restore flow can replace this phone's data (D44/D50), so "never deletes anything" would be false; copy kept until product agrees**
- [x] D15 hub: Restore card icon tile — design: neutral ink-50 tile, `download-cloud` grey / app: blue tile, cloud-download blue (see D5) — file: modules/account/lib/src/presentation/screens/backup_settings_screen.dart:167 — **fixed via D5**
- [x] D16 hub: Restore section header icon — design: Lucide `rotate-ccw`-style restore glyph in violet / app: `Icons.settings_backup_restore` grey — file: backup_settings_screen.dart:162 — **fixed: `rotate-ccw` in the accent**
- [x] D17 hub: Restore card chevron — design: no chevron on the restore card (whole card tappable) / app: trailing chevron — file: backup_settings_screen.dart:348 — **fixed: `BackupRowData.chevron: false` on the restore card**
- [x] D18 hub: footer under sync list — design: `Connect a cloud to sync any category to it.` only when no cloud is connected (state) — not a difference while Drive is connected. — **not a difference (state)**
- Sample data, not a difference: 1.8 GB vs 324.0 KB, category sizes, "This device only" vs "Device + Google Drive".

## 2. Google Drive cloud screen — `en|ar-cloud-gdrive.png` (design 2.2) vs app `cloud-gdrive{,-2}.png`

- [~] D19 gdrive: head card misses the account email — design: Drive logo tile + `Connected` (700) + `layla.sample@gmail.com` (`--fg3`, `--pt-xs`) under it, Disconnect outline button in danger red / app: `Connected` only, no email — file: modules/account/lib/src/presentation/screens/backup_cloud_screen.dart:164 (`_CloudHead`) — **can't match the email because the backup service does not expose the signed-in Drive account (needs new core plumbing); Disconnect stays danger outline**
- [~] D20 gdrive: "When to back up" misses the Automatic backup row — design: first row `repeat` icon, `Automatic backup` / `Daily` (ar `النسخ التلقائي` / `يومياً`), chevron, opens the frequency sheet (2.6) / app: only the mobile-data row — file: backup_cloud_screen.dart:295-305 — **can't match because there is no backup frequency to choose: the scheduler decides when to run, so an `Automatic backup / Daily` row would claim a setting that does not exist**
- [x] D21 gdrive: mobile-data row layout — design: no leading icon tile; title `Back up over mobile data` 600, desc `When off, we only back up on Wi-Fi. Mobile data may cost money.` (ar from `backup.jsx`), iOS-style switch (off = ink-300 track) / app: leading blue `Icons.network_cell` tile + Material switch — file: backup_cloud_screen.dart:300-303 — **fixed: toggle row without tile, `.b-switch` (`BackupSwitch`, accent on / ink-500 off)**
- [x] D22 gdrive: Change password row icon — design: neutral ink-50 tile, Lucide `key-round` grey / app: blue tile, `Icons.key_outlined` blue — file: backup_cloud_screen.dart:313 — **fixed via D5 + key-round**
- [~] D23 gdrive: "In Google Drive" card has no bar or category legend — design: `1.6 GB` / `Balsm backup` caption, stacked category bar, 8 category rows (Lab tests, Scans, Reports, Prescriptions, Care team files, Check-in photos, Health data, Other) with mono sizes, then note `Last backup: Today, 9:14 am. Packed and locked, so a little smaller than on the phone.` / app: size + caption + note only — file: app/lib/balsm_app/widgets/storage_overview.dart:88 (`StorageCloudSpace`), modules/account/lib/src/presentation/backup_storage_slot.dart — **can't match the bar/category legend because the backup's size is only known as a whole (it is one encrypted file); size, caption and note match**
- [~] D24 gdrive: Drive-space card misses the account line and bar — design: `Google Drive space: 6.2 of 15 GB used` (700), `layla.sample@gmail.com` (`--fg3`), 8px bar (violet Balsm backup + blue other files + ink-100 free), legend `Balsm backup · 1.6 GB` (10×10 r3 `--petal-violet`), `Other files in Drive` (`--petal-blue`), `Free · 8.8 GB`, note `Space numbers come straight from Google.` / app: title + legend, no email, no bar visible; the title wraps over two lines — file: app/lib/balsm_app/widgets/storage_overview.dart:88 — **can't match the email (see D19). The bar was blank for the same reason as D11 and is now drawn (violet backup, blue other files, ink-100 free, from Google's numbers; on an 80 TB test quota the used part is a sliver); title now one unit (D25)**
- [x] D25 gdrive: quota numbers look wrong — app: `123.2 MB of 81920.0 GB used`, `Free · 81919.9 GB` (unit/format bug, not sample data). Design format: `6.2 of 15 GB used` (one unit, one decimal) — file: modules/account/lib/src/presentation/backup_format.dart — **fixed: quota reads `<used> of <limit unit>` in the limit's unit (`6.2 of 15 GB`, `0.1 of 80 TB`; a sliver keeps its own unit, `123.2 MB of 80 TB`); TB unit added**
- [x] D26 gdrive: section icons — see D1/D2 (`Backup here` upload-cloud violet; `When to back up` calendar violet; `Backup password` key violet; `In Google Drive` hard-drive violet; `Stop or delete` triangle-alert violet). — **fixed via D1/D2**
- [x] D27 gdrive: Stop/Delete rows — design: `Stop backing up` (neutral tile, `pause-circle`) / `Your last backup stays in your account`; `Delete backup` danger tile `#FBEBE7` + red title / `From Google Drive. What’s on this phone stays.` (ar `من جوجل درايف. يبقى ما على الهاتف.`) — app: verify (only partially captured; capture scroll 3) — file: backup_cloud_screen.dart:364-380 — **fixed: Stop (neutral tile, circle-pause) / Delete (danger tile + red title) rows; copy matches**
- [~] D28 gdrive: "Syncing here" empty state — design: `Nothing syncs here yet. Choose what to sync under “What syncs, and where” in Storage & sync.` / ar `لا يُزامَن شيء هنا بعد. اختر ما تريد مزامنته من «ما يُزامَن وإلى أين» في التخزين والمزامنة.` — app: not captured (capture needed) — file: backup_cloud_screen.dart:401 — **copy kept (`See “What syncs, and where”…`) because categories cannot be chosen per cloud, so "Choose what to sync" would promise a choice the app does not have**

## 3. Balsm Cloud screen — app `cloud-balsm-cloud.png`, **no design frame**

- [x] D29 balsm-cloud: no design artboard exists. The design only reaches Balsm Cloud through the hub row (`Backup coming soon · sync available`) and Where (`Coming soon: a copy on Balsm’s servers, locked the same way.`). App shows `Not connected` + filled grey `Coming soon` badge and note `Backing up to Balsm Cloud is coming soon, locked the same way.` Ask design for a frame; meanwhile apply D4 (logo) and D31 (badge style) — file: backup_cloud_screen.dart:205,249 — **logo (D4) and plain `Coming soon` badge applied; rest needs a design frame**

## 4. Disconnect sheet — `en|ar-disconnect-sheet.png` (design 2.5) vs app `disconnect-sheet.png`

- [x] D30 disconnect: sheet title type — design: Montserrat ~22px/700, wraps `Disconnect Google / Drive?` next to a 32px Drive-logo tile / app: smaller title (~18px) on one line with a folder icon — file: modules/account/lib/src/presentation/widgets/backup_ui.dart:193 (`BackupSheetFrame`) — **fixed: sheet title Montserrat (Cairo ar) 22/700 wrapping next to the Drive tile**
- [x] D31 disconnect: Cancel colour — design: violet #8350DE, 600 / app: blue — file: modules/account/lib/src/presentation/backup_actions.dart (disconnect sheet) / backup_ui.dart — **fixed via D6 (accent)**
- [x] D32 disconnect: icons — design: Lucide `cloud-off`, `refresh-cw`, `smartphone` 17px `--fg3` / app: Material equivalents (`cloud_off`, `sync`, `phone_android`) — file: backup_ui.dart:265 (`BackupIconLine`) + backup_actions.dart — **fixed: Lucide cloud-off / refresh-cw / smartphone 17px fg3**
- Copy matches en and ar (`فصل جوجل درايف؟`, `يتوقف النسخ الاحتياطي. تبقى آخر نسخة في جوجل درايف ويمكنك الاسترجاع منها أو حذفها لاحقاً.`, `تتوقف مزامنة أي بيانات إلى هذه السحابة.`, `كل ما على هذا الهاتف يبقى كما هو.`, `فصل`, `إلغاء`) — verify ar capture.

## 5. Consent (one-time ask) — `en|ar-consent-sheet.png` (design 1.1) vs app `consent-sheet.png`

- [x] D33 consent: checked — point tiles violet-50 + violet Lucide icons and the 64px violet hero already match; Not now / Turn on backup use the accent. No change needed.
- Copy matches (en). ar design: `احتفظ بنسخة آمنة من سجلاتك الصحية` etc., see `ar-1.1-the-one-time-ask.png` — verify app ar capture `ar-consent-sheet.png`.

## 6. Where should your backup go — `en|ar-consent-where.png` (design 1.2) vs app `consent-where.png`

- [~] D34 where: can't match because navigation needs it — Where is a second page of the same full-screen route; the round Back returns to the ask (system Back does the same; on the ask Back means "Not now"). Kept; flag to design.
- [~] D35 where: can't match because of a safety rule — the extra sentences (keep the password; restoring after a reinstall needs it) were added on purpose ("say up front that Android reinstall restores need the password") so Android users learn it before choosing. Kept; agree shorter copy with product/design.
- [~] D36 where: can't match because the app has no account to show — the Google account is chosen in Google's own picker when Continue is tapped (`BackupService.connect`), so on Where no account is known yet and nothing exposes one (no fake email in code).
- [x] D37 where: "Coming soon" is now a plain badge (no fill, padding 3/10, 12px/600, `textSecondary`) — backup_consent_sheet.dart `_CloudOption`.
- [x] D38 where: the Drive card uses the shared `BackupCloudIcon` (so it follows D3); the Balsm Cloud card already draws the petal mark (`StorageIcon`).

## 7. Backup password sheet — `en|ar-backup-password-sheet-filled.png` (design 1.4) vs app `backup-password-sheet{,-filled}.png`

- [x] D39 password: hero icon — design: Lucide `key-round` outline, violet #8350DE on violet-50 64px r18 tile / app: Material `Icons.key_outlined` filled-style — file: modules/account/lib/src/presentation/widgets/backup_password_sheet.dart:187 — **fixed: Lucide key-round on the accent wash**
- [x] D40 password: fields are underline fields — design: outlined boxed inputs (`.b-input`, height 48, radius `--radius-md`, 1px `--balsm-border-control`, label above 12px/600) with an `eye` show/hide button at the end / app: Material underline fields, no reveal toggle — file: backup_password_sheet.dart:113,119 — **fixed: `BackupPasswordField` (label above 13/600, boxed 48px, ink-500 border, accent focus, eye show/hide); reusable for restore D47**
- [x] D41 password: rule rows — design: `circle-check` 14px `--petal-mint-600` + mint text / app: `Icons.check_circle` filled, dark green — file: backup_password_sheet.dart:207 — **fixed: circle-check 14px mint-600**
- [x] D42 password: acknowledgment checkbox — design: Balsm `.b-check` (violet #8350DE box, radius 6) / app: Material blue checkbox — file: backup_password_sheet.dart (ack row) — **fixed: `.b-check` box (`BackupCheckBox`) in the accent**
- [x] D43 password: primary button colour — design: violet #8350DE `Save and continue` (ar `حفظ ومتابعة`) / app: blue — and Cancel link blue (design has no Cancel under it on the first-run screen; Cancel appears in change mode) — file: backup_password_sheet.dart — **fixed via D6 (accent primary + ghost Cancel)**
- Copy en matches. Hero radius/size match. Warning note (sun bg, `triangle-alert`) matches.
- Note: app's unfilled state `backup-password-sheet.png` has no exact design twin (design 1.4 is pre-filled, 1.5 is iPhone-only optional); compare its chrome to 1.4.

## 8. Restore: choose backup — `en|ar-restore-choose-backup.png` (design 7.1) vs app `restore-choose-backup.png`

- [x] D44 restore-choose: one backup already goes straight on (chosen without a list, `search`); the multi-backup list (no design) now uses the design's card language: each card is a radio (accent border + wash, radio dot, no chevron; newest pre-picked), the info note under the cards, primary `Restore` / `استرجاع` with `cloud-download`, ghost `Start fresh without it`. Title stays `Welcome back` (no name, see D45). restore_flow.dart `_ChoosePage`, widgets/backup_step.dart `BackupFoundCard.selected`; Maestro taps `restore.restoreChosen`.
- [~] D45 restore-choose: can't match because the name is not known yet — a backup's readable header holds date, device, size and lock only; the account name is inside the encrypted manifest, readable only after the key is resolved. Card keeps `Your backup`.
- [x] D46 restore-choose: meta matches the pattern (`<cloud> · <date> · <size>` / `From <device> · [This phone ·] Password-locked`); lines wrap, never cut (Arabic test).

## 9. Restore: password — `en|ar-restore-password.png` (design 7.3) vs app `restore-password.png`

- [x] D47 restore-password: label `Backup password` above (13px/600 `textSecondary`), boxed `AuthInput` (white, radius md) with placeholder `Enter your password` / `أدخل كلمة المرور` and an `eye`/`eye-off` toggle — restore_flow.dart `_Field` (the lock fields get the same look).
- [x] D48 restore-password: `Forgot the password?` is plain accent-600 text, 600, no underline, 48dp tap target.
- [~] D49 restore-password: can't match because routing needs it — Back from the password returns to the list / search, and the flow is a pushed route. Kept; flag to design.
- Card: Drive logo (D3), title `<Name>’s backup` (D45).

## 10. Restore: replace confirm — app `restore-replace.png`, **no design frame**

- [x] D50 restore-replace: the stock `AlertDialog` is now a backup sheet in the 2.5 language (`BackupSheetFrame`: the cloud's mark by the title, a `smartphone` line with the body, full-width danger `Replace`, ghost accent `Cancel`; ids `restore.replaceConfirm` / `restore.replaceCancel`). The confirmation stays (the logic replaces this phone's data); copy unchanged — ask design for copy.

## 11. Restore: finished — `en|ar-restore-finish.png` (design 7.7) vs app `restore-finish.png`

- [x] D51 restore-finish: `.success-mark` — 64px mint-50 circle, mint-600 check drawn in (stroke 2.6, round caps), ring pulse once; still when the system reduces motion. restore_flow.dart `_SuccessMark`.
- [~] D52 restore-finish: can't match because the data isn't there — the restore result (`RestoreDone`) carries only the restored accounts, no counts of records, files, members or reminders; counting would need new queries on the restored database. Body keeps `We restored your backup from <date>.`

## 12. Removal guard sheet — design 9.1 `en|ar-removal-guard-sheet.png`, **no app capture**

- [~] D53 removal-guard: styling already matches (violet `user-round-x` hero, title/body, backup card, `refresh-cw` primary with busy state, red ghost `Remove without backing up`, the stays-in-cloud meta line); no edit. Can't match: the name in the title and the `3 records were added…` warning — the guard has no count of changes since the backup and the title carries no account name. Like the restore steps (D49) it has a round Back, as a pushed route.

## Found in the device re-check (2026-12-07, build after 879bda62 / 4cc41fa8)

- [x] D54 all sheets: accent lost in sheets — design: the password sheet (1.4) in violet (`--app-accent`: hero, focus ring, `.b-check`, primary `Save and continue` with white text, Cancel) / app: blue everywhere, and the primary button label turned navy (contrast picked against blue) — file: packages/core/lib/src/kit/widgets/app_sheet.dart — **fixed at the root: `showAppSheet` routes sit on the navigator above the caller's `AccentScope`, so every sheet fell back to the kit's blue. The sheet now carries the caller's accent over, as it already carried the direction; the dialog placement (tablet) now builds its body under both (it read the route context outside them). Tests: packages/core/test/kit/app_sheet_test.dart. Every app sheet now follows the app accent, not just backup's**
- [x] D55 password: sheet title type — design: `BkHero` heading in the display face (Montserrat; Cairo in ar), title size, wraps `Choose a backup / password`, body 16/1.55 / app: body face at 18px — file: modules/account/lib/src/presentation/widgets/backup_password_sheet.dart — **fixed: `Typo.title` / `Typo.body`, the same as the consent and restore headings**
- [~] D56 all: accent shade — design board: `--balsm-primary` #8350DE / app: the app's violet token `AppColors.hueViolet` #724DD0 (`Accent.violet`), used by every screen — **can't match in this scope: it is the app-wide brand token, not a backup style; changing it recolours the whole app. Flag to design which value is canonical**
- [x] D57 restore-password / removal-guard: captured on device for the first time (en + ar) — see `design-check/<lang>-restore-password.png`, `<lang>-removal-guard-sheet.png`; flows `design-check-restore-password.yaml`, `design-check-guard.yaml`

- [x] D58 all (ar): digits — design: Western digits in Arabic (`1.6 جيجابايت`, `اليوم، 9:14 ص`, `8 أحرف على الأقل`), as the rest of the app shows them (intl formats `ar` with them) / app: the backup screens alone converted to Arabic-Indic (`٣٢٤٫٠ ك.ب`, `١٢:٥٩ ص`, `٨ أحرف`) — files: modules/account/lib/src/presentation/backup_format.dart (`backupDigits`), app/lib/balsm_app/widgets/storage_overview.dart (`localizeDigits`), restore_flow.dart — **fixed: both converters removed; Arabic keeps its unit words and month names, digits are Western. Tests updated**
- [x] D59 restore-password / lock fields: field border — design: `.b-input` control border `--balsm-border-control` (ink-500 #78838F), as the password sheet / app: the sign-in field's light border (#DBDFE3) — file: restore_flow.dart `_Field`, packages/core/lib/src/kit/widgets/auth_input.dart — **fixed: `AuthInput.borderColor` (default unchanged), the restore fields pass ink-500**

- [x] D60 removal-guard (ar): the backup card read `Today, 1:17 AM · 1 MB` in English inside the Arabic page — design: `اليوم، … · … ميجابايت` / app: the account module's Arabic copy (a deferred library) was never loaded on the way to the guard, so its date and size fell back to English — file: app/lib/balsm_app/screens/remove_device_account.dart (`guardRemovalWithBackup`, presentation only: the copy loads while the "checking" spinner shows; no removal logic touched) — **fixed; test in restore_flow_test**

## Design screens with no app capture (capture needed)

1.5 password optional (iOS only, skip on Android) · 1.6 first backup running · 2.3/2.4 iCloud (iOS only) · 2.6 Automatic backup sheet (app lacks the row, D20) · 2.7 backup is off · 3.1–3.10 every status card state · 4.1 change password · 4.2 remove password (iOS) · 4.3 needs the password (unlock sheet) · 5.1–5.3 storage overview states · 6.1 move · 6.2 stop · 6.3 delete · 6.4 another phone took over · 7.2 looking for the backup · 7.4 wrong password (exists as `docs/qa/evidence/cloud-backup/06-restore-wrong-password-en.png`, not in design-check) · 7.5 restoring · 7.6 leaving mid-restore · 7.8 back into the right account (`07-restore-account-mismatch-en.png`) · 7.9 resume card · 8.1–8.6 restore errors · 9.1 removal guard · 9.2 forgot the lock code. ar `restore-password` and the removal guard (en + ar) are now captured (D57).

## App screens with no design

- `cloud-balsm-cloud` (D29)
- `restore-replace` (D50)
- `restore-choose-backup` multi-backup list (D44)
- `backup-password-sheet` (empty state; nearest design 1.4)

## 2026-12-27: "Profiles and data"

The hub's "What syncs, and where" list is now one row, "Profiles and data", above "Space on this device"; its sheet
holds the list, with ten kinds of data (lab tests, scans and reports listed separately; symptoms with the check-ins).
D12 and D28 above describe the earlier list. Differences from the design, on purpose:

- No choice of clouds per kind or per profile, no "Sync all" and no "Add new profiles automatically": the backup is one
  copy of everything, in one cloud.
- A cloud's row leaves out "change it in Storage & sync" (there is nothing to change). While the backup is in another
  cloud, the row names that cloud, so it does not read as a copy in this one.
- Backup off, paused, held by another device, or not finished yet: the row and the sheet say that instead of "backed up".
