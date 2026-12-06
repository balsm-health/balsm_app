import 'dart:async';
import 'dart:convert';
import 'dart:io' show FileSystemException, SocketException;

import 'package:flutter/foundation.dart' show TargetPlatform, defaultTargetPlatform;
import 'package:flutter/services.dart' show PlatformException;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/legacy.dart';
import 'package:http/http.dart' as http;

import '../event_bus/event_bus.dart';
import '../secure_storage/secure_storage_wrapper.dart';
import '../telemetry/analytics_logger.dart';
import 'engine/backup_engine.dart';
import 'engine/restore_engine.dart';
import 'store/backup_store.dart';
import 'sync_status.dart';

/// Where the encrypted backup lives. [name] is the stored id.
enum BackupTarget { icloud, drive }

/// The user's backup choices, read before every run.
class BackupSettings {
  const BackupSettings({required this.enabled, required this.target, this.cellular = false});

  final bool enabled;
  final BackupTarget target;

  /// Automatic runs may use mobile data (otherwise Wi-Fi only).
  final bool cellular;
}

/// File upload progress of the run in flight.
class BackupProgress {
  const BackupProgress(this.filesDone, this.filesTotal);

  final int filesDone;
  final int filesTotal;
}

/// Non-null while a backup run is in flight.
final backupProgressProvider = StateProvider<BackupProgress?>((_) => null);

/// Runs backups in the app: decides when a run may go (enabled, paused,
/// Wi-Fi), never runs two at once, maps each [BackupRunResult] to a
/// [SyncState] and reports `backup_completed` / `backup_failed`.
///
/// Triggers: `backup_flush_requested` on the bus (`BackupDebouncer`), the
/// daily background task, the device coming back online while a run is owed
/// (dirty), and the user. A trigger during a run marks a re-run, done once
/// after it. Quota-full is not retried until the next trigger.
///
/// Telemetry carries only the target, duration and coarse buckets, never file
/// names, ids or counts of medical items.
class BackupService {
  BackupService({
    required EventBus bus,
    required BackupEngine Function(BackupTarget) engineFor,
    required SyncStatusNotifier status,
    required AnalyticsLogger analytics,
    required Future<BackupSettings> Function() settings,
    required Future<bool> Function() onWifi,
    required SecureStorageWrapper local,
    Stream<bool>? onlineStream,
    void Function(BackupProgress? progress)? onProgress,
  })  : _engineFor = engineFor,
        _status = status,
        _analytics = analytics,
        _settings = settings,
        _onWifi = onWifi,
        _local = local,
        _onProgress = onProgress {
    _flushSub = bus.events.where((e) => e.eventName == 'backup_flush_requested').listen((_) => unawaited(flush()));
    _onlineSub = onlineStream?.listen((online) {
      if (online) unawaited(_retryIfDirty());
    });
  }

  static const _kDirty = 'balsm.backup.dirty';

  /// ISO-8601 time of the last successful backup.
  static const lastSuccessStorageKey = 'balsm.backup.last';
  static const _kPaused = 'balsm.backup.paused';

  /// JSON `{"all": bool, "accounts": [id, ...]}`: account erasure still owed
  /// to the backup (see [onAccountDeleted]).
  static const _kPendingPurge = 'balsm.backup.pending_purge';

  final BackupEngine Function(BackupTarget) _engineFor;
  final SyncStatusNotifier _status;
  final AnalyticsLogger _analytics;
  final Future<BackupSettings> Function() _settings;
  final Future<bool> Function() _onWifi;
  final SecureStorageWrapper _local;
  final void Function(BackupProgress?)? _onProgress;

  StreamSubscription<void>? _flushSub;
  StreamSubscription<void>? _onlineSub;

  /// Every engine operation goes through here, so none overlap.
  Future<void> _tail = Future.value();

  Future<void>? _flushing;
  bool _rerun = false;
  bool _rerunManual = false;

  /// A password protects the key unless the platform keychain syncs it
  /// (iPhone + iCloud).
  bool passwordRequiredFor(BackupTarget t) =>
      defaultTargetPlatform == TargetPlatform.android || t == BackupTarget.drive;

  /// Backs up now if allowed. [manual] runs ignore the Wi-Fi rule; nothing
  /// runs while disabled or paused.
  Future<void> flush({bool manual = false}) {
    final running = _flushing;
    if (running != null) {
      _rerun = true;
      _rerunManual = _rerunManual || manual;
      return running;
    }
    final run = _flushChain(manual).whenComplete(() => _flushing = null);
    _flushing = run;
    return run;
  }

  Future<void> _flushChain(bool manual) async {
    await _serial(() => _flushOnce(manual));
    if (!_rerun) return;
    final again = _rerunManual;
    _rerun = false;
    _rerunManual = false;
    return _flushChain(again);
  }

