import 'package:account/account.dart' show accountMessagesOf, accountStrings;
import 'package:app/balsm_app/app_state.dart';
import 'package:app/balsm_app/flags.dart';
import 'package:app/balsm_app/i18n/strings.i69n.dart';
import 'package:app/balsm_app/prefs.dart';
import 'package:app/balsm_app/screens/backup_consent_sheet.dart';
import 'package:core/core.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mocktail/mocktail.dart';

import 'support/flag_overrides.dart';

class _MemoryKV implements KeyValueDataSource {
  final store = <String, Object?>{};
  @override
  Future<T?> get<T>(String key) async => store[key] as T?;
  @override
  Future<void> put<T>(String key, T value) async => store[key] = value;
  @override
  Future<bool> exists(String key) async => store.containsKey(key);
  @override
  Future<void> delete(String key) async => store.remove(key);
  @override
  Future<void> clear() async => store.clear();
}

class _Service extends Mock implements BackupService {}

class _Analytics extends NoopAnalyticsLogger {
  final events = <(String, Map<String, Object?>?)>[];
  @override
  void logEvent(String name, {Map<String, Object?>? props, bool key = false}) => events.add((name, props));
}

Future<void> frames(WidgetTester tester) async {
  for (var i = 0; i < 10; i++) {
    await tester.pump(const Duration(milliseconds: 50));
  }
}

