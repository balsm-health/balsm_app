import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'cloud_backup_kit.dart';

/// Matrix row 12 on an iPhone: the app in Arabic, Storage & sync laid out
/// right to left with its key strings in Arabic.
void main() {
  cloudBackupTest('Arabic: Storage & sync is right to left and in Arabic', ($) async {
    final tester = $.tester;
    final c = await bootCloudBackup($, lang: 'ar');
    final m = c.account;

    await openDeviceOnlyForm(tester);
    expect(find.text(c.app.auth.device_title), findsWidgets);
    await createDeviceAccount(tester, c);
    await waitForBackupAsk(tester);
    expect(find.text(c.app.restore.consent_title), findsOneWidget);
    await shot(tester, 'e1-ar-backup-ask');
    await tapId(tester, 'backup.consentLater');
    await waitForHome(tester, c);

    await openStorageAndSync(tester, c);
    for (final text in [m.backupTitle, m.stOffTitle, m.secClouds, m.turnOn]) {
      expect(find.text(text), findsWidgets, reason: '"$text"');
    }
    expect(Directionality.of(tester.element(byId('backup.status'))), TextDirection.rtl);
    await shot(tester, 'e2-ar-storage-sync');

    await tapId(tester, 'backup.cloud.icloud');
    await waitFor(tester, byId('backup.backUpHere'));
    expect(find.text(m.cloudNotConnected), findsWidgets);
    expect(find.text(m.backUpTo(m.targetIcloud)), findsOneWidget);
    await shot(tester, 'e3-ar-icloud');
  });
}
