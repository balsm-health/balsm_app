import 'dart:async';
import 'dart:io' show FileSystemException, SocketException;

import 'package:account/account.dart'
    show BackupSettingsScreen, DriftAccountDetails, accountDetailsPortProvider, accountStrings, kBackupRestoreRoute;
import 'package:app/balsm_app/app_state.dart';
import 'package:app/balsm_app/auth/device_account_remover.dart';
import 'package:app/balsm_app/backup/backup_wiring.dart' show keptBackupIdProvider;
import 'package:app/balsm_app/dev/shake_to_dev_config.dart';
import 'package:app/balsm_app/flags.dart';
import 'package:app/balsm_app/i18n/strings.i69n.dart';
import 'package:app/balsm_app/routes.dart';
import 'package:app/balsm_app/screens/auth_flow.dart';
import 'package:app/balsm_app/screens/device_only_detect.dart';
import 'package:app/balsm_app/screens/remove_device_account.dart';
import 'package:app/balsm_app/screens/restore_after_sign_in.dart';
import 'package:app/balsm_app/screens/restore_flow.dart';
import 'package:app/balsm_app/screens/restore_home.dart';
import 'package:app/balsm_app/screens/restore_mismatch.dart';
import 'package:auth/auth.dart';
import 'package:core/core.dart';
import 'package:disclosure/disclosure.dart'
    show DisclosureAcceptance, DisclosureDao, DisclosureId, disclosureDaoProvider;
import 'package:drift/drift.dart' as drift show Table;
import 'package:drift/drift.dart' show GeneratedDatabase, TableInfo;
import 'package:drift/native.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart' show MethodChannel;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mocktail/mocktail.dart';
import 'package:url_launcher_platform_interface/link.dart' show LinkDelegate;
import 'package:url_launcher_platform_interface/url_launcher_platform_interface.dart';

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

  final errors = <({Object error, StackTrace? stackTrace})>[];
  @override
  void logError(
    Object error, {
    StackTrace? stackTrace,
    String? message,
    Map<String, Object?>? context,
    bool fatal = false,
  }) =>
      errors.add((error: error, stackTrace: stackTrace));
}

class _Offline extends Mock implements OfflineAccountService {}

class _Service extends Mock implements BackupService {}

class _Remover extends Mock implements DeviceAccountRemover {}

class _Files extends Mock implements UserFileStore {}

class _Dao extends Mock implements DisclosureDao {}

class _SignOut extends Mock implements SignOutUseCase {}

/// Fast stand-in for Argon2id.
class _PlainHasher implements OfflinePasswordHasher {
  @override
  Future<String> hash(String pw) async => 'h:$pw';
  @override
  Future<bool> verify(String pw, String encoded) async => encoded == 'h:$pw';
}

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
  Future<void> adoptAsFamily({required String from, required String to, required String name}) async {
    _maybeFail();
    calls.add('family $from->$to ($name)');
  }

  @override
  Future<void> discard(String owner) async {
    _maybeFail();
    calls.add('discard $owner');
  }

  @override
  Future<void> reopen() async => calls.add('reopen');
}

/// A [RestoreEngine] scripted per test.
class _Engine implements RestoreEngine {
  List<BackupCandidate> candidates = [];
  String? incomplete;
  int leftOut = 0;
  Object? discoverError;

  /// Per password (null: no password given).
  KeyResolution Function(String? password) resolve = (_) => KeyResolved(BackupKeys(Uint8List(32)));

  /// Per recovery key given: resolved, or throws.
  KeyResolution Function(RecoveryKey key) resolveRecovery = (_) => throw const RestoreWrongRecoveryKeyException();
  final recoveryKeys = <String>[];
  Exception? preflightError;
  Object? restoreError;
  List<ManifestAccount> accounts = const [];

  final resolved = <String?>[];
  final restored = <String>[];

  /// What [merge] was asked: `<backupId> own <userId>` or
  /// `<backupId> separate <from>-><to> (<name>)`.
  final merged = <String>[];

  /// The generation each preflight / restore / merge was asked for.
  final generations = <String, int?>{};

  /// Holds resolveKey / the restore (after its first step) until completed.
  Completer<void>? resolveGate;
  Completer<void>? restoreGate;

  int discovers = 0;

  /// Holds discover until completed.
  Completer<void>? discoverGate;

  @override
  Future<List<BackupCandidate>> discover() async {
    discovers++;
    await discoverGate?.future;
    final error = discoverError;
    if (error is Exception) throw error;
    if (error is Error) throw error;
    return candidates;
  }

  @override
  Future<KeyResolution> resolveKey(BackupCandidate c, {String? password, RecoveryKey? recoveryKey}) async {
    if (recoveryKey != null) {
      recoveryKeys.add(recoveryKey.value);
      return resolveRecovery(recoveryKey);
    }
    resolved.add(password);
    await resolveGate?.future;
    return resolve(password);
  }

  @override
  Future<List<ManifestAccount>> preflight(BackupCandidate c, BackupKeys keys, {int? generation}) async {
    generations['preflight'] = generation;
    if (preflightError != null) throw preflightError!;
    return accounts;
  }

  @override
  Stream<RestoreProgress> merge(BackupCandidate c, BackupKeys keys, {required MergeInto into, int? generation}) async* {
    generations['merge'] = generation;
    merged.add(
      switch (into) {
        MergeOwnAccount(:final userId) => '${c.backupId} own $userId',
        MergeAsSeparateProfile(:final from, :final to, :final displayName) =>
          '${c.backupId} separate $from->$to ($displayName)',
      },
    );
    yield const RestoreStep('manifest', 0);
    await restoreGate?.future;
    final error = restoreError;
    if (error is Exception) throw error;
    if (error is Error) throw error;
    yield const RestoreStep('database', 0.5);
    yield const RestoreStep('files', 1);
    yield const RestoreStep('database', 1);
    yield RestoreDone(accounts, leftOut: leftOut);
  }

  @override
  Stream<RestoreProgress> restore(BackupCandidate c, BackupKeys keys, {int? generation}) async* {
    generations['restore'] = generation;
    restored.add(c.backupId);
    yield const RestoreStep('manifest', 0);
    await restoreGate?.future;
    final error = restoreError;
    if (error is Exception) throw error;
    if (error is Error) throw error;
    yield const RestoreStep('database', 0.5);
    yield const RestoreStep('files', 1);
    yield RestoreDone(accounts);
  }

  @override
  Future<String?> incompleteRestore() async => incomplete;

  bool isRolledBack = false;
  @override
  Future<bool> hasRolledBack() async => isRolledBack;

  @override
  Future<void> forgetIncomplete() async => incomplete = null;

  @override
  Future<void> recoverInterruptedRestore() async {}
}

BackupCandidate _candidate(
  String id, {
  String model = 'Pixel 7',
  DateTime? at,
  int? sizeBytes,
  bool thisDevice = false,
  bool locked = false,
  bool recovery = false,
  List<String>? ownerTags,
}) =>
    BackupCandidate(
      backupId: id,
      thisDevice: thisDevice,
      header: ManifestHeader(
        createdAt: at ?? DateTime.utc(2026, 11, 20),
        deviceInstallId: 'install-$id',
        deviceModel: model,
        platform: 'android',
        appVersion: '1.0',
        sizeBytes: sizeBytes,
        ownerTags: ownerTags,
        wrappedKey: locked
            ? WrappedKey(salt: Uint8List(16), nonce: Uint8List(12), mac: Uint8List(16), cipherText: Uint8List(32))
            : null,
        recoveryKey: recovery
            ? WrappedKey(salt: Uint8List(16), nonce: Uint8List(12), mac: Uint8List(16), cipherText: Uint8List(32))
            : null,
      ),
    );

