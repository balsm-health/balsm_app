// Shared steps for the cloud-backup Patrol suite (integration_test/patrol/cloud_backup).
//
// iOS simulator first: Maestro cannot drive iPhones with this Xcode, so these
// tests cover the iPhone side of docs/qa/cloud-backup-test-matrix.md (see
// ../README.md). They boot the REAL app (`bootstrap()` from main_balsm.dart)
// with the `cloud_backup` flag forced on through the Dev Config override (the
// production default stays off) and Home's location lookup answered "denied",
// so no native location alert covers the app.
//
// Each test starts as a reinstall ([simulateReinstall]): the app's
// preferences and files are deleted and the keychain kept, as iOS does.
//
// Widgets are found by their Semantics identifiers (the ids the Maestro flows
// in app/.maestro/cloud_backup use) and labels are read from the i69n bundles,
// never typed out, so the same steps run in English and Arabic.
//
// The only data is invented: a device-only account qa.test.user@example.com.
// Nothing here is PHI.

import 'dart:io';

import 'package:account/account.dart' show Messages, accountStrings;
import 'package:app/balsm_app/backup/backup_wiring.dart' show backupKeyVault;
import 'package:app/balsm_app/care/care_entity.dart' show DeviceLocationIssue, deviceLocationProvider;
import 'package:app/balsm_app/flags.dart';
import 'package:app/balsm_app/i18n/strings.i69n.dart' as en;
import 'package:app/balsm_app/i18n/strings_ar.i69n.dart' as ar;
import 'package:app/balsm_app/prefs.dart';
import 'package:app/balsm_app/screens/backup_consent_sheet.dart' show resetBackupConsentForTest;
import 'package:app/brands/balsm/main_balsm.dart' as app;
import 'package:core/core.dart';
import 'package:flutter/services.dart' show MethodChannel, PlatformException;
import 'package:flutter_riverpod/flutter_riverpod.dart' show ProviderContainer;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path_provider/path_provider.dart';
import 'package:patrol/patrol.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../demo/demo_kit.dart' show pumpUntil, scrollTo, scrollToAndTap, settle, tapWhenReady;

/// `--dart-define=PATROL_ICLOUD=true`: the simulator is signed in to a TEST
/// Apple Account, so the iCloud backup/restore tests may run.
const icloudSignedIn = bool.fromEnvironment('PATROL_ICLOUD');

const testEmail = 'qa.test.user@example.com';
const testAppPassword = 'TestPass!2026';

/// Invented names and passwords for the iCloud cycle.
const testMedicine = 'TestMedAlpha';
const testBackupPassword = 'TestBackup1';
const testWrongPassword = 'TestBackup2';

/// The running app's container, so a second boot in one test can close the
/// first app (its database and backup scheduler) as an uninstall would.
ProviderContainer? _running;

/// The copy a test reads, in the language it booted the app in.
class Copy {
  Copy._(this.lang, this.app, this.account);

  final String lang;

  /// The app's own bundle (Welcome, setup, restore, consent).
  final en.Strings app;

  /// The account module's bundle (Storage & sync, password sheet).
  final Messages account;

  static Future<Copy> load(String lang) async => Copy._(
        lang,
        lang == 'ar' ? const ar.Strings_ar() : const en.Strings(),
        await accountStrings.loadFor(Locale(lang)),
      );
}

/// A widget by the Semantics identifier Maestro also uses. Needs the
/// semantics tree, which [cloudBackupTest] turns on.
/// The widget carrying Semantics identifier [id]. Matches the `Semantics`
/// widget itself rather than using `find.bySemanticsIdentifier`, which reads
/// `RenderObject.debugSemantics`: that is null in release builds, and Patrol
/// runs only release builds on a physical iPhone.
Finder byId(String id) => find.byWidgetPredicate((w) => w is Semantics && w.properties.identifier == id);

/// A [patrolTest] with the semantics tree built, so [byId] can find widgets.
/// The handle is released inside the test body: the end-of-test check runs
/// before `addTearDown` callbacks and fails on a live handle.
void cloudBackupTest(String description, Future<void> Function(PatrolIntegrationTester $) body, {bool skip = false}) {
  patrolTest(description, skip: skip, ($) async {
    final semantics = $.tester.ensureSemantics();
    try {
      await body($);
    } finally {
      semantics.dispose();
    }
  });
}

