# Cloud backup device flows (Maestro)

Maestro flows for the rows of
[docs/qa/cloud-backup-test-matrix.md](../../../docs/qa/cloud-backup-test-matrix.md)
that one Android phone can run. A "new phone" is an uninstall + reinstall of
the same phone. Maestro cannot uninstall an app, so `run.sh` does the adb
steps (install, uninstall, flag override, logcat) between flows.

**iPhone rows use Patrol, not Maestro.** Maestro's bundled XCTest driver
targets iOS 14 and does not build with Xcode 27 (iOS 15 and up), so it cannot
drive a physical iPhone; Patrol's runner is a target in our own Xcode project.
See [integration_test/patrol/README.md](../../integration_test/patrol/README.md)
(`cloud_backup/` suites, iOS simulator and physical iPhone). These Maestro
flows stay for Android.

## Prerequisites

- Maestro CLI 2.x (`~/.maestro/bin/maestro`) and a JDK. `run.sh` sets
  `JAVA_HOME` to Android Studio's bundled JBR when it is not set:
  `export JAVA_HOME="/Applications/Android Studio.app/Contents/jbr/Contents/Home"`.
- One Android phone over adb, unlocked, with a Google account already on it
  (the Drive backup target). The flows never add or remove accounts.
  `SERIAL=<adb serial>` selects it; there is no default, as the runs wipe Balsm on it.
- The **dev flavor debug APK**, built from `app/`:

  ```sh
  fvm flutter build apk --debug --flavor balsm -t lib/brands/balsm/main_balsm.dart \
    --dart-define-from-file=env/shared.json --dart-define-from-file=env/balsm/dev.json
  ```

  (`APK=<path>` overrides the default
  `app/build/app/outputs/flutter-apk/app-balsm-debug.apk`.)
- The `cloud_backup` flag override. On a real phone Dev Config only opens with
  a shake, so `run.sh flag` writes `flutter.balsm.flags.overrides =
  {"cloud_backup":true}` into the app's SharedPreferences with `run-as`
  (debug builds only). `run.sh install` / `reinstall` do it for you. Flows
  never use `clearState`, which would wipe the override.

**Running a row wipes Balsm's app data on the phone.** Accounts are
device-only (`qa.test.user@example.com`, no server) and the only data is a
fake medication, `TestMedAlpha`. Each install writes its own backup to the
Google account's Drive appData folder, and those backups stay there.

`DRIVE_ACCOUNT` (regex, default `.*@balsm\.health`) picks the Google account
in the chooser: `maestro test -e DRIVE_ACCOUNT='.*@example\.org' ...`.

## Running

```sh
app/.maestro/cloud_backup/run.sh all          # every row, then uninstalls Balsm
app/.maestro/cloud_backup/run.sh row 13       # one matrix row (with its setup)
app/.maestro/cloud_backup/run.sh flow 23-storage-breakdown.yaml   # one flow as is
app/.maestro/cloud_backup/run.sh reinstall    # uninstall + install + flag
```

