import 'package:app/balsm_app/app_state.dart';
import 'package:app/balsm_app/flags.dart';
import 'package:app/balsm_app/prefs.dart';
import 'package:app/balsm_app/screens/backup_host.dart';
import 'package:app/balsm_app/screens/restore_flow.dart';
import 'package:core/core.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mocktail/mocktail.dart';

import 'support/flag_overrides.dart';

class _Keychain extends SecureStorageWrapper {
  final data = <String, String>{};
  @override
  Future<String?> readToken(String key) async => data[key];
  @override
  Future<void> writeToken(String key, String value) async => data[key] = value;
  @override
  Future<void> deleteToken(String key) async => data.remove(key);
}

class _Service extends Mock implements BackupService {}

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

/// Finds [candidates]; nothing is restored in these tests.
class _Engine extends Fake implements RestoreEngine {
  _Engine(this.candidates);
  final List<BackupCandidate> candidates;

  @override
  Future<List<BackupCandidate>> discover() async => candidates;

  @override
  Future<String?> incompleteRestore() async => null;
}

BackupCandidate _candidate(String id, DateTime at) => BackupCandidate(
      backupId: id,
      header: ManifestHeader(
        createdAt: at,
        deviceInstallId: 'install-$id',
        deviceModel: 'samsung SM-A175F',
        platform: 'android',
        appVersion: '1.0',
        sizeBytes: 1 << 20,
      ),
    );

void main() {
  testWidgets('the scoped backup screens follow the app language: Arabic framework strings and dates', (tester) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.android;
    tester.view.physicalSize = const Size(400, 1000);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() {
      debugDefaultTargetPlatformOverride = null;
      tester.view.reset();
    });
    final state = PatientAppState()
      ..attachFlags(flagsWith({AppFlags.cloudBackup: true}))
      ..setLang(LanguageCode.ar);
    final engine = _Engine([
      _candidate('new', DateTime(2026, 12, 2, 21, 5)),
      _candidate('old', DateTime(2026, 12, 2, 9, 14)),
    ]);

    await tester.pumpWidget(
      ProviderScope(
        retry: noProviderRetry,
        overrides: [
          backupServiceProvider.overrideWithValue(_Service()),
          restoreEngineProvider.overrideWithValue(engine),
          restoreEngineForProvider.overrideWithValue((_) => engine),
          secureStorageProvider.overrideWithValue(_Keychain()),
          analyticsLoggerProvider.overrideWithValue(const NoopAnalyticsLogger()),
          backupPrefsProvider.overrideWith((_) => state.backup),
          currentUserIdProvider.overrideWithValue(const UserId.value('u1')),
        ],
        child: AppScope(
          state: state,
          // As the shell's app: Arabic, with the framework's localizations.
          child: MaterialApp(
            localizationsDelegates: GlobalMaterialLocalizations.delegates,
            supportedLocales: const [Locale('en'), Locale('ar', 'EG')],
            locale: const Locale('ar'),
            home: Builder(
              builder: (context) => Scaffold(
                body: TextButton(onPressed: () => openBackupRestoreFlow(context), child: const Text('open')),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    for (var i = 0; i < 20; i++) {
      await tester.pump(const Duration(milliseconds: 50));
    }

    final card = find.bySemanticsIdentifier('restore.candidate.0');
    expect(card, findsOneWidget);
    final inner = tester.element(card);
    expect(Localizations.localeOf(inner).languageCode, 'ar');
    expect(MaterialLocalizations.of(inner), isNot(isA<DefaultMaterialLocalizations>()));
    expect(find.byType(RestoreFlow), findsOneWidget);
    final text =
        tester.widgetList<Text>(find.descendant(of: card, matching: find.byType(Text))).map((t) => t.data).join('\n');
    expect(text, contains('ديسمبر'), reason: 'Arabic month name');
    expect(text, contains('9:05'), reason: 'the time, in Western digits as the design');
    expect(tester.takeException(), isNull);
  });

  group('Back from a cloud screen returns to Storage & sync', () {
    Future<void> frames(WidgetTester tester) async {
      for (var i = 0; i < 20; i++) {
        await tester.pump(const Duration(milliseconds: 50));
      }
    }

    Future<void> openDriveScreen(WidgetTester tester) async {
      debugDefaultTargetPlatformOverride = TargetPlatform.android;
      tester.view.physicalSize = const Size(400, 1000);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        debugDefaultTargetPlatformOverride = null;
        tester.view.reset();
      });
      final state = PatientAppState()..attachFlags(flagsWith({AppFlags.cloudBackup: true}));
      await state.backup.load(PatientAppPrefs(_MemoryKV()));
      await state.backup.setTarget(BackupTarget.drive);
      await state.backup.setEnabled(true);
      final engine = _Engine(const []);
      final service = _Service();
      registerFallbackValue(BackupTarget.drive);
      when(() => service.passwordRequiredFor(any())).thenReturn(true);
      await tester.pumpWidget(
        ProviderScope(
          retry: noProviderRetry,
          overrides: [
            backupServiceProvider.overrideWithValue(service),
            restoreEngineProvider.overrideWithValue(engine),
            restoreEngineForProvider.overrideWithValue((_) => engine),
            secureStorageProvider.overrideWithValue(_Keychain()),
            analyticsLoggerProvider.overrideWithValue(const NoopAnalyticsLogger()),
            backupPrefsProvider.overrideWith((_) => state.backup),
            currentUserIdProvider.overrideWithValue(const UserId.value('u1')),
          ],
          child: AppScope(
            state: state,
            child: MaterialApp(
              home: Builder(
                builder: (context) => Scaffold(
                  body: TextButton(onPressed: () => openBackupSettings(context), child: const Text('profile')),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('profile'));
      await frames(tester);
      await tester.tap(find.bySemanticsIdentifier('backup.cloud.gdrive'));
      await frames(tester);
      expect(find.bySemanticsIdentifier('backup.cloudDisconnect'), findsOneWidget);
    }

    testWidgets('the system Back', (tester) async {
      await openDriveScreen(tester);

      await tester.binding.handlePopRoute();
      await frames(tester);

      expect(find.bySemanticsIdentifier('backup.cloud.gdrive'), findsOneWidget);
      expect(find.bySemanticsIdentifier('backup.cloudDisconnect'), findsNothing);
    });

    testWidgets('the system Back twice leaves Storage & sync too', (tester) async {
      await openDriveScreen(tester);

      await tester.binding.handlePopRoute();
      await frames(tester);
      await tester.binding.handlePopRoute();
      await frames(tester);

      expect(find.bySemanticsIdentifier('backup.cloud.gdrive'), findsNothing);
      expect(find.text('profile'), findsOneWidget);
    });

    testWidgets('Cancel on Disconnect, then the system Back', (tester) async {
      await openDriveScreen(tester);
      await tester.tap(find.bySemanticsIdentifier('backup.cloudDisconnect'));
      await frames(tester);
      await tester.tap(find.bySemanticsIdentifier('backup.disconnectCancel'));
      await frames(tester);
      expect(find.bySemanticsIdentifier('backup.cloudDisconnect'), findsOneWidget);

      await tester.binding.handlePopRoute();
      await frames(tester);

      expect(find.bySemanticsIdentifier('backup.cloud.gdrive'), findsOneWidget);
      expect(find.bySemanticsIdentifier('backup.cloudDisconnect'), findsNothing);
    });
  });
}