/// Makes iCloud answer as signed in on a simulator that has no Apple Account,
/// so a test can reach the steps after "Where should your backup go?" (turning
/// backup on stops there while the device is signed out). Nothing can be stored:
/// every other call still answers "no account".
void pretendSignedInToICloud(WidgetTester tester) {
  const channel = MethodChannel('balsm/cloudkit');
  final messenger = tester.binding.defaultBinaryMessenger
    ..setMockMethodCallHandler(
      channel,
      (call) async => switch (call.method) {
        'accountStatus' => 'available',
        _ => throw PlatformException(code: 'noAccount'),
      },
    );
  addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
}

/// Waits for [finder] to be on screen and hit-testable.
Future<void> waitFor(WidgetTester tester, Finder finder, {Duration timeout = const Duration(seconds: 30)}) =>
    pumpUntil(tester, finder.hitTestable(), timeout: timeout);

/// Waits for either finder; returns true when [a] matched first.
Future<bool> waitForEither(
  WidgetTester tester,
  Finder a,
  Finder b, {
  Duration timeout = const Duration(seconds: 30),
}) async {
  final end = DateTime.now().add(timeout);
  while (DateTime.now().isBefore(end)) {
    await tester.pump(const Duration(milliseconds: 100));
    if (a.hitTestable().evaluate().isNotEmpty) return true;
    if (b.hitTestable().evaluate().isNotEmpty) return false;
  }
  throw TestFailure('Timed out waiting for $a or $b');
}

Future<void> tapId(WidgetTester tester, String id, {Duration timeout = const Duration(seconds: 30)}) =>
    tapWhenReady(tester, byId(id), timeout: timeout);

/// Boots the app as a reinstall in [lang] with the `cloud_backup` flag forced
/// on, and leaves the walkthrough for Welcome. Returns the copy for [lang].
///
/// Only the language is written before boot. The walkthrough is skipped
/// through its own buttons: a `walkthroughSeen` written here would make the
/// install look used, and the boot's reinstall repair (iOS keeps the keychain
/// across an uninstall; `PatientAppPrefs.isFreshInstall`) would then keep the
/// previous test's device-only account and open Unlock instead of Welcome.
///
/// Called again in the same test, it is the reinstall: the first app is closed
/// before its files go.
Future<Copy> bootCloudBackup(PatrolIntegrationTester $, {String lang = 'en'}) async {
  await $.tester.pumpWidget(const SizedBox.shrink());
  _running?.dispose();
  _running = null;
  // The ask is offered once per launch; this is a new launch.
  resetBackupConsentForTest();
  await simulateReinstall();
  final prefs = PatientAppPrefs(await SharedPrefsKVDataSource.create());
  await prefs.setLang(lang);
  final c = await Copy.load(lang);

  // bootstrap() rewires FlutterError.onError and debugPrint for telemetry;
  // both are put back so the test still fails on framework errors.
  final onError = FlutterError.onError;
  final print = debugPrint;
  await app.bootstrap(
    extraOverrides: [
      // Home's "Nearby" would raise the iOS location alert otherwise.
      deviceLocationProvider.overrideWith((ref) async => (position: null, issue: DeviceLocationIssue.denied)),
    ],
    onContainerReady: (c) async {
      _running = c;
      // The Dev Config override: wins over remote config and the build's
      // FEATURE_FLAGS, exactly as the Maestro run.sh `flag` step does.
      await FeatureFlags.current!.setOverride(AppFlags.cloudBackup, true);
    },
  );
  FlutterError.onError = onError;
  debugPrint = print;

  await settle($.tester);
  await _skipWalkthrough($.tester, c);
  return c;
}

/// Skip, then Get started, until Welcome shows.
Future<void> _skipWalkthrough(WidgetTester tester, Copy c) async {
  final skip = find.text(c.app.walkthrough.wt_skip).hitTestable();
  final start = find.text(c.app.walkthrough.wt_start).hitTestable();
  final welcome = byId('welcome.deviceOnly').hitTestable();
  final end = DateTime.now().add(const Duration(seconds: 60));
  while (welcome.evaluate().isEmpty) {
    if (DateTime.now().isAfter(end)) {
      final shown = find.byType(Text).hitTestable().evaluate().map((e) => (e.widget as Text).data).nonNulls;
      throw TestFailure('Welcome never showed; on screen: ${shown.take(12).join(' | ')}');
    }
    if (start.evaluate().isNotEmpty) {
      await tapWhenReady(tester, start);
    } else if (skip.evaluate().isNotEmpty) {
      await tapWhenReady(tester, skip);
    } else {
      await tester.pump(const Duration(milliseconds: 100));
    }
  }
}

