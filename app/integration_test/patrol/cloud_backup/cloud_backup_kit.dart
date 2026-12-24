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
import 'package:app/balsm_app/care/care_entity.dart' show DeviceLocationIssue, deviceLocationProvider;
import 'package:app/balsm_app/flags.dart';
import 'package:app/balsm_app/i18n/strings.i69n.dart' as en;
import 'package:app/balsm_app/i18n/strings_ar.i69n.dart' as ar;
import 'package:app/balsm_app/prefs.dart';
import 'package:app/brands/balsm/main_balsm.dart' as app;
import 'package:core/core.dart';
import 'package:flutter/services.dart' show MethodChannel, PlatformException;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path_provider/path_provider.dart';
import 'package:patrol/patrol.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../demo/demo_kit.dart' show pumpUntil, scrollTo, settle, tapWhenReady;

/// `--dart-define=PATROL_ICLOUD=true`: the simulator is signed in to a TEST
/// Apple Account, so the iCloud backup/restore tests may run.
const icloudSignedIn = bool.fromEnvironment('PATROL_ICLOUD');

const testEmail = 'qa.test.user@example.com';
const testAppPassword = 'TestPass!2026';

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
Future<Copy> bootCloudBackup(PatrolIntegrationTester $, {String lang = 'en'}) async {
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
