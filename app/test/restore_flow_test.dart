import 'dart:async';
import 'dart:io' show FileSystemException;

import 'package:account/account.dart' show BackupSettingsScreen, accountStrings, kBackupRestoreRoute;
import 'package:app/balsm_app/app_state.dart';
import 'package:app/balsm_app/auth/device_account_remover.dart';
import 'package:app/balsm_app/backup/backup_wiring.dart' show keptBackupIdProvider;
import 'package:app/balsm_app/dev/shake_to_dev_config.dart';
import 'package:app/balsm_app/flags.dart';
import 'package:app/balsm_app/i18n/strings.i69n.dart';
import 'package:app/balsm_app/routes.dart';
import 'package:app/balsm_app/screens/auth_flow.dart';
import 'package:app/balsm_app/screens/remove_device_account.dart';
import 'package:app/balsm_app/screens/restore_flow.dart';
import 'package:auth/auth.dart';
import 'package:core/core.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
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

class _Analytics extends NoopAnalyticsLogger {
  final events = <(String, Map<String, Object?>?)>[];
  @override
  void logEvent(String name, {Map<String, Object?>? props, bool key = false}) => events.add((name, props));
  List<String> get names => events.map((e) => e.$1).toList();
}

class _Offline extends Mock implements OfflineAccountService {}

class _Service extends Mock implements BackupService {}

class _Remover extends Mock implements DeviceAccountRemover {}

/// Records what the flow asks of the restored rows and files.
class _Data implements RestoredData {
  final calls = <String>[];
  bool failNext = false;
  void _maybeFail() {
    if (!failNext) return;
    failNext = false;
    throw const FileSystemException('disk');
  }

  @override
  Future<void> keep({required String from, required String to, bool intoExisting = false}) async {
    _maybeFail();
    calls.add('keep $from->$to${intoExisting ? ' (existing)' : ''}');
  }

  @override
  Future<void> discard(String owner) async {
    _maybeFail();
    calls.add('discard $owner');
  }
}

/// A [RestoreEngine] scripted per test.
class _Engine implements RestoreEngine {
  List<BackupCandidate> candidates = [];
  String? incomplete;
  Exception? discoverError;

  /// Per password (null: no password given).
  KeyResolution Function(String? password) resolve = (_) => KeyResolved(BackupKeys(Uint8List(32)));
  Exception? preflightError;
  Object? restoreError;
  List<ManifestAccount> accounts = const [];

  final resolved = <String?>[];
  final restored = <String>[];

  @override
  Future<List<BackupCandidate>> discover() async {
    if (discoverError != null) throw discoverError!;
    return candidates;
  }

  @override
  Future<KeyResolution> resolveKey(BackupCandidate c, {String? password}) async {
    resolved.add(password);
    return resolve(password);
  }

  @override
  Future<void> preflight(BackupCandidate c, BackupKeys keys) async {
    if (preflightError != null) throw preflightError!;
  }

  @override
  Stream<RestoreProgress> restore(BackupCandidate c, BackupKeys keys) async* {
    restored.add(c.backupId);
    yield const RestoreStep('manifest', 0);
    final error = restoreError;
    if (error is Exception) throw error;
    if (error is Error) throw error;
    yield const RestoreStep('database', 0.5);
    yield const RestoreStep('files', 1);
    yield RestoreDone(accounts);
  }

  @override
  Future<String?> incompleteRestore() async => incomplete;

  @override
  Future<void> recoverInterruptedRestore() async {}
}

BackupCandidate _candidate(String id, {String model = 'Pixel 7', DateTime? at}) => BackupCandidate(
      backupId: id,
      header: ManifestHeader(
        createdAt: at ?? DateTime.utc(2026, 11, 20),
        deviceInstallId: 'install-$id',
        deviceModel: model,
        platform: 'android',
        appVersion: '1.0',
      ),
    );

const _server = ManifestAccount(
  id: 'srv-1',
  type: 'server',
  displayName: 'Layla',
  email: 'layla@example.test',
  provider: 'password',
);

const _deviceOnly = ManifestAccount(
  id: 'dev-1',
  type: 'device_only',
  displayName: 'Layla',
  email: 'layla@example.test',
  provider: 'device',
);

Future<void> frames(WidgetTester tester) async {
  for (var i = 0; i < 10; i++) {
    await tester.pump(const Duration(milliseconds: 50));
  }
}

