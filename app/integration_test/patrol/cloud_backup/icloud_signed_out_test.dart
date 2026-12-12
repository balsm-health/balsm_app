import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../demo/demo_kit.dart' show tapWhenReady;
import 'cloud_backup_kit.dart';

/// An iPhone that is not signed in to iCloud. Run on a simulator with no
/// Apple Account (skipped with `--dart-define=PATROL_ICLOUD=true`).
void main() {
  // Storage & sync before and after choosing iCloud: before, the iCloud row
  // is just "Not connected"; once a backup run meets no Apple account, the
  // status card and iCloud's own screen say the iPhone is signed out of
  // iCloud (no generic error, no crash).
  cloudBackupTest(
    'Storage & sync: iCloud says the iPhone is signed out',
    // A --dart-define switch: false only by default.
    // ignore: avoid_redundant_argument_values
    skip: icloudSignedIn,
    ($) async {
      final tester = $.tester;
      final c = await bootCloudBackup($);
      final m = c.account;

      await openDeviceOnlyForm(tester);
      await createDeviceAccount(tester, c);
      await waitForBackupAsk(tester);
      await tapId(tester, 'backup.consentLater');
      await waitForHome(tester, c);

      // Backup off: the iCloud row is not connected.
      await openStorageAndSync(tester, c);
      expect(find.text(m.stOffTitle), findsOneWidget);
      await waitFor(tester, byId('backup.cloud.icloud'));
      expect(
        find.descendant(of: byId('backup.cloud.icloud'), matching: find.text(m.cloudNotConnected)),
        findsOneWidget,
      );
      await shot(tester, 'b1-storage-sync-off');

      // iCloud's screen offers "Back up to iCloud".
      await tapId(tester, 'backup.cloud.icloud');
      await waitFor(tester, byId('backup.backUpHere'));
      await shot(tester, 'b2-icloud-not-connected');

      // Back up to iCloud -> the ask with iCloud picked -> locked with the phone's key.
      await tapId(tester, 'backup.backUpHere');
      await tapId(tester, 'backup.consentTurnOn');
      await tapId(tester, 'backup.whereContinue');
      await tapId(tester, 'backup.protectTurnOn');

      // The run finds no Apple account.
      await waitFor(tester, find.text(m.stIcloudOutTitle), timeout: const Duration(seconds: 60));
      expect(find.text(m.stIcloudOutBody), findsWidgets);
      expect(find.text(m.stErrorTitle), findsNothing);
      await shot(tester, 'b3-icloud-signed-out');

      // Storage & sync's status card says the same.
      await goBack(tester, c);
      await waitFor(tester, byId('backup.status'));
      expect(find.descendant(of: byId('backup.status'), matching: find.text(m.stIcloudOutTitle)), findsOneWidget);
      await shot(tester, 'b4-storage-sync-signed-out');
    },
  );

  // Restore entry with no iCloud: "Restore from a backup" under the form.
  // With CloudKit answering "no account" the quiet look counts as "nothing in
  // iCloud", so the link goes straight to Google Drive; when iCloud could not
  // be asked at all it first asks where to look, and iCloud then says it
  // could not be reached. Either way nothing is restored and setup goes on.
  cloudBackupTest(
    'restore entry: no iCloud backup, Google Drive offered',
    // A --dart-define switch: false only by default.
    // ignore: avoid_redundant_argument_values
    skip: icloudSignedIn,
    ($) async {
      final tester = $.tester;
      final c = await bootCloudBackup($);
      final r = c.app.restore;

      await openDeviceOnlyForm(tester);
      await tapId(tester, 'deviceOnly.restoreLink', timeout: const Duration(seconds: 15));

      final straightToDrive = await waitForEither(tester, byId('restore.drive.look'), byId('restore.pickCloud.icloud'));
      if (straightToDrive) {
        expect(find.text(r.drive_ask_title), findsOneWidget);
        expect(byId('restore.drive.skip'), findsOneWidget);
        await shot(tester, 'd1-restore-drive-ask');
        await tapId(tester, 'restore.drive.skip');
      } else {
        expect(find.text(r.pick_title), findsOneWidget);
        expect(byId('restore.pickCloud.drive'), findsOneWidget);
        await shot(tester, 'd1-restore-pick-cloud');
        await tapId(tester, 'restore.pickCloud.icloud');
        final unreached = await waitForEither(tester, byId('restore.tryAgain'), find.text(r.none_title));
        if (unreached) {
          expect(find.text(r.unreached_title(c.app.storage.store_icloud)), findsOneWidget);
          expect(byId('restore.continueWithout'), findsOneWidget);
          await shot(tester, 'd2-restore-icloud-unreached');
          await tapId(tester, 'restore.continueWithout');
        } else {
          await shot(tester, 'd2-restore-icloud-none');
          await tapWhenReady(tester, byId('restore.startFresh'));
        }
      }

      // Back on the form, nothing restored.
      await waitFor(tester, find.byKey(const ValueKey('emailField')));
      expect(find.text(c.app.auth.device_title), findsWidgets);
    },
  );
}
