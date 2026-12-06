# Cloud backup device flows (Maestro)

Maestro flows for the rows of
[docs/qa/cloud-backup-test-matrix.md](../../../docs/qa/cloud-backup-test-matrix.md)
that one Android phone can run. A "new phone" is an uninstall + reinstall of
the same phone. Maestro cannot uninstall an app, so `run.sh` does the adb
steps (install, uninstall, flag override, logcat) between flows.

## Prerequisites

- Maestro CLI 2.x (`~/.maestro/bin/maestro`) and a JDK. `run.sh` sets
  `JAVA_HOME` to Android Studio's bundled JBR when it is not set:
  `export JAVA_HOME="/Applications/Android Studio.app/Contents/jbr/Contents/Home"`.
- One Android phone over adb, unlocked, with a Google account already on it
  (the Drive backup target). The flows never add or remove accounts.
  `SERIAL=<adb serial>` selects it (default `RKGL900W6FN`).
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
app's logcat) goes to `docs/qa/evidence/cloud-backup/maestro/<flow>/`.

## Files

| File | What |
|---|---|
| `_setup_device_account.yaml` | fresh install -> device-only account -> privacy consent |
| `_enable_backup_drive.yaml` | consent sheet -> Back up -> Google account -> backup password |
| `_add_fake_med.yaml` | adds the `TestMedAlpha` marker medication |
| `_make_backup.yaml` | the three above + Back up now, waits for "Last backup just now" |
| `_unlock.yaml` | relaunch + app-lock password |
| `_open_backup_settings.yaml` | Profile -> Storage & sync -> Backup settings |
| `_restore_start.yaml` | Welcome -> Restore from backup -> account -> newest backup |
| `_restore_finish.yaml` | lock password -> finish -> `TestMedAlpha` is back |
| `NN-*.yaml` | one per matrix row (`00` reproduces the Back up now finding) |

## Selector gaps (no product change made)

- Backup settings: "Back up now" and the status line are merged into one
  Semantics node with the whole "Backed up to" card, so the flows tap it by
  position (`50%,46%`) and read the status from the merged label.
- Backup password sheet: the two password fields have no label, hint or
  identifier; tapped by position.
- Restore "Choose a backup": entries read `<model> · <date>` with no time, so
  several backups from one day look identical; the flows take the first
  (newest).