/// Does to the app's data what deleting and reinstalling the app does on an
/// iPhone: the preferences and the files in Documents and Application Support
/// (database, vault, backup staging) go; the keychain stays. Each test then
/// starts as a reinstall whatever ran before it, on a simulator or a physical
/// iPhone, without relying on Patrol's `--full-isolation` (which deletes the
/// app through the home screen and does not always manage to). The
/// screenshot handshake folder is kept.
Future<void> simulateReinstall() async {
  await (await SharedPreferences.getInstance()).clear();
  final docs = await getApplicationDocumentsDirectory();
  final support = await getApplicationSupportDirectory();
  for (final dir in [docs, support]) {
    if (!dir.existsSync()) continue;
    for (final entry in dir.listSync()) {
      if (entry.path.endsWith('/e2e_shot')) continue;
      entry.deleteSync(recursive: true);
    }
  }
}

/// Welcome -> Use on this device only: the "Account on this device" form.
Future<void> openDeviceOnlyForm(WidgetTester tester) async {
  await tapId(tester, 'welcome.deviceOnly', timeout: const Duration(seconds: 60));
  await waitFor(tester, find.byKey(const ValueKey('emailField')));
}

/// Fills the device-only form, creates the account and accepts the privacy
/// notice. Ends where the one-time backup ask opens.
Future<void> createDeviceAccount(WidgetTester tester, Copy c) async {
  // Each field is scrolled into view first: the keyboard can cover the next
  // one (the Arabic copy is taller).
  for (final (key, text) in [('emailField', testEmail), ('passwordField', testAppPassword)]) {
    final field = find.byKey(ValueKey(key));
    FocusManager.instance.primaryFocus?.unfocus();
    await settle(tester, 3);
    await scrollTo(tester, field);
    await tester.enterText(field.hitTestable().first, text);
  }
  FocusManager.instance.primaryFocus?.unfocus();
  await settle(tester, 3);
  final create = find.text(c.app.auth.device_create);
  await scrollTo(tester, create);
  await tapWhenReady(tester, create);
  await acceptPrivacy(tester, c);
}

/// Scrolls the privacy notice to its end (the button waits for that), then
/// agrees.
Future<void> acceptPrivacy(WidgetTester tester, Copy c) async {
  final agree = find.text(c.app.privacy.pv_agree);
  await pumpUntil(tester, agree, timeout: const Duration(seconds: 60));
  for (var i = 0; i < 8; i++) {
    await tester.drag(find.byType(Scrollable).hitTestable().first, const Offset(0, -2000));
    await settle(tester, 2);
  }
  await tapWhenReady(tester, agree);
}

/// The one-time backup ask, opened after the privacy notice.
Future<void> waitForBackupAsk(WidgetTester tester) =>
    waitFor(tester, byId('backup.consentTurnOn'), timeout: const Duration(seconds: 60));

/// Waits for the app shell (the tab bar).
Future<void> waitForHome(WidgetTester tester, Copy c) =>
    waitFor(tester, find.text(c.app.nav.tab_meds), timeout: const Duration(seconds: 60));

/// Profile -> Storage & sync (the screen: the flag is on).
Future<void> openStorageAndSync(WidgetTester tester, Copy c) async {
  await tapWhenReady(tester, find.text(c.app.nav.tab_profile));
  final row = find.text(c.app.storage.storage);
  await scrollTo(tester, row);
  await tapWhenReady(tester, row);
  await waitFor(tester, byId('backup.status'));
}

/// Creates the device-only account and answers the backup ask "Not now".
Future<void> createAccountWithoutBackup(WidgetTester tester, Copy c) async {
  await openDeviceOnlyForm(tester);
  await createDeviceAccount(tester, c);
  await waitForBackupAsk(tester);
  await tapId(tester, 'backup.consentLater');
  await waitForHome(tester, c);
}

