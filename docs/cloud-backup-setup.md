# Cloud backup — platform setup

The encrypted cloud backup (`packages/core/lib/src/backup/`) copies the whole
phone (database, vault files, backup manifest) to the patient's **own** cloud,
end-to-end encrypted on the device first:

| Platform | Backup store | Master-key custody |
|----------|--------------|--------------------|
| Android  | Google Drive `appDataFolder` (`drive.appdata`) | Block Store (with a screen lock), plus a required password (Block Store loses the key on uninstall) |
| iPhone   | iCloud (CloudKit private database) or Google Drive | iCloud Keychain (synced), plus an optional password |

The Dart code is complete. This is the one-time console and platform
configuration that makes the stores usable. Until it is done, a run fails
gracefully (status "Couldn't back up"); nothing crashes.

The whole feature sits behind the `cloud_backup` feature flag
(`AppFlags.cloudBackup`, default **off**). With the flag off no backup runs,
the backup UI is hidden, and nothing is deleted: an existing cloud backup stays
restorable. See [feature-flags.md](feature-flags.md) to turn it on per
environment.

## 1. Google Drive (Android, and Drive on iPhone)

1. Create / select a project at <https://console.cloud.google.com>.
2. **APIs & Services → Enable APIs** → enable **Google Drive API**.
3. **OAuth consent screen**:
   - User type: External.
   - Add scope **`https://www.googleapis.com/auth/drive.appdata`** (requested
     in `store/drive_backup_store.dart`). The app only sees its own hidden folder,
     never the user's files.
   - Add test users while unverified.
4. **Credentials → Create OAuth client ID**, one per platform:
   - **iOS**: bundle id `app.balsm.health` (+ the `.dev` / `.staging`
     variants).
   - **Android**: package name + **SHA-1** of each signing key
     (`./gradlew signingReport` or `keytool`), for debug, dev, staging, prod.
5. Follow [social-sign-in-setup.md](social-sign-in-setup.md) for the client
   ids, `google-services.json` and the iOS URL scheme: backup authorizes the
   `drive.appdata` scope through the same native Google session as sign-in.

The consent prompt for the scope appears the first time a user turns backup on
(it cannot be silent). Each build variant's SHA-1 must be registered or the
silent authorization returns nothing.

## 2. CloudKit (iPhone)

The backup uses the **private** database of the container
**`iCloud.app.balsm.health`** (App ID `app.balsm.health`), with one record
type, `BackupObject`: `recordName` = object path, an `asset` field holds the
bytes (`app/ios/Runner/CloudKitBackupPlugin.swift`).

1. Apple Developer → Identifiers → the App ID: enable **iCloud** with
   **CloudKit**, and add the container `iCloud.app.balsm.health`. Then
   generate the **ad-hoc and App Store provisioning profiles** again and put
   them in the GitHub secrets (`APPLE_PROVISIONING_PROFILE`,
   `APPSTORE_PROVISIONING_PROFILE`). Do this **before merging to develop**,
   whatever the flags say: the app is signed with the entitlement, and
   `tool/ios_manual_signing.py` stops a build whose profile lacks it.
2. `Runner.entitlements` already lists the container. Keep it out of
   `Runner-Personal.entitlements` (a personal team cannot use CloudKit).
