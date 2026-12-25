# Cloud backup to iCloud / Google Drive — design

Status: draft 2026-12-06 (awaiting approval)
Repos: `balsm_app` (no API changes)

## Intent

Balsm is local-first: health data lives only on the phone (SQLCipher
`balsm.db` + the encrypted file vault). **A user who loses their phone loses
everything.** This feature gives every user a WhatsApp-style backup into
*their own* cloud account, so a new phone can be restored in full.

The backup is a safety net, not sync. Success = a user who drops their phone
in the sea installs Balsm on a new phone, and gets back every record and every
attached file with as little friction as possible — ideally without having
written anything down.

## Goals

- Full restore: **every table and every vault file**, now and as the schema
  grows, without anyone maintaining a table list.
- iPhone → iPhone restore with no password, by signing in to the same Apple
  account on the new phone (iCloud Keychain carries the key).
- Android: backup password **required** (decided 2026-12-06 — Block Store
  only returns the key if the user restored their Google device backup during
  phone setup, which many skip). When Block Store does return the key,
  restore needs no password; otherwise the password always works.
- Cross-platform restore (iPhone ↔ Android) through Google Drive, using the
  backup password.
- End-to-end encrypted: Apple, Google and Balsm cannot read the backup.
- Works for every Balsm account type: email OTP, password, Apple, Google and
  device-only (`docs/offline-account.md`). Backup target depends on the
  platform, never on how the user signed in to Balsm.
- Honest status: "Last backup: 2 min ago" means the bytes are in the cloud.

## Non-goals

- Live multi-device sync (CloudKit records per row, conflict resolution).
- iCloud on Android (no Apple SDK; CloudKit Web Services + browser Apple ID
  login is too fragile).
- Web and macOS backup (web has no keychain sync; macOS later if asked).
- Server-side AI or any server-side reading of backups.
- **"Export my records"** — a readable PDF / standard-format export the user
  can save to a visible folder and open in other apps or AI tools. Planned
  follow-up (also serves GDPR portability); not in this build.
- Phone-to-phone direct transfer.
- Backing up to iCloud and Google Drive at the same time (decided
  2026-12-06: one target at a time; iPhone users switch to Drive before
  moving to Android). Engine is per-target, so an "Also back up to Drive"
  option can be added later without redesign.

## Anti-goals (fails even if it "works")

- A backup that silently omits tables or files.
- A backup Balsm, Apple or Google can decrypt.
- A restore that needs a code the user never knew they had to keep.
- Plaintext health data written to disk at any step.
- Health data or file names in telemetry.

## Constraints

- Compliance per `Balsm-Core/NON_FUNCTIONAL_REQUIREMENTS.md:66-68`: HIPAA,
  GDPR, Egypt PDPL. iCloud / Drive servers are outside Egypt. **Open legal
  question:** whether an E2E-encrypted blob in the user's own cloud account
  counts as cross-border PHI transfer under PDPL. The setup prompt doubles as
  explicit consent either way (see Consent).
- iOS deployment target 15.0. Apple developer team ownership is settled
  (enables the iCloud/CloudKit entitlement).
- Telemetry only through `AnalyticsLogger`, never PHI (`flutter-log-telemetry`).
- RTL: `EdgeInsetsDirectional` only. Dart: declarative collections, no `for`
  loops for transforms.

## Current state (what exists, what changes)

`packages/core/lib/src/backup/` is half-built and **never reachable by users**
(`BackupSettingsScreen` route not referenced; `storage_sheet.dart:27` says
backup is not wired):

| Piece | Today | This design |
|---|---|---|
| Snapshot | `snapshot_service.dart` — JSON of 12 hand-listed tables, no files | **Replaced** by whole-DB export + vault files |
| Encryption | `blob_codec.dart` AES-256-GCM, key = Argon2id(recovery code) | Codec kept for wrapping; key model replaced (below) |
| Key | Recovery code is the only key | Random backup key in synced platform keychain; password (required on Android, optional on iPhone + iCloud) |
| Drive | `drive_backup_adapter.dart`, `appDataFolder`, needs Google *sign-in* session | Kept; auth becomes a Drive-only authorization independent of Balsm login; works on iOS too |
| iCloud | `icloud_backup_adapter.dart` throws | New CloudKit adapter via native Swift bridge |
| Adapter API | upload / download / hasBackup | Adds list, delete, manifest handling |
| Scheduling | `BackupDebouncer` (1 h after changes) | Kept + OS background task daily |
| Blob naming | `balsm-backup-<userId>.aes` | Keyed by a backup id, discoverable without a Balsm login |

