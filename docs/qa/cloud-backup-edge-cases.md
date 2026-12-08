# Cloud backup — edge cases: design vs app

Design: the "Cloud Backup" page of the Balsm App canvas (artifact 101891dd…, version 1796619075-9dbb:
`backup.jsx?v=12`, `backup-board.jsx?v=8`), compared with the copies the last ports read (`backup.jsx?v=8/10`,
`backup-board.jsx?v=5/7`). The only new frames are **7.10, 7.11, 7.12** (someone else's backup) plus a text variant
of 7.1; everything else in sections 3, 6, 7, 8 and 9 is unchanged since the last re-sync. Design renders of the new
frames: `docs/qa/evidence/cloud-backup/design-ref/{en,ar}-7.1{0,1,2}-*.png`.

Status: **matches** = already as designed; **changed** = restyled / re-flowed in this change; **added** = new here;
**not built** = see the reason.

| Case | Design | App | Status |
|---|---|---|---|
| Where a restore starts (2026-12-07, sign in first) | Frames still show the old Welcome "Restore from backup" button (pending update by the user) | Welcome: Sign in · Create account · Use on this device only, no Restore button (only the "Finish restoring" card for a restore cut short). Sign in → the account's own backup is offered before entering ("We found your backup from <date>", Restore / Start fresh, `backup/found_yours`), once per account per install; Create account → nothing; Use on this device only → a silent look for a backup first (see "Detection first" below) → this phone's device-only account | **changed** |
| Use on this device only, backup found in iCloud (2026-12-07, detection first) | — (frames pending the user's update) | Brief check (`deviceOnly.checking`, ≤5 s, no prompt) → "We found your backup from <date>" + device card, "n other backups" expander (`deviceOnly.found.others`), Restore (`deviceOnly.found.restore`: iCloud Keychain key, else the password) / Start fresh (`deviceOnly.found.startFresh`) | **added** |
| Use on this device only, Android with a Balsm key in Block Store | — | "You have a Balsm backup in Google Drive" → Connect Google Drive (`deviceOnly.connectDrive`: the existing `drive.appdata` authorization → search → list → unlock) / Start fresh. Drive is never asked before that tap | **added** |
| …Connected, but no backup in Drive | — | The restore flow's "No backup found"; Start fresh continues to the setup | **added** |
| Use on this device only, nothing found / iCloud signed out / offline / slow (>5 s) / any error | — | Straight into the setup, no choice screen and no error; "Restore from a backup" (`deviceOnly.restoreLink`) at its foot opens the manual path (iPhone: iCloud or Google Drive; Android: Drive) for what the look cannot see (Drive on an iPhone, a cleared Block Store) | **changed** (was the Start fresh / Restore choice) |
| Flag off, Use on this device only | — | Same look as flag on (the old rule already offered a restore when one was discoverable). The setup's restore link is kept on Android only (Drive cannot be searched without asking, so the flag never strands a backup); an iPhone with nothing in iCloud gets no link | **changed** |
| Which backup is "yours" before the password | — | The manifest's plaintext header carries `ownerTags` (per account: base64url of HMAC-SHA256 with key "balsm.backup.owner.v1" over the user id, first 16 bytes; never the id, email or health data; AAD-bound). Signed in, the account's backups are listed first and the rest under "Other backups"; a backup from before the tags (no field) counts as another's until unlocked, when the decoded owner check decides | **added** |
| Only other accounts' backups found after signing in | — | No prompt; they are under Settings › Backup › Restore from backup › "Other backups"; picking one runs the someone-else page | **added** |
| Google Drive access declined / no iCloud account after signing in | — | Straight into the app, not asked again on this install; offline: straight in, and the next sign-in looks again | **added** |
| Online account's backup chosen on Use on this device only | — | "This backup belongs to <email>" with Sign in to restore it (email filled in on sign-in) / Start fresh; nothing restored, never turned into a device-only account; after that sign-in the prompt offers it | **added** |
| A header's tag that does not match the decoded owner | — | The tag is only a hint: after unlock the decoded owner is checked, and another account's backup opens the someone-else page before anything is written | **added** (safety) |
| Someone else's backup, signed in to another account, before restoring | 7.10 `BkRestoreMismatch`: "This backup belongs to someone else", owner card + signed-in card, radio options Sign in as / Add as family profile / Don't restore, Continue (or "Don't restore") | `RestoreMismatchPage` (`screens/restore_mismatch.dart`), shown by the restore flow after the key is known and before Replace / any write (`RestoreEngine.preflight` now returns the manifest's accounts). Don't restore leaves; nothing written | **added** |
| …as a family profile | 7.11: warn note "You'll be able to see and manage …'s records. Nothing is added to your own profile, and nothing is merged." | Same note under the option; Continue → Replace → restore → `adoptOwnerAsDependent` (core) + `mergeOwnerFiles`: the owner's self profile becomes a dependent of the signed-in account, named from the backup, never merged | **added** |
| Added as a family profile | 7.12 `BkRestoreDone asFamily`: check, "<name> is now a family profile", body, owner card, info note | `RestoreFamilyDonePage`; Continue (and Back) leave | **added** |
| …Sign in as the owner | 7.10 option → 7.8 "One last step: sign back in" → restore | Restore runs, the owner's account is recorded, 7.8 page; Sign in signs the current account out and opens sign-in with the owner's email; signing in to it settles it | **added** |
| Signed in to a different account after a restore (settle) | (same choice as 7.10) | The old keep/discard `AlertDialog` is replaced by the same page (`backup/restored_other_account`, copy "Nothing has been added to your account yet", Don't restore = remove from this phone). Back still never discards. Family → done page; Sign in → signs out to sign-in | **changed** |
| Device-only owner / device-only current account | — | "Sign in as" is hidden (no account to sign in to / nothing to sign out of) | **changed** (data rule) |
| Keep restored data merged into the signed-in account's own profile | Design: "never merged" | `keepInCurrent` / "Keep it in this account" removed; family profile replaces it | **changed** |
| Back into the right account | 7.8 | `_SignIn` page | matches |
| Device-only account restored | — | recreated with the backup's own id (`_Lock`) | matches |
| No account on the phone, can't sign in | — | Keep on this phone only / Discard (`_KeepOrDiscard`) | matches |
| Interrupted restore | 7.9 `BkResumeCard` | `RestoreResumeCard`, "Finish restoring" entry, `restore_incomplete` marker | matches |
| Leaving mid-restore | 7.6 | "Stop restoring?" sheet; never discards | matches |
| Wrong password / many tries | 7.4, 8.1 | inline error + hint, wrong-password screen after 5 | matches |
| Can't be opened (damaged) | 8.2 | `_Damaged`, Contact support | matches |
| App too old (newer backup) | 8.3 | `_Newer`, Update Balsm | matches |
| Not enough space | 8.4 | `_Space` with the real needed size | matches |
| No backup found / couldn't search (no network) | 8.5, 8.6 | `_NoBackup` / `_Failed(searching)` kept apart | matches |
| Used by another phone (owned elsewhere) | 3.10, 6.4 | `SyncState.ownedElsewhere` status + take-over sheet | matches |
| Drive full / iCloud full (no numbers) / low phone storage / offline / stale / paused for Wi-Fi / needs the password | 3.x | status card states | matches |
| Removing an account / forgot the lock code | 9.1, 9.2 | removal guard (pauses backup first), Unlock "Start over" guard | matches |
| New phone offer, someone else's backup | 7.1 variant: "We found a backup / … We'll check whose it is before restoring anything." | Superseded by sign in first: the header's owner tags tell the signed-in account's backup apart before the key, so another account's backup is never offered as the patient's; it waits under "Other backups", and the decoded owner is still checked after unlock | **changed** |
| Orphan data at launch (rows of an id with no local account) | no screen in the design | not built, as briefed (only if the design has it) | **not built** |
| Balsm Cloud | coming soon | unchanged, no behaviour | matches |

## Deviations from the design copy, and why

- The design's sample is a woman (Layla); the app never knows the owner's gender, so the option lines and the done
  copy are neutral ("their", Arabic "صاحب النسخة", "باسم صاحبها") and the name comes from the backup
  (`displayName`, else email). The owner card shows the email (the backup holds no handle); the signed-in card shows
  the account's name and @handle.
- 7.12's "Layla can take her profile back later by signing in herself" is dropped: there is no such hand-back in the
  app, and the phone carries on backing up into the restored backup set (existing take-over), so it would be a false
  promise. The note keeps "Switch to it from the “Viewing” bar on Home" (the app's bar reads "Viewing").
- Order: the design asks before the password; the app asks right after unlock (the owner is only readable with the
  key), still before Replace and before anything is written.
- "Replace the data on this phone?" still follows the choice: a restore replaces this phone's database (existing
  behaviour), so the signed-in account's own rows on this phone go with it.

## Sign in first (2026-12-07)

The user approved moving the restore entry off Welcome ("implement it now, I'll update the design later"). The design
frames still show the old Welcome "Restore from backup" button; it was **not** ported back. Strings and look reuse the
current cloud-backup UI (`BackupStep`, `BackupFoundCard`, `BackupStepButton`). The Welcome "Finish restoring" card
(design 7.9) stays: it only finishes a restore cut short and is not a way to start one.

## Detection first (2026-12-07)

The user approved making "Use on this device only" look for a backup before setup ("yes, build it"); the design
frames are pending the user's update, so the screens reuse the cloud-backup UI (`BackupStep`, `BackupHero`,
`BackupFoundCard`, `BackupStepButton`, `BackupNote`). The look sits behind an app port
(`deviceOnlyBackupDetectorProvider`, `screens/device_only_detect.dart`): iPhone lists the private CloudKit database
(no prompt); Android asks Block Store a yes/no `hasAnyKey` (core `BlockStoreKeyStore.hasAnyKey`, native
`BlockStorePlugin.hasAnyKey`: `retrieveAll`, answers only whether an entry with the `balsm.backup.bmk.` prefix exists,
never names or bytes). The optional iCloud Keychain hint was not added: CloudKit already answers on iPhone. The
`auth/device_only_choice` page and its ids `deviceOnly.startFresh` / `deviceOnly.restore` are gone.

## Tests

- core: `owner_rekey_test` (adopt as dependent: self → dependent named, nothing merged, unanchored rows kept with the
  owner, selection dropped, idempotent; keeps an existing name), `restore_engine_test` (preflight returns accounts).
- app: `restore_flow_test` — someone else's backup (asks before restoring; Don't restore writes nothing; family
  profile; failed move + retry restores once; sign in as owner signs out + prefill; can't sign in → back to the
  choice; device-only owner has no sign-in) and settle (choice page, Back asks again, Don't restore, family + done,
  sign in → switched, failure keeps the record).
- Maestro: `24-someone-elses-backup.yaml` (row 24); `_restore_replace.yaml`, row 18 updated for the new title.
- Sign in first: core `backup_manifest_test` (owner tags: reference value, round-trip, legacy header decodes with no
  tags, swapped or stripped tag fails decode), `restore_engine_test` (discover + `partitionBackupsByOwner`: yours,
  others, legacy = unknown → others), `backup_engine_test` (writer tags included accounts, never a purged owner; kept
  on a password change). App `restore_flow_test`: welcome (no Restore button; device-only choice; flag off; Drive
  without permission; device-only restore with its own id; online backup → sign in with the email; iPhone asks where),
  after signing in (yours / replace confirm / Start fresh remembered / others only / none / this phone's own /
  Drive declined / offline / flag off / device-only / a lying tag / `enterAfterSignIn(offerRestore:)`), Settings
  "Other backups". Maestro: `_restore_start.yaml`, `_device_only_start_fresh.yaml`, rows 03, 11, 24 and the restore
  password design check updated; rows 25–27 added to the matrix.
- Detection first: core `block_store_key_store_test` (`hasAnyKey`: asks without naming an entry; false on no, null,
  platform error, missing plugin). App `restore_flow_test` welcome: checking then nothing → setup with the link;
  Android no key → setup, Drive never asked; timeout → setup; failure → setup; iPhone no iCloud → setup; Back while
  checking; iCloud found (date, device, keychain key, own id), password unlock, Start fresh, several + Other backups,
  online backup → sign in with email, online Start fresh → setup, Back from the restore; Android key (through the
  real Block Store channel) → Connect → restored with own id / → no backup → setup / Start fresh; setup link (Android
  Drive, iPhone pick cloud, online backup turns the setup into sign-in with the email, Start fresh stays); flag off
  (iPhone none → no link, iPhone found → offered, Android → link). Maestro: `_device_only_start_fresh.yaml`,
  `_restore_start.yaml`, `_design_check_restore_password.yaml`, rows 00/03/11/13 comments, README; matrix rows 3, 26,
  27 updated, 28–30 added.

## Restore (offline accounts), ported from the design (2026-12-08)

Source: the Cloud Backup design board (`Cloud Backup.html` / `backup-board.jsx`, version 1796705167-36d0), its "This
phone only" frames: R1.5–R1.10, R2.1–R2.8 and R3.6, plus R1.12/R1.13 and R5 where the same flow can reach them.
The board has no section literally titled "Restore (offline accounts)"; those frames are the device-only restore.
Reference renders, en + ar, iPhone + Android: `evidence/cloud-backup/design-ref/offline-restore-*.png`.

| Design frame | App before | Now |
|---|---|---|
| Use on this device only → "Account on this device" at once (`BkDeviceEntry`) | a separate "Checking for a backup…" page, then a found / Block Store page, then setup | **changed**: the form opens at once; the look runs quietly on it (`auth/device_only_detect` route gone) |
| R1.5 iPhone, iCloud backup: a card above the form ("We found a Balsm backup · In iCloud · from <device>, <date> · <size>", Restore my journal, "We'll show whose it is once it's unlocked…") | "We found your backup from <date>" page, Restore / Start fresh, "n other backups" | **changed** to the card (`deviceOnly.found`, `deviceOnly.found.restore` kept) |
| R1.6 iPhone nothing / Android: just the form and the link; with the iCloud card the link reads "Backup in Google Drive?" | link "Restore from a backup" | **matches**, label switch added; Arabic link copy now the design's "الاسترجاع من نسخة احتياطية" |
| R1.6 Android "The link is the way in" | Block Store "key exists" → "You have a Balsm backup in Google Drive", Connect Google Drive | **changed**: Android looks at nothing by itself. Core `BlockStoreKeyStore.hasAnyKey` and its native method stay, now unused by the app |
| R1.7 "You may have a Balsm backup in Google Drive", Look in Google Drive / Skip for now | link went straight to Google's prompt (Android) or iCloud-or-Drive (iPhone) | **added** `_DriveAsk` (`restore.drive.look`, `restore.drive.skip`). Its "Account: <email>" note is left out: the Google account is unknown until Google's prompt |
| R1.8 Google's own consent | system | Google's own UI |
| R1.9 "We found a Balsm backup" / "We found n Balsm backups", rows with date, Newest, From <device> · <size>, Restore / Skip for now, "Skipping doesn't delete anything…" | one backup went straight to unlocking; several → "Welcome back" cards | **added** `_FoundPage` for the device-only flow, one or several (`restore.found.restore`, `restore.found.skip`, `restore.candidate.<n>`) |
| R1.10 "Balsm couldn't look in Google Drive", Try again / Continue without restoring | "We couldn't look for your backup" (`nosearch_*`) | **added** `_Declined` (Try again explains Google's OK again) |
| R1.11 slow check, "Continue without waiting" | — | not ported: the device-only look is quiet on the form and never blocks |
| R1.12 / R1.13 offline / "We couldn't reach <cloud>" | `nosearch_*` | **added** `_CheckProblem` in the device-only flow; the body drops "we'll check once you're back online / keep trying in the background" because nothing looks later for a phone with no account |
| R2.1 "Unlocking your backup…" with where the key comes from | generic spinner | **added** `_Unlocking` (also for the other restores, which share `choose`) |
| R2.2–R2.4 password, wrong, forgot | existing | matches (unchanged) |
| R2.5 / R2.6 recovery key | — | not in the app (no recovery-key entry exists yet); unchanged |
| R2.7 "Restore <name>'s journal?", person card, backup row, "There's nothing in Balsm on this phone yet…", Restore this journal / Start fresh instead (or Choose another backup) | restored straight after unlocking | **added** `_Whose` (`restore.whose.restore`, `.startFresh`, `.other`). The card says "On a phone only" without "3 profiles (you and 2 family members)": the profile count is inside the encrypted database, not the manifest, and reading it would mean restoring first |
| R2.8 "This backup belongs to a Balsm account", masked email, Sign in to that account / Choose another backup / Start fresh, "Nothing was restored…" | "This backup belongs to <email>", Sign in to restore it / Start fresh | **changed** (`restore.onlineOwner.*` kept, `.other` added). The email is masked on screen (`maskedOwnerEmail`), but sign-in still opens with it filled in, as before: the person has just unlocked that backup |
| R3.1–R3.4 progress | existing | unchanged |
| R3.5 Everything's back | the device-only flow went from progress to the lock | **added** in the device-only flow: Everything's back, then Continue goes to the lock |
| R3.6 "Lock Balsm on this phone": email from the backup in a card, one "Password to lock the app" (8+), "This isn't your backup password…", Open Balsm | editable email, password + confirm, Continue | **changed** for every restored device-only account (`restore.lockConfirm` gone; `restore.lockEmail` only when the backup has no email) |
| R3.7 / R3.8 unfinished restore | Welcome "Finish restoring" card | unchanged (not device-only specific) |
| R5 wrong password many tries, no space, damaged, newer | existing | unchanged |

Kept although the design lacks it:

- "No backup found" after a Look in Google Drive the patient asked for. The design returns to the form silently; a
  look the person asked for gets an answer.
- On an iPhone whose quiet iCloud look failed (offline, timeout), the link opens "Where is your backup?" (iCloud or
  Google Drive) instead of Drive only, so iCloud stays reachable. With no iCloud account it goes to Drive, as the design does.
- The `cloud_backup` flag-off rule for the link (shown on Android only) is unchanged.

Safety rules re-checked: nothing is written before "Restore this journal" or signing in; an online account's backup is
never restored as a device-only account; a device-only restore keeps the backup's own id; Back during unlock and
restore stays blocked (`_Unlocking` added to the blocked views) and never discards restored data; the restored account
record is written before the lock step, so leaving there leaves "Finish restoring". Password rules (8+, required on
Android and Drive) are the backup's own and unchanged. No health data in any new string or log.

Tests (`restore_flow_test` welcome): the form opens at once, nothing found → link; Android asks neither Block Store nor
Drive; iCloud card + Drive link label; timeout/failure → form; no iCloud account → link to Drive; iCloud look failed →
pick cloud → Drive ask; Restore my journal → found → keychain → whose → Everything's back → lock with own id; password
unlock; Skip; Back; several + Choose another backup; Start fresh instead; online backup masked + sign-in prefill;
online among several; online Start fresh; Drive ask → found → password → whose → own id; Skip; declined; offline +
retry; no answer; none; online from Drive; iPhone Drive link; flag off ×3; Arabic layout; `maskedOwnerEmail`. Lock
tests updated for one password field. Maestro: `_restore_start`, `_restore_finish`, `_device_only_start_fresh`,
`_design_check_restore_password`, row 13 comment, README, run.sh; matrix rows 3, 26–30.