/// Medications -> Add: [testMedicine].
Future<void> addTestMedicine(WidgetTester tester, Copy c) async {
  await tapWhenReady(tester, find.text(c.app.nav.tab_meds));
  await tapId(tester, 'meds.add');
  await waitFor(tester, find.text(c.app.meds.med_add_title));
  await _enterMedicineField(tester, c.app.meds.rx_med_name_ph, testMedicine);
  await _enterMedicineField(tester, c.app.meds.rx_med_dose_ph, '500');
  await scrollToAndTap(tester, find.text(c.app.meds.med_add_btn));
  await waitFor(tester, find.text(testMedicine));
}

/// Types into the medicine sheet's field whose spoken name is [label].
Future<void> _enterMedicineField(WidgetTester tester, String label, String text) async {
  final field = find.descendant(
    of: find.byWidgetPredicate((w) => w is Semantics && w.properties.label == label),
    matching: find.byType(EditableText),
  );
  await scrollTo(tester, field);
  await tester.enterText(field.hitTestable().first, text);
  FocusManager.instance.primaryFocus?.unfocus();
  await settle(tester, 3);
}

/// Storage & sync -> iCloud -> Back up to iCloud, up to "How it's locked".
Future<void> chooseICloudBackup(WidgetTester tester, Copy c) async {
  await openStorageAndSync(tester, c);
  await scrollToAndTap(tester, byId('backup.cloud.icloud'));
  await scrollToAndTap(tester, byId('backup.backUpHere'));
  await tapId(tester, 'backup.consentTurnOn');
  await tapId(tester, 'backup.whereContinue');
  await waitFor(tester, byId('backup.protectTurnOn'), timeout: const Duration(seconds: 60));
}

/// Adds [testBackupPassword] on "How it's locked".
Future<void> lockWithTestPassword(WidgetTester tester, Copy c) async {
  await tapId(tester, 'backup.protectAddPassword');
  await waitFor(tester, byId('backup.password'));
  await tester.enterText(fieldOf('backup.password'), testBackupPassword);
  await tester.enterText(fieldOf('backup.passwordConfirm'), testBackupPassword);
  FocusManager.instance.primaryFocus?.unfocus();
  await settle(tester, 4);
  await tapWhenReady(tester, find.text(c.account.pwSavedAck));
  await tapWhenReady(tester, find.widgetWithText(PButton, c.account.passwordSave));
}

/// The text field inside the field with Semantics identifier [id].
Finder fieldOf(String id) => find.descendant(of: byId(id), matching: find.byType(EditableText)).hitTestable().first;

/// Waits for "Your backup is up to date" (a real upload can take a while).
Future<void> waitForUpToDate(WidgetTester tester, Copy c) =>
    waitFor(tester, find.text(c.account.stOkTitle), timeout: const Duration(minutes: 2));

/// On iCloud's screen: Delete backup, ticked and confirmed, until Balsm says
/// it is deleted.
Future<void> deleteICloudBackup(WidgetTester tester, Copy c) async {
  await scrollToAndTap(tester, byId('backup.delete'));
  await tapId(tester, 'backup.deleteUnderstood');
  await tapId(tester, 'backup.deleteConfirm');
  await waitFor(tester, find.text(c.account.deleteBackupDone), timeout: const Duration(minutes: 1));
}

/// Leaves iCloud with no Balsm backup, through the app's own UI, whatever an
/// earlier run left there. Backup is turned on first because only then can it
/// be deleted; an earlier backup makes that stop at "There's already another
/// backup here", and Delete backup still removes it.
Future<void> clearICloudBackup(PatrolIntegrationTester $) async {
  final tester = $.tester;
  final c = await bootCloudBackup($);
  await createAccountWithoutBackup(tester, c);
  await chooseICloudBackup(tester, c);
  await tapId(tester, 'backup.protectTurnOn');
  await deleteICloudBackup(tester, c);
}

/// Forgets the backup key on this phone and its iCloud Keychain copy, as on a
/// new phone where the key has not arrived. The test puts it back at its end:
/// if it failed before restoring, [clearICloudBackup] can still delete the
/// backup (without its key, only a restore with the password could).
Future<void> forgetBackupKey() async {
  final vault = backupKeyVault(SecureStorageWrapper());
  final key = (await vault.read())!;
  addTearDown(() => vault.write(key));
  await vault.delete();
}

