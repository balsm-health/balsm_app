# Cloud backup — edge cases: design vs app

Design: the "Cloud Backup" page of the Balsm App canvas (artifact 101891dd…, version 1796619075-9dbb:
`backup.jsx?v=12`, `backup-board.jsx?v=8`), compared with the copies the last ports read (`backup.jsx?v=8/10`,
`backup-board.jsx?v=5/7`). The only new frames are **7.10, 7.11, 7.12** (someone else's backup) plus a text variant
of 7.1; everything else in sections 3, 6, 7, 8 and 9 is unchanged since the last re-sync. Design renders of the new
frames: `docs/qa/evidence/cloud-backup/design-ref/{en,ar}-7.1{0,1,2}-*.png`.
(The `evidence/` folder named here and below is local only, not in git; the design canvas is the reference.)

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

## Remaining sections, pass 1: on existing backup logic (2026-12-08)

Source: the Cloud Backup design board (`backup-board.jsx?v=15`, `backup.jsx?v=20`, artifact version
1796706948-e362). Reference renders, iPhone + Android, en + ar: `evidence/cloud-backup/design-ref/pass1-*.png`.
Pass 1 ports what sits on the existing backup logic. Pass 2 (new core logic) owns version history (4.4–4.7), the
recovery key (1.7, 2.5, 2.6, 5.4, 5.5, R2.5, R2.6), "Add what's missing" (the merge restore of R4.2/4.6), and
the weekly "checked restorable" health check (4.1–4.3). Every entry that would lead to one of these is hidden, not
dead.

**Cleanup.** The design's Android behaviour has no silent Block Store look ("the link is the way in"), so core
`BlockStoreKeyStore.hasAnyKey`, its native `hasAnyKey` in `BlockStorePlugin.kt` and their tests are removed (the
"Detection first" notes above describe the earlier state).

### Signed-in restore (R1.1–R1.4, R1.10–R1.13)

| Frame | App before | Now |
|---|---|---|
| R1.1 "Looking for your backup…" · In iCloud · <Apple ID> | silent search, no screen (iCloud 8 s timeout) | **added** (`backup/found_yours` page): spinner, "Looking for your backup…", "In iCloud". The Apple ID is not known to the app, so it is left out. Nothing found: the page closes, no other screen |
| R1.2 "Restore your backup?", "We found a backup for <email>", one row (date, Newest, From <device> · <size>), skip note, "Backup in Google Drive? Look there", Restore / Skip for now | "We found your backup from <date>" + card, Restore / Start fresh | **changed** to the design (`restore.foundYours.restore`, `.startFresh` = Skip for now, `.drive` on iPhone only). The email is the sign-in's (`authEmail`); without one the body says "your account" |
| R1.3 "Choose a backup to restore", the newest picked | only the newest offered | **added**: all of the account's backups as radios (`restore.candidate.<n>`) |
| R1.4 note "There's another backup in the same cloud that belongs to someone else's account…" | not said | **added** when other accounts' (or untagged, older) backups are in the same cloud; they are never listed here |
| R1.7 online "Your backup may be in Google Drive" (Android first; iPhone from the link) | Android went straight to Google's prompt | **added**: Android asks first (`restore.drive.look` / `.skip`). The "Account: <email>" note is left out (the Google account is chosen in Google's own prompt) |
| R1.10 Drive declined, "You can look later from Profile › Storage & sync…" | straight in, no screen | **added** (Try again asks again; Continue is remembered) |
| R1.11 slow, "Continue without waiting", "We'll keep looking and tell you on Home" | 8 s timeout, then in silently | **added**: after 4 s the note and the button; the look carries on and a backup it finds goes to Home (R3.9) |
| R1.12 offline / R1.13 "We couldn't reach <cloud>" | straight in, no screen | **added** with the design's copy ("we'll check once you're back online…", "we'll keep trying"): Continue is not remembered; the app looks again once online (or after 30 s for no answer) and offers what it finds on Home, in this app run; the next sign-in looks again too |

