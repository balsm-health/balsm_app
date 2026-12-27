import 'package:flutter/foundation.dart' show ValueKey;
import 'package:flutter_test/flutter_test.dart';

import '../demo/demo_kit.dart' show scrollToAndTap;
import 'cloud_backup_kit.dart';

/// The whole iCloud cycle against real iCloud, on a simulator signed in to a
/// TEST Apple Account (never a personal one): matrix rows 28 and 30.
///
/// Gated: runs only with `--dart-define=PATROL_ICLOUD=true`.
///
/// Patrol runs tests by name, not in declared order, so the names are
/// numbered. The order does not matter for the result: each test first deletes
/// any Balsm backup through the app ([clearICloudBackup]), makes what it needs,
/// and reinstalls inside the test. The last step of each deletes its backup.
void main() {
  cloudBackupTest('iCloud 1: back up, history, health check, where data is kept', skip: !icloudSignedIn, ($) async {
    final tester = $.tester;
    await clearICloudBackup($);
    final c = await bootCloudBackup($);
    final m = c.account;
    await createAccountWithoutBackup(tester, c);
    await addTestMedicine(tester, c);

    await chooseICloudBackup(tester, c);
    await tapId(tester, 'backup.protectTurnOn');
    await waitForUpToDate(tester, c);
    await scrollToAndTap(tester, byId('backup.backUpNow'));
    await waitForUpToDate(tester, c);
    await shot(tester, 'f1-icloud-up-to-date');

    await scrollToAndTap(tester, byId('backup.healthCheck'));
    await waitFor(tester, find.text(m.healthOkNow), timeout: const Duration(minutes: 1));
    expect(find.text(m.healthOkTitle), findsOneWidget);
    await shot(tester, 'f2-icloud-health');

    await scrollToAndTap(tester, byId('backup.history'));
    await waitFor(tester, find.text(m.historyLatest), timeout: const Duration(minutes: 1));
    expect(byId('backup.history.version.1'), findsOneWidget);
    await shot(tester, 'f3-icloud-history');
    await goBack(tester, c);
    await waitFor(tester, byId('backup.history'));
    await goBack(tester, c);

    // The kinds of data are in the "Profiles and data" sheet.
    await scrollToAndTap(tester, byId('storage.profilesData'));
    await waitFor(tester, byId('storage.category.meds'));
    final st = c.app.storage;
    expect(
      find.descendant(
        of: byId('storage.category.meds'),
        matching: find.text(st.store_device_backup_in(st.store_icloud)),
      ),
      findsOneWidget,
    );
    await shot(tester, 'f4-icloud-categories');

    // The row opens "Where it's stored": the backup's cloud is the one named.
    await tester.tap(byId('storage.category.meds'));
    await waitFor(tester, byId('storage.in.icloud'));
    expect(find.text(st.store_backed_here), findsOneWidget);
    expect(byId('storage.in.backUpNow'), findsOneWidget);
    await shot(tester, 'f5-icloud-where-stored');
    await tester.tapAt(const Offset(20, 60));
    // Can be tapped again only once the sheet is gone.
    await waitFor(tester, byId('storage.category.meds'));
    await tester.tapAt(const Offset(20, 60));
    await waitFor(tester, byId('storage.profilesData'));

    await clearICloudBackup($);
  });

  cloudBackupTest('iCloud 2: a reinstall restores with the keychain key, no password', skip: !icloudSignedIn,
      ($) async {
    final tester = $.tester;
    await clearICloudBackup($);
    var c = await bootCloudBackup($);
    await createAccountWithoutBackup(tester, c);
    await addTestMedicine(tester, c);
    await chooseICloudBackup(tester, c);
    await tapId(tester, 'backup.protectTurnOn');
    await waitForUpToDate(tester, c);

    c = await bootCloudBackup($);
    await openDeviceOnlyForm(tester);
    await waitFor(tester, byId('deviceOnly.found'));
    expect(find.text(c.app.restore.detect_card_title), findsOneWidget);
    await shot(tester, 'g1-icloud-found');
    await restoreFoundBackup(tester);
    await finishRestore(tester, c);
    await expectTestMedicine(tester, c);
    await shot(tester, 'g2-icloud-restored');

    await clearICloudBackup($);
  });

  cloudBackupTest('iCloud 3: without the key, restore needs the backup password', skip: !icloudSignedIn, ($) async {
    final tester = $.tester;
    await clearICloudBackup($);
    var c = await bootCloudBackup($);
    await createAccountWithoutBackup(tester, c);
    await addTestMedicine(tester, c);
    await chooseICloudBackup(tester, c);
    await lockWithTestPassword(tester, c);
    await waitForUpToDate(tester, c);

    await forgetBackupKey();
    c = await bootCloudBackup($);
    await openDeviceOnlyForm(tester);
    await restoreFoundBackup(tester);
    await waitFor(tester, byId('restore.password'), timeout: const Duration(minutes: 1));
    await shot(tester, 'h1-icloud-password-asked');

    await tester.enterText(fieldOf('restore.password'), testWrongPassword);
    await tapId(tester, 'restore.unlock');
    await waitFor(tester, find.text(c.app.restore.pw_wrong), timeout: const Duration(minutes: 1));
    expect(byId('restore.whose.restore'), findsNothing);
    await shot(tester, 'h2-icloud-wrong-password');

    await tester.enterText(fieldOf('restore.password'), testBackupPassword);
    await tapId(tester, 'restore.unlock');
    await finishRestore(tester, c);
    await expectTestMedicine(tester, c);

    await clearICloudBackup($);
  });

  cloudBackupTest('iCloud 4: after Delete backup a reinstall finds nothing', skip: !icloudSignedIn, ($) async {
    final tester = $.tester;
    await clearICloudBackup($);
    var c = await bootCloudBackup($);
    await createAccountWithoutBackup(tester, c);
    await chooseICloudBackup(tester, c);
    await tapId(tester, 'backup.protectTurnOn');
    await waitForUpToDate(tester, c);
    await deleteICloudBackup(tester, c);

    c = await bootCloudBackup($);
    await openDeviceOnlyForm(tester);
    await tapId(tester, 'deviceOnly.restoreLink');
    // Straight to Google Drive: iCloud was asked and holds nothing.
    await waitFor(tester, byId('restore.drive.look'));
    expect(find.text(c.app.restore.drive_ask_title), findsOneWidget);
    await tapId(tester, 'restore.drive.skip');
    await waitFor(tester, find.byKey(const ValueKey('emailField')));
    expect(byId('deviceOnly.found'), findsNothing);
    await shot(tester, 'i1-icloud-nothing-found');
  });

  cloudBackupTest('iCloud 5: paused by a removed account, a new account can back up', skip: !icloudSignedIn, ($) async {
    final tester = $.tester;
    await backUpThenPause($);

    final c = await bootCloudBackup($);
    await openDeviceOnlyForm(tester);
    await createDeviceAccount(tester, c);
    await tapId(tester, 'backup.consentTurnOn', timeout: const Duration(minutes: 1));
    await tapId(tester, 'backup.whereContinue');
    await tapId(tester, 'backup.replaceConfirm');
    await shot(tester, 'j1-icloud-paused-replace');
    await tapId(tester, 'backup.protectTurnOn', timeout: const Duration(minutes: 1));
    await waitForHome(tester, c);
    await openStorageAndSync(tester, c);
    await waitForUpToDate(tester, c);
    await shot(tester, 'j2-icloud-paused-backed-up');

    await clearICloudBackup($);
  });

  cloudBackupTest('iCloud 6: paused by a removed account, a restore resumes backup', skip: !icloudSignedIn, ($) async {
    final tester = $.tester;
    await backUpThenPause($);

    final c = await bootCloudBackup($);
    await openDeviceOnlyForm(tester);
    await waitFor(tester, byId('deviceOnly.found'));
    await restoreFoundBackup(tester);
    await finishRestore(tester, c);
    await openStorageAndSync(tester, c);
    await scrollToAndTap(tester, byId('backup.backUpNow'));
    await waitFor(tester, find.text(c.account.backupComplete), timeout: const Duration(minutes: 2));
    await shot(tester, 'k1-icloud-paused-restored');

    await clearICloudBackup($);
  });
}
