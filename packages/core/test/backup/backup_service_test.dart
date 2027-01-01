import 'dart:async';
import 'dart:io';

import 'package:core/core.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart' show PlatformException;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

/// Scripted engine: [results] answer successive runs (a thrown object is
/// thrown); [gate] holds a run open until completed.
class _FakeEngine implements BackupEngine {
  final runs = <({bool passwordRequired, Set<String> purge})>[];
  final results = <Object>[];
  Completer<void>? gate;
  void Function()? duringRun;
  int deleteAlls = 0;
  int storedDeletes = 0;
  int separates = 0;
  int beforeRestoreRuns = 0;
  int? kept;
  final keptHistory = <bool>[];
  final passwords = <String?>[];
  int? stored = 4096;
  bool storedThrows = false;
  int storedReads = 0;
  bool _running = false;

  /// Held by a run in another isolate (the daily background task).
  Completer<void>? otherIsolateRun;
  Exception? idleError;

  @override
  Future<void> waitUntilIdle() async {
    await otherIsolateRun?.future;
    if (idleError case final e?) throw e;
  }

  @override
  Future<BackupRunResult> run({
    required bool passwordRequired,
    Set<String> purgeAccounts = const {},
    bool takeOver = false,
    bool beforeRestore = false,
    int? keepGeneration,
    bool keepHistory = false,
    bool isSecond = false,
    bool keysChanged = false,
    String? account,
    Future<Set<String>> Function()? otherAccounts,
  }) async {
    if (beforeRestore) beforeRestoreRuns++;
    kept = keepGeneration;
    keptHistory.add(keepHistory);
    if (_running) throw StateError('backup already running');
    _running = true;
    try {
      runs.add((passwordRequired: passwordRequired, purge: purgeAccounts));
      duringRun?.call();
      await gate?.future;
      final next = results.isEmpty ? BackupCompleted(DateTime(2026, 12, 6), 5 << 20, 3) : results.removeAt(0);
      if (next is BackupRunResult) return next;
      Error.throwWithStackTrace(next, StackTrace.current);
    } finally {
      _running = false;
    }
  }

  @override
  Future<int?> storedBytes() async {
    storedReads++;
    if (storedThrows) throw const SocketException('down');
    return stored;
  }

  @override
  Future<void> setPassword(String? password) async => passwords.add(password);
  final removals = <String>[];
  @override
  Future<void> removePassword(String current) async => removals.add(current);

  @override
  Future<bool> deleteAll({bool evenIfTakenOver = false}) async {
    deleteAlls++;
    return true;
  }

  @override
  Future<bool> deleteStoredBackup({bool evenIfTakenOver = false}) async {
    storedDeletes++;
    return true;
  }

  @override
  Future<void> startSeparateBackup() async {
    separates++;
    if (id != null) id = '$id-new';
  }

  /// This phone's backup id (null: none yet).
  String? id;
  final copyDeletes = <({String id, bool forgetKey})>[];
  Object? copyDeleteError;

  @override
  Future<String?> backupId() async => id;

  @override
  Future<void> deleteCopy(String backupId, {required bool forgetKey, bool evenIfTakenOver = false}) async {
    final error = copyDeleteError;
    // Injected failures may be any object, by design of the test hook.
    // ignore: only_throw_errors
    if (error != null) throw error;
    copyDeletes.add((id: backupId, forgetKey: forgetKey));
  }

  BackupHealth? health = BackupHealth.restorable;
  Object? verifyError;
  int verifies = 0;

  @override
  Future<BackupHealth?> verify() async {
    verifies++;
    final error = verifyError;
    // Injected failures may be any object, by design of the test hook.
    // ignore: only_throw_errors
    if (error != null) throw error;
    return health;
  }

  bool recoveryApplied = true;
  int recoveryRevokes = 0;

  @override
  Future<NewRecoveryKey> setRecoveryKey() async {
    madeKeys++;
    return NewRecoveryKey(RecoveryKey.generate());
  }

  int madeKeys = 0;

  @override
  Future<({DateTime at, bool applied})?> markRecoveryKeySaved() async =>
      madeKeys == 0 ? null : (at: DateTime.utc(2026, 12, 8), applied: recoveryApplied);