### Restoring from Settings (R4)

| Frame | App before | Now |
|---|---|---|
| R4.1 "Restore from a backup": Your backups in <cloud> (rows open), Other backups in the same cloud ("Another account's backup · <device> · <date>. Opens only as a separate profile…"), Somewhere else › Look in Google Drive (iPhone), "Restoring never removes anything without asking" | "Welcome back" card list with radios + Restore; one own backup went straight to unlocking | **changed** to the list (`restore.candidate.<n>`, `restore.otherBackups`, `restore.lookDrive`); always shown signed in. Drive with nothing: "No backups in Google Drive · We looked in your Google Drive" (the Google account's email is not known). The resume card at its top is not shown: a restore cut short is picked by itself, as before |
| R4.2 "This phone already has your journal", Add what's missing (default) / Replace | "Replace the data on this phone?" sheet | **changed** to a page (`backup/restore_onto`) with Replace only, already picked; **Add what's missing is omitted (pass 2)**, so the body says restoring replaces what's on the phone |
| R4.3 Replace: warning "we save a copy of this phone to your backup history", tick "I understand anything added after <date> will be removed" | sheet Replace / Cancel | **changed**: the tick (`restore.replaceAck`) gates Continue (`restore.replaceConfirm`); Back restores nothing and returns to the list. The history warning is **left out**: there is no backup history yet (pass 2). Order kept: the key is resolved first, then this page, before anything is written |
| R4.4 "This is <name>'s backup", only ever a separate profile; Add as a separate profile / Cancel | "This backup belongs to someone else" with Sign in as / family profile / Don't restore | **changed** for a backup picked before restoring (`restore.separate.add` / `.cancel`): no Sign in as. The note "can take his profile back by signing in on his own phone" is dropped (no such hand-back exists). Add then asks R4.3 too, because the existing restore replaces this phone's database (merging is pass 2). After signing in to another account with restored data waiting, the 7.10 choice page stays |
| R4.5 "<name> is now a separate profile", person card tagged "Separate profile" | "… is now a family profile" | **changed** copy and tag |

### Restoring and after (R3)

| Frame | App before | Now |
|---|---|---|
| R3.1 / R3.2 progress, Stop | as designed | matches |
| R3.3 slow: "about 25 minutes left. Wi-Fi will speed it up. You can put the phone down…" | none | **added** after 12 s without progress: "Your connection is slow. Wi-Fi will speed it up. Keep Balsm open and it carries on." No time left (unknown), and no "put the phone down" (the phone may suspend the app) |
| R3.4 "Waiting for the internet…", paused at N%, Try now | "The restore didn't finish" | **added** for a network error while restoring (`restore.tryNow`): carries on by itself when the phone comes back online. The percentage is left out (progress is per stage); "what's back is safe" became "Nothing on this phone is lost" (the engine puts the old journal back and keeps what it fetched). Stop asks with Keep restoring / Stop and finish later (`restore.stopLater`); later is offered again (Home, next launch, Settings) |
| R3.5 Everything's back, full length: profiles, records, attached files, medicines; "Getting the rest ready": reminders, offline maps, backup carries on, Face ID | title + date only | **changed**: the four counts, counted on the restored database (a zero or unreadable count is left out; counts are never logged), and "Backup carries on to <cloud>" when backup is on. Reminders, offline maps and Face ID are **left out**: the app has no reminder rescheduling to report, maps are not part of it, and there is no biometric lock |
| R3.7 "Let's finish restoring your backup" at next launch | only the Welcome card (signed out) | **added** for a signed-in app (`backup/restore_unfinished`, `restore.launch.continue` / `.later`), once per run. "stopped at 47%" is left out (only "unfinished" is recorded) |
| R3.8 Unfinished · on Home | none signed in | **added** (`RestoreResumeCard`, `restore.resume`) |
| R3.9 Found later · on Home | none | **added** (`restore.later`, Restore / Not now, both remembered): detectable with the existing discovery after "Continue without waiting" or the look again once online. Held for this app run only |

### Storage & sync, sections 2–8

| Frame | Design | App before | Now |
|---|---|---|---|
| 2.1 Storage & sync, full length | Cloud backup (status, Back up now, "only new files upload" line, privacy note), recovery-key card, Your clouds + hint, space on this phone, what syncs, Restore | same, without the "only new files" line | **changed**: the line added under Back up now when up to date (true: files are content-addressed). Key card hidden (pass 2) |
| 2.2 Google Drive holds the backup | head, Backup here, health card, Your backup (history, What's in), When (Automatic, mobile data, Remind me), password, backup key, required note, space, Stop or delete, Syncing here | head, Backup here, mobile data, password, note, space, Stop or delete, Syncing | **changed**: "Your backup" with "What's in your backup" (`backup.whatsIn`) and the incremental line. Health card, history, Automatic, Remind me and Backup key hidden |
| 2.3 iCloud holds the backup | as 2.2, with Add/Change/Remove password | as 2.2 | **changed**, as 2.2 |
| 2.4 iCloud not the backup | Connect, "Move your backup here", Syncing here | same | matches |
| 2.5 What's in your backup | sheet: backed up / not backed up / deletions note / Got it | none | **added** (`BackupActions.showWhatsIn`); "App preferences" dropped (not confirmed in the snapshot); "Face ID, lock code" became "notification permissions" (no biometric lock); "earlier copies" dropped |
| 2.6 Automatic backup | Daily / Weekly / Monthly / Manual | none | **not built**: core has no schedule setting; row hidden |
| 2.7 Disconnect a cloud | three lines, Disconnect, Cancel | same | matches |
| 2.8 Backup is off | off card + Turn on backup | same, plus kept-restore row and declined note | matches |
| 3.1 Running | % and MB of MB | % and files of files | matches (core reports file counts) |
| 3.2 Up to date | last backup · where · size | same | matches, plus the incremental line |
| 3.3 Overdue | "No backup for N days", last backup to X on <date> | "Your last backup was N days ago" | **changed** title and body (`formatBackupDay`) |
| 3.4 Offline | — | same | matches |
| 3.5 Paused for Wi-Fi, "Use mobile data this time" | — | no such state (core skips silently) | **not built**; existing paused card kept |
| 3.6 Low phone space | — | same | matches |
| 3.7 Google Drive full, "Manage Google storage" | — | same body, "Try again" | body matches; button stays Try again (no external link helper) |
| 3.8 iCloud full, no numbers, "Open iCloud settings" | — | no numbers, Try again | Try again kept; no numbers, quota never asked |
| 3.9 Signed out of Google | "You're signed out of Google Drive", Sign in to Google | "Can't reach your Google Drive" | **changed** copy, icon and button; the email is not known, so left out |
| 3.10 Signed out of iCloud | title, body, Open iPhone Settings | generic error | **added** (`signedout`, from CloudKit `noAccount`); no button (Balsm can't open iCloud settings) |
| 3.11 Needs the password (changed elsewhere) | Enter your backup password | Add a backup password | **not matched**: core's needsPassword means no password yet; card kept |
| 3.12 Another phone took over | "Back up from this phone instead" + "Use another account" | "Back up this phone separately", no sheet | **changed** label + "Back up from this phone?" sheet (`backup.takeRestoreFirst` / `backup.takeConfirm`), worded for the separate backup core starts (the other phone's is left alone). "Use another account" not built |
| 4.1–4.3 Health check | weekly restorable check | none in core | **not built**; card hidden |
| 5.1 Change password | full-screen step | sheet, same copy, rules, warning, tick, min 8 | matches as a sheet |
| 5.2 Remove password (iPhone + iCloud) | asks for the current password | confirm sheet | **not matched**: core can't check the current password |
| 5.3 Needs the password | unlock sheet + Forgot it? | opens Add password | not built (as 3.11) |
| 6.1 Space · Google Drive | phone by category, backup by category, Drive quota | phone by category, backup total, real quota | matches; backup by category left out (only its total is known) |
| 6.2 Space · iCloud | no quota number | note, no number | matches |
| 6.3 Space · backup off | phone only | same | matches |
| 7.1 Move to iCloud | fresh backup, delete old; Move / Cancel | plus "Move and keep the old copy" | **changed**: keep-old removed (one place at a time) |
| 7.2 Turn off · keep (default) | one sheet, keep / delete choice | two sheets | **changed** to one sheet (`backup.stopKeepCopy`, `backup.stopDeleteCopy`, `backup.stopConfirm`, `backup.stopKeep`), keep by default |
| 7.3 Turn off · delete | delete picked, red button | second sheet | **changed** (same sheet) |
| 7.4 Delete backup | "Delete … and stop backing up", phone stays | backup stayed on | **changed**: turns backup off, then deletes |
| 7.5 Another phone took over | sheet | direct action | **added** sheet (as 3.12) |
| 8.1 The three indicators | Backed up / In the next backup / Only on this phone | icon-only storage pill | **changed** to state icon + label (Meds header compact) |
| 8.2 On a record | pill on a record screen | pill on meds / vitals / care / medical headers | pill changed on those screens; records detail keeps its own row |
| 8.3 / 8.4 Detail sheets | "Where this is kept", "a backup is not a sync", Backup settings | category sheet | **changed** (`showWhereKept`); a Balsm Cloud row only for the care team while its mirror is on |

### Hidden until pass 2

- Signed-in / Settings: "Add what's missing" (R4.2), the backup-history warning on Replace (R4.3), the recovery key
  on unlock (R2.5/R2.6, already absent).
- Storage & sync: Backup history row (4.4–4.7), "checked restorable" health card (4.1–4.3), Backup key / Recovery key
  rows and the hub's key card (1.7, 5.4, 5.5), Automatic backup frequency (2.6), "Remind me if a backup is overdue"
  (section 9), "Use another account" on the another-phone card.

### Safety rules re-checked

Nothing is written before Restore this journal / the R4.3 tick + Continue / Add as a separate profile; someone
else's backup is only ever a separate profile, never merged; Back never discards (a paused restore can be left, the
engine has already put the phone back as it was, and it is offered again); Back stays blocked while unlocking and
restoring; device-only restores keep the backup's own id; password rules, one cloud at a time, iCloud without a
quota and Drive's real quota are unchanged; Balsm Cloud stays coming soon. The new counts on "Everything's back" are
shown only, never logged or sent; analytics gained `restore_paused` (cloud name only).

### Tests

App `restore_flow_test`: after signing in (Android asks first; Skip; one / several / hidden others; replace
confirm; Skip remembered; others only; none; this phone's; declined → Try again → Continue; offline → looks again
→ Home; no answer → Try again; iPhone slow → Continue without waiting → found later; iPhone Drive link; flag off;
device-only; a lying tag → separate profile; Arabic; `enterAfterSignIn`), replacing (tick gates Continue, Back to
the list), someone else's backup (separate profile only; Cancel → list; Add → replace → separate profile; Back on
replace; failed move + retry; device-only owner), Settings list (Android, iPhone Look in Google Drive → none,
Skip → list, Arabic), restoring (slow note; connection lost → Back asks → back online carries on; Try now; Stop and
finish later; Everything's back rows; zero counts), Home (no card; found later Not now / Restore / another
account's; unfinished card; next-launch page Later). Account module and storage sheet tests for sections 2–8.
Core: `block_store_key_store_test` (hasAnyKey group removed). Maestro: `_replace_confirm.yaml` (new),
`_restore_replace.yaml`, `_design_check.yaml` (+ en/ar env), `20-start-over-restore.yaml`,
`24-someone-elses-backup.yaml`, README, run.sh; matrix rows 18, 20 (re-run), 24, 25 rewritten, 31–35 added.

## Pass 2: new backup logic (2026-12-08)

Design: artifact version 1796706948-e362 (`backup.jsx`, `backup-board.jsx`). Everything pass 1 hid is now built,
except "Remind me if a backup is overdue".

| Case | Design | App | Status |
|---|---|---|---|
| Backup history (4.4) | a copy a day for 7 days, one a week for 4 weeks | `retainGenerations` (core): the two newest, newest per calendar day for 7 days, newest per calendar week (Sun–Sat) for 4 weeks, a pre-restore copy for 35 days; `BackupHistoryScreen` (`backup/history`, `backup.history`, `backup.history.version.<n>`) | **added**; note reworded: files are stored once, every copy has its own database snapshot |
| Picking an older copy (4.5) | modal, Nothing changes until you choose | modal (`backup.historyRestore` / `backup.historyCancel`) → restore flow with that generation → onto page with the copy's date | **added** |
| Add what's missing (4.6, R4.2) | default, keeps everything on the phone | `RestoreEngine.merge`: rows by primary key (`INSERT OR IGNORE`, parents first, one transaction), the phone's row wins, files only where missing; self profile and default groups fold into the phone's; sync state, caches, profile selection and map packs never merged; no swap, no takeover (`restore.ontoAdd`) | **added**; "Here's what came back" still counts the whole phone (the merge does not report what it added) |
| Replace (4.7, R4.3) | ticked, "we save a copy … to your backup history" | with backup on, a run marked `beforeRestore` first (keeps the copy being restored); if it fails: Try again / Replace without a copy (deliberate) / Cancel. With backup off the note says nothing is saved first | **added** |
| Someone else's backup (R4.4) | only ever a separate profile | merged as a separate family profile (`MergeAsSeparateProfile`), no replace; a backup profile already on the phone under another account is refused | **changed** (was replace + adopt) |
| Health check (4.1–4.3) | weekly, Check now, problem → Back up now | weekly at launch (Wi-Fi rule), manifest + newest snapshot opened on a temp file + every file object listed; a check that cannot be made records nothing ("Couldn't check right now") | **added** |
| Automatic backup (2.6) | Daily / Weekly / Monthly / Only when I tap | same; weekly/monthly wait 7/30 days after the last success; manual cancels the background task; owed erasure always runs. Footnote made truthful (no "at night while charging") | **added** |
| Recovery key (1.7, 5.4, 5.5) | only when the key can't sync; 24 characters; Copy, Save as PDF | Android without a screen lock (Block Store unavailable); never on iPhone (iCloud Keychain off cannot be detected). 120 bits, 6×4 Crockford base32, wrapped like the password into a separate header slot; shown once, applies only after "I've saved the key" (`recoveryKey.ack`/`.done`); remove (`backup.recoveryKeyRemove`) | **added**; no Save as PDF (no PDF generation in the app), no QR (not in the design) |
| Unlock with the recovery key (R2.4–R2.6) | Forgot password → Use your recovery key; wrong key error | `restore.useRecoveryKey` (only when the backup has one) → `restore.recoveryKeyField` / `restore.recoveryKeyUnlock`; a backup with only a recovery key goes straight there | **added** |
| Use another account (3.10 cta2) | opens Move to the other cloud | `backup.useAnotherAccount`, iPhone only (Android has no other cloud) | **added** |
| Remind me if overdue (§9) | toggle + notification | not built: the app has no local-notification support; adding a plugin and permissions is its own change | **not built** |
| Delete the cloud copy → hub | Restore row goes | `setHasKeptBackup(false)` after a delete; the hub updates at once | **fixed** (pass-1 bug) |

### Format and compatibility

Container version stays 2. New manifest keys are optional: `recoveryKey` in the header (AAD-bound), `createdAt`,
`deviceModel`, `beforeRestore` per generation in the encrypted body. A manifest from before (two undated
generations) decodes, lists and restores; its undated generations age out as the two newest are replaced. Older
apps reading a new manifest ignore the new keys (and restore the newest copy as before).

### Safety rules re-checked

Password rules, one cloud at a time, iCloud without a quota / Drive's real quota, Back never discarding, Back
blocked while restoring, device-only restores keeping the backup's id and the removal guard are unchanged. Nothing
is replaced without the ticked choice; Add never changes or removes a row or file. Pending-deletion accounts are
left out of every run, and no older copy is kept until their erasure is confirmed. The recovery key and health data
are never logged; analytics gained `backup_health_checked` (target, restorable) and `mode` (add/replace) on restore
events.

### Tests

Core: `backup_engine_history_test` (retention over 10 weeks of runs, GC, erasure, history listing, legacy
manifests, recovery key lifecycle, `verify`), `merge_restore_test` (real app schema: dose-event guards, FK order,
self fold, other owners, default groups, primary contacts, idempotence, orphan rollback, separate profile),
`restore_engine_test` (recovery-key unlock, chosen copy, resume, merge orchestration), `backup_service_test`
(frequency, saveBeforeReplace, health check, recovery key). App: `merge_round_trip_sqlcipher_test` (real SQLCipher
merge, `canOpen`, staged opener), `restore_flow_test`, `app_backup_prefs_test`; account module
`backup_history_key_health_test`, `backup_settings_screen_test`. Maestro 36–40 (not run on a device).

## Backup password scenarios, ported from the design (2026-12-12)

Design: artifact version 1797037730 (`backup.jsx` BkProtect, BkPassword, BkSettings "How it's locked",
BkKeyCard, BkRecoveryKey, BkRestoreUnlock, BkForgotPw, BkRecoveryEnter, BK_ERRORS.wrongpw). Rendered en + ar,
iPhone + Android: `evidence/cloud-backup/design-ref/password-<lang>-<ios|android>-<frame>.png` (frames 1.5–1.9,
3.11, 5.0–5.5, R2.0–R2.6, R5.1).

The design's new rule (`bkPwRequired`): the backup is locked with **the phone's key** by default (iCloud Keychain;
Google Block Store protected by the screen lock), WhatsApp-passkey style. A password is required only when that key
can't sync safely, and is otherwise an optional second lock. The recovery key is optional on every phone, for moving
between iPhone and Android.

### The rule as built, and the one place it is stricter than the design

| Phone | Design | App | Why |
|---|---|---|---|
| iPhone, iCloud | password optional | optional (unchanged) | key in iCloud Keychain |
| iPhone, Google Drive | password optional | **optional (was required)** | the key is in iCloud Keychain whatever the cloud; split custody (data in Google, key with Apple) is no weaker than iCloud + iCloud |
| iPhone, key can't sync / unknown | required | required | `keySyncs() != true` (an error or unknown counts as not syncing) |
| Android with a screen lock | optional | **required (kept)** | **safer variant, flagged:** Block Store deletes the key when Balsm is uninstalled (seen on device, matrix row 13: `Deleted restore credential for package`). A no-password Android backup could not be opened after reinstalling Balsm on the same phone, a common path. Until the key lives somewhere that survives a reinstall (e.g. a passkey in Google Password Manager), the password stays required on Android |
| Android without a screen lock | required | required | unchanged |

Core: `BackupService.passwordRequired()` (async, replaces `passwordRequiredFor(target)`): Android, or the key does
not sync. `backupPasswordRequiredProvider` for screens. `BackupKeyVault.keepSynced()` (now behind `keySyncs`):
"the key syncs" means the key **is** in the synced store, and a key made while the store was off (no screen lock
yet) is copied there once it is on. Without that, adding a screen lock later would have counted as syncing for a
key that never left the phone. Argon2id (m=64 MiB, t=3) and the 8-character minimum are unchanged.

### Frame by frame

| Frame | Design | App now | Status |
|---|---|---|---|
| 1.5 Locked with the phone's key | step after Where: hero, "Before your backup leaves this phone…", On a new phone (same account; Face ID / screen lock), privacy note, Add a password too, Moving between iPhone and Android?, Turn on backup | iPhone: `BackupProtectScreen` (route `backup/protect`, `backup.protectTurnOn` / `.protectAddPassword` / `.protectRecoveryKey`), same copy. Android: not shown (password required, see above) | **added** (iPhone) |
| 1.6 Key can't sync safely | "Turn on iCloud Keychain / Add a screen lock to skip the password", note where the setting is, Use a backup password instead | iPhone variant (`backup.protectRecheck` checks again, also on return to the app; `backup.protectUsePassword`). iOS can't open the Keychain setting for an app, and can't report Keychain off, so this shows only when the key can't be told to sync. Android variant not shown (its password is required anyway, "skip the password" would be untrue) | **added** (iPhone) |
| 1.7 Password, required | sheet copy names the reason (no screen lock / Keychain off) | iPhone: the design's Keychain-off copy (`passwordRequiredBodyIos`); Android: the existing "Your backup is locked with it…" (the design's "no screen lock" reason is not why Android needs it here) | **changed** (iPhone) |
| 1.8 Password, optional second lock | "Optional. Your backup is already locked with your phone's key…", Not now | same copy; "Not now" (`backup.passwordSkip`) returns to 1.5 | **changed** |
| 1.9 Recovery key at setup | from 1.5, saved, back to 1.5 | the row turns backup on, then opens the recovery key screen (the key is made for the backup just turned on; making it before backup is on would leave a key behind when the person backs out) | **changed order** |
| Rules, confirm, "saved it" tick, min 8 | 8+, both match, tick gates Save, "We can't get it back for you" | unchanged | matches |
| 2.x / 3.x privacy note | key: "locked before it leaves your phone, with a key only your own Apple devices hold"; password: "locked with your password" | the key line on any iPhone without a password (was iCloud only) | **changed** |
| iPhone "Add a password" banner (app-only) | none | removed (no password is now the design's normal state) | **removed** |
| 5.0 How it's locked (settings) | section "How it's locked": Your phone's key (On/Off + why), Change / Remove (when not required) or Add a password (optional / "Needed until…"), Recovery key (optional / saved on date), required note | `BackupLockSection` (`backup.phoneKey`, `.changePassword`, `.removePassword`, `.addPassword`, `.recoveryKey`), same copy; keeps the app's own "Remove recovery key" (`backup.recoveryKeyRemove`) so a key that leaked can be revoked | **changed** |
| 5.1 Change password | full step, "New backup password", Save new password | sheet, same copy | matches (as a sheet) |
| 5.2 Remove password | asks for the current password; platform copy | `backup/remove_password` sheet: iPhone copy, current password field (`backup.removePasswordCurrent`), Remove / Keep it; a wrong password says so and changes nothing. Core `removePassword(current)` unwraps the wrapped key with it and checks it gives this phone's key; refused while a password is required | **added** (was a plain confirm) |
| 5.3 Needs the password, changed on another phone | unlock sheet + "Forgot it? Start a new backup" | **not built**: the phone that backs up always holds the master key; another phone changing the password takes the backup over ("Another phone is using this backup"), and taking it back adopts that phone's wrapped key. The app's needs-password state means "a required password is not set" | not applicable |
| 3.11 status "Needs the password" | "Enter your backup password" | "Add a backup password" (unchanged): what the state means here | differs (as 5.3) |
| 5.4 Key stopped syncing, needs a lock | card: Turn on iCloud Keychain / a screen lock, or Choose a backup password | iPhone card (`backup.keyCardTurnOn` checks again and says where the setting is; `backup.keyCardPassword`). Android: the status card asks for the password (always required there) | **changed** (was "Save your recovery key") |
| 5.5 Password required (settings) | Off badge, Add/Change, required note | same, note: iPhone "…because iCloud Keychain is off", Android "A password is always needed on Android." | **changed** |
| Move iCloud → Drive | "Google Drive needs a backup password" | said only when a password is required and none is set ("A backup password is needed. We'll ask for one next.") | **changed** (design's line contradicts its own rule) |
| R2.0 Confirm with Face ID / screen lock | a confirm step before using the synced key | **not built**: the OS already asked for the old phone's screen lock / passcode when the key came to this phone (Block Store restore at setup, iCloud Keychain sync); a second prompt needs a new biometric plugin. The app unlocks with the synced key at once (R2.1) | not ported |
| R2.1 Unlocking | "Using your phone's key from iCloud Keychain / your Google account" | same copy | **changed** (copy) |
| R2.2–R2.4 password, wrong (hint after 2), forgot | as before | unchanged | matches |
| R2.5 / R2.6 recovery key | "Your old phone's key didn't reach this one, for example after moving between iPhone and Android…" | same copy | **changed** (copy) |
| R5.1 wrong password, many tries | after 5: keep trying / start fresh | unchanged (no lockout, no attempt limit: the password is checked on the phone against Argon2id, which is what slows guessing) | matches |
| Where | "In your own Apple / Google account." | same; Android's note about reinstalls kept (still true: the password is required there) | **changed** |

### Safety rules re-checked
Nothing is saved before the lock step is finished (Back on it saves nothing; the one-time ask comes back next
launch, as for a cancelled Google prompt). One cloud at a time, Back never discarding, nothing overwritten without
a choice, someone else's backup never merged, Balsm Cloud coming soon: unchanged. The password and recovery key are
never logged or kept in plain; the current password typed to remove it is only passed to `removePassword`.

### Tests
Core: `backup_key_vault_test` (keepSynced), `backup_engine_test` (removePassword: wrong, right, none),
`backup_service_test` (rule per platform and key state, runs pass it, removal refused while required). Account:
`backup_history_key_health_test` ("How it's locked" per platform and key state, remove with current password,
needs-a-lock card), `backup_settings_screen_test` (sheet copy, remove, no banner, move line, Back up to Drive on
iPhone), `backup_sheets_rtl_test` (lock step and remove sheet in Arabic). App: `backup_consent_sheet_test`
(Android required sheet, Cancel saves nothing, iPhone lock step, Not now, password too, key not syncing, recovery
key, Back), `storage_sheet_test`. Patrol: `backup_password_test` (lock step, then the optional sheet),
`icloud_signed_out_test`, `icloud_backup_restore_test` (Turn on backup instead of Skip). Maestro: 38a (key from the
cloud's screen on any phone), 40 (`backup.phoneKey`), README ids. Matrix rows 41–44.

## A second backup ("Also back up here", 2026-12-29)

The design now allows two clouds on an iPhone; "one cloud at a time" above no longer holds. The same backup (same id and
key) is written to both, one after the other.

| Case | What happens | Test |
|---|---|---|
| One cloud fails | The other is still written; each says how it stands | `second_backup_test.dart` |
| An account is deleted | Left out of both; owed until it is out of both | same |
| The password is removed | From the second first; when it cannot be reached nothing changes | same |
| Stop backing up here | Asks, deletes that copy, keeps the backup and its key; not saved when the delete fails | same |
| Disconnect the main cloud | The second carries on as the only one, with its own date | same |
| An older phone's copy is in the second cloud | Left alone until the patient agrees to replace it | same |
| Restore from the second cloud's history | Reads that cloud: each counts its copies for itself | `BackupVersion.cloud` |

Not tried yet on a real iPhone with a real Google account.