Evidence (screenshots from `takeScreenshot`, JUnit XML, and for row 00 the
app's logcat) goes to `docs/qa/evidence/cloud-backup/maestro/<flow>/` (git-ignored).

## Files

| File | What |
|---|---|
| `_setup_device_account.yaml` | fresh install -> device-only account (Start fresh when a backup is found first) -> privacy consent |
| `_device_only_start_fresh.yaml` | right after "Use on this device only": waits for the "Account on this device" form (`emailField`), which opens at once; a backup found quietly shows as a card above it (`deviceOnly.found`, screenshot only) and is left alone |
| `_enable_backup_drive.yaml` | consent sheet -> Back up -> Google account (optional: Google skips the chooser once access is granted) -> backup password |
| `_add_fake_med.yaml` | adds the fake medication named by `MED_NAME` (required, no default: a flow's own `env` would win over `-e` and `runFlow` env); `_make_backup` passes `TestMedAlpha`, rows 36 and 39 `TestMedBeta` |
| `_make_backup.yaml` | the three above + Back up now, waits for "Your backup is up to date" |
| `_unlock.yaml` | relaunch + app-lock password |
| `_open_backup_settings.yaml` | Profile -> Storage & cloud (the screen, flag on) |
| `_unlock_backup.yaml` | backup password -> Unlock backup (when asked) |
| `_restore_replace.yaml` | restore over this phone's data: "Restore from a backup" list -> the newest (`restore.candidate.0`) -> password -> "This device already has your journal" (`_replace_confirm.yaml`) -> Everything's back -> Continue; fails on "This is <name>'s backup" |
| `_replace_confirm.yaml` | "This device already has your journal": pick Replace (`restore.ontoReplace`; Add what's missing is picked first), tick `restore.replaceAck`, then Continue `restore.replaceConfirm` |
| `_restore_add.yaml` | the same restore with "Add what's missing" (`restore.ontoAdd`, the default, no tick) -> Everything's back -> Continue |
| `_restore_start.yaml` | Welcome (asserts no Restore button) -> Use on this device only -> the form's "Restore from a backup" (`deviceOnly.restoreLink`) -> "You may have a Balsm backup in Google Drive" -> Look in Google Drive (`restore.drive.look`) -> Google account (Drive access only) -> "We found a Balsm backup", newest picked -> Restore (`restore.found.restore`); ends on the password or "Restore <name>'s journal?" |
| `_restore_finish.yaml` | "Restore <name>'s journal?" -> Restore this journal (`restore.whose.restore`, device-only setup only) -> Everything's back -> Continue -> one app lock password -> Open Balsm -> `TestMedAlpha` is back; no backup ask after a restore (backup turns itself on) |
| `design-check-en.yaml`, `design-check-ar.yaml`, `_design_check.yaml` | fresh install (English / Arabic) -> a screenshot of every new backup screen: backup ask, Where, password sheet, Storage & cloud, each cloud's screen, Disconnect sheet, restore list, password, Replace, Everything's back. Copy them to `docs/qa/evidence/cloud-backup/design-check/` |
| `consent-after-signup.yaml` | after `run.sh reinstall`: device-only account, then asserts the one-time backup ask appears within 20 s. Repeat it over several installs to check the ask is deterministic |
| `design-check-guard-{en,ar}.yaml` (`_design_check_guard.yaml`) | right after `design-check-<lang>`: Profile -> Remove this account -> a screenshot of the removal guard, then Back (nothing removed) |
| `design-check-restore-password-{en,ar}.yaml` (`_design_check_restore_password.yaml`) | after `run.sh reinstall`: Welcome (Arabic for `-ar`) -> Use on this device only -> "Restore from a backup" -> Look in Google Drive -> the backup found -> a screenshot of the password step; nothing restored |
| `NN-*.yaml` | one per matrix row (`00` reproduces the Back up now finding) |
| `18b-after-restore-check.yaml` | row 18's last steps alone (Meds shows the restored data with no relaunch), to re-check without another restore |
| `24-someone-elses-backup.yaml` | a backup made by `qa.test.user`, restored from Storage & cloud while `qa.other.user` is signed in: listed under "Other backups in the same cloud" (`restore.otherBackups`), then "This is <name>'s backup" before anything is restored (only ever a separate profile, no "Sign in as"), Cancel (back to the list), then Add as a separate profile -> "... is now a separate profile" (added beside this phone's journal, nothing replaced) |
| `36-restore-add-missing.yaml` | row 03's end state + `TestMedBeta` -> Restore from a backup -> Add what's missing -> both medicines are there |
| `37-replace-saved-copy.yaml` | row 03's end state -> Replace: the "we save a copy of this device" note, then the save and the replace; the saved copy in Google Drive's backup history. "We couldn't save this device first" fails the row |
| `38a-recovery-key-make.yaml`, `38b-recovery-key-restore.yaml` | The recovery key is optional on every phone (design 1.9, 5.0). 38a shows the key (Google Drive's screen -> `backup.recoveryKey`) and screenshots it; read the key from it and delete the screenshot. On a new phone 38b: password -> Forgot the password? -> Use your recovery key -> a wrong key's error -> Back (to "Forgot your backup password?") and in again with an empty field -> the key (`-e RECOVERY_KEY=...`, never stored in the repo) -> restored |
| `39-history-older-copy-add.yaml` | two copies (backup, `TestMedBeta`, backup) -> Google Drive -> Backup history -> the older copy -> Cancel, then Continue -> Add what's missing -> both medicines are there. Fails at the second copy if the history lists only one |
| `40-cloud-health-frequency.yaml` | Google Drive's screen: restore check (`backup.health`, Check now), how often (`backup.frequency.*`, back to Daily), how it's locked (`backup.phoneKey`, On or Off, and `backup.recoveryKey`). "Use another account" is iPhone only |

Not automated here (they need an online test account with a backup made by
it, and the flows use device-only accounts only): the restore offered right
after signing in ("Restore your backup?" / "Choose a backup to restore",
`restore.foundYours.*`, matrix row 25), and "This backup belongs to <email> — sign in to restore it"
on Use on this device only (`restore.onlineOwner.*`, row 26).

## Selectors

The flows tap the backup screens by their Semantics identifiers (Flutter
exposes them to Maestro as `id:`), not by position:

- Storage & cloud: `backup.status`, `backup.backUpNow`, `backup.keptRestore`,
  `restore.open`, `storage.profilesData` (its sheet: `storage.category.<id>`
  and `storage.profilesData.done`), and the "Your clouds" rows
  `backup.cloud.<icloud|gdrive|balsm-cloud>`, each opening that cloud's screen
  (Back with Maestro's `back`); the sheet's clouds `storage.connect.<target>` /
  `storage.disconnect`.
- A cloud's screen: `backup.cloudConnect` / `backup.cloudDisconnect`; on the
  cloud holding the backup `backup.backUpNow`, `backup.cellular`,
  `backup.changePassword` / `backup.addPassword` / `backup.removePassword`,
  `backup.stop`, `backup.delete`; on another cloud `backup.move` ("Move your
  backup here") or `backup.backUpHere` ("Back up to <cloud>"); "What's backed up here"
  rows `backup.syncing.<category>`; on every cloud `storage.profilesData`. Disconnect sheet: `backup.disconnectConfirm`,
  `backup.disconnectCancel`. Moving, the mobile-data switch, the password and
  Stop or delete are no longer on Storage & cloud itself.
- Restore errors: `restore.update` (Update Balsm, a newer backup),
  `restore.support` (Contact support, a backup that can't be opened).
- Backup ask: `backup.consentTurnOn`, `backup.consentLater`,
  `backup.where.<target>`, `backup.whereContinue`.
- Password sheet: `backup.password`, `backup.passwordConfirm`,
  `backup.passwordSaved` (the "I've saved my password" tick that Save waits
  for), `backup.passwordSave`.
- Welcome: `welcome.deviceOnly` (there is no Restore button on Welcome). Use on
  this device only opens "Account on this device" at once. A backup is looked
  for quietly there (iPhone: iCloud, at most 5 s, no prompt; Android looks at
  nothing by itself). An iCloud backup shows as a card above the form
  (`deviceOnly.found`, "Restore my journal" `deviceOnly.found.restore`). The
  form's foot has `deviceOnly.restoreLink` ("Restore from a backup", or "Backup
  in Google Drive?" under an iCloud card): "You may have a Balsm backup in
  Google Drive" `restore.drive.look` / `restore.drive.skip`; on an iPhone whose
  iCloud could not be looked at it asks where to look first
  (`restore.pickCloud.<icloud|drive>`). Found: `restore.candidate.<n>` (when
  several), `restore.found.restore` / `restore.found.skip`. Declined, offline,
  or no answer: `restore.tryAgain` / `restore.continueWithout`. After unlocking
  ("Unlocking your backup…"): a device-only journal shows
  `restore.whose.restore` and `restore.whose.startFresh` (one backup) or
  `restore.whose.other` (several); an online account's backup shows
  `restore.onlineOwner.signIn`, `restore.onlineOwner.other` (several),
  `restore.onlineOwner.startFresh`.
- After signing in (route `backup/found_yours`): Android first asks before
  looking in Google Drive (`restore.drive.look` / `restore.drive.skip`); iPhone
  shows "Looking for your backup…", and after a few seconds
  `restore.continueWithoutWaiting`. Found: `restore.candidate.<n>` (several),
  `restore.foundYours.restore`, `restore.foundYours.startFresh` (Skip for now),
  `restore.foundYours.drive` (iPhone: "Backup in Google Drive? Look there").
  Declined / offline / no answer: `restore.tryAgain`, `restore.continueWithout`.
- Home: `restore.later` card (`restore.later.restore`, `restore.later.notNow`)
  for a backup found after sign-in carried on; `restore.resume` for a restore
  cut short; at launch "Let's finish restoring your backup"
  (`restore.launch.continue`, `restore.launch.later`, route
  `backup/restore_unfinished`).
- Restore: with no account, `restore.candidate.<n>` (newest first, picked
  like a radio) and `restore.restoreChosen`. Signed in (Storage & cloud › Restore
  from a backup, route `backup/restore`): the account's backups as rows
  `restore.candidate.<n>` (tap opens), other accounts' under
  `restore.otherBackups`, iPhone `restore.lookDrive`. Then `restore.password`,
  `restore.unlock`, `restore.keep`, `restore.lockPassword`,
  `restore.lock` (Open Balsm; the email comes from the backup, `restore.lockEmail`
  only when it has none), `restore.done`.
- A phone that already has a journal: route `backup/restore_onto`,
  `restore.ontoAdd` (Add what's missing, picked first) / `restore.ontoReplace`;
  Replace needs `restore.replaceAck`; Continue is `restore.replaceConfirm`
  (Back restores nothing). With backup on, Replace saves this phone first
  ("Saving a copy of this device first…"); if it can't: `restore.saveFailedRetry`,
  `restore.replaceWithoutCopy`, `restore.saveFailedCancel`.
- Forgot the backup password: `restore.forgot` -> `restore.useRecoveryKey`
  (only when the backup has a recovery key) / `restore.tryAgain` (Try the
  password again) / `restore.startFresh`. Recovery key: `restore.recoveryKeyField`,
  `restore.recoveryKeyUnlock`; a backup with no password but a key goes
  straight there. A copy no longer in the backup: `restore.versionGoneClose`.
- A cloud's screen (history and key): `backup.health`, `backup.healthCheck`,
  `backup.healthBackUpNow`, `backup.history` (route `backup/history`) ->
  `backup.history.version.<generation>` -> `backup.historyRestore` /
  `backup.historyCancel`; `backup.frequency` ->
  `backup.frequency.<daily|weekly|monthly|manual>`; how it's locked:
  `backup.phoneKey`, `backup.addPassword` / `backup.changePassword` /
  `backup.removePassword` (sheet: `backup.removePasswordCurrent`,
  `backup.removePasswordConfirm`, `backup.removePasswordKeep`),
  `backup.recoveryKey` (route `backup/recovery_key`: `recoveryKey.copy`,
  `recoveryKey.ack`, `recoveryKey.done`, `recoveryKey.instead`),
  `backup.recoveryKeyRemove`; Storage & cloud's "Your backup needs a lock"
  card (iPhone, key not syncing): `backup.keyCardTurnOn` / `backup.keyCardPassword`;
- Turning backup on, iPhone (route `backup/protect`): `backup.protectTurnOn`,
  `backup.protectAddPassword`, `backup.protectRecoveryKey`; key not syncing:
  `backup.protectRecheck` / `backup.protectUsePassword`. Android goes straight
  to the required password sheet (`backup.password`, unchanged);
  `backup.useAnotherAccount`.
- While restoring: `restore.stop`; connection lost: `restore.tryNow`, and on
  Stop `restore.stopKeep` / `restore.stopLater`.
- Someone else's backup picked in Settings: `restore.separate.add` (adds it
  as a separate profile, replacing nothing) / `restore.separate.cancel`, then
  `restore.familyDone` on "... is now a separate profile". After signing in to another account with restored data
  waiting, route `backup/restored_other_account` asks
  `restore.mismatch.<signIn|family|cancel>`, `restore.mismatchContinue` (Back
  stays on it).
- Removal guard: `backup.guardBackUpFirst`, `backup.guardRemove` (Profile);
  `backup.guardRestore`, `backup.guardErase` (Unlock's Start over).

Restore list cards read "<cloud> · <date, time> · <size>" and "From <model> ·
This device · Password-locked", newest first; the flows take
`restore.candidate.0` (the newest). How to restore onto the phone is asked on
its own page (`_replace_confirm.yaml`, `_restore_add.yaml`).

Position fallback: the Meds header ("Medications / Your daily medicines / Add")
is one merged Semantics node, so `_add_fake_med.yaml` taps the + button by
position (88%,9%) when "Add" cannot be found.