  @override
  Future<bool> revokeRecoveryKey() async {
    recoveryRevokes++;
    return true;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _Analytics extends NoopAnalyticsLogger {
  final events = <(String, Map<String, Object?>)>[];
  @override
  void logEvent(String name, {Map<String, Object?>? props, bool key = false}) => events.add((name, props ?? {}));

  final errors = <(Object, StackTrace?)>[];
  @override
  void logError(
    Object error, {
    StackTrace? stackTrace,
    String? message,
    Map<String, Object?>? context,
    bool fatal = false,
  }) =>
      errors.add((error, stackTrace));
}

void main() {
  late EventBus bus;
  late SyncStatusNotifier status;
  late FakeSecureStorage local;
  late _Analytics analytics;
  late StreamController<bool> online;
  late Map<BackupTarget, _FakeEngine> engines;
  late BackupSettings settings;
  late bool wifi;
  late bool mobile;
  late List<String> extraTime;
  late List<BackupProgress?> progress;

  /// Accounts with data on the phone, and whether a cloud copy was kept.
  late Set<String> owners;
  late bool hasCopy;
  late CloudQuota? driveQuota;
  late bool quotaFails;
  late DateTime clock;
  late bool? keySyncs;

  /// The passwords own-cloud sync was told, each with how many the backup had
  /// by then.
  late List<(String, int)> told;

  BackupService build() => BackupService(
        bus: bus,
        engineFor: (t) => engines[t]!,
        status: status,
        analytics: analytics,
        settings: () async => settings,
        onWifi: () async => wifi,
        onMobileData: () async => mobile,
        extraTime: () async {
          extraTime.add('asked');
          return () => extraTime.add('given back');
        },
        local: local,
        localOwners: () async => owners,
        hasCloudCopy: () async => hasCopy,
        driveQuota: () async => quotaFails ? throw const SocketException('down') : driveQuota,
        driveEmail: () async => quotaFails ? throw const SocketException('down') : 'someone@example.com',
        onlineStream: online.stream,
        onProgress: progress.add,
        now: () => clock,
        keySyncs: () async => keySyncs ?? (throw StateError('unknown')),
        onPasswordSet: (password) async => told.add((password, engines[BackupTarget.drive]!.passwords.length)),
      );

  setUp(() {
    BackupTelemetry.resetForTest();
    told = [];
    bus = EventBus();
    status = SyncStatusNotifier();
    local = FakeSecureStorage();
    analytics = _Analytics();
    online = StreamController<bool>.broadcast();
    engines = {BackupTarget.icloud: _FakeEngine(), BackupTarget.drive: _FakeEngine()};
    settings = const BackupSettings(enabled: true, target: BackupTarget.drive);
    wifi = true;
    mobile = false;
    extraTime = [];
    progress = [];
    owners = {'u1', 'u2'};
    hasCopy = false;
    driveQuota = const CloudQuota(usedBytes: 100, limitBytes: 1000);
    quotaFails = false;
    clock = DateTime.utc(2026, 12, 8, 12);
    keySyncs = true;
  });

  tearDown(() => debugDefaultTargetPlatformOverride = null);

  _FakeEngine drive() => engines[BackupTarget.drive]!;

  test('disabled: the engine is never called, manual or not', () async {
    settings = const BackupSettings(enabled: false, target: BackupTarget.drive, cellular: true);
    final svc = build();
    await svc.flush();
    await svc.flush(manual: true);
    expect(drive().runs, isEmpty);
    svc.dispose();
  });

  test('cellular off and not on Wi-Fi: automatic runs skip, manual runs go', () async {
    wifi = false;
    final svc = build();
    await svc.flush();
    expect(drive().runs, isEmpty);
    await svc.flush(manual: true);
    expect(drive().runs, hasLength(1));
    svc.dispose();
  });

  test('on mobile data only: an automatic run says it waits for Wi-Fi', () async {
    wifi = false;
    mobile = true;
    final svc = build();
    await svc.flush();
    expect((status.current.state, status.current.message), (SyncState.offline, BackupService.waitingForWifi));
    svc.dispose();
  });

  test('offline: an automatic run does not claim to wait for Wi-Fi', () async {
    wifi = false;
    final svc = build();
    await svc.flush();
    expect(status.current.message, isNot(BackupService.waitingForWifi));
    svc.dispose();
  });

  test('a waiting backup runs once mobile data is allowed', () async {
    wifi = false;
    mobile = true;
    final svc = build();
    await svc.flush();
    settings = const BackupSettings(enabled: true, target: BackupTarget.drive, cellular: true);
    await svc.runIfOwed();
    expect(drive().runs, hasLength(1));
    svc.dispose();
  });

  test('mobile data that is not allowed needs asking', () async {
    mobile = true;
    final svc = build();
    expect(await svc.wouldUseMobileData(), isTrue);
    svc.dispose();
  });

  test('mobile data that is allowed needs no asking', () async {
    mobile = true;
    settings = const BackupSettings(enabled: true, target: BackupTarget.drive, cellular: true);
    final svc = build();
    expect(await svc.wouldUseMobileData(), isFalse);
    svc.dispose();
  });

  test('a run asks for extra time and gives it back', () async {
    final svc = build();
    await svc.flush();
    expect(extraTime, ['asked', 'given back']);
    svc.dispose();
  });

  test('a completed run owes nothing, and keeps the item: a locked iPhone could not make a new one', () async {
    final svc = build();
    await svc.flush();
    expect(await local.readToken(BackupService.owedStorageKey), '0');
    svc.dispose();
  });

  test('cellular on: automatic runs go without Wi-Fi', () async {
    wifi = false;
    settings = const BackupSettings(enabled: true, target: BackupTarget.drive, cellular: true);
    final svc = build();
    await svc.flush();
    expect(drive().runs, hasLength(1));
    svc.dispose();
  });

  group('each result maps to a status', () {
    Future<SyncStatus> after(Object result) async {
      drive().results.add(result);
      final svc = build();
      await svc.flush();
      svc.dispose();
      return status.state;
    }

    test('completed -> synced at the run time', () async {
      final s = await after(BackupCompleted(DateTime(2026, 12, 1, 9), 1, 0));
      expect(s.state, SyncState.synced);
      expect(s.lastSyncedAt, DateTime(2026, 12, 1, 9));
    });

    test('owned elsewhere -> ownedElsewhere', () async {
      expect((await after(BackupOwnedElsewhere('Pixel 9', DateTime(2026)))).state, SyncState.ownedElsewhere);
    });

    test('needs password -> needsPassword', () async {
      expect((await after(const BackupNeedsPassword())).state, SyncState.needsPassword);
    });

    test('insufficient space -> lowSpace carrying the bytes needed', () async {
      final s = await after(const BackupInsufficientSpace(123456));
      expect(s.state, SyncState.lowSpace);
      expect(s.message, '123456');
    });

    test('quota -> quotaFull', () async {
      expect((await after(const BackupStoreQuotaException())).state, SyncState.quotaFull);
    });

    test('a network error -> offline', () async {
      expect((await after(const SocketException('down'))).state, SyncState.offline);
    });

    test('any other error -> error', () async {
      expect((await after(StateError('boom'))).state, SyncState.error);
    });
  });

  test('busy (a run in another isolate): status unchanged, nothing logged, still owed', () async {
    final svc = build();
    await svc.flush();
    final before = status.state;
    drive().results.add(const BackupBusy());
    await svc.flush();
    expect(drive().runs, hasLength(2));
    expect(status.state.state, SyncState.synced);
    expect(status.state.lastSyncedAt, before.lastSyncedAt);
    expect(await local.readToken('balsm.backup.dirty'), '1');
    expect(analytics.events.map((e) => e.$1), ['backup_completed']);
    online.add(true);
    await pumpEventQueue();
    expect(drive().runs, hasLength(3), reason: 'the trigger is not lost');
    svc.dispose();
  });

  test('an error status carries the error class, never the exception text', () async {
    drive().results.add(StateError('secret file name.pdf'));
    final svc = build();
    await svc.flush();
    expect(status.state.message, 'other');
    svc.dispose();
  });

  test('a launch owing a run does not run it twice back to back', () async {
    await local.writeToken('balsm.backup.dirty', '1');
    drive().gate = Completer<void>();
    final svc = build();
    unawaited(svc.hydrateStatus());
    await pumpEventQueue();
    online.add(true); // connectivity reports the current state on subscribe
    await pumpEventQueue();
    drive().gate!.complete();
    await pumpEventQueue();
    expect(drive().runs, hasLength(1));
    svc.dispose();
  });

  test('a retry during a run that leaves the backup owed runs once more after it', () async {
    drive()
      ..gate = Completer<void>()
      ..results.add(const SocketException('down'));
    final svc = build();
    final first = svc.flush();
    await pumpEventQueue();
    await local.writeToken('balsm.backup.dirty', '1'); // owed from earlier
    online.add(true);
    await pumpEventQueue();
    drive().gate!.complete();
    await first;
    await pumpEventQueue();
    expect(drive().runs, hasLength(2));
    expect(status.state.state, SyncState.synced);
    svc.dispose();
  });

  group('outcomes that need the user survive a relaunch', () {
    Future<SyncStatus> relaunch() async {
      final fresh = SyncStatusNotifier();
      final again = BackupService(
        bus: bus,
        engineFor: (t) => engines[t]!,
        status: fresh,
        analytics: analytics,
        settings: () async => settings,
        onWifi: () async => wifi,
        local: local,
        localOwners: () async => owners,
      );
      await again.hydrateStatus();
      again.dispose();
      return fresh.state;
    }

    test('needs password, low space (with its message), quota full, owned elsewhere', () async {
      final cases = <Object, (SyncState, String?)>{
        const BackupNeedsPassword(): (SyncState.needsPassword, null),
        const BackupInsufficientSpace(42): (SyncState.lowSpace, '42'),
        const BackupStoreQuotaException(): (SyncState.quotaFull, null),
        BackupOwnedElsewhere('Pixel 9', DateTime(2026)): (SyncState.ownedElsewhere, 'Pixel 9'),
      };
      await Future.forEach(cases.entries, (e) async {
        drive().results.add(e.key);
        final svc = build();
        await svc.flush();
        svc.dispose();
        final s = await relaunch();
        expect((s.state, s.message), e.value);
      });
    });

    test('a later success clears it', () async {
      drive().results.add(const BackupNeedsPassword());
      final svc = build();
      await svc.flush();
      await svc.flush();
      svc.dispose();
      expect((await relaunch()).state, SyncState.synced);
    });
  });

  test('quota full is not retried when the device comes back online', () async {
    drive().results.add(const BackupStoreQuotaException());
    final svc = build();
    await svc.flush();
    online.add(true);
    await pumpEventQueue();
    expect(drive().runs, hasLength(1));
    expect(status.state.state, SyncState.quotaFull);
    svc.dispose();
  });

  test('a generic error marks dirty and retries once back online', () async {
    drive().results.add(const SocketException('down'));
    final svc = build();
    await svc.flush();
    expect(await local.readToken('balsm.backup.dirty'), '1');
    online.add(true);
    await pumpEventQueue();
    expect(drive().runs, hasLength(2));
    expect(status.state.state, SyncState.synced);
    expect(await local.readToken('balsm.backup.dirty'), '0');
    svc.dispose();
  });

  test('a backup_flush_requested event triggers a run', () async {
    final svc = build();
    bus.publish(_FlushRequested());
    await pumpEventQueue();
    expect(drive().runs, hasLength(1));
    svc.dispose();
  });

  test('triggers during a run re-run once after it, never concurrently', () async {
    drive().gate = Completer<void>();
    final svc = build();
    final first = svc.flush();
    await pumpEventQueue();
    final second = svc.flush();
    final third = svc.flush();
    drive().gate!.complete();
    await Future.wait([first, second, third]);
    expect(drive().runs, hasLength(2));
    svc.dispose();
  });

  group('telemetry', () {
    test('an unexpected failure is one error with a stack trace', () async {
      drive().results.add(StateError('fake private text'));
      final svc = build();
      await svc.flush();
      expect(analytics.errors.single.$2, isNotNull);
      svc.dispose();
    });

    test('the error carries none of the exception text', () async {
      drive().results.add(StateError('fake private text'));
      final svc = build();
      await svc.flush();
      expect('${analytics.errors.single.$1}', isNot(contains('fake')));
      svc.dispose();
    });

    test('no connection is not an error', () async {
      drive().results.add(const SocketException('down'));
      final svc = build();
      await svc.flush();
      expect(analytics.errors, isEmpty);
      svc.dispose();
    });

    test('a full cloud is not an error', () async {
      drive().results.add(const BackupStoreQuotaException());
      final svc = build();
      await svc.flush();
      expect(analytics.errors, isEmpty);
      svc.dispose();
    });

    test('a failure outside the run is an error too', () async {
      final svc = BackupService(
        bus: bus,
        engineFor: (t) => engines[t]!,
        status: status,
        analytics: analytics,
        settings: () async => throw StateError('fake private text'),
        onWifi: () async => wifi,
        local: local,
        localOwners: () async => owners,
      );
      await svc.flush();
      expect(analytics.errors, hasLength(1));
      svc.dispose();
    });

    test('a failed switch names its stage', () async {
      engines[BackupTarget.icloud]!.results.add(StateError('fake private text'));
      final svc = build();
      await svc.switchTarget(BackupTarget.icloud, deleteOld: false);
      expect((analytics.errors.single.$1 as BackupFailure).stage, BackupStage.switchCloud);
      svc.dispose();
    });

    test('backup_completed carries only target, duration and buckets', () async {
      drive().results.add(BackupCompleted(DateTime(2026), 150 << 20, 42));
      final svc = build();
      await svc.flush();
      final (name, props) = analytics.events.single;
      expect(name, 'backup_completed');
      expect(props.keys.toSet(), {'target', 'duration_ms', 'size_bucket', 'files_bucket'});
      expect(props['target'], 'drive');
      expect(props['size_bucket'], '100MB-1GB');
      expect(props['files_bucket'], '11-100');
      expect(props['duration_ms'], isA<int>());
      svc.dispose();
    });

    test('backup_failed carries only target and error class', () async {
      drive().results.add(StateError('secret file name.pdf'));
      final svc = build();
      await svc.flush();
      final (name, props) = analytics.events.single;
      expect(name, 'backup_failed');
      expect(props.keys.toSet(), {'target', 'error_class'});
      expect(props['error_class'], 'other');
      svc.dispose();
    });

    test('every prop key is on the telemetry allowlist', () {
      expect(
        kTelemetryAllowlist,
        containsAll(['target', 'duration_ms', 'size_bucket', 'files_bucket', 'error_class', 'key_source']),
      );
      expect(scrubTelemetry({'key_source': 'password'}), {'key_source': 'password'});
    });

    test('buckets', () {
      expect(backupSizeBucket(0), '<10MB');
      expect(backupSizeBucket(10 << 20), '10-100MB');
      expect(backupSizeBucket(100 << 20), '100MB-1GB');
      expect(backupSizeBucket(1 << 30), '>1GB');
      expect(backupFilesBucket(0), '0');
      expect(backupFilesBucket(10), '1-10');
      expect(backupFilesBucket(100), '11-100');
      expect(backupFilesBucket(101), '>100');
    });
  });

  test('stale when the last success is more than 7 days old', () {
    expect(SyncStatus(lastSyncedAt: DateTime.now().subtract(const Duration(days: 8))).stale, isTrue);
    expect(SyncStatus(lastSyncedAt: DateTime.now().subtract(const Duration(days: 6))).stale, isFalse);
    expect(const SyncStatus().stale, isFalse);
  });

  test('pauseAutomatic returns only once a run in flight has finished, and nothing runs after', () async {
    final svc = build();
    drive().gate = Completer<void>();
    unawaited(svc.flush(manual: true));
    await pumpEventQueue();
    expect(drive().runs, hasLength(1));
    // A second trigger during the run is queued as a re-run.
    unawaited(svc.flush());

    var paused = false;
    final pausing = svc.pauseAutomatic().then((_) => paused = true);
    await pumpEventQueue();
    expect(paused, isFalse, reason: 'the run is still exporting');

    drive().gate!.complete();
    await pausing;
    expect(drive().runs, hasLength(1), reason: 'the queued re-run saw the pause');
    expect(status.state.state, SyncState.paused);
    svc.dispose();
  });

  test('pauseAutomatic waits for a backup run in another isolate (the background task)', () async {
    final svc = build();
    drive().otherIsolateRun = Completer<void>();
    var paused = false;
    final pausing = svc.pauseAutomatic().then((_) => paused = true);
    await pumpEventQueue();
    expect(await svc.isPaused(), isTrue, reason: 'the flag is set first, so the other run stops at its next check');
    expect(paused, isFalse, reason: 'the background run still holds the lock');

    drive().otherIsolateRun!.complete();
    await pausing;
    expect(paused, isTrue);
    svc.dispose();
  });

  test('pauseAutomatic throws when the other run never lets go, so nothing is removed', () async {
    final svc = build();
    drive().idleError = const BackupBusyException();
    await expectLater(svc.pauseAutomatic(), throwsA(isA<BackupBusyException>()));
    expect(await svc.isPaused(), isTrue, reason: 'still paused: no run may start');
    svc.dispose();
  });

  test('a run that ends paused leaves the status paused', () async {
    final svc = build();
    drive().results.add(const BackupPaused());
    await svc.flush(manual: true);
    expect(status.state.state, SyncState.paused);
    svc.dispose();
  });

  test('paused: manual and automatic runs skip with status paused; resume runs one backup', () async {
    final svc = build();
    await svc.pauseAutomatic();
    expect(await svc.isPaused(), isTrue);
    await svc.flush();
    await svc.flush(manual: true);
    expect(drive().runs, isEmpty);
    expect(status.state.state, SyncState.paused);

    await svc.resume();
    expect(await svc.isPaused(), isFalse);
    expect(drive().runs, hasLength(1));
    expect(status.state.state, SyncState.synced);
    svc.dispose();
  });

  test('replacing a paused backup marks it to be taken over', () async {
    final svc = build();
    await svc.pauseAutomatic();
    drive().id = 'X';
    await svc.liftPause();
    expect(await local.readToken(BackupEngine.pendingTakeoverStorageKey), 'X');
    svc.dispose();
  });

  test('a restore lifts the pause of a removed account', () async {
    final svc = build();
    await svc.pauseAutomatic();
    await svc.onRestored(BackupTarget.drive, 'R');
    expect(await svc.isPaused(), isFalse);
    svc.dispose();
  });

  test('after a restore on a paused phone the next backup runs', () async {
    final svc = build();
    await svc.pauseAutomatic();
    await svc.onRestored(BackupTarget.drive, 'R');
    await svc.flush(manual: true);
    expect(drive().runs, hasLength(1));
    svc.dispose();
  });

  test('onDeletionCancelled for an account that is not pending does nothing', () async {
    final svc = build();
    await svc.onDeletionCancelled('u1');
    await pumpEventQueue();
    expect(drive().runs, isEmpty);
    svc.dispose();
  });

  test('progress is set while a run is in flight and cleared after', () async {
    final container = ProviderContainer();
    addTearDown(container.dispose);
    BackupProgress? seen;
    drive().duringRun = () => seen = container.read(backupProgressProvider);
    final svc = BackupService(
      bus: bus,
      engineFor: (t) => engines[t]!,
      status: status,
      analytics: analytics,
      settings: () async => settings,
      onWifi: () async => wifi,
      local: local,
      localOwners: () async => owners,
      onProgress: (p) => container.read(backupProgressProvider.notifier).state = p,
    );
    await svc.flush();
    expect(seen, isNotNull);
    expect(container.read(backupProgressProvider), isNull);
    svc.dispose();
  });

  group('password', () {
    test('required on Android always; on iPhone only when the key does not sync', () async {
      final svc = build();
      debugDefaultTargetPlatformOverride = TargetPlatform.android;
      expect(await svc.passwordRequired(), isTrue);
      debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
      expect(await svc.passwordRequired(), isFalse, reason: 'iCloud and Google Drive alike');
      keySyncs = false;
      expect(await svc.passwordRequired(), isTrue);
      keySyncs = null;
      expect(await svc.passwordRequired(), isTrue, reason: 'unknown counts as not syncing');
      svc.dispose();
    });

    test('runs pass whether a password is required', () async {
      debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
      settings = const BackupSettings(enabled: true, target: BackupTarget.drive);
      final svc = build();
      await svc.flush();
      expect(drive().runs.single.passwordRequired, isFalse);
      keySyncs = false;
      await svc.flush(manual: true);
      expect(drive().runs.last.passwordRequired, isTrue);
      svc.dispose();
    });

    test('removing checks the current password and is refused while one is required', () async {
      debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
      final svc = build();
      await svc.removePassword('pw12345678');
      expect(drive().removals, ['pw12345678']);
      keySyncs = false;
      await expectLater(svc.removePassword('pw12345678'), throwsStateError);
      debugDefaultTargetPlatformOverride = TargetPlatform.android;
      keySyncs = true;
      await expectLater(svc.removePassword('pw12345678'), throwsStateError);
      expect(drive().removals, hasLength(1));
      svc.dispose();
    });

    test('a new password is passed on once the backup has it', () async {
      final svc = build();
      await svc.setPassword('pw12345678');
      expect(told, [('pw12345678', 1)]);
      svc.dispose();
    });

    test('removing the password passes nothing on', () async {
      final svc = build();
      await svc.setPassword(null);
      expect(told, isEmpty);
      svc.dispose();
    });

    test('setting a password stores it, then backs up', () async {
      final svc = build();
      await svc.setPassword('pw12345678');
      expect(drive().passwords, ['pw12345678']);
      expect(drive().runs, hasLength(1));
      svc.dispose();
    });
  });

  test('deleteBackup deletes the whole backup and forgets the last success', () async {
    final svc = build();
    await svc.flush();
    await svc.deleteBackup();
    expect(drive().deleteAlls, 1);
    expect(await local.readToken('balsm.backup.last'), isNull);
    expect(status.state.state, SyncState.idle);
    svc.dispose();
  });

  test('backUpSeparately starts a new backup and runs it', () async {
    drive().results.add(BackupOwnedElsewhere('Pixel 9', DateTime(2026)));
    final svc = build();
    await svc.flush();
    await svc.backUpSeparately();
    expect(drive().separates, 1);
    expect(drive().runs, hasLength(2));
    expect(status.state.state, SyncState.synced);
    svc.dispose();
  });

  group('switchTarget', () {
    test('backs up to the new target, then deletes the old copy when asked', () async {
      settings = const BackupSettings(enabled: true, target: BackupTarget.icloud);
      final svc = build();
      expect((await svc.switchTarget(BackupTarget.drive, deleteOld: true)).switched, isTrue);
      expect(drive().runs, hasLength(1));
      expect(engines[BackupTarget.icloud]!.storedDeletes, 1);
      expect(engines[BackupTarget.icloud]!.deleteAlls, 0);
      svc.dispose();
    });

    test('paused: neither backs up nor deletes the old copy', () async {
      settings = const BackupSettings(enabled: true, target: BackupTarget.icloud);
      final svc = build();
      await svc.pauseAutomatic();
      expect((await svc.switchTarget(BackupTarget.drive, deleteOld: true)).switched, isFalse);
      expect(drive().runs, isEmpty);
      expect(engines[BackupTarget.icloud]!.storedDeletes, 0);
      svc.dispose();
    });

    test('keeps the old copy when the new backup did not complete', () async {
      settings = const BackupSettings(enabled: true, target: BackupTarget.icloud);
      drive().results.add(const BackupNeedsPassword());
      final svc = build();
      expect((await svc.switchTarget(BackupTarget.drive, deleteOld: true)).switched, isFalse);
      expect(engines[BackupTarget.icloud]!.storedDeletes, 0);
      expect(status.state.state, SyncState.needsPassword);
      svc.dispose();
    });

    test('disabled: nothing happens', () async {
      settings = const BackupSettings(enabled: false, target: BackupTarget.icloud);
      final svc = build();
      expect((await svc.switchTarget(BackupTarget.drive, deleteOld: true)).switched, isFalse);
      expect(drive().runs, isEmpty);
      expect(engines[BackupTarget.icloud]!.storedDeletes, 0);
      svc.dispose();
    });

    test('an owed erasure: purged from the new copy, the old copy deleted even when kept by choice', () async {
      settings = const BackupSettings(enabled: true, target: BackupTarget.icloud);
      await local.writeToken('balsm.backup.pending_purge', '{"accounts":["u1"]}');
      final svc = build();
      final r = await svc.switchTarget(BackupTarget.drive, deleteOld: false);
      expect((r.switched, r.oldDeleted, r.oldDeletedForErasure), (true, true, true));
      expect(drive().runs.single.purge, {'u1'});
      expect(engines[BackupTarget.icloud]!.storedDeletes, 1);
      expect(await local.readToken('balsm.backup.pending_purge'), contains('u1'));
      svc.dispose();
    });

    test('no erasure owed and the old copy kept by choice: it stays', () async {
      settings = const BackupSettings(enabled: true, target: BackupTarget.icloud);
      final svc = build();
      final r = await svc.switchTarget(BackupTarget.drive, deleteOld: false);
      expect((r.switched, r.oldDeleted, r.oldDeletedForErasure), (true, false, false));
      expect(engines[BackupTarget.icloud]!.storedDeletes, 0);
      svc.dispose();
    });

    test('the old copy cannot be deleted: no switch, and the erasure stays owed', () async {
      settings = const BackupSettings(enabled: true, target: BackupTarget.icloud);
      await local.writeToken('balsm.backup.pending_purge', '{"accounts":["u1"]}');
      engines[BackupTarget.icloud] = _ThrowingStoredDeleteEngine();
      final svc = build();
      final r = await svc.switchTarget(BackupTarget.drive, deleteOld: true);
      expect(r.switched, isFalse);
      expect(await local.readToken('balsm.backup.pending_purge'), contains('"accounts":["u1"]'));
      expect(status.state.state, SyncState.offline);
      // The old target's next run still purges the account.
      await svc.flush(manual: true);
      expect(engines[BackupTarget.icloud]!.runs.single.purge, {'u1'});
      svc.dispose();
    });

    test("the last account's erasure owed: nothing is written, the backup is deleted", () async {
      settings = const BackupSettings(enabled: true, target: BackupTarget.icloud);
      owners = {'u1'};
      await local.writeToken('balsm.backup.pending_purge', '{"accounts":["u1"]}');
      final svc = build();
      expect((await svc.switchTarget(BackupTarget.drive, deleteOld: true)).switched, isFalse);
      expect(drive().runs, isEmpty);
      expect(engines[BackupTarget.icloud]!.deleteAlls, 1);
      svc.dispose();
    });
  });

  group('an unreadable owed-erasure record', () {
    setUp(() => local.writeToken('balsm.backup.pending_purge', 'not json'));

    test('blocks runs with an error and never deletes the backup; the record is kept', () async {
      final svc = build();
      await svc.flush(manual: true);
      await svc.onAccountDeleted('u2');
      expect(drive().runs, isEmpty);
      expect(drive().deleteAlls, 0);
      expect(status.state.state, SyncState.error);
      expect(status.state.message, 'purge_record');
      expect(analytics.events.last.$2, {'target': 'drive', 'error_class': 'purge_record'});
      expect(await local.readToken('balsm.backup.pending_purge'), 'not json');
      svc.dispose();
    });

    test('deleting the backup clears it', () async {
      final svc = build();
      await svc.deleteBackup();
      await svc.flush(manual: true);
      expect(drive().runs, hasLength(1));
      svc.dispose();
    });
  });

  group('account deletion', () {
    Future<String?> record() => local.readToken('balsm.backup.pending_purge');

    test('returns once recorded: the run is not awaited', () async {
      drive().gate = Completer<void>();
      final svc = build();
      await svc.onAccountDeleted('u1');
      await pumpEventQueue();
      expect(drive().runs.single.purge, {'u1'});
      expect(await record(), contains('u1'));
      drive().gate!.complete();
      await pumpEventQueue();
      svc.dispose();
    });

    test('another account remains: a purge run without the deleted account', () async {
      wifi = false;
      final svc = build();
      await svc.onAccountDeleted('u1');
      await pumpEventQueue();
      expect(drive().runs.single.purge, {'u1'});
      expect(drive().deleteAlls, 0);
      svc.dispose();
    });

    test('purge run succeeded: the next normal run still excludes the account', () async {
      final svc = build();
      await svc.onAccountDeleted('u1');
      await pumpEventQueue();
      await svc.flush(manual: true);
      expect(drive().runs.last.purge, {'u1'});
      svc.dispose();
    });

    test('every account on the phone pending: one cloud delete, then no engine run at all', () async {
      owners = {'u1', 'u2'};
      final svc = build();
      await svc.onAccountDeleted('u1');
      await pumpEventQueue();
      drive().runs.clear();
      await svc.onAccountDeleted('u2');
      await pumpEventQueue();
      await svc.flush(manual: true);
      await svc.flush();
      expect(drive().deleteAlls, 1);
      expect(drive().runs, isEmpty);
      expect(status.state.state, SyncState.paused);
      svc.dispose();
    });

    test('repeating the trigger is harmless', () async {
      final svc = build();
      await svc.onAccountDeleted('u1');
      await svc.onAccountDeleted('u1');
      await pumpEventQueue();
      expect(drive().runs, hasLength(1));
      svc.dispose();
    });

    test('a completed deletion (no data left) drops out, and a new account backs up normally', () async {
      owners = {'u1'};
      final svc = build();
      await svc.onAccountDeleted('u1');
      await pumpEventQueue();
      expect(drive().deleteAlls, 1);
      owners = {'u3'};
      await svc.flush(manual: true);
      expect(drive().runs.single.purge, isEmpty);
      expect(await record(), isNull);
      svc.dispose();
    });

    test('a new account appearing after the whole copy was erased is backed up, the pending one left out', () async {
      owners = {'u1'};
      final svc = build();
      await svc.onAccountDeleted('u1');
      await pumpEventQueue();
      owners = {'u1', 'u3'};
      await svc.flush(manual: true);
      expect(drive().runs.single.purge, {'u1'});
      svc.dispose();
    });

    test('cancelled with another still pending: the cancelled one is included again', () async {
      owners = {'u1', 'u2', 'u3'};
      final svc = build();
      await svc.onAccountDeleted('u1');
      await svc.onAccountDeleted('u2');
      await pumpEventQueue();
      drive().runs.clear();
      await svc.onDeletionCancelled('u1');
      await pumpEventQueue();
      expect(drive().runs.single.purge, {'u2'});
      await svc.onDeletionCancelled('u2');
      await pumpEventQueue();
      expect(drive().runs.last.purge, isEmpty);
      expect(await record(), isNull);
      svc.dispose();
    });

    test('cancelled after the whole copy was erased: backs up again, account included', () async {
      owners = {'u1'};
      final svc = build();
      await svc.onAccountDeleted('u1');
      await pumpEventQueue();
      await svc.onDeletionCancelled('u1');
      await pumpEventQueue();
      expect(drive().runs.single.purge, isEmpty);
      expect(await record(), isNull);
      svc.dispose();
    });

    test('a failed purge is kept and retried by the next run', () async {
      drive().results.add(const SocketException('down'));
      final svc = build();
      await svc.onAccountDeleted('u1');
      await pumpEventQueue();
      online.add(true);
      await pumpEventQueue();
      expect(drive().runs.map((r) => r.purge), [
        {'u1'},
        {'u1'},
      ]);
      svc.dispose();
    });

    test('a failed whole-backup delete is retried by the next run', () async {
      owners = {'u1'};
      final svc = build();
      final failing = _ThrowingDeleteEngine();
      engines[BackupTarget.drive] = failing;
      await svc.onAccountDeleted('u1');
      await pumpEventQueue();
      failing.fail = false;
      await svc.flush(manual: true);
      expect(failing.deleteAlls, 1);
      expect(failing.runs, isEmpty);
      svc.dispose();
    });

    group('backup off', () {
      setUp(() => settings = const BackupSettings(enabled: false, target: BackupTarget.drive));

      test('recorded, but with no cloud copy nothing runs; turning backup on later never uploads the account',
          () async {
        final svc = build();
        await svc.onAccountDeleted('u1');
        await pumpEventQueue();
        expect(drive().runs, isEmpty);
        expect(drive().deleteAlls, 0);
        settings = const BackupSettings(enabled: true, target: BackupTarget.drive);
        await svc.flush(manual: true);
        expect(drive().runs.single.purge, {'u1'});
        svc.dispose();
      });

      test('a kept cloud copy is deleted once: no engine run, no success written', () async {
        hasCopy = true;
        final svc = build();
        await svc.onAccountDeleted('u1');
        await pumpEventQueue();
        await svc.flush(manual: true);
        await svc.flush();
        expect(drive().deleteAlls, 1);
        expect(drive().runs, isEmpty);
        expect(await local.readToken(BackupService.lastSuccessStorageKey), isNull);
        expect(status.state.state, isNot(SyncState.synced));
        svc.dispose();
      });

      test('a failed delete of the kept copy shows an error and is retried', () async {
        hasCopy = true;
        final failing = _ThrowingDeleteEngine();
        engines[BackupTarget.drive] = failing;
        final svc = build();
        await svc.onAccountDeleted('u1');
        await pumpEventQueue();
        expect(status.state.state, SyncState.offline);
        failing.fail = false;
        await svc.flush(manual: true);
        expect(failing.deleteAlls, 1);
        svc.dispose();
      });

      test('erasure owed to a kept copy is retried at launch', () async {
        hasCopy = true;
        await local.writeToken('balsm.backup.pending_purge', '{"accounts":["u1"]}');
        final svc = build();
        await svc.hydrateStatus();
        await pumpEventQueue();
        expect(drive().deleteAlls, 1);
        expect(drive().runs, isEmpty);
        svc.dispose();
      });
    });

    group('ids drop only once their erasure is confirmed', () {
      Future<String?> record() => local.readToken('balsm.backup.pending_purge');

      test('no data left but not yet erased from the cloud: stays pending and is still purged', () async {
        owners = {'u3'};
        await local.writeToken('balsm.backup.pending_purge', '{"accounts":["u1"]}');
        final svc = build();
        await svc.flush(manual: true);
        expect(drive().runs.single.purge, {'u1'});
        // Now confirmed: the next run drops it.
        await svc.flush(manual: true);
        expect(drive().runs.last.purge, isEmpty);
        expect(await record(), isNull);
        svc.dispose();
      });

      test('a purge run whose garbage collection failed is not a confirmed erasure', () async {
        owners = {'u3'};
        await local.writeToken('balsm.backup.pending_purge', '{"accounts":["u1"]}');
        drive().results.add(BackupCompleted(DateTime(2026, 12, 6), 1, 0, collected: false));
        final svc = build();
        await svc.flush(manual: true);
        expect(drive().runs.single.purge, {'u1'});
        expect(await record(), isNot(contains('erased":["u1"')));
        expect(await local.readToken('balsm.backup.dirty'), '1');
        // The next run purges again, collects, and confirms it.
        await svc.flush(manual: true);
        expect(drive().runs.last.purge, {'u1'});
        await svc.flush(manual: true);
        expect(await record(), isNull);
        svc.dispose();
      });

      test('no data seen at all (e.g. database closed for a restore): nothing is dropped, nothing runs', () async {
        owners = {};
        await local.writeToken('balsm.backup.pending_purge', '{"accounts":["u1"],"erased":["u2"]}');
        final svc = build();
        await svc.flush(manual: true);
        expect(drive().runs, isEmpty);
        expect(drive().deleteAlls, 0);
        expect(await record(), contains('u1'));
        svc.dispose();
      });

      test('owners that cannot be read: nothing is dropped, nothing runs', () async {
        await local.writeToken('balsm.backup.pending_purge', '{"accounts":["u1"],"erased":["u1"]}');
        final failing = BackupService(
          bus: bus,
          engineFor: (t) => engines[t]!,
          status: status,
          analytics: analytics,
          settings: () async => settings,
          onWifi: () async => wifi,
          local: local,
          localOwners: () async => throw StateError('db closed'),
        );
        await failing.flush(manual: true);
        expect(drive().runs, isEmpty);
        expect(await record(), contains('u1'));
        failing.dispose();
      });
    });

    test('no account visible and the record only confirmed erased: nothing dropped, no run', () async {
      owners = {};
      const json = '{"accounts":["u1"],"erased":["u1"]}';
      await local.writeToken('balsm.backup.pending_purge', json);
      final svc = build();
      await svc.flush(manual: true);
      expect(drive().runs, isEmpty);
      expect(drive().deleteAlls, 0);
      expect(await local.readToken('balsm.backup.pending_purge'), json);
      svc.dispose();
    });

    test('whole copy erased and no account data left: the record goes, idle, nothing written', () async {
      owners = {};
      await local.writeToken('balsm.backup.dirty', '1');
      await local.writeToken('balsm.backup.pending_purge', '{"accounts":["u1"],"erased":["u1"],"done":true}');
      final svc = build();
      await svc.flush(manual: true);
      expect(drive().runs, isEmpty);
      expect(drive().deleteAlls, 0);
      expect(await local.readToken('balsm.backup.pending_purge'), isNull);
      expect(await local.readToken('balsm.backup.dirty'), isNull);
      expect(status.state.state, SyncState.idle);

      // A relaunch shows idle and owes nothing.
      await local.writeToken('balsm.backup.dirty', '1');
      await local.writeToken('balsm.backup.pending_purge', '{"accounts":["u1"],"erased":["u1"],"done":true}');
      await svc.hydrateStatus();
      await pumpEventQueue();
      expect(drive().runs, isEmpty);
      expect(status.state.state, SyncState.idle);

      // A new account's data later backs up normally.
      owners = {'u9'};
      await svc.flush(manual: true);
      expect(drive().runs.single.purge, isEmpty);
      svc.dispose();
    });

    test('unknown accounts: the run stays owed and the status says unavailable, not synced', () async {
      owners = {};
      await local.writeToken('balsm.backup.pending_purge', '{"accounts":["u1"]}');
      final svc = build();
      await svc.flush(manual: true);
      expect(await local.readToken('balsm.backup.dirty'), '1');
      expect((status.state.state, status.state.message), (SyncState.offline, 'unavailable'));
      // The next online event retries; once the accounts are visible it runs.
      owners = {'u1', 'u2'};
      online.add(true);
      await pumpEventQueue();
      expect(drive().runs.single.purge, {'u1'});
      svc.dispose();
    });

    test('switching target while the accounts are unknown does not switch and shows why', () async {
      owners = {};
      await local.writeToken('balsm.backup.pending_purge', '{"accounts":["u1"]}');
      settings = const BackupSettings(enabled: true, target: BackupTarget.icloud);
      final svc = build();
      expect((await svc.switchTarget(BackupTarget.drive, deleteOld: true)).switched, isFalse);
      expect(drive().runs, isEmpty);
      expect(engines[BackupTarget.icloud]!.storedDeletes, 0);
      expect((status.state.state, status.state.message), (SyncState.offline, 'unavailable'));
      svc.dispose();
    });

    test('a failure in the online-event retry becomes an error status, not an uncaught error', () async {
      final broken = _BrokenStorage();
      final svc = BackupService(
        bus: bus,
        engineFor: (t) => engines[t]!,
        status: status,
        analytics: analytics,
        settings: () async => settings,
        onWifi: () async => wifi,
        local: broken,
        localOwners: () async => owners,
        onlineStream: online.stream,
      );
      await broken.writeToken('balsm.backup.dirty', '1');
      broken.failReads = true;
      online.add(true);
      await pumpEventQueue();
      expect(status.state.state, SyncState.error);
      svc.dispose();
    });

    test('a failure in the background run becomes an error status, not an uncaught error', () async {
      final broken = _BrokenStorage();
      final svc = BackupService(
        bus: bus,
        engineFor: (t) => engines[t]!,
        status: status,
        analytics: analytics,
        settings: () async => settings,
        onWifi: () async => wifi,
        local: broken,
        localOwners: () async => owners,
      );
      await svc.onAccountDeleted('u1');
      broken.failReads = true;
      await svc.onDeletionCancelled('u1');
      await pumpEventQueue();
      expect(status.state.state, SyncState.error);
      expect(status.state.message, 'platform');
      svc.dispose();
    });
  });

  group('storage figures', () {
    test("lastBackupBytes is the current target's stored backup size", () async {
      final svc = build();
      expect(await svc.lastBackupBytes(), 4096);
      svc.dispose();
    });

    test('lastBackupBytes uses the size of the last completed run without downloading the manifest', () async {
      final svc = build();
      await svc.flush(manual: true);
      expect(await svc.lastBackupBytes(), 5 << 20);
      expect(drive().storedReads, 0);
      svc.dispose();
    });

    test('with no size cached the manifest is read once, then remembered', () async {
      final svc = build();
      expect(await svc.lastBackupBytes(), 4096);
      expect(await svc.lastBackupBytes(), 4096);
      expect(drive().storedReads, 1);
      svc.dispose();
    });

    test("another target's cached size is not used, and deleting the backup forgets it", () async {
      final svc = build();
      await svc.flush(manual: true);
      settings = const BackupSettings(enabled: true, target: BackupTarget.icloud);
      engines[BackupTarget.icloud]!.stored = 77;
      expect(await svc.lastBackupBytes(), 77);

      settings = const BackupSettings(enabled: true, target: BackupTarget.drive);
      await svc.deleteBackup();
      drive().stored = null;
      expect(await svc.lastBackupBytes(), isNull);
      svc.dispose();
    });

    test('lastBackupBytes is null with no backup, or when the engine throws', () async {
      drive().stored = null;
      final svc = build();
      expect(await svc.lastBackupBytes(), isNull);
      drive().storedThrows = true;
      expect(await svc.lastBackupBytes(), isNull);
      svc.dispose();
    });

    test("Drive's account is named", () async {
      expect(await build().accountEmail(BackupTarget.drive), 'someone@example.com');
    });

    test("iCloud's is not: Apple does not say", () async {
      expect(await build().accountEmail(BackupTarget.icloud), isNull);
    });

    test('a Drive that cannot be asked names nobody', () async {
      quotaFails = true;
      expect(await build().accountEmail(BackupTarget.drive), isNull);
    });

    test("quota is Drive's; null on iCloud, and null when Drive fails", () async {
      final svc = build();
      expect((await svc.quota())!.limitBytes, 1000);
      quotaFails = true;
      expect(await svc.quota(), isNull);
      quotaFails = false;
      settings = const BackupSettings(enabled: true, target: BackupTarget.icloud);
      expect(await svc.quota(), isNull);
      svc.dispose();
    });
  });

  test('hydrateStatus while disabled: idle, and an owed run is not attempted', () async {
    await local.writeToken('balsm.backup.dirty', '1');
    settings = const BackupSettings(enabled: false, target: BackupTarget.drive);
    final svc = build();
    await svc.hydrateStatus();
    await pumpEventQueue();
    expect(status.state.state, SyncState.idle);
    expect(drive().runs, isEmpty);
    svc.dispose();
  });

  test('hydrateStatus retries a run the last session owed', () async {
    await local.writeToken('balsm.backup.dirty', '1');
    final svc = build();
    await svc.hydrateStatus();
    await pumpEventQueue();
    expect(drive().runs, hasLength(1));
    svc.dispose();
  });

  test('hydrateStatus restores the last success, and paused wins', () async {
    final svc = build();
    await svc.flush();
    final fresh = SyncStatusNotifier();
    final again = BackupService(
      bus: bus,
      engineFor: (t) => engines[t]!,
      status: fresh,
      analytics: analytics,
      settings: () async => settings,
      onWifi: () async => wifi,
      local: local,
      localOwners: () async => owners,
    );
    await again.hydrateStatus();
    expect(fresh.state.state, SyncState.synced);
    expect(fresh.state.lastSyncedAt, DateTime(2026, 12, 6));
    await again.pauseAutomatic();
    await again.hydrateStatus();
    expect(fresh.state.state, SyncState.paused);
    svc.dispose();
    again.dispose();
  });

  group('every copy this phone wrote or kept', () {
    _FakeEngine icloud() => engines[BackupTarget.icloud]!;
    BackupCompleted done(String id) => BackupCompleted(DateTime(2026, 12, 6), 1, 0, backupId: id);
    Future<String?> copies() => local.readToken('balsm.backup.copies');

    setUp(() {
      drive().id = 'X';
      icloud().id = 'X';
      drive().results.add(done('X'));
    });

    /// Backed up to Drive, then moved to iCloud keeping the Drive copy.
    Future<BackupService> movedKeepingOld() async {
      final svc = build();
      await svc.flush(manual: true);
      icloud().results.add(done('X'));
      expect((await svc.switchTarget(BackupTarget.icloud, deleteOld: false)).switched, isTrue);
      settings = const BackupSettings(enabled: true, target: BackupTarget.icloud);
      return svc;
    }

    test('a kept old copy is deleted with the backup (its key stays: same backup)', () async {
      final svc = await movedKeepingOld();
      expect(await copies(), allOf(contains('drive'), contains('icloud')));

      await svc.deleteBackup();

      expect(icloud().deleteAlls, 1);
      expect(drive().copyDeletes, [(id: 'X', forgetKey: false)]);
      expect(await copies(), isNull);
      svc.dispose();
    });

    test('an account deletion deletes the kept old copy whole', () async {
      final svc = await movedKeepingOld();
      icloud().results.add(done('X'));

      await svc.onAccountDeleted('u2');
      await pumpEventQueue();

      expect(icloud().runs.last.purge, {'u2'});
      expect(drive().copyDeletes, [(id: 'X', forgetKey: false)]);
      expect(await copies(), isNot(contains('drive')));
      svc.dispose();
    });

    test('a failed delete of the kept copy leaves the erasure owed and the copy tracked', () async {
      final svc = await movedKeepingOld();
      drive().copyDeleteError = const SocketException('down');
      icloud().results.add(done('X'));

      await svc.onAccountDeleted('u2');
      await pumpEventQueue();

      expect(status.current.state, SyncState.offline);
      expect(await copies(), contains('drive'));
      expect(await local.readToken('balsm.backup.dirty'), '1');

      drive().copyDeleteError = null;
      icloud().results.add(done('X'));
      await svc.flush(manual: true);
      expect(drive().copyDeletes, [(id: 'X', forgetKey: false)]);
      expect(await copies(), isNot(contains('drive')));
      svc.dispose();
    });

    test('a backup restored from another cloud is erased with the backup, key included', () async {
      final svc = build();
      await svc.flush(manual: true);
      await svc.onRestored(BackupTarget.icloud, 'R');

      await svc.deleteBackup();

      expect(drive().deleteAlls, 1);
      expect(icloud().copyDeletes, [(id: 'R', forgetKey: true)]);
      expect(await copies(), isNull);
      svc.dispose();
    });

    test('the whole-copy erasure (last account deleted) reaches every copy', () async {
      final svc = await movedKeepingOld();
      owners = {'u1'};

      await svc.onAccountDeleted('u1');
      await pumpEventQueue();

      expect(icloud().deleteAlls, 1);
      expect(drive().copyDeletes, [(id: 'X', forgetKey: false)]);
      expect(await copies(), isNull);
      svc.dispose();
    });

    test("backing up separately drops the other phone's backup from this phone's copies", () async {
      final svc = build();
      await svc.flush(manual: true);
      drive().results.add(done('X-new'));

      await svc.backUpSeparately();

      final record = await copies();
      expect(record, contains('X-new'));
      expect(record, isNot(contains('"X"')));
      svc.dispose();
    });
  });

  group('a restore not settled yet', () {
    late bool pending;

    BackupService withRestore() => BackupService(
          bus: bus,
          engineFor: (t) => engines[t]!,
          status: status,
          analytics: analytics,
          settings: () async => settings,
          onWifi: () async => wifi,
          local: local,
          localOwners: () async => owners,
          hasCloudCopy: () async => hasCopy,
          restorePending: () async => pending,
        );

    setUp(() => pending = true);

    test('no run, manual or not, until it is; the run stays owed', () async {
      final svc = withRestore();
      await svc.flush();
      await svc.flush(manual: true);
      expect(drive().runs, isEmpty);
      expect(await local.readToken('balsm.backup.dirty'), '1');

      pending = false;
      await svc.flush(manual: true);
      expect(drive().runs, hasLength(1));
      svc.dispose();
    });

    test('nothing is erased either while it is pending', () async {
      settings = const BackupSettings(enabled: false, target: BackupTarget.drive);
      hasCopy = true;
      owners = {'u1'};
      final svc = withRestore();
      await svc.onAccountDeleted('u1');
      await pumpEventQueue();
      expect(drive().deleteAlls, 0);
      svc.dispose();
    });

    test('switching target waits too', () async {
      final svc = withRestore();
      final r = await svc.switchTarget(BackupTarget.icloud, deleteOld: true);
      expect(r.switched, isFalse);
      expect(engines[BackupTarget.icloud]!.runs, isEmpty);
      expect(drive().storedDeletes, 0);
      svc.dispose();
    });
  });

  group('connect (Google Drive authorization)', () {
    BackupService withConnector(Future<bool> Function() connectDrive) => BackupService(
          bus: bus,
          engineFor: (t) => engines[t]!,
          status: status,
          analytics: analytics,
          settings: () async => settings,
          onWifi: () async => wifi,
          local: local,
          localOwners: () async => owners,
          connectDrive: connectDrive,
        );

    test('Drive asks once through the connector; iCloud needs nothing', () async {
      var asked = 0;
      final svc = withConnector(() async {
        asked++;
        return true;
      });
      expect(await svc.connect(BackupTarget.icloud), isTrue);
      expect(asked, 0);
      expect(await svc.connect(BackupTarget.drive), isTrue);
      expect(asked, 1);
      svc.dispose();
    });

    test('a cancelled or failing prompt is false, never thrown', () async {
      expect(await withConnector(() async => false).connect(BackupTarget.drive), isFalse);
      expect(
        await withConnector(() async => throw PlatformException(code: 'canceled')).connect(BackupTarget.drive),
        isFalse,
      );
    });

    test('a run Drive refuses (no permission) asks to connect Google Drive', () async {
      drive().results.add(const BackupUnavailableException('No Google Drive session'));
      final svc = build();
      await svc.flush(manual: true);
      expect(status.current.state, SyncState.error);
      expect(BackupService.needsDriveConnect(status.current, BackupTarget.drive), isTrue);
      expect(BackupService.needsDriveConnect(status.current, BackupTarget.icloud), isFalse);
      expect(BackupService.needsDriveConnect(const SyncStatus(state: SyncState.offline), BackupTarget.drive), isFalse);
      svc.dispose();
    });
  });

  group('connect (iCloud account)', () {
    BackupService withStatus(Future<String> Function() accountStatus) => BackupService(
          bus: bus,
          engineFor: (t) => engines[t]!,
          status: status,
          analytics: analytics,
          settings: () async => settings,
          onWifi: () async => wifi,
          local: local,
          localOwners: () async => owners,
          icloudAccountStatus: accountStatus,
        );

    for (final (answer, connected) in [
      ('available', true),
      ('noAccount', false),
      ('restricted', false),
      // Not a sign-out: the run reports what it meets.
      ('temporarilyUnavailable', true),
    ]) {
      test('$answer: connected is $connected', () async {
        final svc = withStatus(() async => answer);
        expect(await svc.connect(BackupTarget.icloud), connected);
        svc.dispose();
      });
    }

    test('a status that cannot be read is not a sign-out, and never throws', () async {
      final svc = withStatus(() async => throw PlatformException(code: 'network'));
      expect(await svc.connect(BackupTarget.icloud), isTrue);
      svc.dispose();
    });

    test('asks iCloud nothing for Google Drive', () async {
      var asked = 0;
      final svc = withStatus(() async {
        asked++;
        return 'noAccount';
      });
      expect(await svc.connect(BackupTarget.drive), isTrue);
      expect(asked, 0);
      svc.dispose();
    });

    test('a run that meets no iCloud account reads as signed out', () async {
      settings = const BackupSettings(enabled: true, target: BackupTarget.icloud);
      engines[BackupTarget.icloud]!.results.add(const BackupUnavailableException('No iCloud account'));
      final svc = build();
      await svc.flush(manual: true);
      expect(BackupService.signedOut(status.current), isTrue);
      svc.dispose();
    });

    test('a run iCloud gives no answer to says so, and is still owed', () async {
      settings = const BackupSettings(enabled: true, target: BackupTarget.icloud);
      engines[BackupTarget.icloud]!.results.add(const BackupNotAnsweringException());
      final svc = build();
      await svc.flush(manual: true);
      final isOwed = await local.readToken('balsm.backup.dirty') == '1';
      expect((BackupService.notAnswering(status.current), isOwed), (true, true));
      svc.dispose();
    });

    test('offline is not signed out', () {
      expect(
        BackupService.signedOut(const SyncStatus(state: SyncState.offline, message: 'unavailable')),
        isFalse,
      );
    });
  });

  group('automatic backup frequency', () {
    Future<void> lastBackupDaysAgo(int days) =>
        local.writeToken(BackupService.lastSuccessStorageKey, clock.subtract(Duration(days: days)).toIso8601String());

    test('manual only: no automatic run at all, Back up now still runs', () async {
      settings = const BackupSettings(enabled: true, target: BackupTarget.drive, frequency: BackupFrequency.manual);
      final svc = build();
      await svc.flush();
      expect(drive().runs, isEmpty);
      expect(await local.readToken('balsm.backup.dirty'), isNull, reason: 'nothing owed');
      await svc.flush(manual: true);
      expect(drive().runs, hasLength(1));
      svc.dispose();
    });

    test('weekly: an automatic run waits until the last backup is a week old', () async {
      settings = const BackupSettings(enabled: true, target: BackupTarget.drive, frequency: BackupFrequency.weekly);
      final svc = build();
      await lastBackupDaysAgo(3);
      await svc.flush();
      expect(drive().runs, isEmpty);
      await lastBackupDaysAgo(7);
      await svc.flush();
      expect(drive().runs, hasLength(1));
      svc.dispose();
    });

    test('monthly: 30 days; daily: as soon as owed', () async {
      settings = const BackupSettings(enabled: true, target: BackupTarget.drive, frequency: BackupFrequency.monthly);
      var svc = build();
      await lastBackupDaysAgo(20);
      await svc.flush();
      expect(drive().runs, isEmpty);
      svc.dispose();
      settings = const BackupSettings(enabled: true, target: BackupTarget.drive);
      svc = build();
      await svc.flush();
      expect(drive().runs, hasLength(1));
      svc.dispose();
    });

    test('an erasure still owed runs on an automatic trigger whatever the frequency', () async {
      settings = const BackupSettings(enabled: true, target: BackupTarget.drive, frequency: BackupFrequency.manual);
      final svc = build();
      drive().results.add(const SocketException('down'));
      await svc.onAccountDeleted('u2');
      await pumpEventQueue();
      expect(drive().runs, hasLength(1));
      await svc.flush();
      expect(drive().runs, hasLength(2), reason: 'not gated: the erasure is owed');
      expect(drive().runs.last.purge, {'u2'});
      expect(drive().keptHistory.last, isFalse, reason: 'erasure not yet confirmed: no history');
      // Confirmed now: automatic triggers are gated again, and a run keeps
      // history while still leaving the account out.
      await svc.flush();
      expect(drive().runs, hasLength(2));
      await svc.flush(manual: true);
      expect(drive().runs.last.purge, {'u2'});
      expect(drive().keptHistory.last, isTrue);
      svc.dispose();
    });

    test('owed erasure runs whatever the frequency', () async {
      settings = const BackupSettings(enabled: true, target: BackupTarget.drive, frequency: BackupFrequency.manual);
      final svc = build();
      await svc.onAccountDeleted('u2');
      await pumpEventQueue();
      expect(drive().runs.single.purge, {'u2'});
      svc.dispose();
    });
  });

  group('saveBeforeReplace', () {
    test('backs up now, marked as the copy saved before the restore', () async {
      wifi = false;
      final svc = build();
      expect(await svc.saveBeforeReplace(keep: 4), isTrue);
      expect(drive().beforeRestoreRuns, 1);
      expect(drive().kept, 4);
      expect(status.current.state, SyncState.synced);
      svc.dispose();
    });

    test('nothing saved while backup is off or paused, or when the run fails', () async {
      settings = const BackupSettings(enabled: false, target: BackupTarget.drive);
      var svc = build();
      expect(await svc.saveBeforeReplace(), isFalse);
      svc.dispose();
      settings = const BackupSettings(enabled: true, target: BackupTarget.drive);
      svc = build();
      await local.writeToken(BackupEngine.pausedStorageKey, '1');
      expect(await svc.saveBeforeReplace(), isFalse);
      await local.deleteToken(BackupEngine.pausedStorageKey);
      drive().results.add(const SocketException('down'));
      expect(await svc.saveBeforeReplace(), isFalse);
      expect(drive().beforeRestoreRuns, 1);
      svc.dispose();
    });

    test('owed erasure still applies to the saved copy', () async {
      final svc = build();
      await svc.onAccountDeleted('u2');
      await pumpEventQueue();
      expect(await svc.saveBeforeReplace(), isTrue);
      expect(drive().runs.last.purge, {'u2'});
      svc.dispose();
    });
  });

  group('health check', () {
    test('records a restorable check with its date, and a problem', () async {
      final svc = build();
      expect(await svc.lastHealthCheck(), isNull);
      final ok = await svc.checkHealth();
      expect(ok?.restorable, isTrue);
      expect((await svc.lastHealthCheck())?.at, clock);
      drive().health = BackupHealth.problem;
      expect((await svc.checkHealth())?.restorable, isFalse);
      expect((await svc.lastHealthCheck())?.restorable, isFalse);
      expect(analytics.events.last.$1, 'backup_health_checked');
      expect(analytics.events.last.$2, {'target': 'drive', 'restorable': false});
      svc.dispose();
    });

    test('a check that could not be made throws and records nothing', () async {
      final svc = build();
      drive().verifyError = const SocketException('down');
      await expectLater(svc.checkHealth(), throwsA(isA<SocketException>()));
      expect(await svc.lastHealthCheck(), isNull);
      svc.dispose();
    });

    test('weekly: only with a backup made, a week after the last check, on Wi-Fi', () async {
      final svc = build();
      await svc.checkHealthIfDue();
      expect(drive().verifies, 0, reason: 'no backup made yet');
      await local.writeToken(BackupService.lastSuccessStorageKey, clock.toIso8601String());
      await svc.checkHealthIfDue();
      expect(drive().verifies, 1);
      clock = clock.add(const Duration(days: 3));
      await svc.checkHealthIfDue();
      expect(drive().verifies, 1);
      clock = clock.add(const Duration(days: 4));
      wifi = false;
      await svc.checkHealthIfDue();
      expect(drive().verifies, 1);
      wifi = true;
      drive().verifyError = const SocketException('down');
      await svc.checkHealthIfDue();
      expect(drive().verifies, 2);
      svc.dispose();
    });

    test('deleting the backup forgets the last check', () async {
      final svc = build();
      await svc.checkHealth();
      await svc.deleteBackup();
      expect(await svc.lastHealthCheck(), isNull);
      svc.dispose();
    });
  });

  group('recovery key', () {
    test('saved but the cloud could not take it yet: a backup puts it in', () async {
      drive().recoveryApplied = false;
      final svc = build();
      final made = await svc.makeRecoveryKey();
      expect(made.key.value, hasLength(24));
      await pumpEventQueue();
      expect(drive().runs, isEmpty, reason: 'a key not yet saved changes nothing');
      expect(await svc.markRecoveryKeySaved(), DateTime.utc(2026, 12, 8));
      await pumpEventQueue();
      expect(drive().runs, hasLength(1));
      svc.dispose();
    });

    test('applied at once: no extra backup', () async {
      final svc = build();
      await svc.makeRecoveryKey();
      await svc.markRecoveryKeySaved();
      await svc.revokeRecoveryKey();
      await pumpEventQueue();
      expect(drive().runs, isEmpty);
      expect(drive().recoveryRevokes, 1);
      svc.dispose();
    });

    test('whether the key syncs: null when it cannot be told', () async {
      final svc = build();
      expect(await svc.keySyncs(), isTrue);
      keySyncs = null;
      expect(await svc.keySyncs(), isNull);
      svc.dispose();
    });
  });
}

class _BrokenStorage extends FakeSecureStorage {
  bool failReads = false;
  int reads = 0;

  /// Fails the reads of the background run (the flush after the record
  /// write), not the record write itself.
  @override
  Future<String?> readToken(String key) async {
    if (failReads && ++reads > 2) throw PlatformException(code: 'keychain');
    return super.readToken(key);
  }
}

class _ThrowingStoredDeleteEngine extends _FakeEngine {
  @override
  Future<bool> deleteStoredBackup({bool evenIfTakenOver = false}) async => throw const SocketException('down');
}

class _ThrowingDeleteEngine extends _FakeEngine {
  bool fail = true;
  @override
  Future<bool> deleteAll({bool evenIfTakenOver = false}) async {
    if (fail) throw const SocketException('down');
    deleteAlls++;
    return true;
  }
}

class _FlushRequested extends AppEvent {
  @override
  String get eventName => 'backup_flush_requested';
  @override
  Map<String, dynamic> toJson() => {};
}