void main() {
  late _Engine engine;
  late _Keychain keychain;
  late _Analytics analytics;
  late _Offline offline;
  late _Data data;
  late PatientAppState state;
  late List<BackupTarget> targets;
  late int dbBuilds;
  RestoreExit? exit;

  setUp(() {
    engine = _Engine();
    keychain = _Keychain();
    analytics = _Analytics();
    offline = _Offline();
    data = _Data();
    targets = [];
    dbBuilds = 0;
    exit = null;
    state = PatientAppState()..attachFlags(flagsWith({AppFlags.cloudBackup: true}));
  });

  List<Override> overrides({UserId? current}) => [
        restoreEngineProvider.overrideWithValue(engine),
        restoreEngineForProvider.overrideWithValue((t) {
          targets.add(t);
          return engine;
        }),
        secureStorageProvider.overrideWithValue(keychain),
        analyticsLoggerProvider.overrideWithValue(analytics),
        backupPrefsProvider.overrideWith((_) => state.backup),
        currentUserIdProvider.overrideWithValue(current),
        restoredDataProvider.overrideWithValue(data),
        offlineAccountServiceProvider.overrideWithValue(offline),
        appDatabaseProvider.overrideWith((ref) {
          dbBuilds++;
          return _NoDb();
        }),
      ];

  void useScreen(WidgetTester tester, TargetPlatform platform) {
    debugDefaultTargetPlatformOverride = platform;
    tester.view.physicalSize = const Size(400, 1200);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() {
      debugDefaultTargetPlatformOverride = null;
      tester.view.reset();
    });
  }

  /// Opens the flow from a plain screen, as the welcome screen does.
  Future<ProviderContainer> openFlow(
    WidgetTester tester, {
    bool replaceExisting = false,
    TargetPlatform platform = TargetPlatform.android,
    UserId? current,
  }) async {
    useScreen(tester, platform);
    final container = ProviderContainer(retry: noProviderRetry, overrides: overrides(current: current));
    addTearDown(container.dispose);
    container.read(appDatabaseProvider);
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: AppScope(
          state: state,
          child: MaterialApp(
            home: Builder(
              builder: (context) => Scaffold(
                body: Center(
                  child: TextButton(
                    onPressed: () async {
                      exit = await openRestoreFlow(context, replaceExisting: replaceExisting);
                    },
                    child: const Text('open'),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await frames(tester);
    return container;
  }

  RestoreStrings r() => state.strings.restore;

  group('finding the backup', () {
    testWidgets('Android looks in Google Drive; one backup goes straight to restoring', (tester) async {
      engine.candidates = [_candidate('b1')];

      await openFlow(tester);

      expect(targets, [BackupTarget.drive]);
      expect(engine.restored, ['b1']);
      expect(exit, isA<RestoreExitDone>());
    });

    testWidgets('two backups: both listed with device and date; the chosen one is restored', (tester) async {
      engine.candidates = [
        _candidate('new', model: 'Pixel 8', at: DateTime.utc(2026, 12, 2)),
        _candidate('old', model: 'Galaxy A17', at: DateTime.utc(2026, 6, 2)),
      ];

      await openFlow(tester);

      expect(find.text(r().choose), findsOneWidget);
      expect(find.textContaining('Pixel 8'), findsOneWidget);
      expect(find.textContaining('Galaxy A17'), findsOneWidget);
      expect(engine.restored, isEmpty);

      await tester.tap(find.textContaining('Galaxy A17'));
      await frames(tester);

      expect(engine.restored, ['old']);
    });

    testWidgets('iPhone checks iCloud first and offers Google Drive', (tester) async {
      await openFlow(tester, platform: TargetPlatform.iOS);

      expect(targets, [BackupTarget.icloud]);
      expect(find.text(r().none(state.strings.storage.store_icloud)), findsOneWidget);

      engine.candidates = [_candidate('d1')];
      await tester.tap(find.text(r().from_drive));
      await frames(tester);

      expect(targets, [BackupTarget.icloud, BackupTarget.drive]);
      expect(engine.restored, ['d1']);
    });
  });

  group('the key', () {
    testWidgets('a password: wrong one says so, the right one restores and is remembered as set', (tester) async {
      engine
        ..candidates = [_candidate('b1')]
        ..resolve = (password) => switch (password) {
              null => const PasswordNeeded(),
              'right-password' => KeyResolved(BackupKeys(Uint8List(32))),
              _ => throw const RestoreWrongPasswordException(),
            };

      await openFlow(tester);
      expect(find.text(r().pw_title), findsOneWidget);
      expect(find.text(r().pw_wrong), findsNothing);

      await tester.enterText(find.byType(TextField), 'wrong-password');
      await tester.tap(find.text(r().go_on));
      await frames(tester);
      expect(find.text(r().pw_wrong), findsOneWidget);
      expect(engine.restored, isEmpty);

      await tester.enterText(find.byType(TextField), 'right-password');
      await tester.tap(find.text(r().go_on));
      await frames(tester);

      expect(engine.restored, ['b1']);
      expect(state.backup.passwordSet, isTrue);
      expect(analytics.events.last.$1, 'restore_completed');
      expect(analytics.events.last.$2, {'target': 'drive', 'key_source': 'password'});
    });

    testWidgets('the keychain key restores without asking', (tester) async {
      engine.candidates = [_candidate('b1')];

      await openFlow(tester);

      expect(engine.resolved, [null]);
      expect(state.backup.passwordSet, isFalse);
      expect(analytics.names, ['restore_started', 'restore_completed']);
      expect(analytics.events.first.$2, {'target': 'drive'});
      expect(analytics.events.last.$2, {'target': 'drive', 'key_source': 'keychain'});
    });

    testWidgets('unrecoverable: a plain explanation and Start fresh', (tester) async {
      engine
        ..candidates = [_candidate('b1')]
        ..resolve = (_) => const Unrecoverable();

      await openFlow(tester);
      expect(find.text(r().unrecoverable_title), findsOneWidget);
      expect(find.text(r().unrecoverable_body), findsOneWidget);

      await tester.tap(find.text(r().start_fresh));
      await frames(tester);

      expect(exit, isA<RestoreExitFresh>());
      expect(engine.restored, isEmpty);
    });
  });

  group('refusals', () {
    testWidgets('a backup from a newer app: update message, nothing restored', (tester) async {
      engine
        ..candidates = [_candidate('b1')]
        ..preflightError = const RestoreNewerVersionException();

      await openFlow(tester);

      expect(find.text(r().newer_title), findsOneWidget);
      expect(engine.restored, isEmpty);
      expect(analytics.events.last.$1, 'restore_failed');
      expect(analytics.events.last.$2, {'target': 'drive', 'error_class': 'newer_version'});
    });

    testWidgets('too little space: how much to free up', (tester) async {
      engine
        ..candidates = [_candidate('b1')]
        ..preflightError = const RestoreInsufficientSpaceException(300 << 20);

      await openFlow(tester);

      expect(find.text(r().space('300 MB')), findsOneWidget);
      expect(engine.restored, isEmpty);
    });

    testWidgets('too little space found by the restore itself says the same', (tester) async {
      engine
        ..candidates = [_candidate('b1')]
        ..restoreError = const RestoreInsufficientSpaceException(2 << 30);

      await openFlow(tester);

      expect(find.text(r().space('2.0 GB')), findsOneWidget);
    });

    testWidgets('a backup running: try again in a minute, and Try again restores', (tester) async {
      engine
        ..candidates = [_candidate('b1')]
        ..restoreError = const BackupBusyException();

      await openFlow(tester);
      expect(find.text(r().busy), findsOneWidget);

      engine.restoreError = null;
      await tester.tap(find.text(r().try_again));
      await frames(tester);

      expect(engine.restored, ['b1', 'b1']);
      expect(exit, isA<RestoreExitDone>());
    });

    testWidgets('a restore cut short and kept aside: contact support, and nothing to delete it', (tester) async {
      engine
        ..candidates = [_candidate('b1')]
        ..restoreError = RestoreInterruptedException();

      await openFlow(tester);

      expect(find.text(r().blocked_title), findsOneWidget);
      expect(find.text(r().try_again), findsNothing);
      expect(find.text(r().discard), findsNothing);
      expect(find.text(r().start_fresh), findsNothing);
      expect(analytics.events.last.$2, {'target': 'drive', 'error_class': 'interrupted'});
    });

    testWidgets('the database is reopened after a restore, and after a failed one', (tester) async {
      engine
        ..candidates = [_candidate('b1')]
        ..restoreError = StateError('boom');

      final container = await openFlow(tester);
      container.read(appDatabaseProvider);
      expect(dbBuilds, 2);
      expect(find.text(r().failed), findsOneWidget);

      engine.restoreError = null;
      await tester.tap(find.text(r().try_again));
      await frames(tester);
      container.read(appDatabaseProvider);

      expect(dbBuilds, 3);
    });
  });

  group('replacing data already on the phone', () {
    testWidgets('asks first; Cancel restores nothing', (tester) async {
      engine.candidates = [_candidate('b1')];

      await openFlow(tester, replaceExisting: true, current: const UserId.value('srv-1'));
      expect(find.text(r().replace_title), findsOneWidget);

      await tester.tap(find.text(state.strings.common.cancel));
      await frames(tester);

      expect(engine.restored, isEmpty);
      expect(exit, isA<RestoreExitFresh>());
    });

    testWidgets('Replace restores; the same account carries on', (tester) async {
      engine
        ..candidates = [_candidate('b1')]
        ..accounts = const [_server];

      await openFlow(tester, replaceExisting: true, current: const UserId.value('srv-1'));
      await tester.tap(find.text(r().replace_confirm));
      await frames(tester);

      expect(engine.restored, ['b1']);
      expect(exit, isA<RestoreExitDone>());
      expect(keychain.data, isNot(contains(RestoredAccountRecord.storageKey)));
      expect(state.backup.restoredAccountPending, isFalse);
    });

    testWidgets('finishing a restore cut short does not ask again', (tester) async {
      engine
        ..candidates = [_candidate('other'), _candidate('b1')]
        ..incomplete = 'b1';

      await openFlow(tester, replaceExisting: true, current: const UserId.value('srv-1'));

      expect(find.text(r().replace_title), findsNothing);
      expect(engine.restored, ['b1']);
    });

    testWidgets('Settings "Restore from backup" opens the flow, which asks to replace', (tester) async {
      useScreen(tester, TargetPlatform.android);
      engine.candidates = [_candidate('b1')];
      await accountStrings.loadFor(const Locale('en'));
      final router = GoRouter(
        initialLocation: '/backup',
        routes: [
          GoRoute(path: '/backup', builder: (_, __) => const BackupSettingsScreen()),
          GoRoute(
            path: '/restore',
            name: kBackupRestoreRoute,
            builder: (_, __) => const RestoreFlow(replaceExisting: true),
          ),
        ],
      );
      await tester.pumpWidget(
        ProviderScope(
          retry: noProviderRetry,
          overrides: [
            ...overrides(current: const UserId.value('srv-1')),
            backupServiceProvider.overrideWithValue(_Service()),
          ],
          child: AppScope(state: state, child: MaterialApp.router(routerConfig: router)),
        ),
      );
      await frames(tester);

      await tester.tap(find.text(accountStrings.current.restoreTitle));
      await frames(tester);

      expect(find.text(r().replace_title), findsOneWidget);
      expect(engine.restored, isEmpty);
    });
  });

  group('the restored account', () {
    testWidgets('a server account: sign in to it, with its email', (tester) async {
      engine
        ..candidates = [_candidate('b1')]
        ..accounts = const [_server];

      await openFlow(tester);
      expect(find.text(r().signin_body('layla@example.test')), findsOneWidget);

      await tester.tap(find.text(r().signin));
      await frames(tester);

      expect(exit, isA<RestoreExitSignIn>().having((e) => e.email, 'email', 'layla@example.test'));
      final waiting = await RestoredAccountRecord(keychain, state.backup).read();
      expect(waiting?.id, 'srv-1');
      expect(state.backup.restoredAccountPending, isTrue);
    });

    testWidgets("I can't sign in → keep on this phone: a device-only account takes the data", (tester) async {
      engine
        ..candidates = [_candidate('b1')]
        ..accounts = const [_server];
      when(() => offline.create(email: any(named: 'email'), password: any(named: 'password')))
          .thenAnswer((_) async => 'local-1');

      await openFlow(tester);
      await tester.tap(find.text(r().cant_signin));
      await frames(tester);
      await tester.tap(find.text(r().keep_device));
      await frames(tester);

      expect(find.text(r().lock_title), findsOneWidget);
      final fields = find.byType(TextField);
      expect(tester.widget<TextField>(fields.at(0)).controller!.text, 'layla@example.test');
      await tester.enterText(fields.at(1), 'short');
      await tester.enterText(fields.at(2), 'short');
      await tester.tap(find.text(r().go_on));
      await frames(tester);
      expect(find.text(r().pw_short('8')), findsOneWidget);

      await tester.enterText(fields.at(1), 'a-long-password');
      await tester.enterText(fields.at(2), 'a-long-password');
      await tester.tap(find.text(r().go_on));
      await frames(tester);

      verify(() => offline.create(email: 'layla@example.test', password: 'a-long-password')).called(1);
      expect(data.calls, ['keep srv-1->local-1']);
      expect(exit, isA<RestoreExitDeviceOnly>());
      expect(keychain.data, isNot(contains(RestoredAccountRecord.storageKey)));
      expect(state.backup.restoredAccountPending, isFalse);
    });

    testWidgets("I can't sign in → discard: the restored rows and files go", (tester) async {
      engine
        ..candidates = [_candidate('b1')]
        ..accounts = const [_server];

      await openFlow(tester);
      await tester.tap(find.text(r().cant_signin));
      await frames(tester);
      await tester.tap(find.text(r().discard));
      await frames(tester);

      expect(data.calls, ['discard srv-1']);
      expect(exit, isA<RestoreExitFresh>());
    });

    testWidgets('a step after the restore fails: Try again goes back to it, never restores twice', (tester) async {
      engine
        ..candidates = [_candidate('b1')]
        ..accounts = const [_server];
      data.failNext = true;

      await openFlow(tester);
      await tester.tap(find.text(r().cant_signin));
      await frames(tester);
      await tester.tap(find.text(r().discard));
      await frames(tester);
      expect(find.text(r().failed), findsOneWidget);

      await tester.tap(find.text(r().try_again));
      await frames(tester);
      expect(find.text(r().signin_title), findsOneWidget);
      await tester.tap(find.text(r().cant_signin));
      await frames(tester);
      await tester.tap(find.text(r().discard));
      await frames(tester);

      expect(engine.restored, ['b1']);
      expect(data.calls, ['discard srv-1']);
      expect(exit, isA<RestoreExitFresh>());
    });

    testWidgets('keeping on this phone failed after the account was made: a retry does not make another',
        (tester) async {
      engine
        ..candidates = [_candidate('b1')]
        ..accounts = const [_deviceOnly];
      data.failNext = true;
      when(() => offline.create(email: any(named: 'email'), password: any(named: 'password')))
          .thenAnswer((_) async => 'local-3');

      await openFlow(tester);
      final fields = find.byType(TextField);
      Future<void> submit() async {
        await tester.enterText(fields.at(1), 'a-long-password');
        await tester.enterText(fields.at(2), 'a-long-password');
        await tester.tap(find.text(r().go_on));
        await frames(tester);
      }

      await submit();
      expect(find.text(r().lock_failed), findsOneWidget);
      await submit();

      verify(() => offline.create(email: any(named: 'email'), password: any(named: 'password'))).called(1);
      expect(data.calls, ['keep dev-1->local-3']);
      expect(exit, isA<RestoreExitDeviceOnly>());
    });

    testWidgets('a device-only account: set the lock password and enter', (tester) async {
      engine
        ..candidates = [_candidate('b1')]
        ..accounts = const [_deviceOnly];
      when(() => offline.create(email: any(named: 'email'), password: any(named: 'password')))
          .thenAnswer((_) async => 'local-2');

      await openFlow(tester);
      expect(find.text(r().lock_title), findsOneWidget);
      final fields = find.byType(TextField);
      await tester.enterText(fields.at(1), 'a-long-password');
      await tester.enterText(fields.at(2), 'a-long-password');
      await tester.tap(find.text(r().go_on));
      await frames(tester);

      expect(data.calls, ['keep dev-1->local-2']);
      expect(exit, isA<RestoreExitDeviceOnly>());
    });

    testWidgets('an account still waiting after a restart is asked about again, without restoring', (tester) async {
      await RestoredAccountRecord(keychain, state.backup).write(_server);

      await openFlow(tester);

      expect(find.text(r().signin_body('layla@example.test')), findsOneWidget);
      expect(targets, isEmpty);
      expect(engine.restored, isEmpty);
    });

    testWidgets('a different account already on the phone: keep the data in it', (tester) async {
      engine
        ..candidates = [_candidate('b1')]
        ..accounts = const [_server];

      await openFlow(tester, replaceExisting: true, current: const UserId.value('other'));
      await tester.tap(find.text(r().replace_confirm));
      await frames(tester);
      expect(find.text(r().other_title), findsOneWidget);

      await tester.tap(find.text(r().other_keep));
      await frames(tester);

      expect(data.calls, ['keep srv-1->other (existing)']);
      expect(exit, isA<RestoreExitDone>());
    });
  });

  group('signing in afterwards', () {
    Future<bool?> settle(WidgetTester tester, {required String current, String? tap}) async {
      useScreen(tester, TargetPlatform.android);
      bool? result;
      await tester.pumpWidget(
        ProviderScope(
          retry: noProviderRetry,
          overrides: overrides(current: UserId.value(current)),
          child: AppScope(
            state: state,
            child: MaterialApp(
              home: Consumer(
                builder: (context, ref, _) => TextButton(
                  onPressed: () async => result = await settleRestoredAccount(context, ref, state),
                  child: const Text('settle'),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('settle'));
      await frames(tester);
      if (tap != null) {
        await tester.tap(find.text(tap));
        await frames(tester);
      }
      return result;
    }

    testWidgets('the same account: nothing asked, the record goes', (tester) async {
      await RestoredAccountRecord(keychain, state.backup).write(_server);

      expect(await settle(tester, current: 'srv-1'), isTrue);

      expect(find.text(r().other_title), findsNothing);
      expect(keychain.data, isNot(contains(RestoredAccountRecord.storageKey)));
      expect(state.backup.restoredAccountPending, isFalse);
      expect(data.calls, isEmpty);
    });

    testWidgets('a different account: discard drops the restored data', (tester) async {
      await RestoredAccountRecord(keychain, state.backup).write(_server);

      expect(await settle(tester, current: 'srv-2', tap: r().discard), isTrue);

      expect(data.calls, ['discard srv-1']);
      expect(keychain.data, isNot(contains(RestoredAccountRecord.storageKey)));
      expect(state.backup.restoredAccountPending, isFalse);
    });

    testWidgets('a different account: keep moves the data into it', (tester) async {
      await RestoredAccountRecord(keychain, state.backup).write(_server);

      expect(await settle(tester, current: 'srv-2', tap: r().other_keep), isTrue);

      expect(data.calls, ['keep srv-1->srv-2 (existing)']);
    });
  });

  group('welcome', () {
    late _Remover remover;

    setUp(() {
      remover = _Remover();
      FlavorConfig.init(
        brand: AppBrand.balsm,
        flavor: Flavor.dev,
        servers: const [ServerPreset(label: 'Local', apiBaseUrl: 'http://localhost:5050')],
      );
    });

    Future<void> pumpWelcome(WidgetTester tester) async {
      useScreen(tester, TargetPlatform.android);
      await tester.pumpWidget(
        ProviderScope(
          retry: noProviderRetry,
          overrides: [
            ...overrides(),
            deviceAccountRemoverProvider.overrideWithValue(remover),
            canShakeProvider.overrideWith((ref) async => true),
          ],
          // As in the app: the scope sits above the navigator, so the
          // restore flow (a pushed route) sees it too.
          child: AppScope(
            state: state,
            child: const MaterialApp(home: Material(type: MaterialType.transparency, child: AuthRouter())),
          ),
        ),
      );
      await frames(tester);
    }

    testWidgets('offers Restore from backup with the flag on', (tester) async {
      await pumpWelcome(tester);
      expect(find.text(r().entry_restore), findsOneWidget);
    });

    testWidgets('with the flag off, only when a backup is found', (tester) async {
      state.attachFlags(flagsWith({AppFlags.cloudBackup: false}));
      await pumpWelcome(tester);
      expect(find.text(r().entry_restore), findsNothing);

      // A fresh welcome screen asks again.
      await tester.pumpWidget(const SizedBox());
      engine.candidates = [_candidate('b1')];
      await pumpWelcome(tester);
      expect(find.text(r().entry_restore), findsOneWidget);
    });

    testWidgets('a restored account still to set up: Finish restore', (tester) async {
      await RestoredAccountRecord(keychain, state.backup).write(_server);
      await pumpWelcome(tester);
      expect(find.text(r().entry_finish), findsOneWidget);
    });

    testWidgets('a restore cut short: Finish restore', (tester) async {
      engine.incomplete = 'b1';
      await pumpWelcome(tester);
      expect(find.text(r().entry_finish), findsOneWidget);
    });

    testWidgets('a restored server account leads to sign-in with its email filled in', (tester) async {
      engine
        ..candidates = [_candidate('b1')]
        ..accounts = const [_server];
      await pumpWelcome(tester);

      await tester.tap(find.text(r().entry_restore));
      await frames(tester);
      await tester.tap(find.descendant(of: find.byType(RestoreFlow), matching: find.text(r().signin)));
      await frames(tester);
      await frames(tester);

      expect(find.byType(RestoreFlow), findsNothing);
      expect(state.route, AppRoutes.phone);
      expect(state.authIntent, AuthIntent.signIn);
      expect(find.widgetWithText(TextField, 'layla@example.test'), findsOneWidget);
    });
  });

  group('removing a device-only account', () {
    late _Service service;
    late _Remover remover;
    late List<String> order;

    setUp(() {
      service = _Service();
      remover = _Remover();
      order = [];
      when(() => service.pauseAutomatic()).thenAnswer((_) async => order.add('pause'));
      when(() => remover.remove()).thenAnswer((_) async => order.add('remove'));
    });

    Future<void> pumpRemove(WidgetTester tester, {String? kept}) async {
      useScreen(tester, TargetPlatform.android);
      state
        ..route = AppRoutes.app
        ..setAccountMode(AccountMode.deviceOnly);
      await tester.pumpWidget(
        ProviderScope(
          retry: noProviderRetry,
          overrides: [
            ...overrides(current: const UserId.value('dev-1')),
            backupServiceProvider.overrideWithValue(service),
            deviceAccountRemoverProvider.overrideWithValue(remover),
            keptBackupIdProvider.overrideWithValue(() async => kept),
          ],
          child: AppScope(
            state: state,
            child: MaterialApp(
              home: Consumer(
                builder: (context, ref, _) => Scaffold(
                  body: Center(
                    child: TextButton(
                      onPressed: () async {
                        if (!await guardRemovalWithBackup(context, ref)) return;
                        await removeDeviceAccount(ref, state);
                      },
                      child: const Text('remove'),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('remove'));
      await frames(tester);
    }

    testWidgets('no backup: removes without asking', (tester) async {
      await pumpRemove(tester);

      expect(find.text(r().guard_remove), findsNothing);
      expect(order, ['remove']);
    });

    testWidgets('a backup: Remove anyway pauses backups before removing', (tester) async {
      engine.candidates = [_candidate('b1', at: DateTime.utc(2026, 11, 20, 12))];
      await pumpRemove(tester, kept: 'b1');

      expect(find.text(r().guard_title('Fri, Nov 20')), findsOneWidget);
      await tester.tap(find.text(r().guard_remove));
      await frames(tester);

      expect(order, ['pause', 'remove']);
    });

    testWidgets('a kept backup the cloud does not list still asks', (tester) async {
      await pumpRemove(tester, kept: 'b1');

      expect(find.text(r().guard_title_nodate), findsOneWidget);
    });

    testWidgets('a backup: Restore opens the restore flow and removes nothing', (tester) async {
      engine.candidates = [_candidate('b1')];
      await accountStrings.loadFor(const Locale('en'));
      await pumpRemove(tester, kept: 'b1');

      await tester.tap(find.text(r().entry_restore));
      await frames(tester);

      expect(find.byType(RestoreFlow), findsOneWidget);
      expect(find.text(r().replace_title), findsOneWidget);
      expect(order, isEmpty);
    });

    testWidgets('a backup: Cancel removes nothing', (tester) async {
      engine.candidates = [_candidate('b1')];
      await pumpRemove(tester, kept: 'b1');

      await tester.tap(find.text(state.strings.common.cancel));
      await frames(tester);

      expect(order, isEmpty);
    });
  });
}

/// Never opened: the flow only invalidates the database.
class _NoDb extends Fake implements AppDatabase {}