Assumption: no user holds a restorable old-format backup (screen unreachable,
recovery code never shown). Old `balsm-backup-*.aes` blobs found in Drive are
ignored and deleted after the first successful new backup.

## Approaches considered

1. **One encrypted archive per backup** (zip DB + files, upload whole).
   Simplest; re-uploads every photo/PDF each time — slow and data-hungry once
   users attach records. Rejected.
2. **DB snapshot + files uploaded once each (chosen).** Each backup uploads
   one encrypted copy of the whole database; vault files are uploaded once
   under content-derived names, later backups add new ones and drop deleted
   ones. Close to WhatsApp (msgstore + media). Whole-DB copy removes the
   hand-maintained table list that caused today's 12-table gap.
3. **Live per-row sync** (CloudKit records / Drive API). True multi-device
   sync; needs conflict handling; overkill for the lost-phone goal. Rejected.

Key custody options considered: recovery-code-only (today — users lose codes,
defeats the goal); no app encryption, rely on Apple/Google (WhatsApp default —
readable by provider, weak for PHI); Balsm-held key (breaks local-first,
adds regulatory exposure). **Chosen: platform keychain + backup password (required on Android, optional on iPhone + iCloud).**

## Decided design

### Targets

| Platform | Default | Option |
|---|---|---|
| iPhone | iCloud (CloudKit private DB) | Google Drive (`appDataFolder`) |
| Android | Google Drive (`appDataFolder`) | — |