  Future<void> _flushOnce(bool manual) async {
    final s = await _settings();
    if (!s.enabled) return;
    final purge = await _pendingPurge();
    // Erasure of the last account is owed: delete, never write a new copy.
    if (purge.all) return _deleteWholeBackup(s.target);
    if (await isPaused()) {
      _status.set(SyncState.paused);
      return;
    }
    if (!manual && !s.cellular && !await _onWifi()) {
      // Owed: the next online event (e.g. joining Wi-Fi) retries.
      await _local.writeToken(_kDirty, '1');
      return;
    }
    await _run(s.target, purge: purge.accounts);
  }

  /// One engine run against [target]; returns whether it completed.
  Future<bool> _run(BackupTarget target, {Set<String> purge = const {}}) async {
    final before = _status.current;
    _status.set(SyncState.syncing);
    _onProgress?.call(const BackupProgress(0, 0));
    final watch = Stopwatch()..start();
    try {
      final result = await _engineFor(target).run(passwordRequired: passwordRequiredFor(target), purgeAccounts: purge);
      switch (result) {
        case BackupCompleted(:final at, :final totalBytes, :final filesUploaded):
          await _local.writeToken(lastSuccessStorageKey, at.toIso8601String());
          await _local.deleteToken(_kDirty);
          if (purge.isNotEmpty) await _clearPurged(purge);
          _status.set(SyncState.synced, lastSyncedAt: at);
          _analytics.logEvent(
            'backup_completed',
            props: {
              'target': target.name,
              'duration_ms': watch.elapsedMilliseconds,
              'size_bucket': backupSizeBucket(totalBytes),
              'files_bucket': backupFilesBucket(filesUploaded),
            },
            key: true,
          );
          return true;
        case BackupOwnedElsewhere(:final deviceModel):
          await _local.deleteToken(_kDirty);
          _status.set(SyncState.ownedElsewhere, message: deviceModel);
        case BackupNeedsPassword():
          await _local.deleteToken(_kDirty);
          _status.set(SyncState.needsPassword);
        case BackupInsufficientSpace(:final neededBytes):
          await _local.deleteToken(_kDirty);
          _status.set(SyncState.lowSpace, message: '$neededBytes');
        case BackupBusy():
          // Another isolate (e.g. the daily background task) is backing up:
          // skipped, as if never triggered. Dirty stays as it was.
          _status.current = before;
      }
      return false;
    } on BackupStoreQuotaException {
      // Not retried on reconnect: only the user freeing space fixes it.
      await _local.deleteToken(_kDirty);
      _status.set(SyncState.quotaFull);
      _logFailed(target, 'quota');
      return false;
    } on Object catch (e) {
      await _local.writeToken(_kDirty, '1');
      final errorClass = _errorClass(e);
      _status.set(errorClass == 'network' ? SyncState.offline : SyncState.error, message: e.toString());
      _logFailed(target, errorClass);
      return false;
    } finally {
      _onProgress?.call(null);
    }
  }

  void _logFailed(BackupTarget target, String errorClass) => _analytics.logEvent(
        'backup_failed',
        props: {'target': target.name, 'error_class': errorClass},
        key: true,
      );

  static String _errorClass(Object e) => switch (e) {
        BackupUnavailableException() => 'unavailable',
        SocketException() || TimeoutException() || http.ClientException() => 'network',
        FileSystemException() => 'filesystem',
        PlatformException() => 'platform',
        _ => 'other',
      };

  Future<void> _retryIfDirty() async {
    if (await _local.readToken(_kDirty) == '1') await flush();
  }

  /// Restores the last-known status on startup (e.g. "Synced · 2 h ago"),
  /// then retries a run the last session still owed. Disabled: idle.
  Future<void> hydrateStatus() async {
    final last = await _local.readToken(lastSuccessStorageKey);
    final ts = last == null ? null : DateTime.tryParse(last);
    if (!(await _settings()).enabled) return _status.set(SyncState.idle, lastSyncedAt: ts);
    final dirty = await _local.readToken(_kDirty) == '1';
    final state = await isPaused()
        ? SyncState.paused
        : dirty
            ? SyncState.offline
            : ts != null
                ? SyncState.synced
                : SyncState.idle;
    _status.set(state, lastSyncedAt: ts);
    if (dirty) unawaited(flush());
  }

  /// GDPR erasure of [userId]'s data from the backup. The last account on
  /// the phone deletes the whole backup; otherwise a purge run writes a
  /// generation without that account and keeps no older one. Owed erasure is
  /// remembered and retried by later runs until it succeeds.
  Future<void> onAccountDeleted(String userId, {required bool lastAccount}) async {
    final s = await _settings();
    if (!s.enabled) return;
    final owed = await _pendingPurge();
    await _savePendingPurge(all: owed.all || lastAccount, accounts: {...owed.accounts, userId});
    await _local.writeToken(_kDirty, '1');
    await flush(manual: true);
  }

  Future<void> _deleteWholeBackup(BackupTarget target) async {
    try {
      await _engineFor(target).deleteAll();
      await _local.deleteToken(_kPendingPurge);
      await _forgetLastSuccess();
      _status.set(SyncState.idle);
    } on Object catch (e) {
      await _local.writeToken(_kDirty, '1');
      final errorClass = _errorClass(e);
      _status.set(errorClass == 'network' ? SyncState.offline : SyncState.error, message: e.toString());
    }
  }

