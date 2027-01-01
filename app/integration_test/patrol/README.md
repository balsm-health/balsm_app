# Patrol end-to-end tests

[Patrol](https://patrol.leancode.co) drives the real app from Dart and can tap
native iOS/Android UI (permission alerts, system sheets). Suites live here
(`patrol.test_directory` in `app/pubspec.yaml`):

| Folder / file | What |
|---|---|
| `sign_in_test.dart` | a new account accepts the privacy notice, then lands in the app (API fakes) |
| `demo/` | demo-readiness cycle against the local Cloud-mode API, in Arabic |
| `cloud_backup/` | cloud backup on an **iPhone** (simulator), the iOS half of [docs/qa/cloud-backup-test-matrix.md](../../../docs/qa/cloud-backup-test-matrix.md). Android keeps its Maestro flows in `app/.maestro/cloud_backup/` |
| `own_sync/` | the iCloud store of own-cloud sync against **real iCloud**, on a simulator signed in to a TEST Apple Account; runs only with `--dart-define=PATROL_ICLOUD=true`. Run it after every change to `ios/Runner/CloudKitSyncPlugin.swift`: a pretend cloud cannot show how iCloud reports errors |

Maestro cannot drive a physical iPhone with the current Xcode (its bundled
XCTest driver targets iOS 14; Xcode 27 builds for iOS 15 and up). Patrol's iOS
runner is the `RunnerUITests` target of our own Xcode project, so it builds
with our deployment target (15.0), team and settings.

## Setup (once)

```sh
fvm dart pub global activate patrol_cli      # puts `patrol` in ~/.pub-cache/bin
export PATH="$PATH:$HOME/.pub-cache/bin"
export PATROL_FLUTTER_COMMAND="fvm flutter"  # patrol must build with the pinned Flutter
patrol doctor
```

The iOS wiring (already committed): `ios/RunnerUITests/RunnerUITests.m`
(`PATROL_INTEGRATION_TEST_IOS_RUNNER`), the `RunnerUITests` UI-testing target
(target app Runner, iOS 15.0, team 56V9N23Y78, the `xcode_backend build` /
`embed_and_thin` script phases, user script sandboxing off, Flutter's
`Debug/Release.xcconfig` as base configuration like Runner, and patrol with
the other plugins from `FlutterGeneratedPluginSwiftPackage`), and a testable
in the `balsm` scheme. No Podfile target: every plugin comes through Swift
Package Manager here (Patrol's docs add `target 'RunnerUITests'` to the
Podfile for CocoaPods projects; its xcconfig would replace Flutter's and
leave `FLUTTER_ROOT` unset). Android: `android/app/build.gradle.kts` (PatrolJUnitRunner)
and `MainActivityTest.java`.

## Cloud backup on the iOS simulator

All commands from `app/`. The flavor is `balsm` (scheme `balsm`, configuration
`Debug-balsm`); the dev environment comes from the same define files as every
dev build. The `cloud_backup` flag is off by default: the tests switch it on
with the Dev Config override (`FeatureFlags.setOverride`), never by changing
the default.

```sh
SIM=<simulator udid>     # xcrun simctl list devices | grep "iPhone 17"
# Screenshots (optional): the host takes them with simctl when a test asks.
integration_test/simctl_shot_watcher.sh $SIM ../docs/qa/evidence/cloud-backup/patrol-ios-sim &

patrol test --device $SIM --flavor balsm \
  --dart-define-from-file=env/shared.json --dart-define-from-file=env/balsm/dev.json \
  --target integration_test/patrol/cloud_backup/device_only_setup_test.dart \
  --target integration_test/patrol/cloud_backup/backup_password_test.dart \
  --target integration_test/patrol/cloud_backup/icloud_signed_out_test.dart \
  --target integration_test/patrol/cloud_backup/arabic_storage_test.dart
```

Every test starts as a reinstall: `simulateReinstall()` in
`cloud_backup_kit.dart` deletes the app's preferences and its Documents /
Application Support files and keeps the keychain, which is what deleting and
reinstalling does on an iPhone (so the boot's reinstall repair runs too). This
replaces Patrol's `--full-isolation`, which deletes the app through the home
screen and in our runs sometimes left it installed (the next test then opened
Unlock). It works the same on a physical iPhone.

Use a simulator that is **not signed in to iCloud** for these: they assert
what a phone with no Apple Account sees.

| File | Covers (matrix row) |
|---|---|
| `device_only_setup_test.dart` | fresh install -> Use on this device only -> the quiet iCloud look shows nothing -> account -> privacy -> backup ask "Not now" -> Home (30) |
| `backup_password_test.dart` | backup ask -> Where (iCloud first; Drive "Needs a backup password") -> password sheet: 8-character and match rules, Save waits for the "saved it" tick |
| `icloud_signed_out_test.dart` | Storage & sync with backup off (iCloud "Not connected"); Back up to iCloud with no Apple Account -> "This iPhone is signed out of iCloud" on iCloud's screen and the status card. Restore from a backup on the form -> Google Drive offered (or, when iCloud could not be asked, "Where is your backup?" -> iCloud unreached) -> back to setup |
| `arabic_storage_test.dart` | the app in Arabic: backup ask, Storage & sync and iCloud's screen right to left, key strings in Arabic (12) |
| `icloud_backup_restore_test.dart` | **gated**, see below (28) |

### Gated: iCloud backup and restore

`icloud_backup_restore_test.dart` needs a simulator signed in to a **test**
Apple Account (Settings -> Sign in; never a personal Apple ID, and never
signed in by an agent). Then:

```sh
patrol test --device $SIM --flavor balsm \
  --dart-define-from-file=env/shared.json --dart-define-from-file=env/balsm/dev.json \
  --dart-define=PATROL_ICLOUD=true \
  --target integration_test/patrol/cloud_backup/icloud_backup_restore_test.dart
```

Four numbered tests (Patrol runs tests by name, not in declared order). Each
one stands alone: it first deletes any Balsm backup through the app, sets up
its own account and data (medicine `TestMedAlpha`), reinstalls inside the test
(`bootCloudBackup` again: the first app is closed, its files deleted, the
keychain kept), and leaves no backup behind. So iCloud may be in any state.

| Test | Proves against real iCloud |
|---|---|
| `iCloud 1` | device-only account, a medicine, iCloud backup on, Back up now -> "Your backup is up to date"; Check now -> "Your backup can be restored"; history lists the copies; Medications says "Device + iCloud" |
| `iCloud 2` | reinstall -> "We found a Balsm backup" -> restored with the key in the keychain, no password -> lock step -> the profile and the medicine are back |
| `iCloud 3` | backup with a password, Balsm's key removed from the keychain -> restore asks for the password, refuses a wrong one, restores with the right one |
| `iCloud 4` | Delete backup right after a backup, then a reinstall finds nothing |

What a simulator does **not** prove: that iCloud Keychain brings the key to a
second device. In `iCloud 2` the key is still in the same simulator's
keychain; `iCloud 3` stands in for a phone the key has not reached. That needs
two iPhones on one Apple Account (matrix row 1).

A backup made by another run or phone is not overwritten: turning backup on
then stops at "Another device is using this backup" (a reinstall counts as
another device). Do not assert "up to date" without deleting it first. If a
run is killed in the middle of `iCloud 3`, its backup can be left without its
key: restore it once with the password in the kit (`testBackupPassword`), then
delete it in the app.

With `PATROL_ICLOUD=true` the signed-out tests skip themselves.

### Not covered here

Google Drive (backup, restore, the required-password sheet behind it) needs a
Google account sign-in in Google's own web sheet; it is covered on Android by
the Maestro flows, and the password sheet's required variant (no Skip, only
Cancel) by `modules/account/test/backup_settings_screen_test.dart`.

## Physical iPhone

Same commands with the phone's UDID (`xcrun xctrace list devices`) as
`--device`, plus **`--release`**: Patrol refuses debug builds on a physical
iPhone ("possible only in release mode"). No screenshot watcher: it reads the
simulator's files. Every test target in the `balsm` scheme, `RunnerTests`
included, is signed with the team below; a device build fails without it. The
first device build takes a long while, so set Auto-Lock to Never while it
runs: a locked phone fails the launch ("Unlock … to Continue"). The phone
must be unlocked,
in Developer Mode, and trust this Mac. Signing uses team **56V9N23Y78**
(automatic signing for both `Runner` and `RunnerUITests`; Xcode must be signed
in to an account of that team). Patrol builds `Debug-balsm`, which installs
the dev bundle `app.balsm.health` and the test runner
`app.balsm.health.RunnerUITests.xctrunner`.

## Troubleshooting

- `pdfrx ... requires SDK version >=3.14.0`: patrol used a global `flutter`;
  set `PATROL_FLUTTER_COMMAND="fvm flutter"`.
- Build artifacts go to `app/build/ios_integ`; delete it after Xcode or
  Flutter upgrades.
- `patrol build ios --simulator --flavor balsm ...` builds without running.