- On iPhone, choosing Drive requires setting the backup password first
  (otherwise a later move to Android can't decrypt — see Keys).
- Switching target on iPhone runs a full backup to the new target; after it
  succeeds, the app offers to delete the old target's backup.
- Drive auth: a Google authorization requesting only `drive.appdata`, with
  its own account picker, independent of the Balsm login method. Email /
  Apple / device-only users on Android get Drive this way.
- iCloud: CloudKit private database in the app's container, via a small
  native Swift platform channel (no third-party plugin). Chosen over iCloud
  Drive files because CloudKit confirms upload completion (honest status) and
  works when iCloud Drive is switched off. Requires a signed-in iCloud
  account; storage counts against the user's iCloud quota.

### Keys

- **Backup master key (BMK):** random 256-bit, generated on first backup.
- **Custody:**
  - iOS: `flutter_secure_storage` with the synchronizable option →
    iCloud Keychain (E2E).
  - Android: Google Block Store via a small native Kotlin channel, with
    "back up to cloud" on — a convenience copy so most restores skip the
    password. Block Store is E2E only when the device has a screen lock, so
    on a device without one the BMK is *not* put in Block Store (my call);
    the required password covers restore.
- **Backup password:** user-chosen. The BMK is wrapped with
  Argon2id(password) (reuse `backup_key_derivation.dart`) and the wrapped key
  is stored in the backup manifest. Needed for cross-platform restore, and the
  fallback if the keychain copy is lost (e.g. iCloud Keychain off — iOS gives
  no way to detect this).
  - **Android:** required to turn backup on.
  - **iPhone + iCloud:** optional; setup recommends it ("Add a password so
    you can restore even if…") and Settings shows a banner until it is set
    or dismissed.
  - **iPhone + Drive:** required (a later move to Android needs it).
  - The app never stores the password; users are told plainly that a
    forgotten password plus a lost keychain copy means the backup can't be
    opened, and can change it any time from Settings while they still have
    the phone.
- Changing the password re-wraps the BMK only (no re-upload). Removing it is
  allowed only on iPhone + iCloud.
- **Recovery key (added 2026-12-08, design 1.7, 5.4, 5.5, R2.5–R2.6):**
  offered only when the BMK cannot sync by itself (Android without a screen
  lock, where Block Store is not used; iOS cannot tell when iCloud Keychain is
  off, so it is never offered there). 120 random bits shown as 24
  Crockford-base32 characters in six groups of four (the design's 24
  characters; input forgives dashes, spaces, case, O/I/L). The BMK is wrapped
  with it exactly like the password (Argon2id m=64 MiB t=3, AES-256-GCM) into
  a separate optional header slot `recoveryKey` (authenticated as part of the
  header AAD; older readers ignore it). The plain key is shown once and never
  stored or logged; the phone keeps only `{backupId, wrapped, savedAt}` or a
  `revoked` tombstone, which every run writes into the header (so a failed
  rewrite is finished by the next run and a revoke is never undone). Making a
  new key replaces the old one; "show again" means a new key. A takeover keeps
  the header's slot unless the new owner made its own; a phone that finds its
  backup owned elsewhere forgets its record.
- Sub-keys derived from BMK via HKDF: one for the DB snapshot, one for file
  encryption, one for file naming (HMAC).
- The local DB key (`balsm.db.key.v2`) and per-user vault keys
  (`balsm.file_key.<userId>`) stay device-only, unchanged.

### Backup layout (same on both targets)

```text
backup/<backupId>/
  manifest            AES-GCM(BMK-derived) JSON, plus plaintext header:
                      format version, created-at, device model, platform,
                      app version, wrapped-BMK (if password set), size,
                      owner tags (added 2026-12-07, below)
  db/<generation>     encrypted DB snapshot (history: see "Backup history")
  files/<name>        encrypted vault file; name = HMAC(naming key, plaintext SHA-256)
```

- `backupId`: random, stored next to the BMK in the synced keychain, and
  listed in the target so a new phone can discover it.
- Manifest (encrypted part): Balsm accounts on the device (id, type, display
  name), per generation: DB snapshot ref + size + schema version, and the set
  of file names it references with their vault path (userId + file name).
- DB snapshot: SQLCipher export into an attached database keyed with the
  snapshot sub-key — **no plaintext copy on disk**. Uploaded as-is.
- Files: decrypt from the vault, re-encrypt (AES-GCM, file sub-key, random
  nonce) in memory or streamed; upload only names not already present.
- Garbage collection: after a new generation uploads and its manifest is
  written, delete DB generations history no longer keeps and files no kept
  generation references.
- **Backup history (added 2026-12-08, design §4):** each generation in the
  encrypted body carries optional `createdAt`, `deviceModel` and
  `beforeRestore` (older manifests decode unchanged; an undated generation is
  kept only as one of the two newest). `retainGenerations` keeps the newest
  two (the old fallback guarantee), the newest of each of the last 7 calendar
  days, the newest of each of the 4 calendar weeks (Sunday–Saturday) before,
  and a copy saved before a restore for 35 days. Calendar days and weeks, not
  counted back from now, so a run keeps what the last one kept (counting back
  would let every newer copy push the weekly ones out). Only files are stored
  once; every copy has its own database snapshot. A run that owes erasure
  keeps no history at all. The container version stays 2: the new keys live
  inside the existing AES-GCM body.
- Write order: files → DB snapshot → manifest last. A half-finished backup
  never replaces the last good manifest.

### Scheduling

- Existing `BackupDebouncer`: backup ~1 h after data changes, and on app
  background if dirty.
- Daily OS background task (iOS `BGProcessingTask`, Android WorkManager).
- **Automatic backup frequency (added 2026-12-08, design 2.6):** Daily (the
  behaviour above), Weekly / Monthly (an automatic run waits until the last
  success is 7 / 30 days old), or "Only when I tap Back up now" (no automatic
  run; the background task is cancelled). Back up now and owed erasure always
  run.
- **Weekly health check (added 2026-12-08, design 4.1–4.3):** at launch, once
  a week, on Wi-Fi unless mobile data is allowed: download and decrypt the
  manifest, download the newest snapshot and open it with its key on a
  temporary file (deleted again), and check every file object it needs is in
  the store. The result and date are kept on the phone; a check that cannot be
  made (offline) records nothing. "Check now" runs it on demand.
- Wi-Fi only by default; "Use cellular" switch. "Back up now" button always
  allowed (uses cellular if needed).
- Failures retry with backoff; status shows the last *successful* backup time
  and, if older than 7 days, a warning.

- **Owner tags (added 2026-12-07):** the header lists, for each account in
  the backup (never a pending-deletion one), `base64url(HMAC-SHA256(key =
  UTF-8 "balsm.backup.owner.v1", msg = userId))` truncated to 16 bytes
  (unpadded). A signed-in phone recognises its own account's backup before
  any password; the raw id, email and health data never appear. The header
  is the body's AAD, so a changed or stripped tag fails decode; the tags are
  still only a hint until then, and the decoded owner is checked after
  unlock. Added as an optional JSON key: the container version stays 2,
  older readers ignore it, and a header without it means "owner unknown"
  (listed with other accounts' backups). The writer fills it on every run
  and keeps it on a password change.

### Restore

- **When offered (changed 2026-12-07, "sign in first"; the design frames
  still show the old Welcome "Restore from backup" button and are pending
  update by the user):** Welcome shows only Sign in · Create account · Use
  on this device only (plus the "Finish restoring" card for a restore cut
  short).
  - **Sign in** (online account): after sign-in succeeds and before
    entering the app, the app looks in the platform's cloud (iCloud on
    iPhone; Google Drive on Android via the existing silent → interactive
    `drive.appdata` authorization — declining it just enters the app). A
    backup whose owner tags name this account → "We found your backup from
    <date>" (device name on the card), Restore / Start fresh. Restore runs
    the restore flow on it (keychain / Block Store key, else the password);
    no someone-else page, since it is the same account. Only other
    accounts' backups (or of unknown owner) → no prompt; they are listed
    under "Other backups" in Settings › Backup › Restore from backup, where
    picking one runs the someone-else page. None → straight in. Asked once
    per account per install (the account's owner tag is remembered; Start
    fresh included); offline is retried at the next sign-in.
  - **Create account:** no restore prompt.
  - **Use on this device only (detection first, 2026-12-07; frames pending
    the user's update):** a brief check (at most 5 s, never blocked by a
    network error, no prompt) before setup:
    - iPhone: Balsm backups in the private CloudKit database of the phone's
      iCloud account (iCloud unavailable or signed out = none). Found → "We
      found your backup from <date>" (device card; newest first, older ones
      behind "n other backups") → Restore (iCloud Keychain key, else the
      password) / Start fresh.
    - Android: Block Store asked whether any Balsm backup key exists (a
      yes/no; no key read, no consent UI; Drive is not asked). Yes → "You
      have a Balsm backup in Google Drive" → Connect Google Drive (the
      existing interactive `drive.appdata` authorization → search → list →
      unlock / restore) / Start fresh. Connected but nothing in Drive → "No
      backup found", then Start fresh continues to setup.
    - Nothing found, timeout or error → straight into the device-only setup
      (no choice screen). Its foot has "Restore from a backup": the manual
      path (iPhone: iCloud or Google Drive; Android: Drive) for what the
      check cannot see (Drive on an iPhone, a cleared Block Store).
    - Restored as before: the restored account becomes this phone's
      device-only account with the backup's own id; no someone-else page (no
      account on the phone). An online account's backup is not restored as
      device-only: "This backup belongs to <email> — sign in to restore it"
      opens sign-in with the email filled in, and the sign-in prompt above
      then offers it.
  - Flag off: sign-in asks nothing; Use on this device only looks the same
    way (the earlier rule already offered a restore whenever a backup was
    discoverable), and the setup's "Restore from a backup" stays on Android
    only (Drive cannot be searched without asking, so turning the flag off
    never strands a backup).