/// Leaves backup paused as "Remove this account from this device" does, in
/// the keychain, where it outlives a reinstall. Lifted when the test ends, so
/// a failure does not reach the next one.
Future<void> pauseBackupAsAccountRemovalDoes() async {
  final keychain = SecureStorageWrapper();
  addTearDown(() => keychain.deleteToken(BackupEngine.pausedStorageKey));
  await keychain.writeToken(BackupEngine.pausedStorageKey, '1');
}

/// An account with [testMedicine] backed up to iCloud, then backup paused.
Future<void> backUpThenPause(PatrolIntegrationTester $) async {
  final tester = $.tester;
  await clearICloudBackup($);
  final c = await bootCloudBackup($);
  await createAccountWithoutBackup(tester, c);
  await addTestMedicine(tester, c);
  await chooseICloudBackup(tester, c);
  await tapId(tester, 'backup.protectTurnOn');
  await waitForUpToDate(tester, c);
  await pauseBackupAsAccountRemovalDoes();
}

/// "Restore my journal" on the form's card, then Restore on the page it opens.
Future<void> restoreFoundBackup(WidgetTester tester) async {
  await tapId(tester, 'deviceOnly.found.restore');
  await tapId(tester, 'restore.found.restore', timeout: const Duration(minutes: 1));
}

/// Once the backup is open: Restore this journal, "Everything's back", then
/// the lock step (a password for this phone), until the app opens.
Future<void> finishRestore(WidgetTester tester, Copy c) async {
  await tapId(tester, 'restore.whose.restore', timeout: const Duration(minutes: 1));
  await waitFor(tester, find.text(c.app.restore.done_title), timeout: const Duration(minutes: 2));
  // What came back, counted on this phone: the profile and the medicine.
  expect(find.text(c.app.restore.done_profiles(1, 0)), findsOneWidget);
  expect(find.text(c.app.restore.done_meds(1)), findsOneWidget);
  await tapId(tester, 'restore.done');
  await waitFor(tester, byId('restore.lockPassword'));
  await tester.enterText(fieldOf('restore.lockPassword'), testAppPassword);
  FocusManager.instance.primaryFocus?.unfocus();
  await settle(tester, 4);
  await tapId(tester, 'restore.lock');
  await waitForHome(tester, c);
}

/// Medications lists [testMedicine].
Future<void> expectTestMedicine(WidgetTester tester, Copy c) async {
  await tapWhenReady(tester, find.text(c.app.nav.tab_meds));
  await waitFor(tester, find.text(testMedicine));
}

/// Taps the screen's back round button: the app's own "Back" label, or the
/// framework's (BalsmAppBar's back button).
Future<void> goBack(WidgetTester tester, Copy c) {
  final material = MaterialLocalizations.of(tester.element(find.byType(Navigator).first)).backButtonTooltip;
  final label = RegExp('^(${RegExp.escape(c.app.common.a11y_back)}|${RegExp.escape(material)})\$');
  // Matched on the widgets, not `find.bySemanticsLabel` (debug builds only,
  // like [byId]): the app's button is a labelled Semantics, the framework's a
  // Tooltip.
  final back = find.byWidgetPredicate(
    (w) =>
        (w is Semantics && label.hasMatch(w.properties.label ?? '')) ||
        (w is Tooltip && label.hasMatch(w.message ?? '')),
  );
  return tapWhenReady(tester, back.first);
}

/// Saves a screenshot as `<name>.png` through the host watcher
/// (integration_test/simctl_shot_watcher.sh, started by the README's run
/// command): the test writes the name to Documents/e2e_shot/request and waits
/// for `done-<name>`. Without a watcher it does nothing.
Future<void> shot(WidgetTester tester, String name) async {
  await settle(tester, 4);
  final dir = Directory('${(await getApplicationDocumentsDirectory()).path}/e2e_shot');
  if (!File('${dir.path}/watching').existsSync()) return;
  final done = File('${dir.path}/done-$name');
  if (done.existsSync()) done.deleteSync();
  File('${dir.path}/request').writeAsStringSync(name);
  final end = DateTime.now().add(const Duration(seconds: 15));
  while (!done.existsSync() && DateTime.now().isBefore(end)) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}