  /// Wraps the backup key with [password] (null removes it), then backs up so
  /// a run that needed a password goes through.
  Future<void> setPassword(String? password) async {
    final target = (await _settings()).target;
    await _serial(() => _engineFor(target).setPassword(password));
    if (password != null) await flush(manual: true);
  }

  /// Deletes the whole backup from the current target.
  Future<void> deleteBackup() async {
    final target = (await _settings()).target;
    await _serial(() => _engineFor(target).deleteAll());
    await _forgetLastSuccess();
    _status.set(SyncState.idle);
  }

  /// After [SyncState.ownedElsewhere]: leaves the other phone's backup alone
  /// and starts this phone's own, then backs it up.
  Future<void> backUpSeparately() async {
    final target = (await _settings()).target;
    await _serial(() => _engineFor(target).startSeparateBackup());
    await flush(manual: true);
  }

  /// Backs up fully to [to]; only once that completed, and when [deleteOld],
  /// deletes the copy in the previous target (the key is kept: the same
  /// backup carries on in [to]). Returns whether the backup to [to] completed;
  /// the caller then saves [to] as the target.
  Future<bool> switchTarget(BackupTarget to, {required bool deleteOld}) async {
    final from = (await _settings()).target;
    // Paused means the phone may hold nothing worth keeping: never write it
    // over a backup, nor delete the old copy.
    if (await isPaused()) {
      _status.set(SyncState.paused);
      return false;
    }
    var completed = false;
    await _serial(() async {
      completed = await _run(to);
      if (completed && deleteOld && from != to) await _engineFor(from).deleteStoredBackup();
    });
    return completed;
  }

  /// Stops every backup, manual included, until [resume].
  Future<void> pauseAutomatic() async {
    await _local.writeToken(_kPaused, '1');
    _status.set(SyncState.paused);
  }

  Future<bool> isPaused() async => await _local.readToken(_kPaused) == '1';

  /// Lifts [pauseAutomatic] and backs up straight away.
  Future<void> resume() async {
    await _local.deleteToken(_kPaused);
    _status.set(SyncState.idle);
    await flush(manual: true);
  }

  /// The backup was purged when deletion was requested; the data is still on
  /// the phone, so back it up again now.
  Future<void> onDeletionCancelled() => flush(manual: true);

  Future<void> _forgetLastSuccess() async {
    await _local.deleteToken(lastSuccessStorageKey);
    await _local.deleteToken(_kDirty);
  }

  Future<({bool all, Set<String> accounts})> _pendingPurge() async {
    final raw = await _local.readToken(_kPendingPurge);
    if (raw == null) return (all: false, accounts: <String>{});
    try {
      final json = jsonDecode(raw) as Map<String, dynamic>;
      return (
        all: json['all'] == true,
        accounts: ((json['accounts'] as List<dynamic>?) ?? const []).whereType<String>().toSet(),
      );
    } on Object {
      // Unreadable: erase everything rather than risk keeping an account.
      return (all: true, accounts: <String>{});
    }
  }

  Future<void> _savePendingPurge({required bool all, required Set<String> accounts}) =>
      _local.writeToken(_kPendingPurge, jsonEncode({'all': all, 'accounts': accounts.toList()}));

  Future<void> _clearPurged(Set<String> done) async {
    final owed = await _pendingPurge();
    final left = owed.accounts.difference(done);
    if (!owed.all && left.isEmpty) return _local.deleteToken(_kPendingPurge);
    return _savePendingPurge(all: owed.all, accounts: left);
  }

  /// Runs [op] after every previously queued engine operation has settled.
  Future<T> _serial<T>(Future<T> Function() op) {
    final result = _tail.then((_) => op());
    _tail = result.then<void>((_) {}, onError: (Object _) {});
    return result;
  }

  void dispose() {
    unawaited(_flushSub?.cancel());
    unawaited(_onlineSub?.cancel());
  }
}

/// `<10MB`, `10-100MB`, `100MB-1GB`, `>1GB` (binary units).
String backupSizeBucket(int bytes) => switch (bytes) {
      < 10 << 20 => '<10MB',
      < 100 << 20 => '10-100MB',
      < 1 << 30 => '100MB-1GB',
      _ => '>1GB',
    };

/// `0`, `1-10`, `11-100`, `>100`.
String backupFilesBucket(int files) => switch (files) {
      <= 0 => '0',
      <= 10 => '1-10',
      <= 100 => '11-100',
      _ => '>100',
    };

/// Set in bootstrap (needs the platform stores, key vault and settings).
final backupServiceProvider = Provider<BackupService>(
  (ref) => throw UnimplementedError('BackupService must be initialized in bootstrap()'),
);

/// Set in bootstrap (needs the database file, vault and store).
final restoreEngineProvider = Provider<RestoreEngine>(
  (ref) => throw UnimplementedError('RestoreEngine must be initialized in bootstrap()'),
);