- **Key resolution:** BMK from the synced keychain if present → else ask for
  the password → else the backup can't be decrypted (explained plainly).
- **Steps:** download manifest → latest DB generation (fall back to previous
  if corrupt) → re-key into a fresh local `balsm.db` with a new local key →
  drift migrations bring the schema up → download files, decrypt,
  re-encrypt into the vault with new per-user vault keys → progress UI,
  resumable if interrupted.
- **Accounts after restore:** device-only accounts come back as device-only,
  under their own account id (the patient sets a new password), so restoring
  the same backup onto that account later is recognised as the same account.
  Server accounts come back with their data and require the user to sign in
  to that same Balsm account before entering (the app prompts with the
  account's email / provider from the manifest).
- After restore, the device keeps backing up to the same `backupId` and
  **takes it over** (my call — one active phone per backup, like WhatsApp).
  The manifest header carries the writing device's install id; the restored
  phone writes its id on its first backup. Before every backup a phone reads
  the manifest header: if another device owns it, it stops backing up and
  shows "This backup is now used by your other phone" with a "Back up this
  phone separately" action that creates a new `backupId`. GC only runs for
  the owning device, so two phones never delete each other's data. The
  restore screen lists every `backupId` found (device model + last backup
  date) when more than one exists.
- **Care-team sync after restore** (my call): the restored outbox and sync
  cursors are discarded; once the user signs in, synced categories are
  re-pulled from the server, which is their source of truth.
- **Can't or won't sign in to the original server account** (deleted
  account, lost email, signs in to a different one) (my call): the user is
  offered to keep the data as a device-only account, using the existing
  owner re-key flow (`rekeyOwner`), or to discard it. Data is never locked
  out.
- Restoring onto a phone that already has Balsm data (changed 2026-12-08,
  design R4.2/4.6/4.7) asks first: **Add what's missing** (default) or
  **Replace**. Add what's missing merges without changing or removing
  anything: the snapshot is staged, opened as the app's database (so its
  schema is upgraded first), other accounts' rows are dropped from it, the
  backup's own self profile takes the phone's self profile id and default
  groups take the phone's ids, then rows whose primary key the phone lacks are
  inserted (`INSERT OR IGNORE`, parents before children, one transaction, the
  append-only guards untouched); the phone's row wins any conflict. Sync
  state, caches, the profile selection and map packs are never merged. Files
  go first, only names the owner lacks. No swap, no takeover: the phone keeps
  its own backup. Replace (ticked confirmation) first backs up the phone as it
  is, marked `beforeRestore`, so it stays in history to undo; if that cannot
  be saved the patient may retry or deliberately replace without a copy.
