import 'package:flutter_test/flutter_test.dart';

import 'cloud_backup_kit.dart';

/// Matrix row 30 on an iPhone with no iCloud: Use on this device only opens
/// the form at once, the quiet iCloud look ends with nothing shown (no card,
/// no error, no prompt), and the account reaches Home after "Not now" on the
/// one-time backup ask.
void main() {
  cloudBackupTest('fresh install: device only, no iCloud backup, reaches Home', ($) async {
    final tester = $.tester;
    final c = await bootCloudBackup($);

    await openDeviceOnlyForm(tester);
    expect(find.text(c.app.auth.device_title), findsWidgets);
    await shot(tester, 'a1-device-only-form');

    // The quiet iCloud look is bounded by 5 s; let it finish, then nothing
    // about a backup may be on screen.
    await waitFor(tester, byId('deviceOnly.restoreLink'), timeout: const Duration(seconds: 15));
    for (var i = 0; i < 60; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    expect(byId('deviceOnly.found'), findsNothing);
    expect(find.text(c.app.restore.detect_card_title), findsNothing);
    expect(find.text(c.app.restore.setup_restore_link), findsOneWidget);

    await createDeviceAccount(tester, c);
    await waitForBackupAsk(tester);
    expect(find.text(c.app.restore.consent_title), findsOneWidget);
    await shot(tester, 'a2-backup-ask');

    await tapId(tester, 'backup.consentLater');
    await waitForHome(tester, c);
    expect(find.text(c.app.nav.tab_home), findsWidgets);
    expect(byId('backup.consentTurnOn'), findsNothing);
    await shot(tester, 'a3-home');
  });
}
