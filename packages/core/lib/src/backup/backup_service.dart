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

/// Outcome of [BackupService.switchTarget].
class TargetSwitch {
  const TargetSwitch({this.switched = false, this.oldDeleted = false, this.oldDeletedForErasure = false});

  /// The new copy is complete (and the old one deleted where required): save
  /// the new target.
  final bool switched;

  /// The copy in the previous target was deleted.
  final bool oldDeleted;

  /// It was deleted although the user chose to keep it, because it held an
  /// account whose erasure was owed. Tell the user.
  final bool oldDeletedForErasure;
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

  /// JSON `{"all": bool, "done": bool, "accounts": [id, ...]}`: the accounts
  /// whose deletion is pending (see [onAccountDeleted]). They stay out of
  /// every backup until the deletion is cancelled ([onDeletionCancelled]);
  /// the record is not cleared when a run succeeds. `all`: the last account
  /// is among them, so nothing is backed up; `done`: the cloud copy of that
  /// case is already deleted.
  static const _kPendingPurge = 'balsm.backup.pending_purge';

  /// JSON `{"state": name, "message": ...}`: the last outcome that needs the
  /// user (see [_terminalStates]), so a relaunch shows it again.
  static const _kTerminal = 'balsm.backup.state';

  static const Set<SyncState> _terminalStates = {
    SyncState.quotaFull,
    SyncState.ownedElsewhere,
    SyncState.needsPassword,
    SyncState.lowSpace,
  };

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