- Someone else's backup, picked while signed in, is merged as a separate
  family profile of the signed-in account (never into its own profile, never
  a replace).
- A copy from the history can be restored (Add what's missing or Replace);
  a replace of an older copy cut short is finished with that same copy.

### Consent and settings

- After onboarding, a one-time prompt: "Back up to iCloud / Google Drive?"
  explaining what is stored and that it is encrypted. Accepting records a
  local consent timestamp (PDPL record); declining leaves backup off with a
  quiet reminder in Settings.
- **Storage sheet is the target picker** (decided 2026-12-06, follows the
  design `storage.jsx` `StorageSyncSheet`): provider cards This device
  (always on) / iCloud / Google Drive / Balsm Cloud ("Coming soon"); picking
  one connects and moves the backup there. iCloud card shown on iPhone only.
  This replaces the current Flutter port's per-category cloud map, which the
  design no longer has. Status line under the active card (last backup).
- **Storage breakdown** in the same sheet (design "Breakdown"): one row per
  category with size + usage bar, then totals. Rows: Lab tests, Scans,
  Reports (`health_record.type` lab / scan / report, excluding check-in
  photos; pregnancy scans count as Scans, pregnancy docs as Reports),
  Prescriptions (`prescription.attachment_path`), Care team files
  (`care_provider_file.path`), Check-in photos (`health_record.source =
  'check-in'`), Health data (the database file — vitals, meds, check-ins,
  symptoms, profile; one row), Other (vault files nothing references), so
  rows always sum to the total. Sizes come from on-disk file sizes (no
  decryption). Totals: "On this phone: X MB" and "Backup: X MB"; with Drive,
  the real account quota ("2.1 GB of 15 GB used", Drive `about.storageQuota`);
  with iCloud no quota (Apple exposes none) — never a made-up "of 5 GB".
- Settings → Backup (wire the existing `BackupSettingsScreen` route; also
  reachable from the Storage sheet): on/off, last backup + size, Back up now,
  Use cellular, set / change / remove password, Delete backup.
- **Delete backup** deletes the whole `backupId` from the target.
- **Account deletion** (GDPR erasure) (my call): if it was the only account
  on the phone, the whole `backupId` is deleted. On a multi-account phone, a
  new generation is written without that account, then **every older
  generation and every file referenced only by the deleted account is
  purged immediately** — the "keep previous generation" rule is suspended
  for that run so no copy of the deleted account survives. If offline, this
  runs at next launch; if it can't run, the user is told how to remove the
  backup from iCloud / Google settings.
- A backup covers the whole phone, all accounts and family profiles on it —
  the same people who can open the phone can restore it (my call; mirrors
  the device itself).
- Feature flag `cloud_backup` (PostHog, per `docs/feature-flags.md`) gates
  the whole feature so it can ship dark and be turned on per country while
  the PDPL question is open.

### Telemetry

Via `AnalyticsLogger`: `backup_enabled` (target), `backup_completed` (target,
duration, size bucket, files-uploaded count bucket), `backup_failed` (target,
error class), `restore_started` / `restore_completed` / `restore_failed`
(target, key source: keychain | password). No file names, table names or
counts of medical items.

## Lifecycle and edge cases (added 2026-12-06)

- **Removing a device-only account / "Forgot password? Start over"**
  (`remove_device_account.dart`, used by Profile and Unlock): if a backup
  exists, first offer "Restore from backup" (opens the restore flow). If the
  user removes anyway, automatic backup is **paused** before the data is
  deleted, so the next run can't overwrite the cloud copy with an empty
  phone. Turning backup back on while paused warns "Your backup from <date>
  will be replaced — restore it instead?".
- **Account deletion cancelled during the grace period:** the backup was
  purged at request time; on cancel, a full backup runs immediately (the data
  is still on the phone).
- **Existing users:** the consent prompt shows once on next launch for anyone
  already past onboarding when the flag turns on (not only right after
  onboarding).
- **Restore later:** Settings → Backup has "Restore from backup" (same flow,
  with the replace-my-data confirm), not only the first-launch entry.
- **Free space:** before restore, and before each backup's DB export, check
  free space against the manifest sizes (restore: DB × 2 + all files; backup:
  DB size). Short → "Free up X on this phone" (`lowSpace` status), nothing
  written.
- **First-backup progress:** the Storage sheet shows "Backing up N of M
  files" while a run uploads; runs resume across app sessions because
  uploaded objects are skipped.
- **Flag switched off after users enabled backup:** new backups stop and the
  backup UI hides, but the cloud backup is untouched and Restore (Use on
  this device only → Restore from backup when a backup is found, and a
  "Your backup in X is kept · Restore" row in the Storage sheet) stays
  reachable. Turning the flag off never strands data.

## Release checklist (added 2026-12-06)

- Privacy policy (`website/src/app/[locale]/privacy`, en + ar): backup to the
  user's own iCloud / Google Drive, E2E encrypted, Balsm can't read it,
  how to delete it.
- App Store privacy labels and Google Play Data safety form updated.
- Google OAuth consent screen covers `drive.appdata` (verification if
  required).
- iCloud / CloudKit entitlement in all provisioning profiles; CloudKit
  `BackupObject` schema deployed to Production.
- Device test matrix passed (see plan): iPhone → iPhone (iCloud),
  Android → Android with and without Google device restore, iPhone (Drive)
  → Android with password, storage full, killed mid-backup, two phones on
  one backup, Start over with a backup present, deletion cancelled.

## Follow-ups (not in this build)

- Reminder notification when backup is off or older than 7 days (design §9
  "Remind me if a backup is overdue"; the app has no local-notification
  support yet, so the setting is not shown).
- The recovery key's "Save as PDF" (no PDF generation in the app yet; Copy is
  there).
- PostHog dashboard + alert on `backup_failed` rate.
- Cleanup of orphaned uploads from runs that never completed (e.g. under
  quota).
- Show backup size before a restore starts downloading.
- "Also back up to Drive" (dual target), "Export my records".

## Left to the builder

- CloudKit record types and how the layout above maps onto them (assets vs
  records); Drive file naming within `appDataFolder`.
- Native channel shapes (Swift CloudKit, Kotlin Block Store) and the chosen
  background-task package.
- Streaming vs in-memory encryption thresholds for large files.
- Exact copy, screen layouts (follow the Claude Design project), and the
  password strength rule.
- Test strategy (fake adapters in core; integration tests on device).
- Android Auto Backup: confirm `balsm.db` / vault are excluded or harmless
  (key isn't backed up, so a restored DB file is unreadable) and pick one.
