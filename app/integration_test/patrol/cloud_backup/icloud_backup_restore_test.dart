import 'package:flutter_test/flutter_test.dart';

import 'cloud_backup_kit.dart';

/// Matrix row 28 on a simulator signed in to a TEST Apple Account (never a
/// personal one): back up to iCloud, then after a reinstall the quiet look on
/// "Account on this device" finds that backup.
///
/// Gated: runs only with `--dart-define=PATROL_ICLOUD=true`. The two tests
/// run in this order (one file, declared order); the second starts as a
/// reinstall like every test here (`simulateReinstall`: app data gone,
/// keychain kept, the backup in iCloud).
void main() {
  cloudBackupTest(
    'iCloud: turn on backup, Back up now, up to date',
    skip: !icloudSignedIn,
    ($) async {
      final tester = $.tester;
      final c = await bootCloudBackup($);
      final m = c.account;

      await openDeviceOnlyForm(tester);
      await createDeviceAccount(tester, c);
      await waitForBackupAsk(tester);
      await tapId(tester, 'backup.consentTurnOn');
      await tapId(tester, 'backup.where.icloud');
      await tapId(tester, 'backup.whereContinue');
      await tapId(tester, 'backup.protectTurnOn');
      await waitForHome(tester, c);

      await openStorageAndSync(tester, c);
      await waitFor(tester, find.text(m.stOkTitle), timeout: const Duration(minutes: 2));
      await tapId(tester, 'backup.backUpNow');
      await waitFor(tester, find.text(m.stOkTitle), timeout: const Duration(minutes: 2));
      expect(find.text(m.stIcloudOutTitle), findsNothing);
      expect(find.text(m.stErrorTitle), findsNothing);
      await shot(tester, 'f1-icloud-up-to-date');
    },
  );

  cloudBackupTest(
    'iCloud: a reinstall finds the backup',
    skip: !icloudSignedIn,
    ($) async {
      final tester = $.tester;
      final c = await bootCloudBackup($);

      await openDeviceOnlyForm(tester);
      await waitFor(tester, byId('deviceOnly.found'), timeout: const Duration(seconds: 20));
      expect(find.text(c.app.restore.detect_card_title), findsOneWidget);
      expect(byId('deviceOnly.found.restore'), findsOneWidget);
      await shot(tester, 'f2-icloud-found');
    },
  );
}