3. In the [CloudKit Console](https://icloud.developer.apple.com) open the
   container → **Development** environment → **Schema → Indexes**, record type
   `BackupObject` (it appears after the first run from a debug build, or
   create it with a `path` String field), and add on the `path` field:
   - a **Queryable** index (listing uses `path BEGINSWITH prefix`), and
   - a **Sortable** index.
4. **Deploy Schema Changes… → Production**. Without this step TestFlight and
   App Store builds fail every list call even though debug builds work, because
   they read the Production environment.

### Own-cloud sync (flag `own_cloud_sync`)

Sync uses the same container, but its own zones and record type, `SyncObject`. The steps, for Development and
Production, are in [own-cloud-sync-setup.md](own-cloud-sync-setup.md#icloud). Backup's record type, index and zone
stay as they are.

## 3. Android Block Store

The backup master key is kept with Block Store
(`com.google.android.gms:play-services-auth-blockstore`, wired in
`BlockStorePlugin.kt`) so a new phone signed in to the same Google account can
recover it. There is nothing to configure in a console; it needs Google Play
services (phones without them, such as recent Huawei models, have no cloud
backup) and the user's Google account with device backup enabled.

## 4. iOS Info.plist and background modes (`app/ios/Runner`)

The daily background backup is a `BGProcessingTask`:

- `Info.plist` → `BGTaskSchedulerPermittedIdentifiers` lists
  **`health.balsm.backup.daily`** (the same id as `kBackupDailyTask` in
  `app/lib/balsm_app/backup/backup_scheduler.dart`, registered in
  `AppDelegate`).
- `Info.plist` → `UIBackgroundModes` contains **`processing`**.

Android uses WorkManager periodic work under the same name. The manifest removes the
notification and foreground-service permissions the plugin brings: the run never shows a notification.

iOS mostly runs it while the device is locked. Once backup is on, `AppDelegate` (`keepReadableWhenLocked`) makes what
secure storage holds readable from the first unlock after a restart, in place. A build from before this change cannot
find those items, so never install an older build over a newer one on a device whose data matters.

One run stops after 9 minutes (`kBackgroundRunLimit`); what it uploaded stays and the next run goes on from there.

When backups run:

- Changes are sent together: 15 minutes after the first one, or on leaving the
  app. A requested deletion goes at once.
- The daily run is skipped when nothing was written since the last backup (at
  most three days). A backup that was cut short or is waiting stays owed and is
  finished by the next launch, connection change or daily run.
- iOS: the time of the next run is kept across launches (`backupNextRunAt`),
  and a run asks for extra time (`balsm/disk` → `beginExtraTime`) when the app
  is left. iOS picks the moment, and runs nothing after a force-quit.
- Android: not on a low battery; on Wi-Fi unless mobile data is allowed.

## 5. Android Auto Backup is off

`allowBackup="false"` and `data_extraction_rules.xml` exclude everything,
including `balsm.db` (+ `-wal`/`-shm`/`-journal`) and `vault/`. A database
restored by Android without its key would be unreadable and confusing; the
encrypted cloud backup is the only copy that leaves the phone.

## 6. Verify

- Turn on the `cloud_backup` flag, then **Settings → Backup & sync → Back up
  now**. The badge reads "Synced · just now".
- Drive: the account's *Settings → Manage apps* shows Balsm holding hidden app
  data. iCloud: *Settings → [name] → iCloud → Manage Account Storage → Balsm*.
- New phone: sign in, accept the restore offer, enter the backup password if
  one was set. Data returns.
- Delete the account (or use the dev "Delete now"): the account's data leaves
  the backup; deleting the last account on the phone deletes the whole backup.

## 7. Events and error reports

All through `BackupTelemetry` (core), with the names in `ProductEvent`. Values
are constants or coarse buckets: never a name, address, file, exact size, id or
exception text. `target` is `icloud` or `drive`.

| Event | When | Properties |
|---|---|---|
| `backup_offer_shown` | the one-time ask is shown | none |
| `backup_offer_declined` | it is answered no | `result`: `not_now`, `not_connected` |
| `backup_enabled` | backup is turned on | `target` |
| `backup_disabled` | backup is turned off | `target`, `action`: `keep`, `delete`, `disconnect` |
| `backup_cloud_switched` | the backup moved to another cloud | `target` (new) |
| `backup_second_enabled` / `backup_second_disabled` | a second cloud is added / stopped | `target` |
| `backup_completed` | a run finished | `target`, `duration_ms`, `size_bucket`, `files_bucket` |
| `backup_failed` | a run or a deletion failed | `target`, `error_class` |
| `backup_health_checked` | the backup was checked | `target`, `restorable` (redacted: not on the allowlist) |
| `restore_search_failed` | looking for backups failed | `target`, `error_class` |
| `restore_started` / `restore_completed` | a restore begins / ends | `target`, `mode` (+ `key_source` when completed) |
| `restore_paused` | the connection dropped | `target` |
| `restore_failed` | a restore failed | `target`, `mode`, `error_class` |
| `restore_kept_as_family` | added as a family profile | `target` |

Unexpected failures also go to crash reporting as a `BackupFailure` (stage,
error class, exception type) with the stack trace, once per app run each. The
original exception is never sent. Conditions the feature is made to meet (no
connection, full cloud, wrong password, another phone's backup…) are not errors:
see `isExpectedBackupError`. The background task reports unexpected failures
only; its product events are not sent.

## Release checklist

Tick every box before the `cloud_backup` flag is turned on for real users. The
console steps are described in sections 1-5 above.

- [ ] CloudKit container `iCloud.app.balsm.health` exists and the App ID has the
      iCloud (CloudKit) capability ([section 2](#2-cloudkit-iphone)).
- [ ] CloudKit Console: `BackupObject.path` has **Queryable** and **Sortable**
      indexes, then the schema is deployed to **Production**.
- [ ] Only for `own_cloud_sync`: `SyncObject` is deployed to **Production** as well
      ([own-cloud-sync-setup.md](own-cloud-sync-setup.md#icloud)). It does not hold up backup.
- [ ] iCloud entitlement is only in `Runner.entitlements` (personal-team builds
      have no iCloud) and present in the dev, staging and prod provisioning
      profiles.
- [ ] Google OAuth consent screen lists `drive.appdata` (submit verification if
      Google requires it) ([section 1](#1-google-drive-android-and-drive-on-iphone)).
- [ ] `Info.plist` has `BGTaskSchedulerPermittedIdentifiers`
      (`health.balsm.backup.daily`) and the `processing` background mode
      ([section 4](#4-ios-infoplist-and-background-modes-appiosrunner)).
- [ ] `cloud_backup` flag created in PostHog with fallback **off**
      ([feature-flags.md](feature-flags.md)).
- [ ] Privacy policy updated, English and Arabic, in the `website` repo (separate
      PR): backup to the user's own iCloud / Google Drive, end-to-end encrypted,
      Balsm cannot read it, how to delete it.
- [ ] In-app privacy, consent and disclosure texts approved, English and Arabic:
      with the flag on they say that health data also goes, encrypted, to the
      patient's own cloud.
- [ ] Release notes and store listing no longer say that data only stays on the device.
- [ ] A daily background backup seen to run on a real iPhone that stayed locked.
- [ ] App Store privacy labels updated.
- [ ] Google Play Data safety form updated.
- [ ] CHANGELOG has a line for this feature ending with the PR as a full
      Markdown link.
- [ ] Device test matrix passed:
      [qa/cloud-backup-test-matrix.md](qa/cloud-backup-test-matrix.md).

## Notes

- With **no password** the key is protected by the platform keychain only
  (iCloud Keychain / Block Store). A password adds a second factor that Balsm
  cannot reset: forgetting it makes the backup unrecoverable, by design.