/// The header owner tags of [ids] (`backupOwnerTag`).
Future<List<String>> _tags(List<String> ids) => Future.wait(ids.map(backupOwnerTag));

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
  late DriftAccountDetails details;
  late _Keychain keychain;
  late _Analytics analytics;
  late _Offline offline;
  late _Data data;
  late PatientAppState state;
  late List<BackupTarget> targets;
  late int dbBuilds;
  late _Service backupService;
  late _SignOut signOut;
  late bool phoneHasData;

  /// The phone's database answers after this.
  late Future<void> Function() phoneAnswers;
  late StreamController<bool> online;
  RestoredSummary? summary;
  RestoreExit? exit;

  setUpAll(() => registerFallbackValue(BackupTarget.drive));

  setUp(() {
    engine = _Engine();
    keychain = _Keychain();
    BackupTelemetry.resetForTest();
    analytics = _Analytics();
    offline = _Offline();
    data = _Data();
    targets = [];
    dbBuilds = 0;
    backupService = _Service();
    when(() => backupService.onRestored(any(), any(), account: any(named: 'account'))).thenAnswer((_) async {});
    when(() => backupService.claim()).thenAnswer((_) async {});
    when(() => backupService.flush()).thenAnswer((_) async {});
    when(() => backupService.accountMoved(from: any(named: 'from'), to: any(named: 'to'))).thenAnswer((_) async {});
    when(() => backupService.saveBeforeReplace(keep: any(named: 'keep'))).thenAnswer((_) async => true);
    signOut = _SignOut();
    when(() => signOut.call(serverSignOut: any(named: 'serverSignOut')))
        .thenAnswer((_) async => const AppSuccess<void>(null));
    exit = null;
    phoneHasData = false;
    phoneAnswers = () async {};
    online = StreamController<bool>.broadcast();
    summary = null;
    addTearDown(online.close);
    state = PatientAppState()..attachFlags(flagsWith({AppFlags.cloudBackup: true}));
  });

  List<Override> overrides({UserId? current, OfflineAccountService? offlineService, BackupService? backup}) => [
        backupServiceProvider.overrideWithValue(backup ?? backupService),
        restoreEngineProvider.overrideWithValue(engine),
        restoreEngineForProvider.overrideWithValue((t) {
          targets.add(t);
          return engine;
        }),
        secureStorageProvider.overrideWithValue(keychain),
        accountDetailsPortProvider.overrideWith((ref) => details),
        accountApiProvider.overrideWithValue(FakeAccountApi()),
        analyticsLoggerProvider.overrideWithValue(analytics),
        backupPrefsProvider.overrideWith((_) => state.backup),
        currentUserIdProvider.overrideWithValue(current),
        restoredDataProvider.overrideWithValue(data),
        offlineAccountServiceProvider.overrideWithValue(offlineService ?? offline),
        signOutUseCaseProvider.overrideWithValue(signOut),
        phoneHasDataProvider.overrideWithValue(() async {
          await phoneAnswers();
          return phoneHasData;
        }),
        onlineProvider.overrideWith((_) => online.stream),
        lookAgainAfterProvider.overrideWithValue(Duration.zero),
        restoredSummaryProvider.overrideWithValue(() async => summary),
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
    OfflineAccountService? offlineService,
  }) async {
    useScreen(tester, platform);
    final container = ProviderContainer(
      retry: noProviderRetry,
      overrides: overrides(current: current, offlineService: offlineService),
    );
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

  /// "This phone already has your journal": pick Replace, tick the box, then
  /// Continue.
  Future<void> confirmReplace(WidgetTester tester) async {
    expect(find.text(r().onto_title), findsOneWidget);
    await tester.tap(find.bySemanticsIdentifier('restore.ontoReplace'));
    await tester.pump();
    await tester.tap(find.bySemanticsIdentifier('restore.replaceAck'));
    await tester.pump();
    await tester.tap(find.bySemanticsIdentifier('restore.replaceConfirm'));
    // The page's own route animates away (Android: about 800 ms).
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
  }

  /// "This phone already has your journal": Add what's missing is picked
  /// already; Continue.
  Future<void> chooseAdd(WidgetTester tester) async {
    expect(find.text(r().onto_title), findsOneWidget);
    await tester.tap(find.bySemanticsIdentifier('restore.replaceConfirm'));
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    await frames(tester);
  }

  /// The system Back.
  Future<void> systemBack(WidgetTester tester) async {
    await tester.binding.handlePopRoute();
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    await frames(tester);
  }

  /// Settings: the list of backups, then the one at [i].
  Future<void> pickListed(WidgetTester tester, [int i = 0]) async {
    expect(find.text(r().list_title), findsWidgets);
    await tester.tap(find.bySemanticsIdentifier('restore.candidate.$i'));
    await frames(tester);
  }

  /// "Everything's back": Continue leaves the flow.
  Future<void> finishDone(WidgetTester tester) async {
    expect(find.text(r().done_title), findsOneWidget);
    expect(exit, isNull, reason: 'the flow waits on the done screen');
    await tester.tap(find.bySemanticsIdentifier('restore.done'));
    await frames(tester);
  }

  /// Types the app lock password of the restored device-only account into
  /// `restore.lockPassword` and taps Open Balsm (`restore.lock`).
  Future<void> setLock(WidgetTester tester, String password) async {
    await tester.enterText(
      find.descendant(of: find.bySemanticsIdentifier('restore.lockPassword'), matching: find.byType(TextField)),
      password,
    );
    await frames(tester);
    await tester.tap(find.bySemanticsIdentifier('restore.lock'));
    await frames(tester);
  }

  /// Types the backup password into `restore.password` and unlocks.
  Future<void> unlock(WidgetTester tester, String password) async {
    await tester.enterText(
      find.descendant(of: find.bySemanticsIdentifier('restore.password'), matching: find.byType(TextField)),
      password,
    );
    await frames(tester);
    await tester.tap(find.bySemanticsIdentifier('restore.unlock'));
    await frames(tester);
  }

  group('finding the backup', () {
    testWidgets('Android looks in Google Drive; one backup goes straight to restoring', (tester) async {
      engine.candidates = [_candidate('b1')];

      await openFlow(tester);

      expect(targets, [BackupTarget.drive]);
      expect(engine.restored, ['b1']);
      await finishDone(tester);
      expect(exit, isA<RestoreExitDone>());
    });

    testWidgets('the done screen names the backup date, and Back is Continue', (tester) async {
      engine.candidates = [_candidate('b1', at: DateTime(2026, 11, 29, 23, 40))];

      await openFlow(tester);

      expect(find.textContaining('Nov 29, 2026'), findsOneWidget);
      await tester.binding.handlePopRoute();
      await frames(tester);
      expect(exit, isA<RestoreExitDone>());
    });

    testWidgets('two backups: both listed with device and date; the chosen one is restored', (tester) async {
      engine.candidates = [
        _candidate('new', model: 'Pixel 8', at: DateTime.utc(2026, 12, 2)),
        _candidate('old', model: 'Galaxy A17', at: DateTime.utc(2026, 6, 2)),
      ];

      await openFlow(tester);

      expect(find.text(r().offer_title), findsOneWidget);
      expect(find.text(r().choose), findsOneWidget);
      expect(find.text(r().offer_note), findsOneWidget);
      expect(find.textContaining('Pixel 8'), findsOneWidget);
      expect(find.textContaining('Galaxy A17'), findsOneWidget);
      expect(engine.restored, isEmpty);

      // The newest is picked first; picking a card only marks it, Restore
      // brings it back.
      expect(tester.getSemantics(find.bySemanticsIdentifier('restore.candidate.0')), isSemantics(isChecked: true));
      await tester.tap(find.textContaining('Galaxy A17'));
      await frames(tester);
      expect(engine.restored, isEmpty);
      expect(tester.getSemantics(find.bySemanticsIdentifier('restore.candidate.1')), isSemantics(isChecked: true));

      await tester.tap(find.bySemanticsIdentifier('restore.restoreChosen'));
      await frames(tester);

      expect(engine.restored, ['old']);
    });

    testWidgets('backups from the same phone and day are told apart: time, size, this phone, newest first',
        (tester) async {
      engine.candidates = [
        _candidate('new', model: 'Galaxy A17', at: DateTime(2026, 12, 2, 21, 5), sizeBytes: 3 << 20, thisDevice: true),
        _candidate('old', model: 'Galaxy A17', at: DateTime(2026, 12, 2, 9, 14), sizeBytes: 1 << 20),
      ];

      await openFlow(tester);

      String cardText(int i) => tester
          .widgetList<Text>(
            find.descendant(of: find.bySemanticsIdentifier('restore.candidate.$i'), matching: find.byType(Text)),
          )
          .map((t) => t.data)
          .join('\n');
      final newest = cardText(0);
      final older = cardText(1);
      expect(newest, contains('9:05'), reason: 'the time, not only the day');
      expect(newest, contains('3 MB'));
      expect(newest, contains(r().card_this_phone));
      expect(older, contains('9:14'));
      expect(older, contains('1 MB'));
      expect(older, isNot(contains(r().card_this_phone)));
      expect(
        tester.getTopLeft(find.bySemanticsIdentifier('restore.candidate.0')).dy,
        lessThan(tester.getTopLeft(find.bySemanticsIdentifier('restore.candidate.1')).dy),
        reason: 'listed in the order found: newest first',
      );
    });

    testWidgets('the list lays out in Arabic: every line wraps, none is cut off', (tester) async {
      state.setLang(LanguageCode.ar);
      engine.candidates = [
        _candidate(
          'new',
          model: 'samsung SM-A175F',
          at: DateTime(2026, 12, 2, 21, 5),
          sizeBytes: 3 << 20,
          locked: true,
        ),
        _candidate(
          'old',
          model: 'samsung SM-A175F',
          at: DateTime(2026, 12, 2, 9, 14),
          sizeBytes: 1 << 20,
          locked: true,
        ),
      ];

      await openFlow(tester);

      final texts = tester.widgetList<Text>(
        find.descendant(of: find.bySemanticsIdentifier('restore.candidate.0'), matching: find.byType(Text)),
      );
      expect(texts, isNotEmpty);
      expect(texts.where((t) => t.overflow == TextOverflow.ellipsis || t.maxLines != null), isEmpty);
      expect(texts.map((t) => t.data).join(), contains(r().card_locked));
      expect(tester.takeException(), isNull);
    });

    testWidgets('iPhone checks iCloud first and offers Google Drive', (tester) async {
      await openFlow(tester, platform: TargetPlatform.iOS);

      expect(targets, [BackupTarget.icloud]);
      expect(find.text(r().none_title), findsOneWidget);
      expect(find.text(r().none_body(state.strings.storage.store_icloud)), findsOneWidget);
      expect(find.text(r().none_note), findsOneWidget);

      engine.candidates = [_candidate('d1')];
      await tester.tap(find.text(r().from_drive));
      await frames(tester);

      expect(targets, [BackupTarget.icloud, BackupTarget.drive]);
      expect(engine.restored, ['d1']);
      // Backups carry on in Google Drive, and the restored copy is tracked.
      expect(state.backup.target, BackupTarget.drive);
      verify(() => backupService.onRestored(BackupTarget.drive, 'd1', account: any(named: 'account'))).called(1);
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
      expect(find.textContaining('Pixel 7'), findsOneWidget, reason: 'the card names the phone it came from');

      await unlock(tester, 'wrong-password');
      expect(find.text(r().pw_wrong), findsOneWidget);
      expect(find.text(r().pw_hint), findsNothing, reason: 'the hint comes from the second try');
      expect(engine.restored, isEmpty);

      await unlock(tester, 'right-password');

      expect(engine.restored, ['b1']);
      expect(state.backup.passwordSet, isTrue);
      expect(analytics.events.last.$1, 'restore_completed');
      expect(analytics.events.last.$2, {'target': 'drive', 'key_source': 'password', 'mode': 'replace'});
    });

    testWidgets('Unlock waits for a password of the minimum length', (tester) async {
      engine
        ..candidates = [_candidate('b1')]
        ..resolve = (password) => password == null ? const PasswordNeeded() : KeyResolved(BackupKeys(Uint8List(32)));

      await openFlow(tester);
      await unlock(tester, 'short');
      expect(engine.restored, isEmpty);
      expect(find.text(r().pw_title), findsOneWidget);
    });

    testWidgets('five wrong passwords: the backup is untouched, keep trying or start fresh', (tester) async {
      engine
        ..candidates = [_candidate('b1')]
        ..resolve = (password) => switch (password) {
              null => const PasswordNeeded(),
              'right-password' => KeyResolved(BackupKeys(Uint8List(32))),
              _ => throw const RestoreWrongPasswordException(),
            };

      await openFlow(tester);
      for (var i = 0; i < 4; i++) {
        await unlock(tester, 'wrong-password');
      }
      expect(find.text(r().pw_hint), findsOneWidget);
      await unlock(tester, 'wrong-password');

      expect(find.text(r().wrongpw_title), findsOneWidget);
      expect(find.text(r().wrongpw_body('5')), findsOneWidget);
      await tester.tap(find.bySemanticsIdentifier('restore.tryAgain'));
      await frames(tester);
      await unlock(tester, 'right-password');

      expect(engine.restored, ['b1']);
    });

    testWidgets('Forgot the password: it cannot be reset; Start fresh leaves the backup', (tester) async {
      engine
        ..candidates = [_candidate('b1')]
        ..resolve = (password) => const PasswordNeeded();

      await openFlow(tester);
      await tester.tap(find.bySemanticsIdentifier('restore.forgot'));
      await frames(tester);

      expect(find.text(r().forgotpw_title), findsOneWidget);
      expect(find.bySemanticsIdentifier('restore.useRecoveryKey'), findsNothing, reason: 'no recovery key was made');
      await tester.tap(find.bySemanticsIdentifier('restore.startFresh'));
      await frames(tester);
      expect(exit, isA<RestoreExitFresh>());
      expect(engine.restored, isEmpty);
    });

    group('the recovery key', () {
      // A made-up key, in Crockford base32 (no real backup's).
      const typed = 'abcd-efgh-jkmn-pqrs-tvwx-yz01';

      Future<void> typeKey(WidgetTester tester, String text) async {
        await tester.enterText(
          find.descendant(of: find.bySemanticsIdentifier('restore.recoveryKeyField'), matching: find.byType(TextField)),
          text,
        );
        await frames(tester);
      }

      TextField keyField(WidgetTester tester) => tester.widget<TextField>(
            find.descendant(
              of: find.bySemanticsIdentifier('restore.recoveryKeyField'),
              matching: find.byType(TextField),
            ),
          );

      testWidgets('Forgot it? offers the recovery key; a wrong one says so; the right one restores', (tester) async {
        engine
          ..candidates = [_candidate('b1', locked: true, recovery: true)]
          ..resolve = (_) => const PasswordNeeded(recoveryKey: true);

        await openFlow(tester);
        await tester.tap(find.bySemanticsIdentifier('restore.forgot'));
        await frames(tester);
        expect(find.text(r().forgotpw_title), findsOneWidget);
        await tester.tap(find.bySemanticsIdentifier('restore.useRecoveryKey'));
        await frames(tester);

        expect(find.text(r().key_title), findsOneWidget);
        expect(find.text(r().key_hint), findsOneWidget);
        final field = keyField(tester);
        expect(field.autocorrect, isFalse);
        expect(field.enableSuggestions, isFalse);
        expect(field.autofillHints, isNull);
        expect(field.textDirection, TextDirection.ltr);

        await typeKey(tester, 'ABCD-EFGH');
        await tester.tap(find.bySemanticsIdentifier('restore.recoveryKeyUnlock'));
        await frames(tester);
        expect(engine.recoveryKeys, isEmpty, reason: 'Unlock waits for a whole key');

        await typeKey(tester, typed);
        await tester.tap(find.bySemanticsIdentifier('restore.recoveryKeyUnlock'));
        await frames(tester);
        expect(find.text(r().key_wrong), findsOneWidget);
        expect(engine.restored, isEmpty);

        await typeKey(tester, '$typed ');
        expect(find.text(r().key_wrong), findsNothing, reason: 'editing the key clears the error');

        engine.resolveRecovery = (_) => KeyResolved(BackupKeys(Uint8List(32)));
        await tester.tap(find.bySemanticsIdentifier('restore.recoveryKeyUnlock'));
        await frames(tester);

        expect(engine.recoveryKeys, ['ABCDEFGHJKMNPQRSTVWXYZ01', 'ABCDEFGHJKMNPQRSTVWXYZ01']);
        expect(engine.restored, ['b1']);
        expect(analytics.events.last.$2?['key_source'], 'recovery_key');
        expect(
          analytics.events.expand((e) => e.$2?.values ?? const []).map((v) => '$v'),
          isNot(contains(contains('ABCD'))),
        );
      });

      testWidgets("the phone's Back steps back like the page's back arrow: key, then Forgot, then password",
          (tester) async {
        engine
          ..candidates = [_candidate('b1', locked: true, recovery: true)]
          ..resolve = (_) => const PasswordNeeded(recoveryKey: true);

        await openFlow(tester);
        await tester.tap(find.bySemanticsIdentifier('restore.forgot'));
        await frames(tester);
        await tester.tap(find.bySemanticsIdentifier('restore.useRecoveryKey'));
        await frames(tester);
        await typeKey(tester, typed);
        await tester.tap(find.bySemanticsIdentifier('restore.recoveryKeyUnlock'));
        await frames(tester);
        expect(find.text(r().key_wrong), findsOneWidget);

        await tester.binding.handlePopRoute();
        await frames(tester);
        expect(find.text(r().forgotpw_title), findsOneWidget, reason: 'Back from the key is the Forgot page');

        await tester.tap(find.bySemanticsIdentifier('restore.useRecoveryKey'));
        await frames(tester);
        expect(keyField(tester).controller?.text, isEmpty, reason: 'the wrong key is not carried back in');

        await tester.binding.handlePopRoute();
        await frames(tester);
        await tester.binding.handlePopRoute();
        await frames(tester);
        expect(
          find.bySemanticsIdentifier('restore.password'),
          findsOneWidget,
          reason: 'Back from Forgot is the password',
        );
        expect(engine.restored, isEmpty);
      });

      testWidgets('no password, only a recovery key: straight to the key', (tester) async {
        engine
          ..candidates = [_candidate('b1', recovery: true)]
          ..resolve = (_) => const PasswordNeeded(password: false, recoveryKey: true);

        await openFlow(tester);

        expect(find.text(r().key_title), findsOneWidget);
        expect(find.bySemanticsIdentifier('restore.password'), findsNothing);
      });
    });

    testWidgets('the unlock screen lays out in Arabic without overflowing', (tester) async {
      state.setLang(LanguageCode.ar);
      engine
        ..candidates = [_candidate('b1', model: 'Galaxy A17')]
        ..resolve = (_) => const PasswordNeeded();

      await openFlow(tester);

      expect(find.text(r().pw_title), findsOneWidget);
      expect(find.text(r().unlock), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('the keychain key restores without asking', (tester) async {
      engine.candidates = [_candidate('b1')];

      await openFlow(tester);

      expect(engine.resolved, [null]);
      expect(state.backup.passwordSet, isFalse);
      // Backup carries on in the restored cloud (see "backing up after the restore").
      expect(analytics.names, ['restore_started', 'backup_enabled', 'restore_completed']);
      expect(analytics.events.first.$2, {'target': 'drive', 'mode': 'replace'});
      expect(analytics.events.last.$2, {'target': 'drive', 'key_source': 'keychain', 'mode': 'replace'});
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

  group('error reports', () {
    testWidgets('an unexpected restore failure is one error with a stack trace', (tester) async {
      engine
        ..candidates = [_candidate('b1')]
        ..restoreError = ArgumentError('fake-private-text');
      await openFlow(tester);
      expect(analytics.errors.single.stackTrace, isNotNull);
    });

    testWidgets('it carries none of the exception text', (tester) async {
      engine
        ..candidates = [_candidate('b1')]
        ..restoreError = ArgumentError('fake-private-text');
      await openFlow(tester);
      expect('${analytics.errors.single.error}', 'BackupFailure(restore, other, ArgumentError)');
    });

    testWidgets('a backup from a newer app is not an error', (tester) async {
      engine
        ..candidates = [_candidate('b1')]
        ..preflightError = const RestoreNewerVersionException();
      await openFlow(tester);
      expect(analytics.errors, isEmpty);
    });

    testWidgets('a key that cannot be read is an error', (tester) async {
      engine
        ..candidates = [_candidate('b1')]
        ..resolve = (_) => throw StateError('fake-private-text');
      await openFlow(tester);
      expect(analytics.errors, hasLength(1));
    });

    testWidgets('a wrong password is not an error', (tester) async {
      engine
        ..candidates = [_candidate('b1')]
        ..resolve = (_) => throw const RestoreWrongPasswordException();
      await openFlow(tester);
      expect(analytics.errors, isEmpty);
    });

    testWidgets('a failed search is an event with its class', (tester) async {
      engine.discoverError = const SocketException('fake-private-text');
      await openFlow(tester);
      expect(analytics.events.single.$1, 'restore_search_failed');
      expect(analytics.events.single.$2, {'target': 'drive', 'error_class': 'network'});
    });

    testWidgets('an unexpected search failure is an error', (tester) async {
      engine.discoverError = StateError('fake-private-text');
      await openFlow(tester);
      expect(analytics.errors, hasLength(1));
    });
  });

  group('refusals', () {
    testWidgets('a backup from a newer app: update message, nothing restored', (tester) async {
      engine
        ..candidates = [_candidate('b1')]
        ..preflightError = const RestoreNewerVersionException();

      await openFlow(tester);

      expect(find.text(r().newer_title), findsOneWidget);
      expect(find.text(r().newer_body), findsOneWidget);
      expect(engine.restored, isEmpty);
      expect(analytics.events.last.$1, 'restore_failed');
      expect(analytics.events.last.$2, {'target': 'drive', 'error_class': 'newer_version', 'mode': 'replace'});
    });

    testWidgets('too little space: how much to free up', (tester) async {
      engine
        ..candidates = [_candidate('b1')]
        ..preflightError = const RestoreInsufficientSpaceException(300 << 20);

      await openFlow(tester);

      expect(find.text(r().space_title), findsOneWidget);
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
      await finishDone(tester);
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
      expect(analytics.events.last.$2, {'target': 'drive', 'error_class': 'interrupted', 'mode': 'replace'});
    });

    testWidgets('a manifest that does not decrypt with the right key: cannot be opened; Try again or support',
        (tester) async {
      engine
        ..candidates = [_candidate('b1')]
        ..preflightError = const BackupDecryptException('bad magic');

      await openFlow(tester);

      expect(find.text(r().damaged_title), findsOneWidget);
      expect(find.text(r().damaged_body), findsOneWidget);
      expect(find.bySemanticsIdentifier('restore.tryAgain'), findsOneWidget);
      expect(find.bySemanticsIdentifier('restore.support'), findsOneWidget);
      expect(find.text(r().wrongpw_title), findsNothing);
      expect(engine.restored, isEmpty);
      expect(analytics.events.last.$2, {'target': 'drive', 'error_class': 'damaged', 'mode': 'replace'});
    });

    testWidgets('no snapshot in the backup opens: cannot be opened, and Try again restores', (tester) async {
      engine
        ..candidates = [_candidate('b1')]
        ..restoreError = StateError('no usable database snapshot in backup');

      await openFlow(tester);
      expect(find.text(r().damaged_title), findsOneWidget);

      engine.restoreError = null;
      await tester.tap(find.bySemanticsIdentifier('restore.tryAgain'));
      await frames(tester);
      expect(engine.restored, ['b1', 'b1']);
    });

    testWidgets('a newer backup offers Update Balsm, which opens the store page', (tester) async {
      final launcher = _Launcher();
      final previous = UrlLauncherPlatform.instance;
      UrlLauncherPlatform.instance = launcher;
      addTearDown(() => UrlLauncherPlatform.instance = previous);
      engine
        ..candidates = [_candidate('b1')]
        ..preflightError = const RestoreNewerVersionException();

      await openFlow(tester);
      await tester.tap(find.bySemanticsIdentifier('restore.update'));
      await frames(tester);

      expect(launcher.launched, [kAppDownloadUrl]);
      expect(find.bySemanticsIdentifier('restore.later'), findsOneWidget);
      expect(engine.restored, isEmpty);
    });

    testWidgets('the database is reopened after a restore, and after a failed one', (tester) async {
      engine
        ..candidates = [_candidate('b1')]
        ..restoreError = const FileSystemException('disk');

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

  group('leaving the flow', () {
    testWidgets('a search that fails is not "no backup": Try again searches again', (tester) async {
      engine.discoverError = const BackupUnavailableException('picker cancelled');

      await openFlow(tester);

      expect(find.text(r().nosearch_title), findsOneWidget);
      expect(find.text(r().nosearch_note), findsOneWidget);
      expect(find.text(r().none_title), findsNothing);
      engine
        ..discoverError = null
        ..candidates = [_candidate('b1')];
      await tester.tap(find.text(r().try_again));
      await frames(tester);

      expect(targets, [BackupTarget.drive, BackupTarget.drive]);
      expect(engine.restored, ['b1']);
    });

    for (final (what, isSearch) in [('a search', true), ('a restore', false)]) {
      final said = find.textContaining('iCloud isn’t answering.');

      testWidgets('$what that iCloud does not answer says so', (tester) async {
        engine
          ..candidates = [_candidate('b1')]
          ..discoverError = [if (isSearch) const BackupNotAnsweringException()].firstOrNull
          ..restoreError = const BackupNotAnsweringException();
        await openFlow(tester);
        expect(said, findsOneWidget);
      });

      testWidgets('$what that iCloud does not answer is not "no backup"', (tester) async {
        engine
          ..candidates = [_candidate('b1')]
          ..discoverError = [if (isSearch) const BackupNotAnsweringException()].firstOrNull
          ..restoreError = const BackupNotAnsweringException();
        await openFlow(tester);
        expect(find.text(r().none_title), findsNothing);
      });
    }

    testWidgets('Back is ignored once a backup is chosen; a screen gone before the restore starts restores nothing',
        (tester) async {
      engine
        ..candidates = [_candidate('b1')]
        ..resolveGate = Completer<void>();

      await openFlow(tester);
      await tester.binding.handlePopRoute();
      await frames(tester);
      expect(find.byType(RestoreFlow), findsOneWidget);

      // The screen goes anyway (the whole app rebuilt).
      await tester.pumpWidget(const SizedBox());
      engine.resolveGate!.complete();
      await frames(tester);

      expect(engine.restored, isEmpty);
      expect(analytics.names, isEmpty);
    });

    testWidgets('Back while restoring asks "Stop restoring?", which keeps going and discards nothing', (tester) async {
      engine
        ..candidates = [_candidate('b1')]
        ..restoreGate = Completer<void>();

      await openFlow(tester);
      expect(find.text(r().progress_title), findsOneWidget);
      await tester.binding.handlePopRoute();
      await frames(tester);
      expect(find.text(r().stop_title), findsOneWidget);
      expect(find.text(r().stop_note), findsOneWidget);
      await tester.tap(find.bySemanticsIdentifier('restore.stopKeep'));
      await frames(tester);
      expect(find.byType(RestoreFlow), findsOneWidget);

      // The corner Stop asks the same.
      await tester.tap(find.bySemanticsIdentifier('restore.stop'));
      await frames(tester);
      expect(find.text(r().stop_title), findsOneWidget);
      await tester.tap(find.bySemanticsIdentifier('restore.stopKeep'));
      await frames(tester);

      engine.restoreGate!.complete();
      await frames(tester);
      expect(engine.restored, ['b1']);
      expect(data.calls, isEmpty);
      await finishDone(tester);
    });

    testWidgets('a restore under way finishes its bookkeeping without the screen', (tester) async {
      engine
        ..candidates = [_candidate('b1')]
        ..accounts = const [_server]
        ..restoreGate = Completer<void>();

      final container = await openFlow(tester);
      expect(engine.restored, ['b1']);
      await tester.pumpWidget(const SizedBox());
      engine.restoreGate!.complete();
      await frames(tester);

      container.read(appDatabaseProvider);
      expect(dbBuilds, 2, reason: 'the database is reopened');
      expect(analytics.names.last, 'restore_completed');
      expect((await RestoredAccountRecord(keychain, state.backup).read())?.id, 'srv-1');
    });
  });

  group('replacing data already on the phone', () {
    testWidgets('asks first; Continue waits for the box; Back restores nothing and goes back to the list',
        (tester) async {
      engine.candidates = [
        _candidate('b1', at: DateTime(2026, 11, 29, 9), ownerTags: await _tags(['srv-1'])),
      ];

      await openFlow(tester, replaceExisting: true, current: const UserId.value('srv-1'));
      await pickListed(tester);
      expect(find.text(r().onto_title), findsOneWidget);
      expect(find.text(r().onto_add), findsOneWidget);
      expect(find.text(r().onto_replace), findsOneWidget);
      expect(find.textContaining('Nov 29, 2026'), findsWidgets);
      expect(
        tester.getSemantics(find.bySemanticsIdentifier('restore.ontoAdd')),
        isSemantics(isChecked: true),
        reason: "Add what's missing is picked first",
      );
      expect(find.bySemanticsIdentifier('restore.replaceAck'), findsNothing);

      await tester.tap(find.bySemanticsIdentifier('restore.ontoReplace'));
      await tester.pump();
      expect(find.bySemanticsIdentifier('restore.replaceAck'), findsOneWidget);
      await tester.tap(find.bySemanticsIdentifier('restore.replaceConfirm'));
      await frames(tester);
      expect(find.text(r().onto_title), findsOneWidget, reason: 'nothing happens before the box is ticked');
      expect(engine.restored, isEmpty);
      expect(engine.merged, isEmpty);

      await systemBack(tester);

      expect(engine.restored, isEmpty);
      expect(engine.merged, isEmpty);
      expect(find.text(r().list_title), findsWidgets);
      expect(exit, isNull);
    });

    testWidgets('the "we save a copy" note only when backup is on; otherwise it says nothing is saved', (tester) async {
      engine.candidates = [
        _candidate('b1', ownerTags: await _tags(['srv-1'])),
      ];

      await openFlow(tester, replaceExisting: true, current: const UserId.value('srv-1'));
      await pickListed(tester);
      await tester.tap(find.bySemanticsIdentifier('restore.ontoReplace'));
      await tester.pump();

      expect(find.text(r().onto_unsaved_note), findsOneWidget);
      expect(find.text(r().onto_saved_note), findsNothing);
    });

    testWidgets('deleted items that stay deleted because they sync are counted', (tester) async {
      engine
        ..candidates = [
          _candidate('b1', ownerTags: await _tags(['srv-1'])),
        ]
        ..accounts = const [_server]
        ..leftOut = 4;

      await openFlow(tester, replaceExisting: true, current: const UserId.value('srv-1'));
      await pickListed(tester);
      await chooseAdd(tester);

      expect(find.textContaining('4 deleted items were not brought back'), findsOneWidget);
    });

    testWidgets("Add what's missing merges into this account; nothing is swapped or taken over", (tester) async {
      await state.backup.setEnabled(true);
      engine
        ..candidates = [
          _candidate('b1', at: DateTime(2026, 11, 29, 9), ownerTags: await _tags(['srv-1'])),
        ]
        ..accounts = const [_server];
      summary = const RestoredSummary(records: 3);

      await openFlow(tester, replaceExisting: true, current: const UserId.value('srv-1'));
      await pickListed(tester);
      await chooseAdd(tester);

      expect(engine.merged, ['b1 own srv-1']);
      expect(engine.restored, isEmpty, reason: 'Add never replaces the database');
      verifyNever(() => backupService.saveBeforeReplace(keep: any(named: 'keep')));
      verifyNever(() => backupService.onRestored(any(), any(), account: any(named: 'account')));
      expect(data.calls, ['reopen']);
      expect(find.text(r().done_title), findsOneWidget);
      expect(find.text(r().done_records(3)), findsOneWidget);
      expect(state.backup.restoredAccountPending, isFalse);
      expect(state.backup.passwordSet, isFalse);
      expect(analytics.events.where((e) => e.$1.startsWith('restore_')).map((e) => (e.$1, e.$2?['mode'])), [
        ('restore_started', 'add'),
        ('restore_completed', 'add'),
      ]);
      await finishDone(tester);
      expect(exit, isA<RestoreExitDone>());
    });

    testWidgets('Replace with backup on saves this phone first, then replaces', (tester) async {
      await state.backup.setEnabled(true);
      final order = <String>[];
      when(() => backupService.saveBeforeReplace(keep: any(named: 'keep'))).thenAnswer((_) async {
        order.add('save');
        return true;
      });
      engine
        ..candidates = [
          _candidate('b1', ownerTags: await _tags(['srv-1'])),
        ]
        ..accounts = const [_server];

      await openFlow(tester, replaceExisting: true, current: const UserId.value('srv-1'));
      await pickListed(tester);
      expect(find.text(r().onto_title), findsOneWidget);
      await tester.tap(find.bySemanticsIdentifier('restore.ontoReplace'));
      await tester.pump();
      expect(find.text(r().onto_saved_note), findsOneWidget);
      await tester.tap(find.bySemanticsIdentifier('restore.replaceAck'));
      await tester.pump();
      await tester.tap(find.bySemanticsIdentifier('restore.replaceConfirm'));
      await tester.pump(const Duration(seconds: 1));
      await frames(tester);
      order.addAll(engine.restored);

      expect(order, ['save', 'b1']);
      verify(() => backupService.saveBeforeReplace()).called(1);
      expect(engine.merged, isEmpty);
      expect(analytics.events.firstWhere((e) => e.$1 == 'restore_started').$2?['mode'], 'replace');
    });

    group('this phone could not be saved first', () {
      Future<void> openFailedSave(WidgetTester tester) async {
        await state.backup.setEnabled(true);
        when(() => backupService.saveBeforeReplace(keep: any(named: 'keep'))).thenAnswer((_) async => false);
        engine
          ..candidates = [
            _candidate('b1', ownerTags: await _tags(['srv-1'])),
          ]
          ..accounts = const [_server];
        await openFlow(tester, replaceExisting: true, current: const UserId.value('srv-1'));
        await pickListed(tester);
        await confirmReplace(tester);
        await frames(tester);
      }

      testWidgets('says so, and nothing is replaced', (tester) async {
        await openFailedSave(tester);

        expect(find.text(r().save_failed_title), findsOneWidget);
        expect(find.bySemanticsIdentifier('restore.saveFailedRetry'), findsOneWidget);
        expect(find.bySemanticsIdentifier('restore.replaceWithoutCopy'), findsOneWidget);
        expect(engine.restored, isEmpty);
      });

      testWidgets('Try again saves again, then replaces', (tester) async {
        await openFailedSave(tester);
        when(() => backupService.saveBeforeReplace(keep: any(named: 'keep'))).thenAnswer((_) async => true);
        await tester.tap(find.bySemanticsIdentifier('restore.saveFailedRetry'));
        await frames(tester);

        verify(() => backupService.saveBeforeReplace()).called(2);
        expect(engine.restored, ['b1']);
      });

      testWidgets('Replace without a copy replaces without saving again', (tester) async {
        await openFailedSave(tester);
        await tester.tap(find.bySemanticsIdentifier('restore.replaceWithoutCopy'));
        await frames(tester);

        verify(() => backupService.saveBeforeReplace()).called(1);
        expect(engine.restored, ['b1']);
      });

      testWidgets('Cancel replaces nothing and goes back to the list', (tester) async {
        await openFailedSave(tester);
        await tester.tap(find.bySemanticsIdentifier('restore.saveFailedCancel'));
        await frames(tester);

        expect(engine.restored, isEmpty);
        expect(find.text(r().list_title), findsWidgets);
        expect(exit, isNull);
      });
    });

    testWidgets('a copy from the history: its generation is restored, and its date shown', (tester) async {
      await state.backup.setEnabled(true);
      final c = _candidate('b1', ownerTags: await _tags(['srv-1']));
      engine
        ..candidates = [c]
        ..accounts = const [_server];
      useScreen(tester, TargetPlatform.android);
      final container =
          ProviderContainer(retry: noProviderRetry, overrides: overrides(current: const UserId.value('srv-1')));
      addTearDown(container.dispose);
      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: AppScope(
            state: state,
            child: MaterialApp(
              home: Builder(
                builder: (context) => TextButton(
                  onPressed: () async => exit = await openRestoreFlow(
                    context,
                    replaceExisting: true,
                    candidate: c,
                    generation: 7,
                    generationAt: DateTime(2026, 11, 24, 9),
                  ),
                  child: const Text('open'),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('open'));
      await frames(tester);

      expect(find.textContaining('Nov 24, 2026'), findsWidgets);
      await confirmReplace(tester);
      await frames(tester);

      expect(engine.generations, {'preflight': 7, 'restore': 7});
      verify(() => backupService.saveBeforeReplace(keep: 7)).called(1);
    });

    group('backup history: Restore this copy', () {
      Future<void> openVersion(WidgetTester tester, {required String? kept}) async {
        useScreen(tester, TargetPlatform.android);
        await tester.pumpWidget(
          ProviderScope(
            retry: noProviderRetry,
            overrides: [
              ...overrides(current: const UserId.value('srv-1')),
              keptBackupIdProvider.overrideWithValue(() async => kept),
            ],
            child: AppScope(
              state: state,
              child: MaterialApp(
                home: Scaffold(
                  body: Consumer(
                    builder: (context, ref, _) => TextButton(
                      onPressed: () => restoreBackupVersion(
                        context,
                        ref,
                        BackupVersion(generation: 4, sizeBytes: 1, latest: false, createdAt: DateTime(2026, 11, 22, 9)),
                      ),
                      child: const Text('restore copy'),
                    ),
                  ),
                ),
              ),
            ),
          ),
        );
        await tester.tap(find.text('restore copy'));
        await frames(tester);
      }

      testWidgets("finds this phone's own backup and restores that copy, asking how first", (tester) async {
        engine
          ..candidates = [
            _candidate('someone', ownerTags: await _tags(['other'])),
            _candidate('mine', ownerTags: await _tags(['srv-1'])),
          ]
          ..accounts = const [_server];

        await openVersion(tester, kept: 'mine');

        expect(find.text(r().onto_title), findsOneWidget);
        expect(find.textContaining('Nov 22, 2026'), findsWidgets);
        await chooseAdd(tester);

        expect(engine.merged, ['mine own srv-1']);
        expect(engine.generations, {'preflight': 4, 'merge': 4});
      });

      testWidgets('no backup of this phone found: says so, and nothing is restored', (tester) async {
        engine.candidates = [
          _candidate('someone', ownerTags: await _tags(['other'])),
        ];

        await openVersion(tester, kept: 'mine');

        expect(find.text(r().version_missing), findsOneWidget);
        expect(find.text(r().onto_title), findsNothing);
        expect(engine.merged, isEmpty);
        expect(engine.restored, isEmpty);
      });
    });

    testWidgets('a copy no longer in the backup: says so plainly', (tester) async {
      engine
        ..candidates = [
          _candidate('b1', ownerTags: await _tags(['srv-1'])),
        ]
        ..preflightError = const RestoreVersionGoneException();

      await openFlow(tester, replaceExisting: true, current: const UserId.value('srv-1'));
      await pickListed(tester);

      expect(find.text(r().version_gone), findsOneWidget);
      expect(engine.restored, isEmpty);
    });

    testWidgets('Replace restores; the same account carries on', (tester) async {
      engine
        ..candidates = [
          _candidate('b1', ownerTags: await _tags(['srv-1'])),
        ]
        ..accounts = const [_server];

      await openFlow(tester, replaceExisting: true, current: const UserId.value('srv-1'));
      await pickListed(tester);
      await confirmReplace(tester);
      await frames(tester);

      expect(engine.restored, ['b1']);
      await finishDone(tester);
      expect(exit, isA<RestoreExitDone>());
      expect(keychain.data, isNot(contains(RestoredAccountRecord.storageKey)));
      expect(state.backup.restoredAccountPending, isFalse);
    });

    testWidgets('finishing a restore cut short does not ask again', (tester) async {
      engine
        ..candidates = [_candidate('other'), _candidate('b1')]
        ..incomplete = 'b1';

      await openFlow(tester, replaceExisting: true, current: const UserId.value('srv-1'));

      expect(find.text(r().onto_title), findsNothing);
      expect(engine.restored, ['b1']);
    });

    testWidgets('details from a device-only time are not kept for an online account', (tester) async {
      final db = AppDatabase(NativeDatabase.memory());
      addTearDown(db.close);
      details = DriftAccountDetails(db);
      await db.customStatement("INSERT INTO account_details (user_id, bio, updated_at) VALUES ('srv-1', 'b', 1)");
      keychain.data['balsm.user_id'] = 'srv-1';
      engine
        ..candidates = [_candidate('b1')]
        ..incomplete = 'b1';

      await openFlow(tester, current: const UserId.value('srv-1'));

      expect(await details.read('srv-1'), isNull);
    });

    testWidgets('finishing asks again when the data here was put back and used since', (tester) async {
      engine
        ..candidates = [_candidate('b1')]
        ..incomplete = 'b1'
        ..isRolledBack = true;

      await openFlow(tester, replaceExisting: true, current: const UserId.value('srv-1'));

      expect(find.text(r().onto_title), findsOneWidget);
    });

    testWidgets('signed out, finishing it asks as well', (tester) async {
      engine
        ..candidates = [_candidate('b1')]
        ..incomplete = 'b1'
        ..isRolledBack = true;

      await openFlow(tester);

      expect(engine.restored, isEmpty);
    });

    testWidgets('and replaces nothing before that', (tester) async {
      engine
        ..candidates = [_candidate('b1')]
        ..incomplete = 'b1'
        ..isRolledBack = true;

      await openFlow(tester, replaceExisting: true, current: const UserId.value('srv-1'));

      expect(engine.restored, isEmpty);
    });

    testWidgets('Settings "Restore from backup" opens the flow, which asks to replace', (tester) async {
      useScreen(tester, TargetPlatform.android);
      engine.candidates = [
        _candidate('b1', ownerTags: await _tags(['srv-1'])),
      ];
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
          ],
          child: AppScope(state: state, child: MaterialApp.router(routerConfig: router)),
        ),
      );
      await frames(tester);

      await tester.tap(find.text(accountStrings.current.restoreTitle));
      await frames(tester);
      await pickListed(tester);

      expect(find.text(r().onto_title), findsOneWidget);
      expect(engine.restored, isEmpty);
    });
  });

  group('backing up after the restore', () {
    testWidgets('backup carries on in the restored cloud: consent recorded, the ask is not repeated', (tester) async {
      engine.candidates = [_candidate('b1', locked: true)];
      expect(state.backup.enabled, isFalse);

      await openFlow(tester);
      await finishDone(tester);

      expect(state.backup.enabled, isTrue);
      expect(state.backup.target, BackupTarget.drive);
      expect(state.backup.consentAt, isNotNull, reason: 'what makes the one-time ask stay away');
      expect(state.backup.passwordSet, isTrue, reason: 'the restored backup is locked with its password');
      verify(() => backupService.onRestored(BackupTarget.drive, 'b1', account: any(named: 'account'))).called(1);
      expect(analytics.names, contains('backup_enabled'));
    });

    testWidgets('the backup is the restored account’s', (tester) async {
      engine
        ..candidates = [_candidate('b1')]
        ..accounts = const [_server];
      await openFlow(tester);
      verify(() => backupService.onRestored(BackupTarget.drive, 'b1', account: 'srv-1')).called(1);
    });

    testWidgets('a backup without a password (iCloud) is not marked as having one', (tester) async {
      engine.candidates = [_candidate('b1')];

      await openFlow(tester, platform: TargetPlatform.iOS);
      await finishDone(tester);

      expect(state.backup.enabled, isTrue);
      expect(state.backup.target, BackupTarget.icloud);
      expect(state.backup.passwordSet, isFalse);
    });

    testWidgets('a patient who said "Not now" on this phone keeps backup off', (tester) async {
      await state.backup.declineConsent();
      engine.candidates = [_candidate('b1')];

      await openFlow(tester);
      await finishDone(tester);

      expect(state.backup.enabled, isFalse);
      expect(state.backup.consentAt, isNull);
    });

    testWidgets('a failed restore turns nothing on', (tester) async {
      engine
        ..candidates = [_candidate('b1')]
        ..restoreError = const SocketException('offline');

      await openFlow(tester);

      expect(state.backup.enabled, isFalse);
      expect(state.backup.consentAt, isNull);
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
      when(() => offline.create(email: any(named: 'email'), password: any(named: 'password'), id: any(named: 'id')))
          .thenAnswer((_) async => 'local-1');

      await openFlow(tester);
      await tester.tap(find.text(r().cant_signin));
      await frames(tester);
      await tester.tap(find.text(r().keep_device));
      await frames(tester);

      expect(find.text(r().lock_title), findsOneWidget);
      // The email comes from the backup: shown, not asked for.
      expect(find.text('layla@example.test'), findsOneWidget);
      expect(find.bySemanticsIdentifier('restore.lockEmail'), findsNothing);
      expect(find.text(r().pw_short('8')), findsOneWidget);
      await setLock(tester, 'short');
      verifyNever(
        () => offline.create(email: any(named: 'email'), password: any(named: 'password'), id: any(named: 'id')),
      );
      expect(find.text(r().lock_title), findsOneWidget, reason: 'Open Balsm waits for 8 characters');

      await setLock(tester, 'a-long-password');

      // A server account kept on the phone gets a new local id (no `id`): its
      // server id is not a device-only account's to take.
      verify(() => offline.create(email: 'layla@example.test', password: 'a-long-password')).called(1);
      expect(data.calls, ['keep srv-1->local-1']);
      expect(exit, isA<RestoreExitDeviceOnly>());
      expect(keychain.data, isNot(contains(RestoredAccountRecord.storageKey)));
      expect(state.backup.restoredAccountPending, isFalse);
    });

    testWidgets('kept on this phone: the backup goes to the new id, after the data', (tester) async {
      engine
        ..candidates = [_candidate('b1')]
        ..accounts = const [_server];
      when(() => offline.create(email: any(named: 'email'), password: any(named: 'password'), id: any(named: 'id')))
          .thenAnswer((_) async => 'local-1');
      final kept = <List<String>>[];
      when(() => backupService.accountMoved(from: 'srv-1', to: 'local-1'))
          .thenAnswer((_) async => kept.add([...data.calls]));

      await openFlow(tester);
      await tester.tap(find.text(r().cant_signin));
      await frames(tester);
      await tester.tap(find.text(r().keep_device));
      await frames(tester);
      await setLock(tester, 'a-long-password');

      expect(kept, [
        ['keep srv-1->local-1'],
      ]);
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
      when(() => offline.create(email: any(named: 'email'), password: any(named: 'password'), id: any(named: 'id')))
          .thenAnswer((_) async => 'local-3');

      await openFlow(tester);
      Future<void> submit() => setLock(tester, 'a-long-password');

      await submit();
      expect(find.text(r().lock_failed), findsOneWidget);
      await submit();

      verify(() => offline.create(email: any(named: 'email'), password: any(named: 'password'), id: 'dev-1')).called(1);
      expect(data.calls, ['keep dev-1->local-3']);
      expect(exit, isA<RestoreExitDeviceOnly>());
    });

    testWidgets('a device-only account: set the lock password and enter', (tester) async {
      engine
        ..candidates = [_candidate('b1')]
        ..accounts = const [_deviceOnly];
      when(() => offline.create(email: any(named: 'email'), password: any(named: 'password'), id: any(named: 'id')))
          .thenAnswer((_) async => 'local-2');

      await openFlow(tester);
      expect(find.text(r().lock_title), findsOneWidget);
      await setLock(tester, 'a-long-password');

      expect(data.calls, ['keep dev-1->local-2']);
      expect(exit, isA<RestoreExitDeviceOnly>());
    });

    testWidgets("the device-only account a restore set up is the backup's: restoring that backup again asks nothing",
        (tester) async {
      final offlineService = OfflineAccountService(storage: keychain, hasher: _PlainHasher(), eventBus: EventBus());
      engine
        ..candidates = [
          _candidate('b1', ownerTags: await _tags([_deviceOnly.id])),
        ]
        ..accounts = const [_deviceOnly];

      await openFlow(tester, offlineService: offlineService);
      await setLock(tester, 'a-long-password');
      expect(exit, isA<RestoreExitDeviceOnly>());
      final id = keychain.data[OfflineAccountService.kUserId];
      expect(id, _deviceOnly.id);

      // Later, signed in to that account, the same backup is restored again.
      exit = null;
      data.calls.clear();
      await tester.pumpWidget(const SizedBox());
      await openFlow(tester, replaceExisting: true, current: UserId.value(id!), offlineService: offlineService);
      await pickListed(tester);
      await confirmReplace(tester);
      await frames(tester);

      expect(find.text(r().mm_title), findsNothing);
      expect(data.calls, isEmpty);
      await finishDone(tester);
      expect(exit, isA<RestoreExitDone>());
      expect(state.backup.restoredAccountPending, isFalse);
    });

    testWidgets('an account still waiting after a restart is asked about again, without restoring', (tester) async {
      await RestoredAccountRecord(keychain, state.backup).write(_server);

      await openFlow(tester);

      expect(find.text(r().signin_body('layla@example.test')), findsOneWidget);
      expect(targets, isEmpty);
      expect(engine.restored, isEmpty);
    });

    group("someone else's backup, another account signed in", () {
      /// Opens the flow signed in to 'other' over a backup of [owner], and
      /// picks it from "Other backups".
      Future<void> openSeparate(WidgetTester tester, {ManifestAccount owner = _server}) async {
        engine
          ..candidates = [
            _candidate('b1', model: 'Pixel 8', ownerTags: await _tags([owner.id])),
          ]
          ..accounts = [owner];
        await openFlow(tester, replaceExisting: true, current: const UserId.value('other'));
        // Not this account's: listed under "Other backups", never picked for
        // the patient.
        expect(find.bySemanticsIdentifier('restore.otherBackups'), findsOneWidget);
        expect(engine.restored, isEmpty);
        await tester.tap(find.bySemanticsIdentifier('restore.candidate.0'));
        await frames(tester);
      }

      testWidgets('asks before anything is restored, naming whose it is; only ever a separate profile', (tester) async {
        await openSeparate(tester);

        expect(find.text(r().sep_title('Layla')), findsOneWidget);
        expect(find.text(r().sep_body), findsOneWidget);
        expect(find.text(r().sep_tag), findsOneWidget);
        expect(find.textContaining('Pixel 8'), findsOneWidget);
        expect(find.bySemanticsIdentifier('restore.mismatch.signIn'), findsNothing);
        expect(find.text(r().onto_title), findsNothing, reason: 'whose it is comes before replacing');
        expect(engine.restored, isEmpty);
      });

      testWidgets('Cancel: nothing restored, nothing recorded, back to the list', (tester) async {
        await openSeparate(tester);
        await tester.tap(find.bySemanticsIdentifier('restore.separate.cancel'));
        await frames(tester);

        expect(find.text(r().list_title), findsWidgets);
        expect(exit, isNull);
        expect(engine.restored, isEmpty);
        expect(data.calls, isEmpty);
        expect(state.backup.restoredAccountPending, isFalse);
      });

      testWidgets('as a separate profile: added beside this phone, nothing replaced, never merged into yours',
          (tester) async {
        await openSeparate(tester);
        await tester.tap(find.bySemanticsIdentifier('restore.separate.add'));
        await frames(tester);

        expect(find.text(r().onto_title), findsNothing, reason: 'nothing on this phone is replaced');
        expect(engine.restored, isEmpty);
        expect(engine.merged, ['b1 separate srv-1->other (Layla)']);
        expect(data.calls, ['reopen']);
        expect(find.text(r().family_done_title('Layla')), findsOneWidget);
        expect(find.text(r().family_done_note), findsOneWidget);
        expect(state.backup.restoredAccountPending, isFalse);
        verifyNever(() => backupService.onRestored(any(), any(), account: any(named: 'account')));
        expect(analytics.events.firstWhere((e) => e.$1 == 'restore_started').$2?['mode'], 'add');
        await tester.tap(find.bySemanticsIdentifier('restore.familyDone'));
        await frames(tester);
        expect(exit, isA<RestoreExitDone>());
      });

      testWidgets('a merge that fails says so; Try again adds it apart again without asking', (tester) async {
        await openSeparate(tester);
        engine.restoreError = StateError('no snapshot opens');
        await tester.tap(find.bySemanticsIdentifier('restore.separate.add'));
        await frames(tester);
        expect(find.text(r().damaged_title), findsOneWidget);

        engine.restoreError = null;
        await tester.tap(find.bySemanticsIdentifier('restore.tryAgain'));
        await frames(tester);

        expect(engine.restored, isEmpty);
        expect(engine.merged, ['b1 separate srv-1->other (Layla)', 'b1 separate srv-1->other (Layla)']);
        expect(find.text(r().family_done_title('Layla')), findsOneWidget);
      });

      testWidgets('a device-only backup is a separate profile too', (tester) async {
        await openSeparate(tester, owner: _deviceOnly);

        expect(find.text(r().sep_title(restoredOwnerName(_deviceOnly))), findsOneWidget);
        expect(find.bySemanticsIdentifier('restore.separate.add'), findsOneWidget);
      });
    });
  });

  group('signing in afterwards', () {
    Future<void> choose(WidgetTester tester, MismatchChoice choice) async {
      await tester.tap(find.bySemanticsIdentifier('restore.mismatch.${choice.name}'));
      await frames(tester);
      await tester.tap(find.bySemanticsIdentifier('restore.mismatchContinue'));
      await frames(tester);
    }

    Future<SettleOutcome?> settle(WidgetTester tester, {required String current, MismatchChoice? pick}) async {
      useScreen(tester, TargetPlatform.android);
      SettleOutcome? result;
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
      if (pick != null) await choose(tester, pick);
      return result;
    }

    testWidgets('the same account: nothing asked, the record goes', (tester) async {
      await RestoredAccountRecord(keychain, state.backup).write(_server);

      expect(await settle(tester, current: 'srv-1'), SettleOutcome.enter);

      expect(find.text(r().mm_title), findsNothing);
      expect(keychain.data, isNot(contains(RestoredAccountRecord.storageKey)));
      expect(state.backup.restoredAccountPending, isFalse);
      expect(data.calls, isEmpty);
    });

    testWidgets("a different account: the design's choice, saying the data isn't in this account yet", (tester) async {
      await RestoredAccountRecord(keychain, state.backup).write(_server);

      await settle(tester, current: 'srv-2');

      expect(find.text(r().mm_title), findsOneWidget);
      expect(find.text(r().mm_body_restored), findsOneWidget);
      expect(find.text(r().mm_cancel_body_restored), findsOneWidget);
      expect(find.bySemanticsIdentifier('restore.mismatch.signIn'), findsOneWidget);
      expect(find.bySemanticsIdentifier('backup.stepBack'), findsNothing, reason: 'a choice has to be made');
    });

    testWidgets("a different account: Don't restore drops the restored data", (tester) async {
      await RestoredAccountRecord(keychain, state.backup).write(_server);

      expect(await settle(tester, current: 'srv-2', pick: MismatchChoice.cancel), SettleOutcome.enter);

      expect(data.calls, ['discard srv-1']);
      expect(keychain.data, isNot(contains(RestoredAccountRecord.storageKey)));
      expect(state.backup.restoredAccountPending, isFalse);
    });

    testWidgets('entering after sign-in: a failed move says so and does not enter', (tester) async {
      await RestoredAccountRecord(keychain, state.backup).write(_server);
      data.failNext = true;
      useScreen(tester, TargetPlatform.android);
      state.route = AppRoutes.phone;
      await tester.pumpWidget(
        ProviderScope(
          retry: noProviderRetry,
          overrides: overrides(current: const UserId.value('srv-2')),
          child: AppScope(
            state: state,
            child: MaterialApp(
              home: Scaffold(
                body: Consumer(
                  builder: (context, ref, _) => TextButton(
                    onPressed: () => enterAfterSignIn(context, ref, state),
                    child: const Text('enter'),
                  ),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('enter'));
      await frames(tester);
      await choose(tester, MismatchChoice.family);

      expect(find.text(r().settle_failed), findsOneWidget);
      expect(state.route, AppRoutes.phone);
      expect(state.backup.restoredAccountPending, isTrue);
    });

    testWidgets('a different account: Back on the choice discards nothing and asks again', (tester) async {
      await RestoredAccountRecord(keychain, state.backup).write(_server);
      await settle(tester, current: 'srv-2');
      expect(find.text(r().mm_title), findsOneWidget);

      await tester.binding.handlePopRoute();
      await frames(tester);

      expect(find.text(r().mm_title), findsOneWidget);
      expect(data.calls, isEmpty);
      expect(state.backup.restoredAccountPending, isTrue);
    });

    testWidgets('a different account: as a family profile, kept apart, then Continue enters', (tester) async {
      await RestoredAccountRecord(keychain, state.backup).write(_server);

      expect(await settle(tester, current: 'srv-2', pick: MismatchChoice.family), isNull, reason: 'done page up');

      expect(data.calls, ['family srv-1->srv-2 (Layla)']);
      expect(find.text(r().family_done_title('Layla')), findsOneWidget);
      expect(state.backup.restoredAccountPending, isFalse);
      // The page transition runs longer than [frames]; a route coming in
      // ignores taps.
      await tester.pump(const Duration(seconds: 1));
      await frames(tester);
      await tester.tap(find.bySemanticsIdentifier('restore.familyDone'));
      await tester.pump(const Duration(seconds: 1));
      await frames(tester);
      expect(find.text(r().family_done_title('Layla')), findsNothing);
    });

    group('a different account, backup on for the restored one', () {
      Future<void> pick(WidgetTester tester, MismatchChoice choice) async {
        await state.backup.setEnabled(true);
        await RestoredAccountRecord(keychain, state.backup).write(_server);
        await settle(tester, current: 'srv-2', pick: choice);
      }

      testWidgets('as a family profile: this account starts its own backup', (tester) async {
        await pick(tester, MismatchChoice.family);
        verifyInOrder([() => backupService.claim(), () => backupService.flush()]);
      });

      testWidgets('as a family profile: backup is on', (tester) async {
        when(() => backupService.claim()).thenAnswer((_) => state.backup.resetForNewOwner());
        await pick(tester, MismatchChoice.family);
        expect(state.backup.enabled, isTrue);
      });

      testWidgets('as a family profile, its own backup cannot start: the profile is still there', (tester) async {
        when(() => backupService.claim()).thenAnswer((_) async => throw StateError('keychain'));
        await pick(tester, MismatchChoice.family);
        expect(find.text(r().family_done_title('Layla')), findsOneWidget);
      });

      testWidgets("Don't restore: no backup is started for this account", (tester) async {
        await pick(tester, MismatchChoice.cancel);
        verifyNever(() => backupService.claim());
      });
    });

    testWidgets('a different account, backup off: a family profile starts no backup', (tester) async {
      await RestoredAccountRecord(keychain, state.backup).write(_server);
      await settle(tester, current: 'srv-2', pick: MismatchChoice.family);
      verifyNever(() => backupService.claim());
    });

    testWidgets('a different account: sign in as the owner signs this one out, the record waits', (tester) async {
      await RestoredAccountRecord(keychain, state.backup).write(_server);

      expect(await settle(tester, current: 'srv-2', pick: MismatchChoice.signIn), SettleOutcome.switched);

      verify(() => signOut.call(serverSignOut: any(named: 'serverSignOut'))).called(1);
      expect(state.route, AppRoutes.phone);
      expect(state.authEmail, 'layla@example.test');
      expect(data.calls, isEmpty);
      expect(state.backup.restoredAccountPending, isTrue);
    });
  });

  group('welcome', () {
    late _Remover remover;

    /// What Block Store was asked (Android's setup asks it nothing).
    late List<String> blockStoreCalls;
    const blockStore = MethodChannel('balsm/blockstore');

    setUp(() {
      remover = _Remover();
      FlavorConfig.init(
        brand: AppBrand.balsm,
        flavor: Flavor.dev,
        servers: const [ServerPreset(label: 'Local', apiBaseUrl: 'http://localhost:5050')],
      );
      blockStoreCalls = [];
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(
        blockStore,
        (call) async {
          blockStoreCalls.add(call.method);
          return null;
        },
      );
      addTearDown(
        () => TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
            .setMockMethodCallHandler(blockStore, null),
      );
    });

    Future<void> pumpWelcome(
      WidgetTester tester, {
      TargetPlatform platform = TargetPlatform.android,
      OfflineAccountService? offlineService,
      DeviceOnlyBackupDetector? detector,
    }) async {
      useScreen(tester, platform);
      await tester.pumpWidget(
        ProviderScope(
          retry: noProviderRetry,
          overrides: [
            ...overrides(offlineService: offlineService),
            if (detector != null) deviceOnlyBackupDetectorProvider.overrideWithValue(detector),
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

    /// Taps "Use on this device only".
    Future<void> deviceOnly(WidgetTester tester) async {
      await tester.tap(find.bySemanticsIdentifier('welcome.deviceOnly'));
      await frames(tester);
    }

    /// On the device-only setup (no choice screen first).
    void expectSetup({bool link = true}) {
      expect(state.route, AppRoutes.phone);
      expect(state.authIntent, AuthIntent.deviceOnly);
      expect(find.text(state.strings.auth.device_title), findsOneWidget);
      expect(find.bySemanticsIdentifier('deviceOnly.restoreLink'), link ? findsOneWidget : findsNothing);
    }

    /// Sets the lock password of the restored device-only account.
    Future<void> lockRestored(WidgetTester tester) async {
      expect(find.text(r().done_title), findsOneWidget);
      await tester.tap(find.bySemanticsIdentifier('restore.done'));
      await frames(tester);
      expect(find.text(r().lock_title), findsOneWidget);
      await setLock(tester, 'a-long-password');
      await frames(tester);
    }

    testWidgets('the landing offers Sign in, Create account and Use on this device only; no Restore', (tester) async {
      engine.candidates = [_candidate('b1')];
      await pumpWelcome(tester);

      final o = state.strings.onboarding;
      expect(find.text(o.w_signin), findsOneWidget);
      expect(find.text(o.w_create), findsOneWidget);
      expect(find.bySemanticsIdentifier('welcome.deviceOnly'), findsOneWidget);
      expect(find.text(r().entry_restore), findsNothing);
      expect(find.text(r().from_drive), findsNothing);
    });

    group('"Account on this device": a backup looked for quietly', () {
      testWidgets('opens the setup at once; nothing found: just the form and "Restore from a backup"', (tester) async {
        final look = Completer<DeviceOnlyDetection>();
        await pumpWelcome(tester, detector: () => look.future);
        await deviceOnly(tester);

        expectSetup();
        expect(find.bySemanticsIdentifier('deviceOnly.found'), findsNothing, reason: 'nothing shows while looking');

        look.complete(const NoBackupDetected());
        await frames(tester);
        expectSetup();
        expect(find.bySemanticsIdentifier('deviceOnly.found'), findsNothing);
        expect(find.text(r().setup_restore_link), findsOneWidget);
        expect(targets, isEmpty, reason: 'nothing found: no cloud is searched');
      });

      testWidgets('Android looks at nothing by itself: neither Block Store nor Google Drive', (tester) async {
        await pumpWelcome(tester);
        await deviceOnly(tester);
        await tester.pump(const Duration(seconds: 1));

        expectSetup();
        expect(find.bySemanticsIdentifier('deviceOnly.found'), findsNothing);
        expect(blockStoreCalls, isEmpty);
        expect(targets, isEmpty);
        expect(engine.discovers, 0);
      });

      testWidgets('iPhone: a backup in iCloud shows above the form, and the link turns to Google Drive',
          (tester) async {
        engine.candidates = [_candidate('b1', model: 'iPhone 15', at: DateTime.utc(2026, 11, 20))];
        await pumpWelcome(tester, platform: TargetPlatform.iOS);
        await deviceOnly(tester);

        expectSetup();
        expect(targets, [BackupTarget.icloud], reason: 'iCloud is listed quietly');
        expect(find.bySemanticsIdentifier('deviceOnly.found'), findsOneWidget);
        expect(find.text(r().detect_card_title), findsOneWidget);
        expect(find.textContaining('iPhone 15'), findsOneWidget);
        expect(find.text(r().detect_card_note), findsOneWidget);
        expect(find.text(r().setup_drive_link), findsOneWidget);
        expect(engine.restored, isEmpty, reason: 'nothing restored before the patient says so');
      });

      testWidgets('a look that takes too long or fails: just the form, no error', (tester) async {
        await pumpWelcome(
          tester,
          platform: TargetPlatform.iOS,
          detector: () => Completer<DeviceOnlyDetection>().future,
        );
        await deviceOnly(tester);
        await tester.pump(kDeviceOnlyDetectTimeout + const Duration(seconds: 1));
        await frames(tester);

        expectSetup();
        expect(find.bySemanticsIdentifier('deviceOnly.found'), findsNothing);
      });

      testWidgets('iPhone with no iCloud account: just the form; the link goes to Google Drive', (tester) async {
        engine.discoverError = const BackupUnavailableException('No iCloud account');
        await pumpWelcome(tester, platform: TargetPlatform.iOS);
        await deviceOnly(tester);
        await tester.tap(find.bySemanticsIdentifier('deviceOnly.restoreLink'));
        await frames(tester);

        expect(find.text(r().drive_ask_title), findsOneWidget);
      });

      testWidgets('iPhone whose iCloud could not be looked at: the link asks where to look', (tester) async {
        await pumpWelcome(
          tester,
          platform: TargetPlatform.iOS,
          detector: () async => throw const SocketException('down'),
        );
        await deviceOnly(tester);
        expect(find.text(r().setup_restore_link), findsOneWidget);
        await tester.tap(find.bySemanticsIdentifier('deviceOnly.restoreLink'));
        await frames(tester);

        expect(find.text(r().pick_title), findsOneWidget);
        expect(targets, isEmpty, reason: 'nothing is searched before the patient picks');
        await tester.tap(find.bySemanticsIdentifier('restore.pickCloud.drive'));
        await frames(tester);
        expect(find.text(r().drive_ask_title), findsOneWidget, reason: "Google's OK is explained first");
        expect(targets, isEmpty);
      });
    });

    group('iPhone: Restore my journal', () {
      testWidgets("found → unlocked with the keychain → whose journal → everything's back → lock; the backup's own id",
          (tester) async {
        final offlineService = OfflineAccountService(storage: keychain, hasher: _PlainHasher(), eventBus: EventBus());
        engine
          ..candidates = [_candidate('b1', model: 'iPhone 15', at: DateTime.utc(2026, 11, 20))]
          ..accounts = const [_deviceOnly];
        await pumpWelcome(tester, platform: TargetPlatform.iOS, offlineService: offlineService);
        await deviceOnly(tester);
        await tester.tap(find.bySemanticsIdentifier('deviceOnly.found.restore'));
        await frames(tester);

        expect(find.text(r().found_in_icloud), findsOneWidget);
        expect(find.text(r().found_newest), findsOneWidget);
        expect(find.bySemanticsIdentifier('restore.candidate.0'), findsNothing, reason: 'one backup: no radios');
        expect(engine.discovers, 1, reason: 'not searched again');
        await tester.tap(find.bySemanticsIdentifier('restore.found.restore'));
        await frames(tester);

        expect(engine.resolved, [null], reason: 'the keychain key, no password asked');
        expect(find.text(r().whose_title('Layla')), findsOneWidget);
        expect(find.text(r().whose_note), findsOneWidget);
        expect(find.bySemanticsIdentifier('restore.whose.startFresh'), findsOneWidget);
        expect(engine.restored, isEmpty, reason: 'nothing is written before the patient checks whose it is');

        await tester.tap(find.bySemanticsIdentifier('restore.whose.restore'));
        await frames(tester);
        expect(engine.restored, ['b1']);
        expect(find.text(r().mm_title), findsNothing, reason: 'no account on the phone: nobody else to ask about');
        await lockRestored(tester);

        expect(find.byType(RestoreFlow), findsNothing);
        expect(state.accountMode, AccountMode.deviceOnly);
        expect(keychain.data[OfflineAccountService.kUserId], _deviceOnly.id);
        expect(data.calls, ['keep dev-1->dev-1']);
      });

      testWidgets('no keychain key: the backup password unlocks it', (tester) async {
        engine
          ..candidates = [_candidate('b1', locked: true)]
          ..resolve = ((password) => password == null ? const PasswordNeeded() : KeyResolved(BackupKeys(Uint8List(32))))
          ..accounts = const [_deviceOnly];
        await pumpWelcome(tester, platform: TargetPlatform.iOS);
        await deviceOnly(tester);
        await tester.tap(find.bySemanticsIdentifier('deviceOnly.found.restore'));
        await frames(tester);
        await tester.tap(find.bySemanticsIdentifier('restore.found.restore'));
        await frames(tester);

        expect(find.bySemanticsIdentifier('restore.password'), findsOneWidget);
        await unlock(tester, 'the-backup-password');
        expect(engine.resolved, [null, 'the-backup-password']);
        expect(find.text(r().whose_title('Layla')), findsOneWidget);
        await tester.tap(find.bySemanticsIdentifier('restore.whose.restore'));
        await frames(tester);
        expect(engine.restored, ['b1']);
      });

      testWidgets('Skip for now: back on the form; the backup is left alone', (tester) async {
        engine.candidates = [_candidate('b1')];
        await pumpWelcome(tester, platform: TargetPlatform.iOS);
        await deviceOnly(tester);
        await tester.tap(find.bySemanticsIdentifier('deviceOnly.found.restore'));
        await frames(tester);
        expect(find.text(r().found_skip_note), findsOneWidget);
        await tester.tap(find.bySemanticsIdentifier('restore.found.skip'));
        await frames(tester);
        await tester.pump(const Duration(seconds: 1));

        expect(find.byType(RestoreFlow), findsNothing);
        expectSetup();
        expect(engine.resolved, isEmpty);
        expect(engine.restored, isEmpty);
      });

      testWidgets('Back on the found page: back on the form', (tester) async {
        engine.candidates = [_candidate('b1')];
        await pumpWelcome(tester, platform: TargetPlatform.iOS);
        await deviceOnly(tester);
        await tester.tap(find.bySemanticsIdentifier('deviceOnly.found.restore'));
        await frames(tester);
        await tester.tap(find.bySemanticsIdentifier('backup.stepBack').last);
        await frames(tester);
        await tester.pump(const Duration(seconds: 1));

        expect(find.byType(RestoreFlow), findsNothing);
        expect(find.bySemanticsIdentifier('deviceOnly.found.restore'), findsOneWidget);
        expect(engine.restored, isEmpty);
      });

      testWidgets('several: the newest is picked; another can be; "Choose another backup" goes back', (tester) async {
        engine
          ..candidates = [
            _candidate('b-new', model: 'iPhone 15', at: DateTime.utc(2026, 11, 20)),
            _candidate('b-old', model: 'iPhone 12', at: DateTime.utc(2026, 3, 2)),
          ]
          ..accounts = const [_deviceOnly];
        await pumpWelcome(tester, platform: TargetPlatform.iOS);
        await deviceOnly(tester);
        await tester.tap(find.bySemanticsIdentifier('deviceOnly.found.restore'));
        await frames(tester);

        expect(find.text(r().found_many(2)), findsOneWidget);
        expect(find.textContaining('iPhone 12'), findsOneWidget);
        await tester.tap(find.bySemanticsIdentifier('restore.candidate.1'));
        await frames(tester);
        await tester.tap(find.bySemanticsIdentifier('restore.found.restore'));
        await frames(tester);
        expect(find.bySemanticsIdentifier('restore.whose.other'), findsOneWidget);
        await tester.tap(find.bySemanticsIdentifier('restore.whose.other'));
        await frames(tester);
        expect(find.text(r().found_many(2)), findsOneWidget);
        expect(engine.restored, isEmpty);

        await tester.tap(find.bySemanticsIdentifier('restore.candidate.0'));
        await frames(tester);
        await tester.tap(find.bySemanticsIdentifier('restore.found.restore'));
        await frames(tester);
        await tester.tap(find.bySemanticsIdentifier('restore.whose.restore'));
        await frames(tester);
        expect(engine.restored, ['b-new']);
      });

      testWidgets('Start fresh instead on whose journal: back on the form, nothing written', (tester) async {
        engine
          ..candidates = [_candidate('b1')]
          ..accounts = const [_deviceOnly];
        await pumpWelcome(tester, platform: TargetPlatform.iOS);
        await deviceOnly(tester);
        await tester.tap(find.bySemanticsIdentifier('deviceOnly.found.restore'));
        await frames(tester);
        await tester.tap(find.bySemanticsIdentifier('restore.found.restore'));
        await frames(tester);
        await tester.tap(find.bySemanticsIdentifier('restore.whose.startFresh'));
        await frames(tester);
        await tester.pump(const Duration(seconds: 1));

        expect(find.byType(RestoreFlow), findsNothing);
        expectSetup();
        expect(engine.restored, isEmpty);
        expect(data.calls, isEmpty);
      });

      testWidgets("an online account's backup: shown masked; sign in with its email; nothing written", (tester) async {
        engine
          ..candidates = [_candidate('b1')]
          ..accounts = const [_server];
        await pumpWelcome(tester, platform: TargetPlatform.iOS);
        await deviceOnly(tester);
        await tester.tap(find.bySemanticsIdentifier('deviceOnly.found.restore'));
        await frames(tester);
        await tester.tap(find.bySemanticsIdentifier('restore.found.restore'));
        await frames(tester);

        expect(find.text(r().owned_title), findsOneWidget);
        expect(find.text('l••••@example.test'), findsOneWidget);
        expect(find.text('layla@example.test'), findsNothing);
        expect(find.text(r().owned_note), findsOneWidget);
        expect(find.bySemanticsIdentifier('restore.onlineOwner.other'), findsNothing, reason: 'only one backup');
        expect(engine.restored, isEmpty, reason: 'nothing is written before signing in');
        await tester.tap(find.bySemanticsIdentifier('restore.onlineOwner.signIn'));
        await frames(tester);
        await frames(tester);

        expect(find.byType(RestoreFlow), findsNothing);
        expect(state.route, AppRoutes.phone);
        expect(state.authIntent, AuthIntent.signIn);
        expect(find.widgetWithText(TextField, 'layla@example.test'), findsOneWidget);
        expect(keychain.data, isNot(contains(RestoredAccountRecord.storageKey)));
      });

      testWidgets('an online backup among several: Choose another backup goes back to the list', (tester) async {
        engine
          ..candidates = [_candidate('b1'), _candidate('b2', at: DateTime.utc(2026, 3, 2))]
          ..accounts = const [_server];
        await pumpWelcome(tester, platform: TargetPlatform.iOS);
        await deviceOnly(tester);
        await tester.tap(find.bySemanticsIdentifier('deviceOnly.found.restore'));
        await frames(tester);
        await tester.tap(find.bySemanticsIdentifier('restore.found.restore'));
        await frames(tester);
        await tester.tap(find.bySemanticsIdentifier('restore.onlineOwner.other'));
        await frames(tester);

        expect(find.text(r().found_many(2)), findsOneWidget);
        expect(engine.restored, isEmpty);
      });

      testWidgets('an online backup: Start fresh comes back to the form and leaves the backup alone', (tester) async {
        engine
          ..candidates = [_candidate('b1')]
          ..accounts = const [_server];
        await pumpWelcome(tester, platform: TargetPlatform.iOS);
        await deviceOnly(tester);
        await tester.tap(find.bySemanticsIdentifier('deviceOnly.found.restore'));
        await frames(tester);
        await tester.tap(find.bySemanticsIdentifier('restore.found.restore'));
        await frames(tester);
        await tester.tap(find.bySemanticsIdentifier('restore.onlineOwner.startFresh'));
        await frames(tester);
        await tester.pump(const Duration(seconds: 1));

        expect(find.byType(RestoreFlow), findsNothing);
        expect(engine.restored, isEmpty);
        expectSetup();
      });
    });

    group('"Restore from a backup": Google Drive', () {
      /// Opens the link on the form: "You may have a Balsm backup in Google
      /// Drive", before Google is asked anything.
      Future<void> openDriveAsk(WidgetTester tester, {OfflineAccountService? offlineService}) async {
        await pumpWelcome(tester, offlineService: offlineService);
        await deviceOnly(tester);
        await tester.tap(find.bySemanticsIdentifier('deviceOnly.restoreLink'));
        await frames(tester);
        expect(find.text(r().drive_ask_title), findsOneWidget);
        expect(targets, isEmpty, reason: 'Google is asked only on Look in Google Drive');
      }

      testWidgets('Android: asks first; Look → found → password → whose → restored with its own id', (tester) async {
        final offlineService = OfflineAccountService(storage: keychain, hasher: _PlainHasher(), eventBus: EventBus());
        engine
          ..candidates = [_candidate('b1', locked: true)]
          ..resolve = ((password) => password == null ? const PasswordNeeded() : KeyResolved(BackupKeys(Uint8List(32))))
          ..accounts = const [_deviceOnly];
        await openDriveAsk(tester, offlineService: offlineService);
        await tester.tap(find.bySemanticsIdentifier('restore.drive.look'));
        await frames(tester);

        expect(targets, [BackupTarget.drive]);
        expect(find.text(r().found_in_drive), findsOneWidget);
        await tester.tap(find.bySemanticsIdentifier('restore.found.restore'));
        await frames(tester);
        await unlock(tester, 'the-backup-password');
        await tester.tap(find.bySemanticsIdentifier('restore.whose.restore'));
        await frames(tester);
        expect(engine.restored, ['b1']);
        await lockRestored(tester);

        expect(state.accountMode, AccountMode.deviceOnly);
        expect(keychain.data[OfflineAccountService.kUserId], _deviceOnly.id);
      });

      testWidgets('Skip for now: back on the form; Google is never asked', (tester) async {
        await openDriveAsk(tester);
        await tester.tap(find.bySemanticsIdentifier('restore.drive.skip'));
        await frames(tester);
        await tester.pump(const Duration(seconds: 1));

        expect(find.byType(RestoreFlow), findsNothing);
        expectSetup();
        expect(targets, isEmpty);
      });

      testWidgets('access declined: says so; Try again explains again; Continue without restoring → form',
          (tester) async {
        engine.discoverError = const BackupUnavailableException('No Google Drive session');
        await openDriveAsk(tester);
        await tester.tap(find.bySemanticsIdentifier('restore.drive.look'));
        await frames(tester);

        expect(find.text(r().declined_title), findsOneWidget);
        expect(find.text(r().declined_note), findsOneWidget);
        await tester.tap(find.bySemanticsIdentifier('restore.tryAgain'));
        await frames(tester);
        expect(find.text(r().drive_ask_title), findsOneWidget);
        await tester.tap(find.bySemanticsIdentifier('restore.drive.look'));
        await frames(tester);
        await tester.tap(find.bySemanticsIdentifier('restore.continueWithout'));
        await frames(tester);
        await tester.pump(const Duration(seconds: 1));

        expect(find.byType(RestoreFlow), findsNothing);
        expectSetup();
      });

      testWidgets("offline: You're offline, never \"no backup\"; Try again looks again", (tester) async {
        engine.discoverError = const SocketException('down');
        await openDriveAsk(tester);
        await tester.tap(find.bySemanticsIdentifier('restore.drive.look'));
        await frames(tester);

        expect(find.text(r().offline_title), findsOneWidget);
        expect(find.text(r().check_note), findsOneWidget);
        expect(find.text(r().none_title), findsNothing);
        engine
          ..discoverError = null
          ..candidates = [_candidate('b1')];
        await tester.tap(find.bySemanticsIdentifier('restore.tryAgain'));
        await frames(tester);
        expect(find.bySemanticsIdentifier('restore.found.restore'), findsOneWidget);
      });

      testWidgets("the cloud didn't answer: says which, and Continue without restoring", (tester) async {
        engine.discoverError = const FormatException('bad answer');
        await openDriveAsk(tester);
        await tester.tap(find.bySemanticsIdentifier('restore.drive.look'));
        await frames(tester);

        expect(find.text(r().unreached_title('Google Drive')), findsOneWidget);
        expect(find.text(r().check_note), findsOneWidget);
        await tester.tap(find.bySemanticsIdentifier('restore.continueWithout'));
        await frames(tester);
        await tester.pump(const Duration(seconds: 1));
        expectSetup();
      });

      testWidgets('nothing in Drive: No backup found, and Start fresh stays on the form', (tester) async {
        await openDriveAsk(tester);
        await tester.tap(find.bySemanticsIdentifier('restore.drive.look'));
        await frames(tester);
        expect(find.text(r().none_title), findsOneWidget);
        await tester.tap(find.bySemanticsIdentifier('restore.startFresh'));
        await frames(tester);
        await tester.pump(const Duration(seconds: 1));

        expect(find.byType(RestoreFlow), findsNothing);
        expectSetup();
      });

      testWidgets("an online account's backup: the form turns into sign-in with its email", (tester) async {
        engine
          ..candidates = [_candidate('b1')]
          ..accounts = const [_server];
        await openDriveAsk(tester);
        await tester.tap(find.bySemanticsIdentifier('restore.drive.look'));
        await frames(tester);
        await tester.tap(find.bySemanticsIdentifier('restore.found.restore'));
        await frames(tester);
        await tester.tap(find.bySemanticsIdentifier('restore.onlineOwner.signIn'));
        await frames(tester);
        await frames(tester);

        expect(state.authIntent, AuthIntent.signIn);
        expect(find.widgetWithText(TextField, 'layla@example.test'), findsOneWidget);
      });

      testWidgets('iPhone with a backup in iCloud: "Backup in Google Drive?" asks, then looks in Drive',
          (tester) async {
        engine.candidates = [_candidate('b1')];
        await pumpWelcome(tester, platform: TargetPlatform.iOS);
        await deviceOnly(tester);
        targets.clear();
        await tester.tap(find.bySemanticsIdentifier('deviceOnly.restoreLink'));
        await frames(tester);
        expect(find.text(r().drive_ask_title), findsOneWidget);
        await tester.tap(find.bySemanticsIdentifier('restore.drive.look'));
        await frames(tester);

        expect(targets, [BackupTarget.drive]);
        expect(find.text(r().found_in_drive), findsOneWidget);
      });
    });

    group('with the flag off', () {
      setUp(() => state.attachFlags(flagsWith({AppFlags.cloudBackup: false})));

      testWidgets('iPhone, nothing in iCloud: just the form, no restore link', (tester) async {
        await pumpWelcome(tester, platform: TargetPlatform.iOS);
        await deviceOnly(tester);
        await tester.pump(const Duration(seconds: 1));

        expectSetup(link: false);
      });

      testWidgets('iPhone, a backup in iCloud: still offered above the form', (tester) async {
        engine.candidates = [_candidate('b1')];
        await pumpWelcome(tester, platform: TargetPlatform.iOS);
        await deviceOnly(tester);

        expect(find.bySemanticsIdentifier('deviceOnly.found.restore'), findsOneWidget);
      });

      testWidgets('Android: the form keeps the restore link (Drive cannot be searched without asking)', (tester) async {
        await pumpWelcome(tester);
        await deviceOnly(tester);
        await tester.pump(const Duration(seconds: 1));

        expectSetup();
      });
    });

    testWidgets('in Arabic: the card, the found page, whose journal and the lock lay out without overflowing',
        (tester) async {
      state.setLang(LanguageCode.ar);
      engine
        ..candidates = [
          _candidate('b1', model: 'samsung SM-A175F', at: DateTime(2026, 12, 2, 21, 5), sizeBytes: 3 << 20),
          _candidate('b2', model: 'iPhone 12', at: DateTime(2026, 3, 2, 9, 14), sizeBytes: 1 << 20),
        ]
        ..accounts = const [_deviceOnly];
      await pumpWelcome(tester, platform: TargetPlatform.iOS);
      await deviceOnly(tester);
      expect(find.text(r().detect_card_title), findsOneWidget);
      expect(find.text(r().setup_drive_link), findsOneWidget);

      await tester.tap(find.bySemanticsIdentifier('deviceOnly.found.restore'));
      await frames(tester);
      expect(find.text(r().found_many(2)), findsOneWidget);
      expect(find.text(r().found_newest), findsOneWidget);
      await tester.tap(find.bySemanticsIdentifier('restore.found.restore'));
      await frames(tester);
      expect(find.text(r().whose_title('Layla')), findsOneWidget);
      await tester.tap(find.bySemanticsIdentifier('restore.whose.restore'));
      await frames(tester);
      await tester.tap(find.bySemanticsIdentifier('restore.done'));
      await frames(tester);
      expect(find.text(r().lock_note), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    test('the owner of an online backup is shown masked', () {
      expect(maskedOwnerEmail('layla@example.test'), 'l••••@example.test');
      expect(maskedOwnerEmail('x'), 'x••••');
      expect(maskedOwnerEmail(''), '••••');
    });

    testWidgets('a restored account still to set up: the resume card', (tester) async {
      await RestoredAccountRecord(keychain, state.backup).write(_server);
      await pumpWelcome(tester);
      expect(find.text(r().resume_title), findsOneWidget);
      expect(find.bySemanticsIdentifier('restore.resume'), findsOneWidget);
      expect(find.text(r().entry_finish), findsOneWidget);
    });

    testWidgets('a restore cut short: Finish restore', (tester) async {
      engine.incomplete = 'b1';
      await pumpWelcome(tester);
      expect(find.text(r().entry_finish), findsOneWidget);
    });
  });

  group('after signing in: your own backup', () {
    SignInRestoreOutcome? outcome;

    Future<void> signedIn(
      WidgetTester tester, {
      String current = 'srv-1',
      TargetPlatform platform = TargetPlatform.android,
      bool look = true,
    }) async {
      useScreen(tester, platform);
      outcome = null;
      await tester.pumpWidget(
        ProviderScope(
          retry: noProviderRetry,
          overrides: overrides(current: UserId.value(current)),
          child: AppScope(
            state: state,
            child: MaterialApp(
              home: Scaffold(
                body: Consumer(
                  builder: (context, ref, _) => TextButton(
                    onPressed: () async => outcome = await offerOwnBackupAfterSignIn(context, ref, state),
                    child: const Text('signed in'),
                  ),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('signed in'));
      await frames(tester);
      // Android: looking in Google Drive needs Google's OK, so it asks first.
      if (look && find.bySemanticsIdentifier('restore.drive.look').evaluate().isNotEmpty) {
        await tester.tap(find.bySemanticsIdentifier('restore.drive.look'));
        await frames(tester);
      }
    }

    ProviderContainer scope(WidgetTester tester) => ProviderScope.containerOf(tester.element(find.text('signed in')));

    Future<bool> asked(String id) async => state.backup.restoreAsked(await backupOwnerTag(id));

    group('left at the password', () {
      Future<void> leave(WidgetTester tester) async {
        engine
          ..candidates = [
            _candidate('b1', ownerTags: await _tags(['srv-1'])),
          ]
          ..resolve = (_) => const PasswordNeeded();
        await signedIn(tester);
        await tester.tap(find.bySemanticsIdentifier('restore.foundYours.restore'));
        await frames(tester);
        await tester.binding.handlePopRoute();
        await frames(tester);
      }

      testWidgets('the answer is not stored', (tester) async {
        await leave(tester);
        expect(await asked('srv-1'), isFalse);
      });

      testWidgets('Home offers the backup', (tester) async {
        await leave(tester);
        expect(scope(tester).read(foundLaterProvider)?.candidate.backupId, 'b1');
      });
    });

    group('iPhone: found in iCloud, then a look in Google Drive', () {
      Future<void> askDrive(WidgetTester tester) async {
        engine.candidates = [
          _candidate('b1', ownerTags: await _tags(['srv-1'])),
        ];
        await signedIn(tester, platform: TargetPlatform.iOS);
        await tester.tap(find.bySemanticsIdentifier('restore.foundYours.drive'));
        await frames(tester);
      }

      Future<void> look(WidgetTester tester) async {
        await askDrive(tester);
        engine.candidates = [];
        await tester.tap(find.bySemanticsIdentifier('restore.drive.look'));
        await frames(tester);
      }

      testWidgets('nothing there: back to the one in iCloud', (tester) async {
        await look(tester);
        expect(find.text(r().si_title_one), findsOneWidget);
      });

      testWidgets('nothing there: says so', (tester) async {
        await look(tester);
        expect(find.text(r().list_drive_none), findsOneWidget);
      });

      testWidgets('nothing there: the page meets the accessibility guidelines', (tester) async {
        final handle = tester.ensureSemantics();
        await look(tester);
        await expectLater(tester, meetsGuideline(textContrastGuideline));
        await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
        await expectLater(tester, meetsGuideline(iOSTapTargetGuideline));
        await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
        handle.dispose();
      });

      testWidgets('nothing there: Restore restores from iCloud', (tester) async {
        await look(tester);
        await tester.tap(find.bySemanticsIdentifier('restore.foundYours.restore'));
        await frames(tester);
        expect(targets.last, BackupTarget.icloud);
      });

      testWidgets('declined: Continue goes back to it', (tester) async {
        await askDrive(tester);
        engine.discoverError = const BackupUnavailableException('declined');
        await tester.tap(find.bySemanticsIdentifier('restore.drive.look'));
        await frames(tester);
        await tester.tap(find.bySemanticsIdentifier('restore.continueWithout'));
        await frames(tester);
        expect(find.text(r().si_title_one), findsOneWidget);
      });

      testWidgets('Back on the ask goes back to it', (tester) async {
        await askDrive(tester);
        await tester.binding.handlePopRoute();
        await frames(tester);
        expect(find.text(r().si_title_one), findsOneWidget);
      });
    });

    testWidgets('Android asks before looking in Google Drive; Skip for now looks nowhere and is remembered',
        (tester) async {
      engine.candidates = [
        _candidate('b1', ownerTags: await _tags(['srv-1'])),
      ];
      await signedIn(tester, look: false);

      expect(find.text(r().si_drive_title), findsOneWidget);
      expect(find.text(r().drive_ask_body), findsOneWidget);
      expect(engine.discovers, 0, reason: 'Google is not asked before Look in Google Drive');
      await tester.tap(find.bySemanticsIdentifier('restore.drive.skip'));
      await frames(tester);

      expect(engine.discovers, 0);
      expect(outcome, SignInRestoreOutcome.enter);
      expect(await asked('srv-1'), isTrue);
    });

    testWidgets('one backup: "Restore your backup?" with its date; Restore brings it back without asking whose',
        (tester) async {
      state.setAuthContact(method: AuthMethod.email, email: 'layla@example.test');
      engine
        ..candidates = [
          _candidate('b1', model: 'Pixel 8', at: DateTime(2026, 11, 29, 9), ownerTags: await _tags(['srv-1'])),
        ]
        ..accounts = const [_server];
      await signedIn(tester);

      expect(find.text(r().si_title_one), findsOneWidget);
      expect(find.text(r().si_body_one('layla@example.test')), findsOneWidget);
      expect(find.textContaining('Nov 29, 2026'), findsWidgets);
      expect(find.textContaining('Pixel 8'), findsOneWidget);
      expect(find.text(r().found_newest), findsOneWidget);
      expect(find.text(r().found_skip_note), findsOneWidget);
      expect(find.text(r().si_hidden_others), findsNothing);
      expect(find.bySemanticsIdentifier('restore.foundYours.drive'), findsNothing, reason: 'Android is in Drive');
      expect(targets, [BackupTarget.drive]);
      expect(engine.restored, isEmpty);
      await tester.tap(find.bySemanticsIdentifier('restore.foundYours.restore'));
      await frames(tester);

      expect(find.text(r().sep_title('Layla')), findsNothing);
      expect(find.text(r().onto_title), findsNothing, reason: 'nothing on this phone to replace');
      expect(engine.restored, ['b1']);
      await finishDone(tester);
      expect(outcome, SignInRestoreOutcome.enter);
      expect(await asked('srv-1'), isTrue);
      expect(state.backup.restoredAccountPending, isFalse);
    });

    testWidgets('several backups: "Choose a backup to restore", the newest picked; another one can be picked',
        (tester) async {
      engine.candidates = [
        _candidate('new', model: 'Pixel 8', ownerTags: await _tags(['srv-1'])),
        _candidate('old', model: 'Galaxy A17', ownerTags: await _tags(['srv-1'])),
      ];
      await signedIn(tester);

      expect(find.text(r().si_title_many), findsOneWidget);
      expect(find.text(r().si_body_many), findsOneWidget);
      expect(tester.getSemantics(find.bySemanticsIdentifier('restore.candidate.0')), isSemantics(isChecked: true));
      await tester.tap(find.textContaining('Galaxy A17'));
      await frames(tester);
      expect(engine.restored, isEmpty);
      await tester.tap(find.bySemanticsIdentifier('restore.foundYours.restore'));
      await frames(tester);

      expect(engine.restored, ['old']);
    });

    testWidgets("someone else's backup in the same cloud is never offered; a note says one is hidden", (tester) async {
      engine.candidates = [
        _candidate('mine', model: 'Pixel 8', ownerTags: await _tags(['srv-1'])),
        _candidate('theirs', model: 'Galaxy A17', ownerTags: await _tags(['srv-9'])),
      ];
      await signedIn(tester);

      expect(find.text(r().si_title_one), findsOneWidget);
      expect(find.text(r().si_hidden_others), findsOneWidget);
      expect(find.textContaining('Galaxy A17'), findsNothing);
    });

    testWidgets('the phone holds data: asks before replacing it', (tester) async {
      phoneHasData = true;
      engine
        ..candidates = [
          _candidate('b1', ownerTags: await _tags(['srv-1'])),
        ]
        ..accounts = const [_server];
      await signedIn(tester);
      await tester.tap(find.bySemanticsIdentifier('restore.foundYours.restore'));
      await frames(tester);

      expect(find.text(r().onto_title), findsOneWidget);
      await systemBack(tester);
      expect(engine.restored, isEmpty);
      expect(outcome, SignInRestoreOutcome.enter);
    });

    testWidgets('Skip for now is remembered: the next sign-in neither asks nor searches', (tester) async {
      engine.candidates = [
        _candidate('b1', ownerTags: await _tags(['srv-1'])),
      ];
      await signedIn(tester);
      await tester.tap(find.bySemanticsIdentifier('restore.foundYours.startFresh'));
      await frames(tester);

      expect(engine.restored, isEmpty);
      expect(outcome, SignInRestoreOutcome.enter);
      expect(await asked('srv-1'), isTrue);

      await tester.pumpWidget(const SizedBox());
      final searches = engine.discovers;
      await signedIn(tester);
      expect(find.bySemanticsIdentifier('restore.drive.look'), findsNothing);
      expect(find.bySemanticsIdentifier('restore.foundYours.restore'), findsNothing);
      expect(engine.discovers, searches);
      expect(outcome, SignInRestoreOutcome.enter);
    });

    testWidgets("only other accounts' backups (or of unknown owner): no screen after the look", (tester) async {
      engine.candidates = [
        _candidate('b1', ownerTags: await _tags(['srv-9'])),
        _candidate('legacy'),
      ];
      await signedIn(tester);

      expect(find.bySemanticsIdentifier('restore.foundYours.restore'), findsNothing);
      expect(outcome, SignInRestoreOutcome.enter);
      expect(await asked('srv-1'), isTrue);
    });

    testWidgets('no backup: straight in, and not searched again', (tester) async {
      await signedIn(tester);
      expect(find.bySemanticsIdentifier('restore.foundYours.restore'), findsNothing);
      expect(outcome, SignInRestoreOutcome.enter);
      expect(await asked('srv-1'), isTrue);
    });

    testWidgets("the backup this installation wrote is already here: it isn't offered", (tester) async {
      engine.candidates = [
        _candidate('b1', thisDevice: true, ownerTags: await _tags(['srv-1'])),
      ];
      await signedIn(tester);
      expect(find.bySemanticsIdentifier('restore.foundYours.restore'), findsNothing);
      expect(outcome, SignInRestoreOutcome.enter);
    });

    testWidgets('Google Drive access declined: says so; Try again asks again; Continue is remembered', (tester) async {
      engine.discoverError = const BackupUnavailableException('declined');
      await signedIn(tester);

      expect(find.text(r().declined_title), findsOneWidget);
      expect(find.text(r().si_declined_note), findsOneWidget);
      await tester.tap(find.bySemanticsIdentifier('restore.tryAgain'));
      await frames(tester);
      expect(find.text(r().si_drive_title), findsOneWidget);
      await tester.tap(find.bySemanticsIdentifier('restore.drive.look'));
      await frames(tester);
      await tester.tap(find.bySemanticsIdentifier('restore.continueWithout'));
      await frames(tester);

      expect(engine.discovers, 2);
      expect(outcome, SignInRestoreOutcome.enter);
      expect(await asked('srv-1'), isTrue);
    });

    testWidgets('offline: never "no backup"; Continue is not remembered and it looks again once online',
        (tester) async {
      engine.discoverError = const SocketException('down');
      await signedIn(tester);

      expect(find.text(r().offline_title), findsOneWidget);
      expect(find.text(r().si_offline_body), findsOneWidget);
      expect(find.text(r().check_note), findsOneWidget);
      // Once back online (here: at once) it looks again and offers it on Home.
      engine
        ..discoverError = null
        ..candidates = [
          _candidate('b1', model: 'Pixel 8', ownerTags: await _tags(['srv-1'])),
        ];
      await tester.tap(find.bySemanticsIdentifier('restore.continueWithout'));
      await frames(tester);
      expect(outcome, SignInRestoreOutcome.enter);
      expect(await asked('srv-1'), isFalse);
      expect(engine.discovers, 2);
      expect(scope(tester).read(foundLaterProvider)?.candidate.backupId, 'b1');
    });

    testWidgets("the cloud didn't answer: says so; Try again looks again", (tester) async {
      engine.discoverError = StateError('no answer');
      await signedIn(tester);

      expect(find.text(r().unreached_title('Google Drive')), findsOneWidget);
      expect(find.text(r().si_unreached_body('Google Drive')), findsOneWidget);
      engine
        ..discoverError = null
        ..candidates = [
          _candidate('b1', ownerTags: await _tags(['srv-1'])),
        ];
      await tester.tap(find.bySemanticsIdentifier('restore.tryAgain'));
      await frames(tester);
      expect(find.text(r().si_title_one), findsOneWidget);
    });

    testWidgets(
        'iPhone: "Looking for your backup…" in iCloud; slow: Continue without waiting, and a backup found later '
        'is offered on Home', (tester) async {
      final gate = Completer<void>();
      engine
        ..discoverGate = gate
        ..candidates = [
          _candidate('b1', model: 'iPhone 15', ownerTags: await _tags(['srv-1'])),
        ];
      await signedIn(tester, platform: TargetPlatform.iOS);

      expect(find.text(r().search_title), findsOneWidget);
      expect(find.text(r().search_in('iCloud')), findsOneWidget);
      expect(find.bySemanticsIdentifier('restore.continueWithoutWaiting'), findsNothing);
      await tester.pump(const Duration(seconds: 5));
      expect(find.text(r().si_slow), findsOneWidget);
      expect(find.text(r().si_keep_looking), findsOneWidget);
      await tester.tap(find.bySemanticsIdentifier('restore.continueWithoutWaiting'));
      await frames(tester);
      expect(outcome, SignInRestoreOutcome.enter);
      expect(await asked('srv-1'), isFalse);
      expect(scope(tester).read(foundLaterProvider), isNull);

      gate.complete();
      await frames(tester);
      expect(scope(tester).read(foundLaterProvider)?.candidate.backupId, 'b1');
    });

    testWidgets('iPhone: "Backup in Google Drive? Look there" asks for Google\'s OK, then looks in Drive',
        (tester) async {
      engine.candidates = [
        _candidate('b1', ownerTags: await _tags(['srv-1'])),
      ];
      await signedIn(tester, platform: TargetPlatform.iOS);
      expect(find.text(r().si_title_one), findsOneWidget);
      expect(targets, [BackupTarget.icloud]);

      await tester.tap(find.bySemanticsIdentifier('restore.foundYours.drive'));
      await frames(tester);
      expect(find.text(r().si_drive_title), findsOneWidget);
      await tester.tap(find.bySemanticsIdentifier('restore.drive.look'));
      await frames(tester);

      expect(targets, [BackupTarget.icloud, BackupTarget.drive]);
      expect(find.text(r().si_title_one), findsOneWidget);
      expect(find.bySemanticsIdentifier('restore.foundYours.drive'), findsNothing);
    });

    testWidgets('with the flag off nothing is searched', (tester) async {
      state.attachFlags(flagsWith({AppFlags.cloudBackup: false}));
      engine.candidates = [
        _candidate('b1', ownerTags: await _tags(['srv-1'])),
      ];
      await signedIn(tester);
      expect(engine.discovers, 0);
      expect(find.bySemanticsIdentifier('restore.foundYours.restore'), findsNothing);
      expect(outcome, SignInRestoreOutcome.enter);
    });

    testWidgets('a device-only account is never offered a sign-in restore', (tester) async {
      state.setAccountMode(AccountMode.deviceOnly);
      engine.candidates = [
        _candidate('b1', ownerTags: await _tags(['srv-1'])),
      ];
      await signedIn(tester);
      expect(engine.discovers, 0);
    });

    testWidgets('a tag that lies: the unlocked owner is checked, and nothing is written before the choice',
        (tester) async {
      engine
        ..candidates = [
          _candidate('b1', ownerTags: await _tags(['srv-1'])),
        ]
        ..accounts = const [_deviceOnly];
      await signedIn(tester);
      await tester.tap(find.bySemanticsIdentifier('restore.foundYours.restore'));
      await frames(tester);

      expect(find.text(r().sep_title(restoredOwnerName(_deviceOnly))), findsOneWidget);
      expect(engine.restored, isEmpty);
    });

    testWidgets('Arabic: the found page lays out right to left', (tester) async {
      state.setLang(LanguageCode.ar);
      engine.candidates = [
        _candidate('b1', ownerTags: await _tags(['srv-1'])),
      ];
      await signedIn(tester);

      expect(find.text(r().si_title_one), findsOneWidget);
      final restore = tester.getRect(find.bySemanticsIdentifier('restore.foundYours.restore'));
      final title = tester.getTopRight(find.text(r().si_title_one));
      expect(title.dx, greaterThan(restore.center.dx), reason: 'the heading starts on the right');
    });

    testWidgets('entering after a sign-in offers the backup first, then enters; a new account is not offered',
        (tester) async {
      registerFallbackValue(const DisclosureId.value('consolidated'));
      final dao = _Dao();
      when(() => dao.watchAcceptance(any(), any())).thenAnswer(
        (_) => Stream.value(
          DisclosureAcceptance(
            disclosureId: const DisclosureId.value('consolidated'),
            version: '1',
            countryCodeAtAccept: 'EG',
            supervisoryAuthorityNameAtAccept: 'x',
            preferredLanguageAtAccept: 'en',
            acceptedAt: DateTime.utc(2026),
          ),
        ),
      );
      engine.candidates = [
        _candidate('b1', ownerTags: await _tags(['srv-1'])),
      ];
      useScreen(tester, TargetPlatform.android);
      state.route = AppRoutes.phone;
      Future<void> pump({required bool offer}) => tester.pumpWidget(
            ProviderScope(
              retry: noProviderRetry,
              overrides: [
                ...overrides(current: const UserId.value('srv-1')),
                disclosureDaoProvider.overrideWithValue(dao),
              ],
              child: AppScope(
                state: state,
                child: MaterialApp(
                  home: Scaffold(
                    body: Consumer(
                      builder: (context, ref, _) => TextButton(
                        onPressed: () => enterAfterSignIn(context, ref, state, offerRestore: offer),
                        child: const Text('enter'),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          );

      await pump(offer: false);
      await tester.tap(find.text('enter'));
      await frames(tester);
      expect(engine.discovers, 0, reason: 'a new account has no backup to look for');
      expect(state.route, AppRoutes.app);

      state.route = AppRoutes.phone;
      await tester.pumpWidget(const SizedBox());
      await pump(offer: true);
      await tester.tap(find.text('enter'));
      await frames(tester);
      expect(state.route, AppRoutes.phone, reason: 'asked before entering');
      await tester.tap(find.bySemanticsIdentifier('restore.drive.look'));
      await frames(tester);
      await tester.tap(find.bySemanticsIdentifier('restore.foundYours.startFresh'));
      await frames(tester);
      expect(state.route, AppRoutes.app);
    });
  });

  group('Settings: Other backups', () {
    testWidgets("yours first; other accounts' and unknown ones apart; picking one asks whose it is", (tester) async {
      engine
        ..candidates = [
          _candidate('mine', model: 'Pixel 8', ownerTags: await _tags(['srv-1'])),
          _candidate('theirs', model: 'Galaxy A17', ownerTags: await _tags(['srv-9'])),
          _candidate('old', model: 'iPhone 12'),
        ]
        ..accounts = const [
          ManifestAccount(id: 'srv-9', type: 'server', displayName: 'Omar', email: 'omar@example.test'),
        ];
      await openFlow(tester, replaceExisting: true, current: const UserId.value('srv-1'));

      expect(find.text(r().list_title), findsWidgets);
      expect(find.text(r().list_yours('Google Drive')), findsOneWidget);
      expect(find.bySemanticsIdentifier('restore.otherBackups'), findsOneWidget);
      expect(find.text(r().list_others), findsOneWidget);
      expect(find.text(r().list_other_title), findsNWidgets(2));
      expect(find.text(r().list_safe), findsOneWidget);
      expect(find.bySemanticsIdentifier('restore.lookDrive'), findsNothing, reason: 'Android looks in Drive already');
      expect(
        find.descendant(
          of: find.bySemanticsIdentifier('restore.otherBackups'),
          matching: find.textContaining('Pixel 8'),
        ),
        findsNothing,
      );
      expect(
        find.descendant(
          of: find.bySemanticsIdentifier('restore.otherBackups'),
          matching: find.textContaining('Galaxy A17'),
        ),
        findsOneWidget,
      );
      expect(engine.restored, isEmpty);

      await tester.tap(find.textContaining('Galaxy A17'));
      await frames(tester);

      expect(find.text(r().sep_title('Omar')), findsOneWidget);
      expect(engine.restored, isEmpty);
    });

    testWidgets('only other backups: listed, none restored until one is picked', (tester) async {
      engine.candidates = [
        _candidate('theirs', ownerTags: await _tags(['srv-9'])),
      ];
      await openFlow(tester, replaceExisting: true, current: const UserId.value('srv-1'));

      expect(find.text(r().list_title), findsWidgets);
      expect(find.bySemanticsIdentifier('restore.otherBackups'), findsOneWidget);
      expect(find.text(r().list_yours('Google Drive')), findsNothing);
      expect(engine.restored, isEmpty);
      expect(find.text(r().onto_title), findsNothing);
    });
  });

  group('Settings: Restore from a backup (R4.1)', () {
    testWidgets('iPhone: Look in Google Drive asks first; nothing there: the list says so', (tester) async {
      engine.candidates = [
        _candidate('mine', model: 'iPhone 15', ownerTags: await _tags(['srv-1'])),
      ];
      await openFlow(tester, replaceExisting: true, platform: TargetPlatform.iOS, current: const UserId.value('srv-1'));

      expect(find.text(r().list_yours('iCloud')), findsOneWidget);
      expect(find.text(r().list_look_drive), findsOneWidget);
      engine.candidates = [];
      await tester.tap(find.bySemanticsIdentifier('restore.lookDrive'));
      await frames(tester);
      expect(find.text(r().si_drive_title), findsOneWidget);
      await tester.tap(find.bySemanticsIdentifier('restore.drive.look'));
      await frames(tester);

      expect(targets, [BackupTarget.icloud, BackupTarget.drive]);
      expect(find.text(r().list_yours('iCloud')), findsOneWidget);
      expect(find.text(r().list_drive_none), findsOneWidget);
      expect(find.text(r().list_look_drive), findsNothing);
      expect(engine.restored, isEmpty);
    });

    testWidgets('iPhone: Skip on the Drive ask goes back to the list', (tester) async {
      engine.candidates = [
        _candidate('mine', ownerTags: await _tags(['srv-1'])),
      ];
      await openFlow(tester, replaceExisting: true, platform: TargetPlatform.iOS, current: const UserId.value('srv-1'));
      await tester.tap(find.bySemanticsIdentifier('restore.lookDrive'));
      await frames(tester);
      await tester.tap(find.bySemanticsIdentifier('restore.drive.skip'));
      await frames(tester);

      expect(find.text(r().list_yours('iCloud')), findsOneWidget);
      expect(exit, isNull);
    });

    testWidgets('the list lays out in Arabic', (tester) async {
      state.setLang(LanguageCode.ar);
      engine.candidates = [
        _candidate('mine', ownerTags: await _tags(['srv-1'])),
        _candidate('theirs', ownerTags: await _tags(['srv-9'])),
      ];
      await openFlow(tester, replaceExisting: true, platform: TargetPlatform.iOS, current: const UserId.value('srv-1'));

      expect(find.text(r().list_others), findsOneWidget);
      expect(tester.takeException(), isNull);
      final header = tester.getTopRight(find.text(r().list_others));
      expect(header.dx, greaterThan(200), reason: 'section headers start on the right');
    });
  });

  group('restoring: slow, connection lost, everything back (R3.3–R3.5)', () {
    testWidgets('no progress for a while: the slow note', (tester) async {
      final gate = Completer<void>();
      engine
        ..candidates = [_candidate('b1')]
        ..restoreGate = gate;
      await openFlow(tester);

      expect(find.text(r().progress_title), findsOneWidget);
      expect(find.text(r().slow_note), findsNothing);
      await tester.pump(const Duration(seconds: 13));
      expect(find.text(r().slow_note), findsOneWidget);
      gate.complete();
      await frames(tester);
      expect(find.text(r().slow_note), findsNothing);
    });

    testWidgets('connection lost: waits, carries on by itself once back online; Back asks, never discards',
        (tester) async {
      engine
        ..candidates = [_candidate('b1')]
        ..restoreError = const SocketException('down');
      await openFlow(tester);

      expect(find.text(r().paused_title), findsOneWidget);
      expect(find.text(r().paused_body), findsOneWidget);
      expect(find.text(r().failed), findsNothing);
      expect(analytics.names, contains('restore_paused'));

      await tester.binding.handlePopRoute();
      await frames(tester);
      expect(find.text(r().stop_paused_body), findsOneWidget);
      await tester.tap(find.bySemanticsIdentifier('restore.stopKeep'));
      await frames(tester);
      expect(find.text(r().paused_title), findsOneWidget);
      expect(exit, isNull);

      engine.restoreError = null;
      online
        ..add(false)
        ..add(true);
      await frames(tester);

      expect(engine.restored, ['b1', 'b1']);
      expect(find.text(r().done_title), findsOneWidget);
    });

    testWidgets('connection lost: Try now tries again', (tester) async {
      engine
        ..candidates = [_candidate('b1')]
        ..restoreError = const SocketException('down');
      await openFlow(tester);
      engine.restoreError = null;
      await tester.tap(find.bySemanticsIdentifier('restore.tryNow'));
      await frames(tester);

      expect(engine.restored, ['b1', 'b1']);
      expect(find.text(r().done_title), findsOneWidget);
    });

    testWidgets('connection lost: Stop and finish later leaves, restoring nothing more', (tester) async {
      engine
        ..candidates = [_candidate('b1')]
        ..restoreError = const SocketException('down');
      await openFlow(tester);
      await tester.binding.handlePopRoute();
      await frames(tester);
      await tester.tap(find.bySemanticsIdentifier('restore.stopLater'));
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));
      await frames(tester);

      expect(exit, isA<RestoreExitFresh>());
      expect(engine.restored, ['b1']);
      expect(data.calls, isEmpty);
    });

    testWidgets("Everything's back lists what came back and where backup carries on", (tester) async {
      summary = const RestoredSummary(profiles: 3, records: 214, files: 386, medicines: 6);
      engine.candidates = [_candidate('b1', at: DateTime(2026, 11, 29, 9))];
      await openFlow(tester);

      expect(find.text(r().done_title), findsOneWidget);
      expect(find.textContaining('Nov 29, 2026'), findsOneWidget);
      expect(find.text(r().done_profiles(3, 2)), findsOneWidget);
      expect(find.text(r().done_records(214)), findsOneWidget);
      expect(find.text(r().done_files(386)), findsOneWidget);
      expect(find.text(r().done_meds(6)), findsOneWidget);
      expect(find.text(r().done_rest), findsOneWidget);
      expect(find.text(r().done_backup_on('Google Drive')), findsOneWidget);
    });

    testWidgets("Everything's back leaves out what it could not count, and counts of zero", (tester) async {
      summary = const RestoredSummary(profiles: 1, files: 2);
      engine.candidates = [_candidate('b1')];
      await openFlow(tester);

      expect(find.text(r().done_profiles(1, 0)), findsOneWidget);
      expect(find.text(r().done_records(0)), findsNothing);
      expect(find.text(r().done_meds(0)), findsNothing);
      expect(find.text(r().done_files(2)), findsOneWidget);
    });
  });

  group('Home: an unfinished restore, a backup found later (R3.7–R3.9)', () {
    Future<ProviderContainer> home(WidgetTester tester, {Widget? child}) async {
      useScreen(tester, TargetPlatform.android);
      final container = ProviderContainer(
        retry: noProviderRetry,
        overrides: overrides(current: const UserId.value('srv-1')),
      );
      addTearDown(container.dispose);
      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: AppScope(
            state: state,
            child: MaterialApp(home: Scaffold(body: child ?? const RestoreHomeCards(gutter: 16))),
          ),
        ),
      );
      await frames(tester);
      return container;
    }

    Future<FoundLater> later() async => FoundLater(
          userId: 'srv-1',
          tag: await backupOwnerTag('srv-1'),
          target: BackupTarget.drive,
          candidate: _candidate('b1', model: 'Pixel 8', ownerTags: await _tags(['srv-1'])),
        );

    testWidgets('nothing to show: no card', (tester) async {
      await home(tester);
      expect(find.bySemanticsIdentifier('restore.later'), findsNothing);
      expect(find.bySemanticsIdentifier('restore.resume'), findsNothing);
    });

    testWidgets('found later: the card names the phone; Not now is remembered', (tester) async {
      final c = await home(tester);
      c.read(foundLaterProvider.notifier).found(await later());
      await frames(tester);

      expect(find.text(r().later_title), findsOneWidget);
      expect(find.textContaining('Pixel 8'), findsOneWidget);
      await tester.tap(find.bySemanticsIdentifier('restore.later.notNow'));
      await frames(tester);

      expect(find.text(r().later_title), findsNothing);
      expect(state.backup.restoreAsked(await backupOwnerTag('srv-1')), isTrue);
      expect(engine.restored, isEmpty);
    });

    testWidgets('found later: Restore opens the restore for that backup', (tester) async {
      engine.accounts = const [_server];
      final c = await home(tester);
      c.read(foundLaterProvider.notifier).found(await later());
      await frames(tester);
      await tester.tap(find.bySemanticsIdentifier('restore.later.restore'));
      await frames(tester);

      expect(engine.restored, ['b1']);
      expect(find.text(r().done_title), findsOneWidget);
    });

    testWidgets('found later: Restore opens even when the database is slow', (tester) async {
      phoneAnswers = () => Future.delayed(const Duration(seconds: 2));
      engine.accounts = const [_server];
      final c = await home(tester);
      c.read(foundLaterProvider.notifier).found(await later());
      await frames(tester);
      await tester.tap(find.bySemanticsIdentifier('restore.later.restore'));
      // The card is gone before the database answers.
      await frames(tester);
      await tester.pump(const Duration(seconds: 3));
      await frames(tester);

      expect(engine.restored, ['b1']);
    });

    testWidgets('found later: a restore left at the password is offered again', (tester) async {
      engine.resolve = (_) => const PasswordNeeded();
      final c = await home(tester);
      c.read(foundLaterProvider.notifier).found(await later());
      await frames(tester);
      await tester.tap(find.bySemanticsIdentifier('restore.later.restore'));
      await frames(tester);
      await tester.binding.handlePopRoute();
      await frames(tester);

      expect(find.text(r().later_title), findsOneWidget);
      expect(state.backup.restoreAsked(await backupOwnerTag('srv-1')), isFalse);
    });

    testWidgets("another account's found backup is not shown", (tester) async {
      final c = await home(tester);
      final f = await later();
      c.read(foundLaterProvider.notifier).found(
            FoundLater(userId: 'srv-9', tag: f.tag, target: f.target, candidate: f.candidate),
          );
      await frames(tester);
      expect(find.text(r().later_title), findsNothing);
    });

    testWidgets('a restore cut short: the Finish restoring card', (tester) async {
      engine.incomplete = 'b1';
      await home(tester);
      expect(find.text(r().resume_title), findsOneWidget);
      expect(find.bySemanticsIdentifier('restore.resume'), findsOneWidget);
    });

    testWidgets('next launch: "Let\'s finish restoring your backup"; Later keeps the app', (tester) async {
      engine.incomplete = 'b1';
      await home(tester, child: const RestoreResumeOnLaunch(child: Text('the app')));

      expect(find.text(r().launch_title), findsOneWidget);
      expect(find.text(r().launch_note), findsOneWidget);
      await tester.tap(find.bySemanticsIdentifier('restore.launch.later'));
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));
      expect(find.text(r().launch_title), findsNothing);
      expect(find.text('the app'), findsOneWidget);
      expect(engine.restored, isEmpty);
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

    Future<void> pumpRemove(WidgetTester tester, {String? kept, Future<String?>? looking}) async {
      useScreen(tester, TargetPlatform.android);
      state
        ..route = AppRoutes.app
        ..setAccountMode(AccountMode.deviceOnly);
      await tester.pumpWidget(
        ProviderScope(
          retry: noProviderRetry,
          overrides: [
            ...overrides(current: const UserId.value('dev-1'), backup: service),
            deviceAccountRemoverProvider.overrideWithValue(remover),
            keptBackupIdProvider.overrideWithValue(() => looking ?? Future.value(kept)),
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

    testWidgets('the pause fails: nothing is removed, and it says so', (tester) async {
      when(() => service.pauseAutomatic()).thenThrow(StateError('keychain'));
      await pumpRemove(tester, kept: 'b1');
      await tester.tap(find.bySemanticsIdentifier('backup.guardRemove'));
      await frames(tester);

      expect(find.text(r().guard_pause_failed), findsOneWidget);
      expect(order, isEmpty);
    });

    testWidgets('the spinner while looking for a backup is named', (tester) async {
      final handle = tester.ensureSemantics();
      final kept = Completer<String?>();
      await pumpRemove(tester, looking: kept.future);
      expect(find.bySemanticsLabel(state.strings.common.loading), findsOneWidget);
      kept.complete(null);
      await frames(tester);
      handle.dispose();
    });

    testWidgets('no backup: removes without asking', (tester) async {
      await pumpRemove(tester);

      expect(find.text(r().guard_title), findsNothing);
      expect(order, ['remove']);
    });

    testWidgets('a backup: Remove without backing up pauses backups before removing', (tester) async {
      engine.candidates = [_candidate('b1', at: DateTime(2026, 11, 20, 12))];
      await pumpRemove(tester, kept: 'b1');

      expect(find.text(r().guard_title), findsOneWidget);
      expect(find.textContaining('Nov 20, 2026'), findsOneWidget, reason: 'the backup card says when');
      expect(find.text(r().guard_stays(state.strings.storage.store_gdrive)), findsOneWidget);
      expect(find.bySemanticsIdentifier('backup.guardBackUpFirst'), findsNothing, reason: 'backup is off');
      await tester.tap(find.bySemanticsIdentifier('backup.guardRemove'));
      await frames(tester);

      expect(order, ['pause', 'remove']);
    });

    testWidgets("in Arabic the backup card's size is in Arabic, not the English fallback", (tester) async {
      state.setLang(LanguageCode.ar);
      engine.candidates = [_candidate('b1', sizeBytes: 3 << 20)];
      await pumpRemove(tester, kept: 'b1');

      expect(find.textContaining('3 ميجابايت'), findsOneWidget, reason: "the account module's Arabic is loaded first");
      expect(find.textContaining('MB'), findsNothing);
    });

    testWidgets('a backup that is on: Back up now, then remove, in that order', (tester) async {
      engine.candidates = [_candidate('b1')];
      await state.backup.setEnabled(true);
      late ProviderContainer container;
      when(() => service.flush(manual: true)).thenAnswer((_) async {
        order.add('backup');
        container.read(syncStatusProvider.notifier).set(SyncState.synced, lastSyncedAt: DateTime.now());
      });
      await pumpRemove(tester, kept: 'b1');
      container = ProviderScope.containerOf(tester.element(find.byType(Scaffold).last));

      await tester.tap(find.bySemanticsIdentifier('backup.guardBackUpFirst'));
      await frames(tester);

      expect(order, ['backup', 'pause', 'remove']);
    });

    testWidgets('a backup that did not finish removes nothing and says so', (tester) async {
      engine.candidates = [_candidate('b1')];
      await state.backup.setEnabled(true);
      when(() => service.flush(manual: true)).thenAnswer((_) async => order.add('backup'));
      await pumpRemove(tester, kept: 'b1');

      await tester.tap(find.bySemanticsIdentifier('backup.guardBackUpFirst'));
      await frames(tester);

      expect(order, ['backup']);
      expect(find.text(r().guard_backup_failed), findsOneWidget);
    });

    testWidgets('a kept backup the cloud does not list still asks', (tester) async {
      await pumpRemove(tester, kept: 'b1');

      expect(find.text(r().guard_title), findsOneWidget);
    });

    testWidgets('a backup: Back removes nothing', (tester) async {
      engine.candidates = [_candidate('b1')];
      await pumpRemove(tester, kept: 'b1');

      await tester.tap(find.bySemanticsIdentifier('backup.stepBack'));
      await frames(tester);

      expect(order, isEmpty);
    });
  });

  group('Unlock "Start over" with a backup', () {
    late OfflineAccountService offlineService;
    late String lockedId;
    late _Files files;
    late _Remover remover;

    setUpAll(() => registerFallbackValue(const DisclosureId.value('consolidated')));

    /// The Unlock screen of a device-only account whose password is lost,
    /// up to the restore flow opened from the backup guard.
    Future<void> openFromUnlock(WidgetTester tester) async {
      useScreen(tester, TargetPlatform.android);
      FlavorConfig.init(
        brand: AppBrand.balsm,
        flavor: Flavor.dev,
        servers: const [ServerPreset(label: 'Local', apiBaseUrl: 'http://localhost:5050')],
      );
      offlineService = OfflineAccountService(storage: keychain, hasher: _PlainHasher(), eventBus: EventBus());
      lockedId = await offlineService.create(email: 'old@example.test', password: 'forgotten-pass');
      keychain.data['balsm.refresh_token'] = 'stale-refresh';
      files = _Files();
      when(() => files.deleteOwnerFiles(owner: any(named: 'owner'))).thenAnswer((_) async {});
      final dao = _Dao();
      when(() => dao.watchAcceptance(any(), any())).thenAnswer(
        (_) => Stream.value(
          DisclosureAcceptance(
            disclosureId: const DisclosureId.value('consolidated'),
            version: '1',
            countryCodeAtAccept: 'EG',
            supervisoryAuthorityNameAtAccept: 'x',
            preferredLanguageAtAccept: 'en',
            acceptedAt: DateTime.utc(2026),
          ),
        ),
      );
      remover = _Remover();
      engine
        ..candidates = [_candidate('b1')]
        ..accounts = const [_deviceOnly];
      state
        ..setAccountMode(AccountMode.deviceOnly)
        ..route = AppRoutes.unlock;

      await tester.pumpWidget(
        ProviderScope(
          retry: noProviderRetry,
          overrides: [
            ...overrides(current: UserId.value(lockedId), offlineService: offlineService),
            userFileStoreProvider.overrideWithValue(files),
            disclosureDaoProvider.overrideWithValue(dao),
            deviceAccountRemoverProvider.overrideWithValue(remover),
            keptBackupIdProvider.overrideWithValue(() async => 'b1'),
          ],
          child: AppScope(
            state: state,
            child: const MaterialApp(home: Material(type: MaterialType.transparency, child: AuthRouter())),
          ),
        ),
      );
      await frames(tester);
      final a = state.strings.auth;
      await tester.tap(find.text(a.unlock_forgot));
      await frames(tester);
      await tester.tap(find.text(a.remove_device_confirm_btn));
      await frames(tester);
      await tester.tap(find.text(a.remove_device_confirm_btn));
      await frames(tester);
      expect(find.text(r().forgot_title), findsOneWidget);
      await tester.tap(find.bySemanticsIdentifier('backup.guardRestore'));
      await frames(tester);
    }

    /// The locked account is still there and still opens with its password.
    Future<void> expectLockedIntact() async {
      expect(state.route, AppRoutes.unlock);
      expect(state.accountMode, AccountMode.deviceOnly);
      expect(await offlineService.mode(), AccountMode.deviceOnly);
      expect(keychain.data[OfflineAccountService.kUserId], lockedId);
      expect(await offlineService.unlock('forgotten-pass'), isA<Unlocked>());
      verifyNever(() => files.deleteOwnerFiles(owner: any(named: 'owner')));
      verifyNever(remover.remove);
    }

    testWidgets('restoring replaces the locked account: new device-only account, new password, restored data',
        (tester) async {
      await openFromUnlock(tester);
      await confirmReplace(tester);
      await frames(tester);

      expect(find.text(r().lock_title), findsOneWidget);
      expect(keychain.data, isNot(contains('balsm.refresh_token')));
      await setLock(tester, 'a-new-password');
      await frames(tester);

      final newId = keychain.data[OfflineAccountService.kUserId];
      expect(newId, isNot(lockedId));
      expect(data.calls, ['keep dev-1->$newId']);
      verify(() => files.deleteOwnerFiles(owner: lockedId)).called(1);
      verifyNever(remover.remove);
      expect(state.route, AppRoutes.app);
      expect(state.accountMode, AccountMode.deviceOnly);
      expect(await offlineService.unlock('a-new-password'), isA<Unlocked>());
      expect(await offlineService.unlock('forgotten-pass'), isA<WrongPassword>());
    });

    testWidgets('the restored account is recorded before the locked one is dropped', (tester) async {
      await openFromUnlock(tester);
      await confirmReplace(tester);
      await frames(tester);

      // The patient leaves at the password step (or the app is killed).
      expect(state.backup.restoredAccountPending, isTrue);
      expect((await RestoredAccountRecord(keychain, state.backup).read())?.id, 'dev-1');
    });

    testWidgets('a cancelled restore leaves the locked account as it was', (tester) async {
      await openFromUnlock(tester);
      await systemBack(tester);
      await frames(tester);

      expect(engine.restored, isEmpty);
      await expectLockedIntact();
    });

    testWidgets('a failed restore leaves the locked account as it was', (tester) async {
      engine.restoreError = const BackupUnavailableException('network');
      await openFromUnlock(tester);
      await confirmReplace(tester);
      await frames(tester);
      expect(find.text(r().failed), findsOneWidget);

      await tester.binding.handlePopRoute();
      await frames(tester);
      await frames(tester);

      expect(engine.restored, ['b1']);
      expect(find.byType(RestoreFlow), findsNothing);
      await expectLockedIntact();
    });
  });

  group('RestoredData on a real database', () {
    late _Db db;
    late _Files files;
    late RestoredData restored;
    late int reopened;

    Future<List<String?>> owners(String table) async =>
        (await db.customSelect('SELECT user_id FROM $table ORDER BY rowid').get())
            .map((r) => r.read<String?>('user_id'))
            .toList();

    setUp(() async {
      db = _Db();
      await db.customStatement('CREATE TABLE prescription (id TEXT, user_id TEXT)');
      await db.customStatement('CREATE TABLE sync_outbox (id INTEGER PRIMARY KEY, user_id TEXT)');
      await db.customStatement("INSERT INTO prescription VALUES ('r1','restored'), ('r2','other')");
      await db.customStatement("INSERT INTO sync_outbox (user_id) VALUES ('restored'), ('other')");
      files = _Files();
      when(() => files.rekeyOwnerFiles(from: any(named: 'from'), to: any(named: 'to'))).thenAnswer((_) async {});
      when(() => files.mergeOwnerFiles(from: any(named: 'from'), to: any(named: 'to'))).thenAnswer((_) async {});
      when(() => files.deleteOwnerFiles(owner: any(named: 'owner'))).thenAnswer((_) async {});
      reopened = 0;
      restored = RestoredData(db: () => db, files: () => files, reopen: () async => reopened++);
    });

    tearDown(() => db.close());

    test('keep moves the rows to the new owner, drops its outbox and re-keys its files', () async {
      await restored.keep(from: 'restored', to: 'local');

      expect(await owners('prescription'), ['local', 'other']);
      expect(await owners('sync_outbox'), ['other']);
      verify(() => files.rekeyOwnerFiles(from: 'restored', to: 'local')).called(1);
      verifyNever(() => files.mergeOwnerFiles(from: any(named: 'from'), to: any(named: 'to')));
      expect(reopened, 0);
    });

    test('keep into an account already on the phone merges the files', () async {
      await restored.keep(from: 'restored', to: 'srv', intoExisting: true);

      expect(await owners('prescription'), ['srv', 'other']);
      verify(() => files.mergeOwnerFiles(from: 'restored', to: 'srv')).called(1);
      verifyNever(() => files.rekeyOwnerFiles(from: any(named: 'from'), to: any(named: 'to')));
      // The open screens re-read the moved rows.
      expect(reopened, 1);
    });

    test("discard deletes the owner's rows and files only", () async {
      await restored.discard('restored');

      expect(await owners('prescription'), ['other']);
      expect(await owners('sync_outbox'), ['other']);
      verify(() => files.deleteOwnerFiles(owner: 'restored')).called(1);
    });
  });
}

class _Db extends GeneratedDatabase {
  _Db() : super(NativeDatabase.memory());
  @override
  Iterable<TableInfo<drift.Table, dynamic>> get allTables => const [];
  @override
  int get schemaVersion => 1;
}

/// Never opened: the flow only invalidates the database.
class _NoDb extends Fake implements AppDatabase {}

/// Records what the flow asks the platform to open.
class _Launcher extends UrlLauncherPlatform {
  final launched = <String>[];

  @override
  LinkDelegate? get linkDelegate => null;

  @override
  Future<bool> canLaunch(String url) async => true;

  @override
  Future<bool> launchUrl(String url, LaunchOptions options) async {
    launched.add(url);
    return true;
  }
}