  /// A retry (reconnect, launch) arrived during a run: run again after it
  /// only if the run left the backup still owed.
  bool _rerunIfDirty = false;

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
    final retry = _rerunIfDirty;
    _rerunIfDirty = false;
    if (!_rerun && !(retry && await _local.readToken(_kDirty) == '1')) return;
    final again = _rerunManual;
    _rerun = false;
    _rerunManual = false;
    return _flushChain(again);
  }

  Future<void> _flushOnce(bool manual) async {
    final s = await _settings();
    if (!s.enabled) return;
    final purge = await _pendingPurge();
    if (purge.unreadable) return _purgeRecordUnreadable(s.target);
    // The last account's deletion is pending: never write a new copy.
    if (purge.all) return _eraseWholeBackup(s.target, purge);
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

  /// One engine run against [target]; returns whether it completed. [purge]
  /// are the pending-deletion accounts, left out of the copy.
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
          await _setStatus(SyncState.synced, lastSyncedAt: at);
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
          await _setStatus(SyncState.ownedElsewhere, message: deviceModel);
        case BackupNeedsPassword():
          await _local.deleteToken(_kDirty);
          await _setStatus(SyncState.needsPassword);
        case BackupInsufficientSpace(:final neededBytes):
          await _local.deleteToken(_kDirty);
          await _setStatus(SyncState.lowSpace, message: '$neededBytes');
        case BackupBusy():
          // Another isolate (e.g. the daily background task) is backing up:
          // skipped, status as before. Still owed, so the next online event
          // or launch tries again.
          await _local.writeToken(_kDirty, '1');
          _status.current = before;
      }
      return false;
    } on BackupStoreQuotaException {
      // Not retried on reconnect: only the user freeing space fixes it.
      await _local.deleteToken(_kDirty);
      await _setStatus(SyncState.quotaFull);
      _logFailed(target, 'quota');
      return false;
    } on Object catch (e) {
      await _failed(target, e);
      return false;
    } finally {
      _onProgress?.call(null);
    }
  }

  /// Owed and retried on reconnect. The status message is the error class,
  /// never the exception text (which may name files or accounts).
  Future<void> _failed(BackupTarget target, Object e) async {
    await _local.writeToken(_kDirty, '1');
    final errorClass = _errorClass(e);
    await _setStatus(errorClass == 'network' ? SyncState.offline : SyncState.error, message: errorClass);
    _logFailed(target, errorClass);
  }

  /// Sets [s], remembering it across launches when it needs the user.
  Future<void> _setStatus(SyncState s, {DateTime? lastSyncedAt, String? message}) async {
    await (_terminalStates.contains(s)
        ? _local.writeToken(_kTerminal, jsonEncode({'state': s.name, 'message': message}))
        : _local.deleteToken(_kTerminal));
    _status.set(s, lastSyncedAt: lastSyncedAt, message: message);
  }

  Future<({SyncState state, String? message})?> _terminal() async {
    final raw = await _local.readToken(_kTerminal);
    if (raw == null) return null;
    try {
      final json = jsonDecode(raw) as Map<String, dynamic>;
      final state = SyncState.values.asNameMap()[json['state']];
      if (state == null || !_terminalStates.contains(state)) return null;
      return (state: state, message: json['message'] as String?);
    } on Object {
      return null;
    }
  }

  /// The owed-erasure record cannot be read, so which accounts must go is
  /// unknown: write nothing (a run could keep a deleted account) and delete
  /// nothing (it may not be the last account). The record stays; deleting
  /// the backup clears it.
  Future<void> _purgeRecordUnreadable(BackupTarget target) async {
    await _setStatus(SyncState.error, message: _purgeRecordError);
    _logFailed(target, _purgeRecordError);
  }

  static const _purgeRecordError = 'purge_record';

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

  /// During a run in flight the retry is queued, not dropped: it runs after
  /// that run only if the backup is still owed then (so a launch that owes a
  /// run does not run twice back to back).
  Future<void> _retryIfDirty() async {
    if (await _local.readToken(_kDirty) != '1') return;
    final running = _flushing;
    if (running != null) {
      _rerunIfDirty = true;
      return running;
    }
    await flush();
  }

  /// Restores the last-known status on startup (e.g. "Synced · 2 h ago"),
  /// then retries a run the last session still owed. Disabled: idle. An
  /// outcome that needs the user (quota full, password, space, other phone)
  /// is shown again until a run clears it.
  Future<void> hydrateStatus() async {
    final last = await _local.readToken(lastSuccessStorageKey);
    final ts = last == null ? null : DateTime.tryParse(last);
    if (!(await _settings()).enabled) return _status.set(SyncState.idle, lastSyncedAt: ts);
    final dirty = await _local.readToken(_kDirty) == '1';
    final terminal = await _terminal();
    final state = await isPaused() || (await _pendingPurge()).all
        ? SyncState.paused
        : terminal?.state ??
            (dirty
                ? SyncState.offline
                : ts != null
                    ? SyncState.synced
                    : SyncState.idle);
    _status.set(state, lastSyncedAt: ts, message: state == terminal?.state ? terminal?.message : null);
    if (dirty) unawaited(_retryIfDirty());
  }

  /// GDPR erasure of [userId]'s data from the backup, called when the server
  /// has accepted (or confirmed) the deletion; repeating it is harmless.
  /// The last account on the phone deletes the whole backup and nothing is
  /// written again; otherwise a run writes a generation without that account
  /// and keeps no older one. The account then stays out of every later run
  /// until [onDeletionCancelled]. Remembered even while backup is off, so
  /// turning it on later never uploads the account.
  Future<void> onAccountDeleted(String userId, {required bool lastAccount}) async {
    final owed = await _pendingPurge();
    // An unreadable record is kept as is (see _purgeRecordUnreadable).
    if (!owed.unreadable) {
      if (owed.accounts.contains(userId) && (owed.all || !lastAccount)) return;
      final all = owed.all || lastAccount;
      await _savePendingPurge(all: all, done: all && owed.done, accounts: {...owed.accounts, userId});
    }
    if (!(await _settings()).enabled) return;
    await _local.writeToken(_kDirty, '1');
    await flush(manual: true);
  }

  /// Deletes the cloud copy once the last account's deletion is pending, then
  /// only reports [SyncState.paused] on later runs.
  Future<void> _eraseWholeBackup(
    BackupTarget target,
    ({bool unreadable, bool all, bool done, Set<String> accounts}) purge,
  ) async {
    if (!purge.done) {
      try {
        await _engineFor(target).deleteAll();
        await _savePendingPurge(all: true, done: true, accounts: purge.accounts);
        await _forgetLastSuccess();
      } on Object catch (e) {
        return _failed(target, e);
      }
    }
    await _setStatus(SyncState.paused);
  }

  /// Wraps the backup key with [password] (null removes it), then backs up so
  /// a run that needed a password goes through.
  Future<void> setPassword(String? password) async {
    final target = (await _settings()).target;
    await _serial(() => _engineFor(target).setPassword(password));
    if (password != null) await flush(manual: true);
  }

  /// Deletes the whole backup from the current target. Accounts whose
  /// deletion is pending stay out of later backups; an unreadable record is
  /// dropped, as nothing remains to protect.
  Future<void> deleteBackup() async {
    final target = (await _settings()).target;
    await _serial(() => _engineFor(target).deleteAll());
    final owed = await _pendingPurge();
    await (owed.unreadable
        ? _local.deleteToken(_kPendingPurge)
        : _savePendingPurge(all: owed.all, done: owed.all, accounts: owed.accounts));
    await _forgetLastSuccess();
    await _setStatus(SyncState.idle);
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
  /// backup carries on in [to]). When [TargetSwitch.switched], the caller
  /// saves [to] as the target; otherwise it keeps the old one.
  ///
  /// Like a flush it needs backup enabled and not paused (paused: the phone
  /// may hold nothing worth keeping), and it honours owed erasure:
  /// - deleted accounts are purged from the new copy;
  /// - the old copy still holds them, so it is deleted even when [deleteOld]
  ///   is false ([TargetSwitch.oldDeletedForErasure], for the UI to say so);
  /// - if that delete fails the switch does not happen and the old target's
  ///   next run purges the accounts;
  /// - pending-deletion accounts stay out of every later run (the record is
  ///   kept);
  /// - while the last account's deletion is pending nothing is written
  ///   anywhere (the backup is deleted instead).
  Future<TargetSwitch> switchTarget(BackupTarget to, {required bool deleteOld}) async {
    final s = await _settings();
    if (!s.enabled) return const TargetSwitch();
    final from = s.target;
    if (await isPaused()) {
      _status.set(SyncState.paused);
      return const TargetSwitch();
    }
    var result = const TargetSwitch();
    await _serial(() async {
      final purge = await _pendingPurge();
      if (purge.unreadable) return _purgeRecordUnreadable(from);
      if (purge.all) return _eraseWholeBackup(from, purge);
      final erasureOwed = purge.accounts.isNotEmpty;
      final removeOld = from != to && (deleteOld || erasureOwed);
      if (!await _run(to, purge: purge.accounts)) return;
      if (removeOld) {
        try {
          await _engineFor(from).deleteStoredBackup();
        } on Object catch (e) {
          return _failed(from, e);
        }
      }
      result = TargetSwitch(switched: true, oldDeleted: removeOld, oldDeletedForErasure: removeOld && !deleteOld);
    });
    return result;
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

  /// [userId]'s deletion was cancelled: it is no longer kept out of the
  /// backup, which was purged when the deletion was requested. The data is
  /// still on the phone, so back it up again now.
  Future<void> onDeletionCancelled(String userId) async {
    final owed = await _pendingPurge();
    if (!owed.unreadable) {
      final left = owed.accounts.difference({userId});
      if (left.isEmpty) {
        await _local.deleteToken(_kPendingPurge);
      } else {
        final all = owed.all;
        await _savePendingPurge(all: all, done: all && owed.done, accounts: left);
      }
    }
    await flush(manual: true);
  }

  Future<void> _forgetLastSuccess() async {
    await _local.deleteToken(lastSuccessStorageKey);
    await _local.deleteToken(_kDirty);
  }

  Future<({bool unreadable, bool all, bool done, Set<String> accounts})> _pendingPurge() async {
    final raw = await _local.readToken(_kPendingPurge);
    if (raw == null) return (unreadable: false, all: false, done: false, accounts: <String>{});
    try {
      final json = jsonDecode(raw) as Map<String, dynamic>;
      return (
        unreadable: false,
        all: json['all'] == true,
        done: json['done'] == true,
        accounts: ((json['accounts'] as List<dynamic>?) ?? const []).whereType<String>().toSet(),
      );
    } on Object {
      return (unreadable: true, all: false, done: false, accounts: <String>{});
    }
  }

  Future<void> _savePendingPurge({required bool all, required bool done, required Set<String> accounts}) =>
      _local.writeToken(_kPendingPurge, jsonEncode({'all': all, 'done': done, 'accounts': accounts.toList()}));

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

/// Set in bootstrap (needs the database file, vault and store). Reads the
/// platform's default target (iCloud on iPhone, Google Drive on Android)
/// without asking the user to sign in to anything.
final restoreEngineProvider = Provider<RestoreEngine>(
  (ref) => throw UnimplementedError('RestoreEngine must be initialized in bootstrap()'),
);

/// Set in bootstrap: a [RestoreEngine] reading [BackupTarget] the user chose
/// in the restore flow. Google Drive may ask the user to pick an account.
final restoreEngineForProvider = Provider<RestoreEngine Function(BackupTarget target)>(
  (ref) => throw UnimplementedError('restoreEngineFor must be initialized in bootstrap()'),
);
