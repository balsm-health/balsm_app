import 'package:account/account.dart' show Messages, accountMessagesOf, accountStrings;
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
    when(() => service.passwordRequired()).thenAnswer((_) async => defaultTargetPlatform == TargetPlatform.android);
    when(() => service.setPassword(any())).thenAnswer((_) async {});
    when(() => service.claim()).thenAnswer((_) async {});
    when(() => service.connect(any())).thenAnswer((_) async => true);
    when(() => service.wouldUseMobileData()).thenAnswer((_) async => false);
    when(() => service.runIfOwed()).thenAnswer((_) async {});
    when(() => service.flush(manual: any(named: 'manual'))).thenAnswer((_) async {});
    when(() => service.isPaused()).thenAnswer((_) async => false);
    when(() => service.liftPause()).thenAnswer((_) async {});
    await accountStrings.loadFor(const Locale('en'));
  });

  /// An onboarded patient's app launching: [BackupConsentOnLaunch] around
  /// the signed-in app, with the saved choices loaded.
  Future<PatientAppState> launch(
    WidgetTester tester, {
    bool flag = true,
    TargetPlatform platform = TargetPlatform.android,
    bool ar = false,
  }) async {
    debugDefaultTargetPlatformOverride = platform;
    tester.view.physicalSize = const Size(400, 1200);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() {
      debugDefaultTargetPlatformOverride = null;
      tester.view.reset();
    });
    final state = PatientAppState()..attachFlags(flagsWith({AppFlags.cloudBackup: flag}));
    if (ar) state.setLang(LanguageCode.ar);
    await state.backup.load(prefs);
    await tester.pumpWidget(
      ProviderScope(
        retry: noProviderRetry,
        overrides: [
          backupServiceProvider.overrideWithValue(service),
          analyticsLoggerProvider.overrideWithValue(analytics),
          backupPrefsProvider.overrideWith((_) => state.backup),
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

  /// "Turn on backup", then Continue on "Where should your backup go?"
  /// with [pick] (or the platform's default) chosen.
  Future<void> turnOn(WidgetTester tester, {String? pick}) async {
    await tester.tap(find.bySemanticsIdentifier('backup.consentTurnOn'));
    await frames(tester);
    if (pick != null) {
      await tester.tap(find.bySemanticsIdentifier('backup.where.$pick'));
      await frames(tester);
    }
    await tester.tap(find.bySemanticsIdentifier('backup.whereContinue'));
    await frames(tester);
  }

  testWidgets('shown on launch to an onboarded patient with no consent record', (tester) async {
    final s = await launch(tester);

    expect(find.text(r(s).consent_title), findsOneWidget);
    expect(find.text(r(s).consent_body), findsOneWidget);
    for (final point in [r(s).consent_p1_t, r(s).consent_p2_t, r(s).consent_p3_t]) {
      expect(find.text(point), findsOneWidget);
    }
    expect(find.text(r(s).consent_foot), findsOneWidget);
  });

  testWidgets('the ask being shown is an event', (tester) async {
    await launch(tester);
    expect(analytics.events.single.$1, 'backup_offer_shown');
  });

  testWidgets('Back from the ask is an event: declined', (tester) async {
    await launch(tester);
    await tester.binding.handlePopRoute();
    await frames(tester);
    expect(analytics.events.last.$1, 'backup_offer_declined');
    expect(analytics.events.last.$2, {'result': 'not_now'});
  });

  testWidgets('Where: Android offers Google Drive, and Balsm Cloud only as coming soon', (tester) async {
    final s = await launch(tester);
    await tester.tap(find.bySemanticsIdentifier('backup.consentTurnOn'));
    await frames(tester);

    expect(find.text(r(s).where_title), findsOneWidget);
    expect(find.bySemanticsIdentifier('backup.where.icloud'), findsNothing);
    expect(find.bySemanticsIdentifier('backup.where.gdrive'), findsOneWidget);
    expect(find.text(r(s).where_android), findsOneWidget);
    // Block Store does not reliably keep the key across an uninstall on the
    // same phone, so the password need is stated before backup starts.
    expect(r(s).where_android, contains('reinstall'));
    expect(find.text(s.strings.storage.store_coming_soon), findsOneWidget);
    final balsm = tester.getSemantics(find.bySemanticsIdentifier('backup.where.balsm-cloud'));
    expect(balsm, isSemantics(hasEnabledState: true, isEnabled: false), reason: 'Balsm Cloud cannot be picked');

    await tester.tap(find.bySemanticsIdentifier('backup.where.balsm-cloud'));
    await frames(tester);
    await tester.tap(find.bySemanticsIdentifier('backup.whereContinue'));
    await frames(tester);
    verify(() => service.connect(BackupTarget.drive)).called(1);
  });

  testWidgets('Back on Where returns to the ask; nothing is decided', (tester) async {
    final s = await launch(tester);
    await tester.tap(find.bySemanticsIdentifier('backup.consentTurnOn'));
    await frames(tester);
    await tester.tap(find.bySemanticsIdentifier('backup.stepBack'));
    await frames(tester);

    expect(find.text(r(s).consent_title), findsOneWidget);
    expect(s.backup.consentDeclined, isFalse);
    verifyNever(() => service.connect(any()));
  });

  testWidgets('iPhone offers iCloud first, and can pick Google Drive instead', (tester) async {
    final s = await launch(tester, platform: TargetPlatform.iOS);
    await tester.tap(find.bySemanticsIdentifier('backup.consentTurnOn'));
    await frames(tester);
    final icloud = tester.getSemantics(find.bySemanticsIdentifier('backup.where.icloud'));
    expect(icloud, isSemantics(isChecked: true));
    expect(find.text(r(s).where_android), findsNothing);

    await tester.tap(find.bySemanticsIdentifier('backup.where.gdrive'));
    await frames(tester);
    await tester.tap(find.bySemanticsIdentifier('backup.whereContinue'));
    await frames(tester);

    verify(() => service.connect(BackupTarget.drive)).called(1);
    // Google Drive on iPhone is locked with the phone's key too (1.5): the
    // password is an optional second lock, as with iCloud.
    final m = accountMessagesOf('en');
    expect(find.text(m.protectTitle), findsOneWidget);
    expect(s.backup.enabled, isFalse, reason: 'nothing is saved before Turn on backup');
    await tester.tap(find.bySemanticsIdentifier('backup.protectTurnOn'));
    await frames(tester);
    expect(s.backup.target, BackupTarget.drive);
    expect(s.backup.enabled, isTrue);
    verify(() => service.flush(manual: true)).called(1);
  });

  testWidgets('accept on Android: the required password sheet, then consent recorded and backup on', (tester) async {
    final s = await launch(tester);

    await turnOn(tester);

    final m = accountMessagesOf('en');
    expect(find.text(m.passwordRequiredBody), findsOneWidget);
    expect(find.text(m.passwordSkip), findsNothing, reason: 'required on Android');
    expect(find.text(m.protectTitle), findsNothing, reason: 'Android has no phone-key-only lock');
    expect(s.backup.enabled, isFalse, reason: 'nothing is saved before the password');

    final fields = find.byType(TextField);
    await tester.enterText(fields.at(0), 'a-long-password');
    await tester.enterText(fields.at(1), 'a-long-password');
    await tester.tap(find.bySemanticsIdentifier('backup.passwordSaved'));
    await frames(tester);
    await tester.tap(find.bySemanticsIdentifier('backup.passwordSave'));
    await frames(tester);

    expect(s.backup.enabled, isTrue);
    expect(s.backup.target, BackupTarget.drive);
    expect(await prefs.backupConsentAt(), isNotNull);
    expect(await prefs.backupEnabled(), isTrue);
    expect(analytics.events.map((e) => e.$1), ['backup_offer_shown', 'backup_enabled']);
    expect(analytics.events.last.$2, {'target': 'drive'});
    verify(() => service.setPassword('a-long-password')).called(1);
    expect(s.backup.passwordSet, isTrue);
  });

  group('accept on Android, the password cannot be saved', () {
    Future<PatientAppState> fail(WidgetTester tester) async {
      when(() => service.setPassword(any())).thenThrow(StateError('no network'));
      final s = await launch(tester);
      await turnOn(tester);
      final fields = find.byType(TextField);
      await tester.enterText(fields.at(0), 'a-long-password');
      await tester.enterText(fields.at(1), 'a-long-password');
      await tester.tap(find.bySemanticsIdentifier('backup.passwordSaved'));
      await frames(tester);
      await tester.tap(find.bySemanticsIdentifier('backup.passwordSave'));
      await frames(tester);
      return s;
    }

    testWidgets('backup stays off', (tester) async {
      final s = await fail(tester);
      expect(s.backup.enabled, isFalse);
    });

    testWidgets('it says so', (tester) async {
      final s = await fail(tester);
      expect(find.text(r(s).consent_pw_failed), findsOneWidget);
    });
  });

  group('whose backup it is', () {
    Future<PatientAppState> accept(WidgetTester tester) async {
      final s = await launch(tester);
      await turnOn(tester);
      final fields = find.byType(TextField);
      await tester.enterText(fields.at(0), 'a-long-password');
      await tester.enterText(fields.at(1), 'a-long-password');
      await tester.tap(find.bySemanticsIdentifier('backup.passwordSaved'));
      await frames(tester);
      await tester.tap(find.bySemanticsIdentifier('backup.passwordSave'));
      await frames(tester);
      return s;
    }

    testWidgets('this account’s, before its password is set', (tester) async {
      await accept(tester);
      verifyInOrder([() => service.claim(), () => service.setPassword(any())]);
    });

    testWidgets('left as it was when the patient backs out', (tester) async {
      await launch(tester);
      await turnOn(tester);
      await tester.tap(find.bySemanticsIdentifier('backup.passwordCancel'));
      await frames(tester);
      verifyNever(() => service.claim());
    });

    testWidgets('could not be told: backup stays off', (tester) async {
      when(() => service.claim()).thenAnswer((_) async => throw StateError('keychain'));
      expect((await accept(tester)).backup.enabled, isFalse);
    });

    testWidgets('could not be told: it says so', (tester) async {
      when(() => service.claim()).thenAnswer((_) async => throw StateError('keychain'));
      await accept(tester);
      expect(find.text(accountMessagesOf('en').backupFailed), findsOneWidget);
    });
  });

  testWidgets('paused by a removed account: asks before the copy is replaced', (tester) async {
    when(() => service.isPaused()).thenAnswer((_) async => true);
    final s = await launch(tester, platform: TargetPlatform.iOS);
    await turnOn(tester);

    expect(find.text(accountMessagesOf('en').replaceTitle), findsOneWidget);
    expect(s.backup.enabled, isFalse);
  });

  testWidgets('paused by a removed account, Replace: the pause is lifted', (tester) async {
    when(() => service.isPaused()).thenAnswer((_) async => true);
    await launch(tester, platform: TargetPlatform.iOS);
    await turnOn(tester);
    await tester.tap(find.bySemanticsIdentifier('backup.replaceConfirm'));
    await frames(tester);
    await tester.tap(find.bySemanticsIdentifier('backup.protectTurnOn'));
    await frames(tester);

    verify(() => service.liftPause()).called(1);
  });

  testWidgets('Cancel on the Android password sheet saves nothing; the ask comes back', (tester) async {
    final s = await launch(tester);
    await turnOn(tester);
    await tester.tap(find.bySemanticsIdentifier('backup.passwordCancel'));
    await frames(tester);

    expect(s.backup.enabled, isFalse);
    expect(await prefs.backupConsentAt(), isNull);
    expect(await prefs.backupConsentDeclined(), isFalse);
    expect(analytics.events.map((e) => e.$1), isNot(contains('backup_enabled')));
    verifyNever(() => service.flush(manual: any(named: 'manual')));
  });

  testWidgets('accept on Android asks Google Drive first; a cancelled prompt saves nothing', (tester) async {
    when(() => service.connect(BackupTarget.drive)).thenAnswer((_) async => false);
    final s = await launch(tester);

    await turnOn(tester);

    verify(() => service.connect(BackupTarget.drive)).called(1);
    expect(s.backup.enabled, isFalse);
    expect(await prefs.backupEnabled(), isFalse);
    expect(await prefs.backupConsentAt(), isNull);
    expect(await prefs.backupConsentDeclined(), isFalse);
    expect(find.text(accountMessagesOf('en').passwordRequiredBody), findsNothing);
    expect(analytics.events.map((e) => e.$1), isNot(contains('backup_enabled')));
    verifyNever(() => service.flush(manual: any(named: 'manual')));
  });

  for (final (lang, ar) in [('en', false), ('ar', true)]) {
    group('iCloud picked on a device signed out of it, $lang', () {
      late Messages m;

      setUp(() async {
        await accountStrings.loadFor(Locale(lang));
        m = accountMessagesOf(lang);
        when(() => service.connect(BackupTarget.icloud)).thenAnswer((_) async => false);
      });

      Future<PatientAppState> open(WidgetTester tester) async {
        final s = await launch(tester, platform: TargetPlatform.iOS, ar: ar);
        await turnOn(tester);
        return s;
      }

      Future<void> tapId(WidgetTester tester, String id) async {
        await tester.tap(find.bySemanticsIdentifier(id));
        await frames(tester);
      }

      testWidgets('says so before going Home: signed out, nothing backed up, backup stays off', (tester) async {
        final s = await open(tester);
        expect(find.text(m.stIcloudOutTitle), findsOneWidget);
        expect(find.text(m.outIcloudBody), findsOneWidget);
        expect(s.backup.enabled, isFalse);
        expect(await prefs.backupConsentAt(), isNull);
        verifyNever(() => service.flush(manual: any(named: 'manual')));
      });

      testWidgets('Not now is a Not now: backup off, the ask does not come back', (tester) async {
        final s = await open(tester);
        await tapId(tester, 'backup.outNotNow');
        expect(find.text('home'), findsOneWidget);
        expect(s.backup.enabled, isFalse);
        expect(await prefs.backupConsentDeclined(), isTrue);
      });

      testWidgets('signed in, then Try again: goes on to the lock and turns on', (tester) async {
        final s = await open(tester);
        when(() => service.connect(BackupTarget.icloud)).thenAnswer((_) async => true);
        await tapId(tester, 'backup.outRetry');
        await tapId(tester, 'backup.protectTurnOn');
        expect((s.backup.enabled, s.backup.target), (true, BackupTarget.icloud));
        verify(() => service.flush(manual: true)).called(1);
      });

      testWidgets('Google Drive instead: turns on there', (tester) async {
        final s = await open(tester);
        await tapId(tester, 'backup.outUseOther');
        await tapId(tester, 'backup.protectTurnOn');
        expect((s.backup.enabled, s.backup.target), (true, BackupTarget.drive));
      });
    });
  }

  testWidgets('a declined Google prompt says so instead of going Home as if it worked', (tester) async {
    when(() => service.connect(BackupTarget.drive)).thenAnswer((_) async => false);
    await launch(tester);
    await turnOn(tester);
    final m = accountMessagesOf('en');
    expect(find.text(m.outDriveTitle), findsOneWidget);
    expect(find.text(m.outDriveBody), findsOneWidget);
  });

  testWidgets("accept on iPhone: locked with the phone's key; Not now on the password keeps it optional",
      (tester) async {
    final s = await launch(tester, platform: TargetPlatform.iOS);

    await turnOn(tester);
    final m = accountMessagesOf('en');
    expect(find.text(m.protectTitle), findsOneWidget);
    expect(find.text(m.protectStepAccount), findsOneWidget);
    expect(find.text(m.protectStepUnlock), findsOneWidget);
    expect(find.textContaining(m.privacyKeychain, findRichText: true), findsOneWidget);

    await tester.tap(find.bySemanticsIdentifier('backup.protectAddPassword'));
    await frames(tester);
    expect(find.text(m.passwordOptionalBody), findsOneWidget);
    await tester.tap(find.bySemanticsIdentifier('backup.passwordSkip'));
    await frames(tester);
    expect(find.text(m.protectTitle), findsOneWidget, reason: 'Not now goes back to the lock step');
    expect(s.backup.enabled, isFalse);

    await tester.tap(find.bySemanticsIdentifier('backup.protectTurnOn'));
    await frames(tester);

    verify(() => service.flush(manual: true)).called(1);
    verifyNever(() => service.setPassword(any()));
    expect(s.backup.enabled, isTrue);
    expect(s.backup.target, BackupTarget.icloud);
  });

  testWidgets('accept on iPhone with a password too: saving it turns backup on with it', (tester) async {
    final s = await launch(tester, platform: TargetPlatform.iOS);
    await turnOn(tester);
    await tester.tap(find.bySemanticsIdentifier('backup.protectAddPassword'));
    await frames(tester);

    final fields = find.byType(TextField);
    await tester.enterText(fields.at(0), 'a-long-password');
    await tester.enterText(fields.at(1), 'a-long-password');
    await tester.tap(find.bySemanticsIdentifier('backup.passwordSaved'));
    await frames(tester);
    await tester.tap(find.bySemanticsIdentifier('backup.passwordSave'));
    await frames(tester);

    expect(s.backup.enabled, isTrue);
    verify(() => service.setPassword('a-long-password')).called(1);
    expect(s.backup.passwordSet, isTrue);
  });

  testWidgets('iPhone whose key does not sync: turn on iCloud Keychain, or a required password', (tester) async {
    when(() => service.passwordRequired()).thenAnswer((_) async => true);
    final s = await launch(tester, platform: TargetPlatform.iOS);
    await turnOn(tester);
    final m = accountMessagesOf('en');
    expect(find.text(m.noSyncTitle), findsOneWidget);
    expect(find.textContaining(m.noSyncNote, findRichText: true), findsOneWidget);
    expect(find.bySemanticsIdentifier('backup.protectTurnOn'), findsNothing);

    await tester.tap(find.bySemanticsIdentifier('backup.protectUsePassword'));
    await frames(tester);
    expect(find.text(m.passwordRequiredBodyIos), findsOneWidget);
    expect(find.bySemanticsIdentifier('backup.passwordSkip'), findsNothing);
    expect(s.backup.enabled, isFalse);
    await tester.tap(find.bySemanticsIdentifier('backup.passwordCancel'));
    await frames(tester);

    // Still off: the step stays, its note says where the setting is.
    await tester.tap(find.bySemanticsIdentifier('backup.protectRecheck'));
    await frames(tester);
    expect(find.text(m.noSyncTitle), findsOneWidget);

    // Turned on meanwhile: the phone's key is enough again.
    when(() => service.passwordRequired()).thenAnswer((_) async => false);
    await tester.tap(find.bySemanticsIdentifier('backup.protectRecheck'));
    await frames(tester);
    expect(find.text(m.protectTitle), findsOneWidget);
  });

  testWidgets('Moving between iPhone and Android: backup goes on, then the recovery key opens', (tester) async {
    when(() => service.makeRecoveryKey()).thenAnswer((_) async => throw StateError('not in this test'));
    final s = await launch(tester, platform: TargetPlatform.iOS);
    await turnOn(tester);
    await tester.tap(find.bySemanticsIdentifier('backup.protectRecoveryKey'));
    await frames(tester);

    expect(s.backup.enabled, isTrue);
    verifyNever(() => service.setPassword(any()));
    expect(find.bySemanticsIdentifier('recoveryKey.instead'), findsOneWidget);
  });

  testWidgets('Back on the lock step saves nothing; the ask comes back next launch', (tester) async {
    final s = await launch(tester, platform: TargetPlatform.iOS);
    await turnOn(tester);
    await tester.binding.handlePopRoute();
    await frames(tester);

    expect(s.backup.enabled, isFalse);
    expect(await prefs.backupConsentAt(), isNull);
    expect(await prefs.backupConsentDeclined(), isFalse);
  });

  Accent accentAt(WidgetTester tester, String id) => AccentScope.of(tester.element(find.bySemanticsIdentifier(id)));

  testWidgets('the iPhone lock step keeps the app accent', (tester) async {
    final s = await launch(tester, platform: TargetPlatform.iOS);
    await turnOn(tester);
    expect(accentAt(tester, 'backup.protectTurnOn'), s.accent);
  });

  testWidgets('the Android password sheet keeps the app accent', (tester) async {
    final s = await launch(tester);
    await turnOn(tester);
    expect(accentAt(tester, 'backup.password'), s.accent);
  });

  testWidgets('the "not signed in" sheet keeps the app accent', (tester) async {
    when(() => service.connect(any())).thenAnswer((_) async => false);
    final s = await launch(tester, platform: TargetPlatform.iOS);
    await turnOn(tester);
    expect(accentAt(tester, 'backup.outRetry'), s.accent);
  });

  testWidgets('Not now is remembered and never asked again', (tester) async {
    final s = await launch(tester);

    await tester.tap(find.bySemanticsIdentifier('backup.consentLater'));
    await frames(tester);

    expect(s.backup.enabled, isFalse);
    expect(s.backup.consentDeclined, isTrue);
    expect(await prefs.backupConsentDeclined(), isTrue);
    expect(await prefs.backupConsentAt(), isNull);

    // The next launch.
    resetBackupConsentForTest();
    await tester.pumpWidget(const SizedBox());
    final next = await launch(tester);
    expect(find.text(r(next).consent_title), findsNothing);
  });

  testWidgets('shown once: the app remounting in the same run does not ask again', (tester) async {
    await launch(tester);
    await tester.tap(find.bySemanticsIdentifier('backup.consentLater'));
    await frames(tester);
    // Declined, then the record is lost (say, prefs reset): the same run still
    // does not ask a second time.
    kv.store.clear();

    await tester.pumpWidget(const SizedBox());
    final again = await launch(tester);

    expect(find.text(r(again).consent_title), findsNothing);
  });

  testWidgets('not shown once consent was recorded', (tester) async {
    await prefs.setBackupConsentAt(DateTime.utc(2026, 11, 2));

    final s = await launch(tester);

    expect(find.text(r(s).consent_title), findsNothing);
  });

  testWidgets('not shown with the backup flag off', (tester) async {
    final s = await launch(tester, flag: false);

    expect(find.text(r(s).consent_title), findsNothing);
  });

  testWidgets('a flag that arrives after launch still brings the ask in the same run', (tester) async {
    final s = await launch(tester, flag: false);
    expect(find.text(r(s).consent_title), findsNothing);

    s.attachFlags(flagsWith({AppFlags.cloudBackup: true}));
    await frames(tester);

    expect(find.text(r(s).consent_title), findsOneWidget);
  });

  testWidgets('waits for a screen still on top of the app (the terms page closing) to go first', (tester) async {
    tester.view.physicalSize = const Size(400, 1200);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    final s = PatientAppState()..attachFlags(flagsWith({AppFlags.cloudBackup: true}));
    await s.backup.load(prefs);
    final nav = GlobalKey<NavigatorState>();
    await tester.pumpWidget(
      ProviderScope(
        retry: noProviderRetry,
        overrides: [
          backupServiceProvider.overrideWithValue(service),
          analyticsLoggerProvider.overrideWithValue(analytics),
        ],
        child: AppScope(
          state: s,
          child: MaterialApp(
            navigatorKey: nav,
            onGenerateRoute: (_) => MaterialPageRoute<void>(builder: (_) => const SizedBox()),
            onGenerateInitialRoutes: (_) => [
              MaterialPageRoute<void>(builder: (_) => const BackupConsentOnLaunch(child: Scaffold(body: Text('home')))),
              MaterialPageRoute<void>(builder: (_) => const Scaffold(body: Text('terms'))),
            ],
          ),
        ),
      ),
    );
    await frames(tester);
    // Not pushed over (or under) the page still on top.
    expect(find.text(r(s).consent_title), findsNothing);

    nav.currentState!.pop();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));
    // Still closing: a tap meant for it must not land on the ask.
    expect(find.text(r(s).consent_title), findsNothing);

    await frames(tester);
    expect(find.text('terms'), findsNothing);
    expect(find.text(r(s).consent_title), findsOneWidget);
  });

  testWidgets('the ask and Where lay out in Arabic on a phone without overflowing', (tester) async {
    final s = await launch(tester, ar: true);
    expect(find.text(r(s).consent_title), findsOneWidget);
    expect(tester.takeException(), isNull);

    await tester.tap(find.bySemanticsIdentifier('backup.consentTurnOn'));
    await frames(tester);
    expect(find.text(r(s).where_title), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  group('Back up to a cloud from its screen in Storage & sync', () {
    /// Storage & sync's "Back up to Google Drive" while backup is off, on an
    /// iPhone (whose default pick would be iCloud).
    Future<PatientAppState> fromSettings(WidgetTester tester) async {
      debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
      tester.view.physicalSize = const Size(400, 1200);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        debugDefaultTargetPlatformOverride = null;
        tester.view.reset();
      });
      when(() => service.isPaused()).thenAnswer((_) async => false);
      final state = PatientAppState()..attachFlags(flagsWith({AppFlags.cloudBackup: true}));
      await state.backup.load(prefs);
      await tester.pumpWidget(
        ProviderScope(
          retry: noProviderRetry,
          overrides: [
            backupServiceProvider.overrideWithValue(service),
            analyticsLoggerProvider.overrideWithValue(analytics),
            backupPrefsProvider.overrideWith((_) => state.backup),
          ],
          child: AppScope(
            state: state,
            child: MaterialApp(
              home: Consumer(
                builder: (context, ref, _) => Scaffold(
                  body: TextButton(
                    onPressed: () => startBackupConsent(context, ref, BackupTarget.drive),
                    child: const Text('back up to drive'),
                  ),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('back up to drive'));
      await frames(tester);
      return state;
    }

    testWidgets("the ask, then Where with that cloud picked; then how it's locked", (tester) async {
      final s = await fromSettings(tester);
      expect(find.text(r(s).consent_title), findsOneWidget);
      await tester.tap(find.bySemanticsIdentifier('backup.consentTurnOn'));
      await frames(tester);
      expect(
        tester.getSemantics(find.bySemanticsIdentifier('backup.where.gdrive')),
        isSemantics(isChecked: true),
      );
      expect(
        tester.getSemantics(find.bySemanticsIdentifier('backup.where.icloud')),
        isSemantics(isChecked: false),
      );

      await tester.tap(find.bySemanticsIdentifier('backup.whereContinue'));
      await frames(tester);

      verify(() => service.connect(BackupTarget.drive)).called(1);
      final m = accountMessagesOf('en');
      // iPhone + Google Drive: locked with the phone's key, password optional.
      expect(find.text(m.protectTitle), findsOneWidget);
      expect(s.backup.enabled, isFalse, reason: "nothing is on before it's locked");
    });

    testWidgets('Not now leaves everything as it was and is not a refusal', (tester) async {
      final s = await fromSettings(tester);
      await tester.tap(find.bySemanticsIdentifier('backup.consentLater'));
      await frames(tester);
      expect(s.backup.enabled, isFalse);
      expect(s.backup.consentDeclined, isFalse);
      verifyNever(() => service.connect(any()));
    });
  });
}