/// The one-time "Back up to iCloud / Google Drive?" prompt.
void main() {
  late _Service service;
  late _Analytics analytics;
  late _MemoryKV kv;
  late PatientAppPrefs prefs;

  setUpAll(() => registerFallbackValue(BackupTarget.drive));

  setUp(() async {
    resetBackupConsentForTest();
    service = _Service();
    analytics = _Analytics();
    kv = _MemoryKV();
    prefs = PatientAppPrefs(kv);
    when(() => service.passwordRequiredFor(any())).thenAnswer(
      (i) => defaultTargetPlatform == TargetPlatform.android || i.positionalArguments.first == BackupTarget.drive,
    );
    when(() => service.setPassword(any())).thenAnswer((_) async {});
    when(() => service.connect(any())).thenAnswer((_) async => true);
    when(() => service.flush(manual: any(named: 'manual'))).thenAnswer((_) async {});
    await accountStrings.loadFor(const Locale('en'));
  });

  /// An onboarded patient's app launching: [BackupConsentOnLaunch] around
  /// the signed-in app, with the saved choices loaded.
  Future<PatientAppState> launch(
    WidgetTester tester, {
    bool flag = true,
    TargetPlatform platform = TargetPlatform.android,
  }) async {
    debugDefaultTargetPlatformOverride = platform;
    tester.view.physicalSize = const Size(400, 1200);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() {
      debugDefaultTargetPlatformOverride = null;
      tester.view.reset();
    });
    final state = PatientAppState()..attachFlags(flagsWith({AppFlags.cloudBackup: flag}));
    await state.backup.load(prefs);
    await tester.pumpWidget(
      ProviderScope(
        retry: noProviderRetry,
        overrides: [
          backupServiceProvider.overrideWithValue(service),
          analyticsLoggerProvider.overrideWithValue(analytics),
        ],
        child: AppScope(
          state: state,
          child: const MaterialApp(home: BackupConsentOnLaunch(child: Scaffold(body: Text('home')))),
        ),
      ),
    );
    await frames(tester);
    return state;
  }

  RestoreStrings r(PatientAppState s) => s.strings.restore;

  testWidgets('shown on launch to an onboarded patient with no consent record', (tester) async {
    final s = await launch(tester);

    expect(find.text(r(s).consent_title_drive), findsOneWidget);
    expect(find.text(r(s).consent_body), findsOneWidget);
  });

  testWidgets('iPhone asks about iCloud', (tester) async {
    final s = await launch(tester, platform: TargetPlatform.iOS);

    expect(find.text(r(s).consent_title_icloud), findsOneWidget);
  });

  testWidgets('accept on Android: consent recorded, backup on, then the required password sheet', (tester) async {
    final s = await launch(tester);

    await tester.tap(find.text(r(s).consent_accept));
    await frames(tester);

    expect(s.backup.enabled, isTrue);
    expect(s.backup.target, BackupTarget.drive);
    expect(await prefs.backupConsentAt(), isNotNull);
    expect(await prefs.backupEnabled(), isTrue);
    final m = accountMessagesOf('en');
    expect(find.text(m.passwordRequiredBody), findsOneWidget);
    expect(find.text(m.passwordSkip), findsNothing, reason: 'required on Android');
    expect(analytics.events.single.$1, 'backup_enabled');
    expect(analytics.events.single.$2, {'target': 'drive'});

    final fields = find.byType(TextField);
    await tester.enterText(fields.at(0), 'a-long-password');
    await tester.enterText(fields.at(1), 'a-long-password');
    await tester.tap(find.text(m.passwordSave));
    await frames(tester);

    verify(() => service.setPassword('a-long-password')).called(1);
    expect(s.backup.passwordSet, isTrue);
  });

  testWidgets('accept on Android asks Google Drive first; a cancelled prompt saves nothing', (tester) async {
    when(() => service.connect(BackupTarget.drive)).thenAnswer((_) async => false);
    final s = await launch(tester);

    await tester.tap(find.text(r(s).consent_accept));
    await frames(tester);

    verify(() => service.connect(BackupTarget.drive)).called(1);
    expect(s.backup.enabled, isFalse);
    expect(await prefs.backupEnabled(), isFalse);
    expect(await prefs.backupConsentAt(), isNull);
    expect(await prefs.backupConsentDeclined(), isFalse);
    expect(find.text(accountMessagesOf('en').passwordRequiredBody), findsNothing);
    expect(analytics.events, isEmpty);
    verifyNever(() => service.flush(manual: any(named: 'manual')));
  });

  testWidgets('accept on iPhone: the password is optional, and skipping starts the backup', (tester) async {
    final s = await launch(tester, platform: TargetPlatform.iOS);

    await tester.tap(find.text(r(s).consent_accept));
    await frames(tester);
    final m = accountMessagesOf('en');
    expect(find.text(m.passwordOptionalBody), findsOneWidget);

    await tester.tap(find.text(m.passwordSkip));
    await frames(tester);

    verify(() => service.flush(manual: true)).called(1);
    verifyNever(() => service.setPassword(any()));
    expect(s.backup.enabled, isTrue);
  });

  testWidgets('Not now is remembered and never asked again', (tester) async {
    final s = await launch(tester);

    await tester.tap(find.text(r(s).consent_decline));
    await frames(tester);

    expect(s.backup.enabled, isFalse);
    expect(s.backup.consentDeclined, isTrue);
    expect(await prefs.backupConsentDeclined(), isTrue);
    expect(await prefs.backupConsentAt(), isNull);

    // The next launch.
    resetBackupConsentForTest();
    await tester.pumpWidget(const SizedBox());
    final next = await launch(tester);
    expect(find.text(r(next).consent_title_drive), findsNothing);
  });

  testWidgets('shown once: the app remounting in the same run does not ask again', (tester) async {
    final s = await launch(tester);
    await tester.tap(find.text(r(s).consent_decline));
    await frames(tester);
    // Declined, then the record is lost (say, prefs reset): the same run still
    // does not ask a second time.
    kv.store.clear();

    await tester.pumpWidget(const SizedBox());
    final again = await launch(tester);

    expect(find.text(r(again).consent_title_drive), findsNothing);
  });

  testWidgets('not shown once consent was recorded', (tester) async {
    await prefs.setBackupConsentAt(DateTime.utc(2026, 11, 2));

    final s = await launch(tester);

    expect(find.text(r(s).consent_title_drive), findsNothing);
  });

  testWidgets('not shown with the backup flag off', (tester) async {
    final s = await launch(tester, flag: false);

    expect(find.text(r(s).consent_title_drive), findsNothing);
  });
}
