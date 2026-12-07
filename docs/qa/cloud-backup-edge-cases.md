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
| Where a restore starts (2026-12-07, sign in first) | Frames still show the old Welcome "Restore from backup" button (pending update by the user) | Welcome: Sign in · Create account · Use on this device only, no Restore button (only the "Finish restoring" card for a restore cut short). Sign in → the account's own backup is offered before entering ("We found your backup from <date>", Restore / Start fresh, `backup/found_yours`), once per account per install; Create account → nothing; Use on this device only → Start fresh / Restore from backup (`auth/device_only_choice`) → iCloud or Google Drive (iPhone; Android is Drive) → list → unlock → this phone's device-only account | **changed** |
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
