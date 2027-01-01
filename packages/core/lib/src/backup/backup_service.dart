import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart' show TargetPlatform, defaultTargetPlatform, immutable;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/legacy.dart';

import '../event_bus/event_bus.dart';
import '../secure_storage/secure_storage_wrapper.dart';
import '../telemetry/analytics_logger.dart';
import '../telemetry/product_events.dart';
import 'backup_exceptions.dart';
import 'backup_owner.dart';
import 'backup_telemetry.dart';
import 'engine/backup_engine.dart';
import 'engine/restore_engine.dart';
import 'storage_usage.dart';
import 'store/backup_store.dart';
import 'sync_status.dart';

/// Where the encrypted backup lives. [name] is the stored id.
enum BackupTarget { icloud, drive }

/// How often automatic backups run (`backup.jsx` BK_FREQ, "Automatic
/// backup"). [name] is the stored id.
enum BackupFrequency {
  /// Soon after changes and once a day (the default).
  daily,

  /// At most once a week.
  weekly,

  /// At most once every 30 days.
  monthly,

  /// "Only when I tap Back up now": no automatic run at all.
  manual;

  /// The time an automatic run waits after the last successful backup; null
  /// for [daily] (runs as soon as it is owed) and [manual] (never).
  Duration? get gap => switch (this) {
        daily || manual => null,
        weekly => const Duration(days: 7),
        monthly => const Duration(days: 30),
      };
}

/// The user's backup choices, read before every run.
class BackupSettings {
  const BackupSettings({
    required this.enabled,
    required this.target,
    this.cellular = false,
    this.frequency = BackupFrequency.daily,
    this.second,
  });

  final bool enabled;
  final BackupTarget target;

  /// "Also back up here": a second cloud every run writes to as well, never
  /// [target] itself.
  final BackupTarget? second;

  /// Automatic runs may use mobile data (otherwise Wi-Fi only).
  final bool cellular;

  /// How often automatic runs go; "Back up now" and owed erasure always run.
  final BackupFrequency frequency;
}

/// The last weekly check that the backup can be restored
/// ([BackupService.checkHealth]).
@immutable
class BackupHealthCheck {
  const BackupHealthCheck({required this.at, required this.restorable});

  final DateTime at;

  /// False: the check found a problem ("Back up now" makes a fresh copy).
  final bool restorable;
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
/// One phone, one backup, one account ([BackupOwner]): the first run makes
/// it the signed-in account's. While someone else is signed in, it is left
/// exactly as it is (nothing runs, is shown or can be changed) until its
/// owner is back; turning backup on for them ([claim]) starts their own.
/// With nobody signed in, the owner's automatic runs go on. Every run leaves
/// the other accounts' rows and files out.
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
    required Future<Set<String>> Function() localOwners,
    SyncStatusNotifier? secondStatus,
    Future<bool> Function()? onMobileData,
    Future<void Function()> Function()? extraTime,
    Future<bool> Function()? hasCloudCopy,
    Future<CloudQuota?> Function()? driveQuota,
    Future<String?> Function()? driveEmail,
    Future<bool> Function()? connectDrive,
    Future<String> Function()? icloudAccountStatus,
    Future<bool> Function()? restorePending,
    Stream<bool>? onlineStream,
    void Function(BackupProgress? progress)? onProgress,
    Future<bool> Function()? keySyncs,
    Future<void> Function(String password)? onPasswordSet,
    Future<String?> Function()? currentAccount,
    Future<void> Function()? onClaimed,
    DateTime Function()? now,
  })  : _currentAccount = currentAccount,
        _onClaimed = onClaimed,
        _connectDrive = connectDrive,
        _icloudAccountStatus = icloudAccountStatus,
        _keySyncs = keySyncs,
        _onPasswordSet = onPasswordSet,
        _now = now ?? DateTime.now,
        _restorePending = restorePending ?? (() async => false),
        _engineFor = engineFor,
        _status = status,
        _secondStatus = secondStatus ?? SyncStatusNotifier(),
        _telemetry = BackupTelemetry(analytics),
        _settings = settings,
        _onWifi = onWifi,
        _onMobileData = onMobileData ?? (() async => false),
        _extraTime = extraTime,
        _local = local,
        _localOwners = localOwners,
        _hasCloudCopy = hasCloudCopy ?? (() async => false),
        _driveQuota = driveQuota,
        _driveEmail = driveEmail,
        _onProgress = onProgress {
    _flushSub = bus.events.where((e) => e.eventName == 'backup_flush_requested').listen((_) => _inBackground(flush()));
    _onlineSub = onlineStream?.listen((online) {
      if (online) _inBackground(_retryIfDirty());
    });
  }

  /// '1' while a backup is owed: waiting for a connection, or cut short.
  static const owedStorageKey = 'balsm.backup.dirty';
  static const String _kDirty = owedStorageKey;

  /// Nothing is owed. Kept rather than deleted: while an iPhone is locked, a
  /// new keychain item could not be made for the next background run.
  Future<void> _settled() => _local.writeToken(_kDirty, '0');

  /// [SyncStatus.message] of an offline status that waits for Wi-Fi only:
  /// the phone is on mobile data, which backups may not use.
  static const waitingForWifi = 'wifi';

  /// ISO-8601 time of the last successful backup.
  static const lastSuccessStorageKey = 'balsm.backup.last';

  /// JSON `{"at": iso, "restorable": bool}`: the last [checkHealth].
  static const healthStorageKey = 'balsm.backup.health';

  /// How often the quiet check runs ("every week Balsm quietly opens a test
  /// copy").
  static const healthEvery = Duration(days: 7);
  static const String _kPaused = BackupEngine.pausedStorageKey;

  /// JSON `{"accounts": [id, ...], "erased": [id, ...], "done": bool}`: the
  /// accounts whose deletion is pending (see [onAccountDeleted]), the ones
  /// already left out of the cloud copy, and whether the whole copy was
  /// deleted because every account on the phone is pending. Exclusion is
  /// derived on each run (see [_resolve]): an account with no data left on
  /// the phone has been deleted for good and drops out; a new account backs
  /// up normally. An account stays excluded until [onDeletionCancelled].
  static const _kPendingPurge = 'balsm.backup.pending_purge';

  /// The copies this phone wrote or kept (see [_copies]), so deleting the
  /// backup or an account reaches every one, not only the current target's.
  static const _kCopies = 'balsm.backup.copies';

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

  /// The second backup's own status: trouble in one cloud says nothing about
  /// the copy in the other.
  final SyncStatusNotifier _secondStatus;
  final BackupTelemetry _telemetry;
  final Future<BackupSettings> Function() _settings;
  final Future<bool> Function() _onWifi;
  final Future<bool> Function() _onMobileData;

  /// Asks the OS to let a run finish after the app is left; the returned
  /// callback gives the time back.
  final Future<void Function()> Function()? _extraTime;
  final SecureStorageWrapper _local;

  /// Ids of the accounts that still have rows or vault files on this phone.
  final Future<Set<String>> Function() _localOwners;

  /// Whether a cloud copy made or restored by this phone exists, even while
  /// backup is off (the user kept it when turning backup off).
  final Future<bool> Function() _hasCloudCopy;
  final Future<CloudQuota?> Function()? _driveQuota;
  final Future<String?> Function()? _driveEmail;

  /// Asks the user to let Balsm use Google Drive (the `drive.appdata` scope,
  /// with the account picker); true once granted. Null where no prompt can
  /// be shown (the background task), which never needs it.
  final Future<bool> Function()? _connectDrive;

  /// `CloudKitBackupStore.accountStatus`; null where there is no iCloud.
  final Future<String> Function()? _icloudAccountStatus;

  /// A restore has replaced the phone's data but is not settled (files still
  /// to restore, or its account not set up yet): the phone's accounts cannot
  /// be told, so nothing runs, writes or erases until it is.
  final Future<bool> Function() _restorePending;
  final void Function(BackupProgress?)? _onProgress;

  /// Whether the backup's key syncs by itself (iCloud Keychain, or Block
  /// Store with a screen lock); null where it cannot be told.
  final Future<bool> Function()? _keySyncs;

  /// Told the new password once the backup has it: own-cloud sync is locked
  /// with the same one. Never logged or kept.
  final Future<void> Function(String password)? _onPasswordSet;
  final DateTime Function() _now;

  /// The account signed in on this phone. Null function: accounts are not
  /// told apart, and the backup is the whole phone's.
  final Future<String?> Function()? _currentAccount;

  /// Told once [claim] has left another account's backup behind, so that the
  /// app forgets the choices made for it.
  final Future<void> Function()? _onClaimed;

  late final BackupOwner _owner = BackupOwner(_local);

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

  /// Whether the backup needs a password (`backup.jsx` bkPwRequired), for
  /// every cloud alike: when the phone's key does not sync safely
  /// ([keySyncs] false, or unknown), and always on Android.
  ///
  /// Android differs from the design on purpose (the safer rule): Google
  /// Block Store deletes the key when Balsm is uninstalled, so after a
  /// reinstall on the same phone only the password (or a recovery key) opens
  /// the backup. On iPhone the key is in iCloud Keychain, which survives a
  /// reinstall, so the password is an optional second lock on iCloud and
  /// Google Drive alike.
  Future<bool> passwordRequired() async => defaultTargetPlatform == TargetPlatform.android || await keySyncs() != true;

  /// Makes sure Balsm may write to [target] before it is saved as the
  /// target: Google Drive asks the user once (account picker, then the
  /// app-data permission); runs only ever use the permission silently.
  /// False when the user cancelled or it could not be granted. iCloud asks
  /// nothing: false only when the device has no usable iCloud account; an
  /// account that cannot be told (offline) counts as connected, and the run
  /// reports what it meets. Never throws.
  Future<bool> connect(BackupTarget target) async {
    if (target == BackupTarget.icloud) return !await _noICloudAccount();
    final connectDrive = _connectDrive;
    if (connectDrive == null) return true;
    try {
      return await connectDrive();
    } on Object {
      return false;
    }
  }

  Future<bool> _noICloudAccount() async {
    try {
      return const {'noAccount', 'restricted'}.contains(await _icloudAccountStatus?.call());
    } on Object {
      return false;
    }
  }

  /// Whether [s] means this device is signed out of the backup's cloud: the
  /// last run met no iCloud account, or no Google Drive session. Nothing here
  /// reaches the cloud until the patient signs in again.
  static bool signedOut(SyncStatus s) => s.state == SyncState.error && s.message == 'unavailable';

  /// Whether [s] means that the backup's cloud gave no answer, though the
  /// device is online and signed in as far as it knows.
  static bool notAnswering(SyncStatus s) => s.state == SyncState.error && s.message == _notAnsweringError;
  static const _notAnsweringError = 'not_answering';

  /// Whether [s] means Google Drive no longer lets Balsm in (the app-data
  /// permission was never granted or was revoked): [connect] fixes it.
  static bool needsDriveConnect(SyncStatus s, BackupTarget target) => target == BackupTarget.drive && signedOut(s);

  /// Runs the backup that is waiting, if there is one: mobile data was just
  /// allowed.
  Future<void> runIfOwed() => _retryIfDirty();

  /// Whether backing up now would spend mobile data the patient has not
  /// allowed for backups: ask first.
  Future<bool> wouldUseMobileData() async => !(await _settings()).cellular && await _onMobileData();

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
    try {
      await _serial(() => _flushOnce(manual));
      // Someone else signed in meanwhile: not theirs to see.
      if (await isOthers()) _showNothing();
    } on Object catch (e, st) {
      // Never thrown at callers: they may be unawaited or have joined a run.
      await _reportUnexpected(e, st);
    }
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
    final isTheirs = await isOthers();
    // Owed: the next launch or online event after it settles runs it.
    if (await _restorePending()) return isTheirs ? null : await _local.writeToken(_kDirty, '1');
    if (!isTheirs && s.enabled) await _bindIfUnowned();
    await _eraseDeletedOthers();
    final purge = await _resolve();
    if (isTheirs) {
      // Their account was deleted: that is owed whoever is signed in.
      return purge.wholeErase ? await _eraseWholeBackup(s.target, purge, report: false) : null;
    }
    if (!s.enabled) return _eraseWhileDisabled(s.target, purge);
    if (purge.unreadable) return _purgeRecordUnreadable(s.target);
    // The phone's accounts cannot be told (e.g. a restore has the database
    // closed): run nothing rather than guess.
    if (purge.unknown) return _ownersUnknown();
    // Every account on the phone is pending deletion: never write a copy.
    if (purge.wholeErase) return _eraseWholeBackup(s.target, purge);
    // Every deletion went through and the phone holds no account's data:
    // nothing is owed and nothing is written (not even an empty copy).
    if (purge.nothingLeft) return _setStatus(SyncState.idle);
    if (await isPaused()) {
      _status.set(SyncState.paused);
      return;
    }
    // "Only when I tap Back up now", or not due yet at a weekly / monthly
    // pace: an automatic trigger does nothing and owes nothing, unless an
    // erasure is still owed (that always runs).
    final erasureOwed = purge.excluded.difference(purge.erased).isNotEmpty;
    if (!manual && !erasureOwed && !await keysOwed() && !await _due(s.frequency)) return;
    if (!manual && !s.cellular && !await _onWifi()) {
      // Owed: the next online event (e.g. joining Wi-Fi) retries.
      await _local.writeToken(_kDirty, '1');
      // Said on screen, unless something else needs the patient first.
      if (!_terminalStates.contains(_status.current.state) && await _onMobileData()) {
        await _setStatus(SyncState.offline, message: waitingForWifi);
      }
      return;
    }
    final second = s.second;
    if (second == null || second == s.target) {
      await _run(s.target, purge: purge.excluded, erased: purge.erased.union(await _cleanInMain()));
      return;
    }
    // The main cloud is clean already while the second still owes it: its
    // history is then kept, as every copy since was written without them.
    final cleanInMain = purge.erased.union(await _cleanInMain());
    var isCollected = false;
    await _run(
      s.target,
      purge: purge.excluded,
      erased: cleanInMain,
      second: second,
      onCollected: () => isCollected = true,
    );
    // Also when the first one failed: that is what a second backup is for.
    final isSecondCollected = await _runSecond(second, purge: purge.excluded, erased: purge.erased);
    if (purge.excluded.isEmpty) return;
    if (isCollected && isSecondCollected) {
      await _local.deleteToken(_kCleanInMain);
      return _markErased(purge.excluded);
    }
    await _local.writeToken(_kDirty, '1');
  }

  /// The pending accounts already gone from the main cloud's history, while
  /// the second cloud is still to follow. Forgotten when the main cloud or
  /// what is pending changes.
  static const _kCleanInMain = 'balsm.backup.clean_in_main';

  Future<Set<String>> _cleanInMain() async {
    try {
      final raw = await _local.readToken(_kCleanInMain);
      return raw == null ? {} : (jsonDecode(raw) as List<dynamic>).whereType<String>().toSet();
    } on Object {
      return {};
    }
  }

  /// The same backup, written to [target] too. Owed again only when it can
  /// go through by itself later; the main backup's state is left alone.
  /// Returns whether no older generation is left there.
  Future<bool> _runSecond(
    BackupTarget target, {
    required Set<String> purge,
    required Set<String> erased,
  }) async {
    final last = (await _readSecond(target))?.at;
    // Cut short, it is finished by the next launch.
    final wasOwed = await _local.readToken(_kDirty) == '1';
    await _local.writeToken(_kDirty, '1');
    _secondStatus.set(SyncState.syncing, lastSyncedAt: last);
    final giveBackTime = await _extraTime?.call();
    // Tracked before anything is written, so that what a cut-short run left
    // there is deleted with the rest.
    final id = await _engineFor(target).backupId();
    final copy = id == null ? null : await _ours(target, id);
    final wasOurs = copy != null && (await _copies()).contains(copy);
    if (copy != null) await _track(copy);
    // Another phone's copy there says nothing about this phone's own key.
    final recoveryKey = await _local.readToken(BackupEngine.recoveryKeyStorageKey);
    var retries = (await _readSecond(target))?.owesKeys ?? false;
    var isCollected = false;
    Future<void> say(SyncState state, {String? message}) => _saveSecond(
          (target: target, at: last, bytes: null, state: state, message: message, owesKeys: retries),
        );
    try {
      final result = await _engineFor(target).run(
        passwordRequired: await passwordRequired(),
        purgeAccounts: purge,
        keepHistory: purge.isNotEmpty && purge.difference(erased).isEmpty,
        isSecond: true,
        keysChanged: retries,
        account: await _ownerId(),
        otherAccounts: await _otherAccounts(),
      );
      switch (result) {
        case BackupCompleted(:final at, :final totalBytes, :final backupId, :final collected):
          if (backupId != null) await _track(await _ours(target, backupId));
          await _saveSecond(
            (target: target, at: at, bytes: totalBytes, state: SyncState.synced, message: null, owesKeys: false),
          );
          retries = false;
          isCollected = collected;
        case BackupOwnedElsewhere(:final deviceModel):
          if (recoveryKey != null) await _local.writeToken(BackupEngine.recoveryKeyStorageKey, recoveryKey);
          if (!wasOurs && copy != null) await _untrack(copy);
          // Never this phone's: nothing of its accounts is there to erase.
          isCollected = !wasOurs;
          retries = false;
          await say(SyncState.ownedElsewhere, message: deviceModel);
        case BackupNeedsPassword():
          await say(SyncState.needsPassword);
        case BackupInsufficientSpace(:final neededBytes):
          await say(SyncState.lowSpace, message: '$neededBytes');
        case BackupBusy():
          retries = true;
          await say(SyncState.offline);
        case BackupPaused():
          await say(SyncState.paused);
      }
    } on BackupStoreQuotaException {
      await say(SyncState.quotaFull);
      _logFailed(target, 'quota');
    } on _OwnersUnknown {
      retries = true;
      await say(SyncState.offline, message: 'unavailable');
    } on Object catch (e, st) {
      final errorClass = _errorClass(e);
      retries = retries || errorClass == 'network';
      await say(errorClass == 'network' ? SyncState.offline : SyncState.error, message: errorClass);
      _logFailed(target, errorClass, error: e, stackTrace: st);
    } finally {
      giveBackTime?.call();
      _onProgress?.call(null);
    }
    if (!wasOwed && !retries) await _settled();
    return isCollected;
  }

  static const _kSecond = 'balsm.backup.second';

  /// How the backup in [target] stood after its last run as the second one.
  Future<_Second?> _readSecond(BackupTarget target) async {
    final raw = await _local.readToken(_kSecond);
    if (raw == null) return null;
    try {
      final json = jsonDecode(raw) as Map<String, dynamic>;
      if (json['target'] != target.name) return null;
      return (
        target: target,
        at: DateTime.tryParse(json['at'] as String? ?? ''),
        bytes: json['bytes'] as int?,
        state: SyncState.values.asNameMap()[json['state']] ?? SyncState.idle,
        message: json['message'] as String?,
        owesKeys: json['owesKeys'] == true,
      );
    } on Object {
      return null;
    }
  }

  Future<void> _saveSecond(_Second v) async {
    _secondStatus.set(v.state, lastSyncedAt: v.at, message: v.message);
    final bytes = v.bytes ?? (await _readSecond(v.target))?.bytes;
    await _local.writeToken(
      _kSecond,
      jsonEncode({
        'target': v.target.name,
        'at': v.at?.toIso8601String(),
        'bytes': bytes,
        'state': v.state.name,
        'message': v.message,
        'owesKeys': v.owesKeys,
      }),
    );
  }

  Future<bool> _isOurSecond(BackupTarget second) async =>
      (await _ourCopies()).any((c) => c.target == second) &&
      (await _readSecond(second))?.state != SyncState.ownedElsewhere;

  /// The main cloud whose copy the password or recovery key last changed
  /// here did not reach.
  static const _kMainOwesKeys = 'balsm.backup.owes_keys';

  /// Whether a password or recovery key that was replaced or removed still
  /// opens a copy in the main or the second cloud. Such a change is owed:
  /// tried again whenever the phone is online, whatever the frequency.
  Future<bool> keysOwed() async {
    if (await isOthers()) return false;
    final s = await _settings();
    final second = s.second;
    if (await _local.readToken(_kMainOwesKeys) == s.target.name) return true;
    return second != null && ((await _readSecond(second))?.owesKeys ?? false);
  }

  /// The second cloud's copy waits for the keys as this phone knows them now.
  Future<void> _oweKeysToSecond() async {
    final second = (await _settings()).second;
    if (second == null || !await _isOurSecond(second)) return;
    await _oweKeys(second);
    await _local.writeToken(_kDirty, '1');
  }

  Future<void> _oweKeys(BackupTarget second) async {
    final v = await _readSecond(second) ??
        (target: second, at: null, bytes: null, state: SyncState.offline, message: null, owesKeys: true);
    await _saveSecond(
      (target: v.target, at: v.at, bytes: v.bytes, state: v.state, message: v.message, owesKeys: true),
    );
  }

  Future<void> _forgetSecond() async {
    await _local.deleteToken(_kSecond);
    _secondStatus.current = const SyncStatus();
  }

  /// The second backup's size when it was last written; null when it was not.
  Future<int?> secondBackupBytes() async {
    if (await isOthers()) return null;
    final second = (await _settings()).second;
    return second == null ? null : (await _readSecond(second))?.bytes;
  }

  /// "Stop backing up here": deletes the second copy, then [save] forgets
  /// the choice. The backup and its key stay. A copy another phone writes now
  /// is that phone's, so it is left. Throws when it could not be deleted.
  Future<void> stopSecond(Future<void> Function() save) => _serial(() async {
        await _requireOurs();
        final second = (await _settings()).second;
        if (second == null) return;
        final copies = (await _ourCopies()).where((c) => c.target == second).toSet();
        final isOurs = (await _readSecond(second))?.state != SyncState.ownedElsewhere;
        final kept = await _engineFor((await _settings()).target).backupId();
        await Future.forEach(copies, (c) async {
          if (isOurs) await _engineFor(second).deleteCopy(c.id, forgetKey: c.id != kept);
          await _untrack(c);
        });
        await save();
        await _forgetSecond();
      });

  /// The second backup becomes the only one ("Disconnect" on the main cloud,
  /// whose last copy stays there): [save] makes it the target. Owed when it
  /// has never been written.
  Future<void> promoteSecond(Future<void> Function() save) async {
    await _serial(() async {
      await _requireOurs();
      final second = (await _settings()).second;
      if (second == null) return;
      final v = await _readSecond(second);
      // Cut short anywhere below it is owed, with no date of the other cloud.
      await _forgetLastSuccess();
      await _local.deleteToken(_kTerminal);
      await _local.deleteToken(_kCleanInMain);
      await _local.writeToken(_kDirty, '1');
      await save();
      final at = v?.at;
      if (at != null) await _local.writeToken(lastSuccessStorageKey, at.toIso8601String());
      if (v?.bytes case final bytes?) await _cacheBytes(second, bytes);
      if (at != null && v?.state == SyncState.synced) await _settled();
      await _forgetSecond();
      // The date shown was the other cloud's.
      _status.current = const SyncStatus();
    });
    await hydrateStatus();
  }

  /// The second cloud holds this backup as an older phone left it: deletes
  /// that copy and writes this phone's, once the patient agreed. Only while
  /// the main backup is whole, so there is always one.
  Future<void> replaceSecond() async {
    await _serial(() async {
      await _requireOurs();
      final second = (await _settings()).second;
      if (second == null || _status.current.state != SyncState.synced) return;
      if ((await _readSecond(second))?.state != SyncState.ownedElsewhere) return;
      await _engineFor(second).deleteStoredBackup(evenIfTakenOver: true);
    });
    await flush(manual: true);
  }

  /// Backup is off but the user kept the cloud copy: erasure still goes
  /// through, by deleting that whole copy once (never a backup run, which
  /// would upload new data without consent). Status changes only on failure.
  Future<void> _eraseWhileDisabled(BackupTarget target, _Pending purge) async {
    if (purge.unreadable || purge.unknown || purge.excluded.isEmpty) return;
    if (!await _hasCloudCopy() && (await _copies()).isEmpty) return;
    if (purge.done || purge.excluded.difference(purge.erased).isEmpty) return;
    await _eraseWholeBackup(target, purge, report: false);
  }

  /// Runs [work] without being awaited. Its failure becomes
  /// [SyncState.error] with the error class, never an uncaught async error.
  void _inBackground(Future<void> work) => unawaited(work.catchError(_reportUnexpected));

  /// Shows an unexpected failure as [SyncState.error] (persisted, replacing a
  /// stale terminal state); if even that cannot be stored it is still shown.
  Future<void> _reportUnexpected(Object e, StackTrace stackTrace) async {
    final errorClass = _errorClass(e);
    if (e is! _OwnersUnknown) {
      _telemetry
        ..unexpected(BackupStage.backup, e, stackTrace)
        ..event(ProductEvent.backupFailed, props: {'error_class': errorClass});
    }
    try {
      await _setStatus(SyncState.error, message: errorClass);
    } on Object {
      _status.set(SyncState.error, message: errorClass);
    }
  }

  /// The phone's accounts cannot be told, so nothing was decided: owed (the
  /// next online event or launch retries), shown as offline/unavailable.
  Future<void> _ownersUnknown() async {
    await _local.writeToken(_kDirty, '1');
    await _setStatus(SyncState.offline, message: 'unavailable');
  }

  /// Whether an automatic run may go at [frequency]: never for manual, else
  /// once the last successful backup is older than its gap (or there is none).
  Future<bool> _due(BackupFrequency frequency) async {
    if (frequency == BackupFrequency.manual) return false;
    final gap = frequency.gap;
    if (gap == null) return true;
    final last = DateTime.tryParse(await _local.readToken(lastSuccessStorageKey) ?? '');
    return last == null || _now().difference(last) >= gap;
  }

  /// One engine run against [target]; returns whether it completed. [purge]
  /// are the pending-deletion accounts, left out of the copy; [beforeRestore]
  /// marks the copy as the phone saved before a restore replaces it.
  Future<bool> _run(
    BackupTarget target, {
    Set<String> purge = const {},
    bool beforeRestore = false,
    int? keepGeneration,
    Set<String> erased = const {},
    BackupTarget? second,
    void Function()? onCollected,
    BackupStage stage = BackupStage.backup,
  }) async {
    final before = _status.current;
    _status.set(SyncState.syncing);
    _onProgress?.call(const BackupProgress(0, 0));
    final watch = Stopwatch()..start();
    // Owed until it completes: a run cut short when the app is suspended or
    // killed is finished by the next launch or the background task.
    await _local.writeToken(_kDirty, '1');
    final giveBackTime = await _extraTime?.call();
    try {
      final result = await _engineFor(target).run(
        passwordRequired: await passwordRequired(),
        purgeAccounts: purge,
        beforeRestore: beforeRestore,
        keepGeneration: keepGeneration,
        keepHistory: purge.isNotEmpty && purge.difference(erased).isEmpty,
        account: await _ownerId(),
        otherAccounts: await _otherAccounts(),
      );
      switch (result) {
        case BackupCompleted(:final at, :final totalBytes, :final filesUploaded, :final backupId, :final collected):
          final written = backupId == null ? null : await _ours(target, backupId);
          if (written != null) await _track(written);
          await _local.writeToken(lastSuccessStorageKey, at.toIso8601String());
          await _cacheBytes(target, totalBytes);
          await _settled();
          await _local.deleteToken(_kMainOwesKeys);
          // This cloud is clean, whatever becomes of the copies elsewhere.
          if (purge.isNotEmpty && collected) await _local.writeToken(_kCleanInMain, jsonEncode(purge.toList()));
          // Erasure owed: every other copy this phone wrote or kept still
          // holds the deleted accounts, so they go whole (a failure throws:
          // owed, and the next run tries again).
          if (purge.isNotEmpty && written != null && !beforeRestore) {
            await _deleteOtherCopies(keep: written, second: second);
          }
          // Confirmed only once no older generation of theirs is left (GC
          // done); otherwise the next run, which purges again, confirms it.
          // With a second backup only once both are clean.
          if (purge.isNotEmpty && collected) {
            await (onCollected == null ? _markErased(purge) : Future.sync(onCollected));
          }
          if (purge.isNotEmpty && !collected) await _local.writeToken(_kDirty, '1');
          await _setStatus(SyncState.synced, lastSyncedAt: at);
          _telemetry.event(
            ProductEvent.backupCompleted,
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
          await _settled();
          await _setStatus(SyncState.ownedElsewhere, message: deviceModel);
        case BackupNeedsPassword():
          await _settled();
          await _setStatus(SyncState.needsPassword);
        case BackupInsufficientSpace(:final neededBytes):
          await _settled();
          await _setStatus(SyncState.lowSpace, message: '$neededBytes');
        case BackupBusy():
          // Another isolate (e.g. the daily background task) is backing up:
          // skipped, status as before. Still owed, so the next online event
          // or launch tries again.
          await _local.writeToken(_kDirty, '1');
          _status.current = before;
        case BackupPaused():
          // Paused while the run was going (see pauseAutomatic): the cloud
          // copy is unchanged; resume backs up again.
          _status.set(SyncState.paused);
      }
      return false;
    } on BackupStoreQuotaException {
      // Not retried on reconnect: only the user freeing space fixes it.
      await _settled();
      await _setStatus(SyncState.quotaFull);
      _logFailed(target, 'quota');
      return false;
    } on _OwnersUnknown {
      await _ownersUnknown();
      return false;
    } on Object catch (e, st) {
      await _failed(target, e, st, stage: stage);
      return false;
    } finally {
      giveBackTime?.call();
      _onProgress?.call(null);
    }
  }

  /// Owed and retried on reconnect. The status message is the error class,
  /// never the exception text (which may name files or accounts).
  Future<void> _failed(BackupTarget target, Object e, StackTrace stackTrace, {required BackupStage stage}) async {
    final errorClass = _errorClass(e);
    // First: storing the status may fail too.
    _logFailed(target, errorClass, error: e, stackTrace: stackTrace, stage: stage);
    await _local.writeToken(_kDirty, '1');
    await _setStatus(errorClass == 'network' ? SyncState.offline : SyncState.error, message: errorClass);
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

  /// An [error] that is the app's fault is reported as one too, so its event
  /// is not also a `key` one (crash reporting would hold the failure twice).
  void _logFailed(
    BackupTarget target,
    String errorClass, {
    Object? error,
    StackTrace? stackTrace,
    BackupStage stage = BackupStage.backup,
  }) {
    if (error != null) _telemetry.unexpected(stage, error, stackTrace);
    _telemetry.event(
      ProductEvent.backupFailed,
      props: {'target': target.name, 'error_class': errorClass},
      key: error == null || isExpectedBackupError(error),
    );
  }

  /// Whether [e], thrown by a read of the backup ([history], [checkHealth]),
  /// means there is no connection, rather than some other failure.
  static bool isNetworkError(Object e) => _errorClass(e) == 'network';

  static String _errorClass(Object e) => backupErrorClass(e);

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
  /// While the backup is another account's: nothing.
  Future<void> hydrateStatus() async {
    if (await isOthers()) {
      _showNothing();
      if (await _erasureOwed()) _inBackground(flush());
      return;
    }
    if ((await _settings()).enabled || await _hasCloudCopy()) await _bindIfUnowned();
    if ((await _settings()).second case final second?) {
      final v = await _readSecond(second);
      // Cut short: the owed run below says how it went.
      if (v != null) _secondStatus.set(v.state, lastSyncedAt: v.at, message: v.message);
    }
    final last = await _local.readToken(lastSuccessStorageKey);
    final ts = last == null ? null : DateTime.tryParse(last);
    if (!(await _settings()).enabled) {
      _status.set(SyncState.idle, lastSyncedAt: ts);
      // Erasure owed to a kept cloud copy is retried at launch.
      if (await _local.readToken(_kPendingPurge) != null) _inBackground(flush(manual: true));
      return;
    }
    // Resolved first: a settled record also settles the owed run.
    final wholeErase = (await _resolve()).wholeErase;
    final dirty = await _local.readToken(_kDirty) == '1';
    final terminal = await _terminal();
    final state = await isPaused() || wholeErase
        ? SyncState.paused
        : terminal?.state ??
            (dirty
                ? SyncState.offline
                : ts != null
                    ? SyncState.synced
                    : SyncState.idle);
    _status.set(state, lastSyncedAt: ts, message: state == terminal?.state ? terminal?.message : null);
    if (dirty) _inBackground(_retryIfDirty());
  }

  /// GDPR erasure of [userId]'s data from the backup, called when the server
  /// has accepted (or confirmed) the deletion; repeating it is harmless.
  /// Returns once the account is recorded; the run itself (a generation
  /// without the account, keeping no older one, or deleting the whole copy
  /// when every account on the phone is pending) starts in the background so
  /// the caller never waits on the network. The account stays out of every
  /// later run until [onDeletionCancelled]. Recorded even while backup is
  /// off: a kept copy is still erased, and turning backup on later never
  /// uploads the account.
  Future<void> onAccountDeleted(String userId) async {
    final owed = await _readRecord();
    // An unreadable record is kept as is (see _purgeRecordUnreadable).
    if (!owed.unreadable) {
      if (owed.accounts.contains(userId)) return;
      await _local.deleteToken(_kCleanInMain);
      await _saveRecord(
        accounts: {...owed.accounts, userId},
        erased: owed.erased,
        done: false,
      );
    }
    if ((await _settings()).enabled) await _local.writeToken(_kDirty, '1');
    _inBackground(flush(manual: true));
  }

  /// Deletes the cloud copy (and every other copy this phone wrote or kept)
  /// once every account on the phone is pending deletion; later runs only
  /// report [SyncState.paused].
  Future<void> _eraseWholeBackup(BackupTarget target, _Pending purge, {bool report = true}) async {
    if (!purge.done) {
      try {
        await _eraseAllCopies(target, evenIfTakenOver: true);
        final owed = await _readRecord();
        await _saveRecord(
          accounts: {...owed.accounts, ...purge.excluded},
          erased: {...owed.erased, ...purge.excluded},
          done: true,
        );
        await _forgetLastSuccess();
      } on Object catch (e, st) {
        return _failed(target, e, st, stage: BackupStage.erase);
      }
    }
    if (report) await _setStatus(SyncState.paused);
  }

  /// Wraps the backup key with [password] (null removes it), then backs up so
  /// a run that needed a password goes through. Removing goes through
  /// [removePassword], which checks the current one.
  /// [manual] false: the backup that follows keeps to the Wi-Fi rule.
  Future<void> setPassword(String? password, {bool manual = true}) async {
    await _requireOurs();
    final s = await _settings();
    await _serial(() async {
      await _engineFor(s.target).setPassword(password);
      // The backup that follows brings it to the second copy; until then it
      // is owed ([keysOwed]).
      await _oweKeysToSecond();
    });
    if (password == null) return _inBackground(flush(manual: true));
    await _onPasswordSet?.call(password);
    await flush(manual: manual);
  }

  /// Whether [password] is the backup's; true when it has none.
  Future<bool> checkPassword(String password) async {
    await _requireOurs();
    final target = (await _settings()).target;
    return _engineFor(target).checkPassword(password);
  }

  /// Removes the backup password (`BkSettings` sheet `rmpw`) once [current]
  /// is shown to open the backup's key. Throws [StateError] while a password
  /// is required ([passwordRequired]): it is then the only safe lock. Throws
  /// `BackupDecryptException` when [current] is not the password; nothing
  /// changes then.
  Future<void> removePassword(String current) async {
    await _requireOurs();
    if (await passwordRequired()) throw StateError('a backup password is required');
    final s = await _settings();
    await _serial(() async {
      await _engineFor(s.target).removePassword(current);
      await _oweKeysToSecond();
    });
    if (await keysOwed()) await flush(manual: true);
  }

  /// The copies in the backup's history, newest first (`BkHistory`); empty
  /// when there is none. Throws when the cloud cannot be read.
  /// [target]: another cloud than the main one.
  Future<List<BackupVersion>> history({BackupTarget? target}) async {
    if (await isOthers()) return const [];
    if (target == null) return _engineFor((await _settings()).target).history();
    return (await _engineFor(target).history()).map((v) => v.inCloud(target)).toList();
  }

  /// "Before replacing, we save a copy of this phone as it is now to your
  /// backup history, so you can undo" (`BkRestoreOnto` replace): one run,
  /// manual (any network), whose copy history keeps for its whole window.
  /// Owed erasure applies as in any run. Returns whether the copy is in the
  /// cloud; false (nothing written, or the run failed and says why in the
  /// status) when backup is off, paused, a restore is unsettled, or every
  /// account here is pending deletion. [keep]: the generation of this backup
  /// about to be restored (a copy from its history), which the run must not
  /// drop.
  Future<bool> saveBeforeReplace({int? keep}) async {
    final s = await _settings();
    if (!s.enabled || await isOthers() || await isPaused()) return false;
    var saved = false;
    await _serial(() async {
      // A restore cut short that put this phone's own data back: it is that
      // data which is about to be replaced.
      if (await _restorePending() && await _local.readToken(RestoreEngine.rolledBackStorageKey) != '1') return;
      await _bindIfUnowned();
      final purge = await _resolve();
      if (purge.unreadable || purge.unknown || purge.wholeErase || purge.nothingLeft) return;
      saved = await _run(
        s.target,
        purge: purge.excluded,
        erased: purge.erased.union(await _cleanInMain()),
        beforeRestore: true,
        keepGeneration: keep,
        // The second cloud's copies may be what is restored. Its erasure, and
        // this cloud's, stay owed: the next run completes them.
        second: s.second,
        onCollected: () {},
      );
      if (purge.excluded.difference(purge.erased).isNotEmpty) await _local.writeToken(_kDirty, '1');
    });
    return saved;
  }

  /// Whether the backup's key syncs by itself to the patient's other phones
  /// (iCloud Keychain, or Google with a screen lock). False: a recovery key
  /// is what opens the backup on a new phone if the password is lost
  /// (`BkKeyCard`). Null when it cannot be told; never throws.
  Future<bool?> keySyncs() async {
    try {
      return await _keySyncs?.call();
    } on Object {
      return null;
    }
  }

  /// Makes a new recovery key and returns it to show once. It replaces any
  /// earlier key only when the patient confirms they saved it
  /// ([markRecoveryKeySaved]).
  Future<NewRecoveryKey> makeRecoveryKey() async {
    await _requireOurs();
    final target = (await _settings()).target;
    return _serial(() => _engineFor(target).setRecoveryKey());
  }

  /// Removes the recovery key: no recovery key opens the backup any more.
  Future<void> revokeRecoveryKey() async {
    await _requireOurs();
    final s = await _settings();
    await _serial(() async {
      // Every run writes the keys as this phone knows them; owed until one
      // has, or the old key would go on opening a copy unnoticed.
      if (!await _engineFor(s.target).revokeRecoveryKey()) {
        await _local.writeToken(_kMainOwesKeys, s.target.name);
        await _local.writeToken(_kDirty, '1');
      }
      await _oweKeysToSecond();
    });
    if (await keysOwed()) await flush(manual: true);
  }

  /// "I've saved the key somewhere safe": the key just made becomes the
  /// backup's recovery key. Returns when; null when no key was waiting. When
  /// the cloud could not be updated straight away, a backup runs to put it in.
  Future<DateTime?> markRecoveryKeySaved() async {
    await _requireOurs();
    final target = (await _settings()).target;
    final saved = await _serial(() => _engineFor(target).markRecoveryKeySaved());
    final s = await _settings();
    final second = s.second;
    if (saved != null && second != null) await _oweKeys(second);
    if (saved != null && s.enabled && (!saved.applied || s.second != null)) _inBackground(flush(manual: true));
    return saved?.at;
  }

  /// Whether this phone's backup has a recovery key, and when the patient
  /// said they saved it.
  Future<({bool set, DateTime? savedAt})> recoveryKeyStatus() async =>
      await isOthers() ? (set: false, savedAt: null) : await _engineFor((await _settings()).target).recoveryKeyStatus();

  /// The last [checkHealth] result; null when none was made (or it cannot be
  /// read). Never throws.
  Future<BackupHealthCheck?> lastHealthCheck() async {
    try {
      if (await isOthers()) return null;
      final raw = await _local.readToken(healthStorageKey);
      if (raw == null) return null;
      final json = jsonDecode(raw) as Map<String, dynamic>;
      final at = DateTime.tryParse(json['at'] as String? ?? '');
      final ok = json['restorable'];
      return at == null || ok is! bool ? null : BackupHealthCheck(at: at, restorable: ok);
    } on Object {
      return null;
    }
  }

  /// Quietly checks that the backup can be restored (`BackupEngine.verify`)
  /// and records the result. Null when there is no backup to check. Throws
  /// when the check could not be made (offline, cloud unavailable): that is
  /// not recorded, and says nothing about the backup.
  Future<BackupHealthCheck?> checkHealth() async {
    if (await isOthers()) return null;
    final target = (await _settings()).target;
    final health = await _engineFor(target).verify();
    if (health == null) return null;
    final check = BackupHealthCheck(at: _now(), restorable: health == BackupHealth.restorable);
    await _local.writeToken(
      healthStorageKey,
      jsonEncode({'at': check.at.toUtc().toIso8601String(), 'restorable': check.restorable}),
    );
    _telemetry.event(
      ProductEvent.backupHealthChecked,
      props: {
        'target': target.name,
        'result': check.restorable ? ProductBackupHealth.restorable : ProductBackupHealth.damaged,
      },
    );
    return check;
  }

  /// The weekly check, when it is owed: backup on and not paused, a backup
  /// made, the last check a week old or more, and the Wi-Fi rule met. Never
  /// throws (a check that cannot be made is tried at a later launch).
  Future<void> checkHealthIfDue() async {
    try {
      final s = await _settings();
      if (!s.enabled || await isOthers() || await isPaused() || await _restorePending()) return;
      if (await _local.readToken(lastSuccessStorageKey) == null) return;
      final last = await lastHealthCheck();
      if (last != null && _now().difference(last.at) < healthEvery) return;
      if (!s.cellular && !await _onWifi()) return;
      await checkHealth();
    } on Object catch (e, st) {
      // Not checked this time.
      _telemetry.unexpected(BackupStage.check, e, st);
    }
  }

  /// Size of the backup in the current target: the size the last completed
  /// run there recorded, else (once, then remembered) the newest
  /// generation's database and files from its manifest, so opening the
  /// Storage sheet does not download the manifest each time. Null when there
  /// is none or it cannot be read. Never throws: it feeds a display.
  Future<int?> lastBackupBytes() async {
    try {
      if (await isOthers()) return null;
      final target = (await _settings()).target;
      final cached = await _cachedBytes(target);
      if (cached != null) return cached;
      final stored = await _engineFor(target).storedBytes();
      if (stored != null) await _cacheBytes(target, stored);
      return stored;
    } on Object {
      return null;
    }
  }

  /// What this phone's backup in [target] holds, file by file; null when it
  /// cannot be read.
  Future<BackupContents?> contents(BackupTarget target) async =>
      await isOthers() ? null : await _engineFor(target).contents();

  /// JSON `{"target": name, "bytes": n}`: the backup size in that target.
  static const _kLastBytes = 'balsm.backup.last_bytes';

  Future<int?> _cachedBytes(BackupTarget target) async {
    final raw = await _local.readToken(_kLastBytes);
    if (raw == null) return null;
    try {
      final json = jsonDecode(raw) as Map<String, dynamic>;
      return json['target'] == target.name ? json['bytes'] as int? : null;
    } on Object {
      return null;
    }
  }

  Future<void> _cacheBytes(BackupTarget target, int bytes) =>
      _local.writeToken(_kLastBytes, jsonEncode({'target': target.name, 'bytes': bytes}));

  /// The account's storage when the target is Google Drive; null for iCloud
  /// (which reports none) or when Drive cannot be asked. Never throws.
  Future<CloudQuota?> quota({BackupTarget? target}) async {
    try {
      return (target ?? (await _settings()).target) == BackupTarget.drive ? await _driveQuota?.call() : null;
    } on Object {
      return null;
    }
  }

  /// Whose account [target] is; null for iCloud (Apple does not say) or when
  /// Drive cannot be asked. Never kept, logged or thrown about.
  Future<String?> accountEmail(BackupTarget target) async {
    try {
      return target == BackupTarget.drive ? await _driveEmail?.call() : null;
    } on Object {
      return null;
    }
  }

  /// Deletes the whole backup from the current target, and every other copy
  /// this phone wrote or kept (an old target's, a backup restored over).
  /// Accounts whose deletion is pending stay out of later backups; an
  /// unreadable record is dropped, as nothing remains to protect.
  ///
  /// A backup that another phone writes now is left to it: this phone only
  /// forgets it, and [BackupLeftToOtherDeviceException] says so. Not while an
  /// account's deletion is owed, which reaches every copy.
  Future<void> deleteBackup() async {
    await _requireOurs();
    final target = (await _settings()).target;
    final owed = await _readRecord();
    final owner = await _ownerId();
    // Another account's deletion is not settled by deleting this backup.
    final settled = owed.accounts.where((id) => owner == null || id == owner).toSet();
    final isDeleted = await _serial(() => _eraseAllCopies(target, evenIfTakenOver: settled.isNotEmpty));
    await (owed.unreadable
        ? _local.deleteToken(_kPendingPurge)
        : _saveRecord(accounts: owed.accounts, erased: {...owed.erased, ...settled}, done: owed.done));
    await _forgetLastSuccess();
    await _forgetSecond();
    await _setStatus(SyncState.idle);
    if (!isDeleted) throw const BackupLeftToOtherDeviceException();
  }

  /// After [SyncState.ownedElsewhere]: leaves the other phone's backup alone
  /// and starts this phone's own, then backs it up.
  Future<void> backUpSeparately() async {
    await _requireOurs();
    final target = (await _settings()).target;
    await _serial(() async {
      final engine = _engineFor(target);
      final old = await engine.backupId();
      await engine.startSeparateBackup();
      // The other phone writes that backup now: it is no longer this
      // phone's to erase.
      if (old != null) await _untrack(_Copy(target, old));
    });
    await flush(manual: true);
  }

  /// Records the backup a restore brought onto this phone (in [target]) as
  /// one of its copies, so deleting the backup or an account reaches it.
  /// Lifts [pauseAutomatic]: it kept an emptied phone from replacing the
  /// backup, and the phone holds that data again. No run starts here (the
  /// restored account is still to be set up).
  ///
  /// [account]: whose backup it is, from its manifest; it owns the backup from
  /// now on, and what was remembered of another account's is forgotten.
  Future<void> onRestored(BackupTarget target, String backupId, {String? account}) async {
    if (await _local.readToken(_kPaused) == '1') {
      await _local.deleteToken(_kPaused);
      _status.set(SyncState.idle);
    }
    final owner = await _ownerId();
    if (_currentAccount != null && account != null) {
      if (owner != null && owner != account) {
        await _tagCopies(owner);
        await _forgetState();
      }
      await _owner.bind(account);
    }
    await _track(await _ours(target, backupId));
    // The size remembered was the previous backup's.
    await _local.deleteToken(_kLastBytes);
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
    if (!s.enabled || await isOthers()) return const TargetSwitch();
    final from = s.target;
    if (await isPaused()) {
      _status.set(SyncState.paused);
      return const TargetSwitch();
    }
    var result = const TargetSwitch();
    await _serial(() async {
      if (await _restorePending()) return;
      await _bindIfUnowned();
      final purge = await _resolve();
      if (purge.unreadable) return _purgeRecordUnreadable(from);
      if (purge.unknown) return _ownersUnknown();
      if (purge.wholeErase) return _eraseWholeBackup(from, purge);
      final erasureOwed = purge.excluded.isNotEmpty;
      final removeOld = from != to && (deleteOld || erasureOwed);
      if (!await _run(to, purge: purge.excluded, stage: BackupStage.switchCloud)) return;
      // A kept old copy stays tracked (as does one whose delete failed), so
      // deleting the backup or an account later still reaches it. One that
      // another phone writes now is that phone's, so it is left.
      var isOldDeleted = false;
      if (removeOld) {
        try {
          final old = _engineFor(from);
          final id = await old.backupId();
          isOldDeleted = await old.deleteStoredBackup(evenIfTakenOver: erasureOwed);
          if (id != null) await _untrack(_Copy(from, id));
        } on Object catch (e, st) {
          return _failed(from, e, st, stage: BackupStage.switchCloud);
        }
      }
      // What was said of a second copy was of another arrangement.
      await _forgetSecond();
      await _local.deleteToken(_kCleanInMain);
      result = TargetSwitch(switched: true, oldDeleted: isOldDeleted, oldDeletedForErasure: isOldDeleted && !deleteOld);
    });
    return result;
  }

  /// Stops every backup, manual included, until [resume]. Returns only once
  /// a run already in flight has finished, in this isolate (any engine
  /// operation queued too) and in any other (the OS background task, which
  /// has its own service): it waits for the cross-isolate run lock. Every run
  /// re-reads the flag under that lock before the export and before the
  /// manifest write, so once this returns no run, wherever it started, can
  /// write the emptied phone over the backup. Throws (e.g.
  /// `BackupBusyException`) when the other run does not let go: the caller
  /// must not delete the phone's data then. Stays paused either way.
  /// Another account's backup holds none of what this one deletes: it is only
  /// waited for, not paused.
  Future<void> pauseAutomatic() async {
    final isTheirs = await isOthers();
    if (!isTheirs) {
      await _local.writeToken(_kPaused, '1');
      _status.set(SyncState.paused);
    }
    final running = _flushing;
    // Never throws: a flush reports its own failures.
    if (running != null) await running;
    final target = (await _settings()).target;
    // Every engine shares one lock file, so the current target's will do.
    await _serial(() => _engineFor(target).waitUntilIdle());
    if (!isTheirs) _status.set(SyncState.paused);
  }

  /// False while the backup is another account's: that pause is theirs.
  Future<bool> isPaused() async => await _local.readToken(_kPaused) == '1' && !await isOthers();

  Future<String?> _account() async {
    final id = await _currentAccount?.call();
    return id == null || id.isEmpty ? null : id;
  }

  /// The account this backup is of; null when none was recorded yet, or
  /// accounts are not told apart here.
  Future<String?> _ownerId() async => _currentAccount == null ? null : await _owner.read();

  /// Whether the backup is of another account than the one signed in.
  Future<bool> isOthers() async => _currentAccount != null && await _owner.isOthers(await _account());

  Future<void> _requireOurs() async {
    if (await isOthers()) throw StateError('the backup is of another account');
  }

  Future<void> _bindIfUnowned() async {
    if (_currentAccount == null || await _owner.read() != null) return;
    final id = await _account();
    if (id != null) await _owner.bind(id);
  }

  void _showNothing() {
    _status.current = const SyncStatus();
    _secondStatus.current = const SyncStatus();
  }

  /// Makes the backup the signed-in account's, before it is turned on or a
  /// password or key is made for it. A no-op when it is already, or nobody's.
  /// Another account's backup is left in the cloud with its key and history;
  /// this account starts its own, with a new key, and everything remembered
  /// of the other one is forgotten.
  Future<void> claim() async {
    final me = await _account();
    if (me == null) return;
    await _serial(() async {
      final owner = await _owner.read();
      if (owner != null && owner != me) {
        final target = (await _settings()).target;
        final engine = _engineFor(target);
        await _tagCopies(owner);
        final id = await engine.backupId();
        if (id != null) await _track(_Copy(target, id, account: owner));
        await engine.startSeparateBackup();
        await _forgetState();
        await _onClaimed?.call();
      }
      // Last: cut short above, it is still the other account's.
      await _owner.bind(me);
    });
  }

  /// The account [from] goes on as [to] (it went online under a new id, or
  /// its restored data was kept under another one): its backup goes with it.
  Future<void> accountMoved({required String from, required String to}) async {
    if (_currentAccount == null) return;
    final copies = await _copies();
    if (copies.any((c) => c.account == from)) {
      await _saveCopies(copies.map((c) => c.account == from ? c.of(to) : c).toSet());
    }
    await _owner.moved(from: from, to: to);
  }

  /// Everything remembered of the backup's last runs and choices.
  Future<void> _forgetState() async {
    await _forgetLastSuccess();
    await _forgetSecond();
    await Future.forEach([_kTerminal, _kCleanInMain, _kMainOwesKeys, _kPaused], _local.deleteToken);
    _showNothing();
  }

  /// What a run leaves out: every account on this phone but the backup's.
  /// Asked again during the run, it throws [_OwnersUnknown] when the accounts
  /// cannot be told or the backup's own has gone (e.g. it is moving to a new
  /// id): a copy without its data must not be written.
  Future<Future<Set<String>> Function()?> _otherAccounts() async {
    final owner = await _ownerId();
    if (owner == null) return null;
    final wasHere = (await _ownersHere()).contains(owner);
    return () async {
      final here = await _ownersHere();
      if (wasHere && !here.contains(owner)) throw const _OwnersUnknown();
      return here.difference({owner});
    };
  }

  Future<Set<String>> _ownersHere() async {
    try {
      return await _localOwners();
    } on Object {
      throw const _OwnersUnknown();
    }
  }

  Future<Set<String>?> _ownersIfKnown() async {
    try {
      return await _ownersHere();
    } on _OwnersUnknown {
      return null;
    }
  }

  Future<bool> _erasureOwed() async {
    final owed = await _readRecord();
    return !owed.done && owed.accounts.difference(owed.erased).isNotEmpty;
  }

  /// The deleted accounts that the backup is not of: the copies this phone
  /// made for them go, and the backup itself, which has nothing of theirs, is
  /// left alone. They stay on record (so that turning backup on never backs
  /// them up) until their data has left the phone. What cannot be deleted now
  /// is tried again by the next run.
  Future<void> _eraseDeletedOthers() async {
    final owner = await _ownerId();
    if (owner == null) return;
    final owed = await _readRecord();
    final deleted = owed.accounts.difference({owner});
    if (owed.unreadable || deleted.isEmpty) return;
    try {
      final copies = (await _copies()).where((c) => deleted.contains(c.account)).toList();
      await Future.forEach(copies, (c) async {
        await _engineFor(c.target).deleteCopy(c.id, forgetKey: true, evenIfTakenOver: true);
        await _untrack(c);
      });
      final gone = deleted.difference(await _ownersHere());
      await _saveRecord(
        accounts: owed.accounts.difference(gone),
        erased: {...owed.erased, ...deleted}.difference(gone),
        done: owed.done,
      );
    } on Object catch (e, st) {
      await _local.writeToken(_kDirty, '1');
      _logFailed((await _settings()).target, _errorClass(e), error: e, stackTrace: st, stage: BackupStage.erase);
    }
  }

  /// Lifts [pauseAutomatic] once the user agreed that this phone's data
  /// replaces the paused backup; the caller starts the run. The pause outlives
  /// a reinstall, which gets a new install id, so the backup may look like
  /// another phone's: it is marked as this one's to take over, until a run
  /// has done so (a run that fails on the network keeps the mark).
  Future<void> liftPause() async {
    if (await isOthers()) return;
    final id = await _engineFor((await _settings()).target).backupId();
    if (id != null) await _local.writeToken(BackupEngine.pendingTakeoverStorageKey, id);
    await _local.deleteToken(_kPaused);
    _status.set(SyncState.idle);
  }

  /// [liftPause], then backs up straight away.
  Future<void> resume() async {
    await liftPause();
    await flush(manual: true);
  }

  /// [userId]'s deletion was cancelled: it is no longer kept out of the
  /// backup, which was purged when the deletion was requested. The data is
  /// still on the phone, so back it up again now (in the background). A no-op
  /// for an account that is not pending.
  Future<void> onDeletionCancelled(String userId) async {
    final owed = await _readRecord();
    // Not pending (e.g. a status read that sees no deletion): nothing to undo.
    if (owed.unreadable || !owed.accounts.contains(userId)) return;
    await _local.deleteToken(_kCleanInMain);
    final left = owed.accounts.difference({userId});
    if (left.isEmpty) {
      await _local.deleteToken(_kPendingPurge);
    } else {
      await _saveRecord(accounts: left, erased: owed.erased.difference({userId}), done: false);
    }
    if ((await _settings()).enabled) _inBackground(flush(manual: true));
  }

  Future<void> _forgetLastSuccess() async {
    await _local.deleteToken(lastSuccessStorageKey);
    await _local.deleteToken(healthStorageKey);
    await _local.deleteToken(_kDirty);
    await _local.deleteToken(_kLastBytes);
  }

  Future<_Pending> _readRecord() async {
    final raw = await _local.readToken(_kPendingPurge);
    if (raw == null) return _Pending.none;
    Set<String> ids(Object? v) => ((v as List<dynamic>?) ?? const []).whereType<String>().toSet();
    try {
      final json = jsonDecode(raw) as Map<String, dynamic>;
      return _Pending(
        accounts: ids(json['accounts']),
        erased: ids(json['erased']),
        done: json['done'] == true,
      );
    } on Object {
      return _Pending.unreadableRecord;
    }
  }

  Future<void> _saveRecord({required Set<String> accounts, required Set<String> erased, required bool done}) =>
      accounts.isEmpty
          ? _local.deleteToken(_kPendingPurge)
          : _local.writeToken(
              _kPendingPurge,
              jsonEncode({'accounts': accounts.toList(), 'erased': erased.toList(), 'done': done}),
            );

  /// This phone's backup in [target] and every other copy it wrote or kept
  /// go, with their keys. Returns whether the backup in [target] did: one
  /// that another phone writes now is left to it unless [evenIfTakenOver].
  Future<bool> _eraseAllCopies(BackupTarget target, {required bool evenIfTakenOver}) async {
    final engine = _engineFor(target);
    final id = await engine.backupId();
    final isDeleted = await engine.deleteAll(evenIfTakenOver: evenIfTakenOver);
    final current = id == null ? null : _Copy(target, id);
    if (current != null) await _untrack(current);
    await _deleteOtherCopies(keep: current);
    return isDeleted;
  }

  /// Deletes every tracked copy except [keep], untracking each once it is
  /// gone (so a failure part-way keeps only what is left). A copy's synced
  /// key goes with it unless [keep] is the same backup in another store.
  /// The copy in [second] stays too: its own run clears it.
  Future<void> _deleteOtherCopies({required _Copy? keep, BackupTarget? second}) async {
    final others = (await _ourCopies()).where((c) => c != keep && (c.target != second || c.id != keep?.id)).toList();
    await Future.forEach(others, (c) async {
      await _engineFor(c.target).deleteCopy(c.id, forgetKey: c.id != keep?.id);
      await _untrack(c);
    });
  }

  /// The tracked copies of this backup's account; one recorded before
  /// accounts were counts as its.
  Future<Set<_Copy>> _ourCopies() async {
    final owner = await _ownerId();
    return (await _copies()).where((c) => owner == null || c.account == null || c.account == owner).toSet();
  }

  Future<_Copy> _ours(BackupTarget target, String id) async => _Copy(target, id, account: await _ownerId());

  /// Records [account] on the copies that name none.
  Future<void> _tagCopies(String account) async =>
      _saveCopies((await _copies()).map((c) => c.account == null ? c.of(account) : c).toSet());

  /// The copies this phone wrote or kept, with the account each is of:
  /// `[{"target": name, "id": id, "account": id}]` under [_kCopies]. An unreadable record counts as none (the current
  /// copy is still reached through the key vault).
  Future<Set<_Copy>> _copies() async {
    final raw = await _local.readToken(_kCopies);
    if (raw == null) return {};
    try {
      return (jsonDecode(raw) as List<dynamic>).whereType<Map<String, dynamic>>().map(_Copy.fromJson).nonNulls.toSet();
    } on Object {
      return {};
    }
  }

  Future<void> _saveCopies(Set<_Copy> copies) => copies.isEmpty
      ? _local.deleteToken(_kCopies)
      : _local.writeToken(_kCopies, jsonEncode(copies.map((c) => c.toJson()).toList()));

  Future<void> _track(_Copy copy) async {
    final copies = await _copies();
    final known = copies.lookup(copy);
    if (known != null && known.account == copy.account) return;
    await _saveCopies(copies.where((c) => c != copy).toSet()..add(copy));
  }

  Future<void> _untrack(_Copy copy) async {
    final copies = await _copies();
    if (copies.remove(copy)) await _saveCopies(copies);
  }

  Future<void> _markErased(Set<String> ids) async {
    final owed = await _readRecord();
    if (owed.unreadable) return;
    await _saveRecord(accounts: owed.accounts, erased: {...owed.erased, ...ids}, done: owed.done);
  }

  /// The pending deletions as they apply now. An account with no data left
  /// on the phone has been deleted for good, and drops out of the record (the
  /// record goes when none is left) only once its erasure from the cloud
  /// copy is confirmed (`erased` or `done`); until then it stays pending so a
  /// run still purges it. If every account that still has data is pending,
  /// the whole copy is to be erased; otherwise the pending accounts are left
  /// out of runs. When the phone's accounts cannot be read, or none can be
  /// seen while some stay pending, the result is [_Pending.unknown]: nothing
  /// is dropped and nothing runs.
  Future<_Pending> _resolve() async {
    final owed = await _readRecord();
    final owner = await _ownerId();
    if (owner != null) return _resolveOwned(owed, owner);
    if (owed.unreadable || owed.accounts.isEmpty) return owed;
    final Set<String> owners;
    try {
      owners = await _localOwners();
    } on Object {
      return owed.asUnknown();
    }
    // The whole copy is already erased and no account has data left: every
    // deletion went through, nothing is owed any more.
    if (owners.isEmpty && owed.done) {
      await _local.deleteToken(_kPendingPurge);
      await _local.deleteToken(_kDirty);
      return _Pending.settledEmpty;
    }
    // Otherwise no account visible (e.g. the database is closed for a
    // restore) is not evidence that any was deleted: decide nothing, write
    // nothing.
    if (owners.isEmpty) return owed.asUnknown();
    final confirmed = owed.done ? owed.accounts : owed.erased;
    final gone = owed.accounts.difference(owners).intersection(confirmed);
    final left = owed.accounts.difference(gone);
    if (left.isEmpty) {
      await _local.deleteToken(_kPendingPurge);
      return _Pending.none;
    }
    final live = left.intersection(owners);
    final whole = live.isNotEmpty && owners.difference(live).isEmpty;
    final erased = owed.erased.intersection(left);
    // A new account since the whole copy was deleted: the copy is rebuilt.
    final done = owed.done && whole;
    if (left.length != owed.accounts.length || done != owed.done) {
      await _saveRecord(accounts: left, erased: erased, done: done);
    }
    return _Pending(accounts: left, erased: erased, done: done, wholeErase: whole);
  }

  /// [_resolve] for the backup of one account: only [owner]'s own deletion
  /// concerns it, whoever else has data here (see [_eraseDeletedOthers]).
  Future<_Pending> _resolveOwned(_Pending owed, String owner) async {
    if (owed.unreadable) return owed;
    final here = await _ownersIfKnown();
    if (owed.accounts.contains(owner)) {
      if (owed.done && here != null && !here.contains(owner)) {
        await _local.deleteToken(_kDirty);
        return _Pending.settledEmpty;
      }
      return _Pending(
        accounts: {owner},
        erased: owed.erased.intersection({owner}),
        done: owed.done,
        wholeErase: true,
      );
    }
    if (here == null) return _Pending.none.asUnknown();
    // Its data is not here though someone else's is, and was backed up: it
    // may be moving to a new id. Never written over with nothing.
    final isAway = here.isNotEmpty && !here.contains(owner);
    if (isAway && await _local.readToken(lastSuccessStorageKey) != null) return _Pending.none.asUnknown();
    return _Pending.none;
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

/// Whether the backup's key syncs by itself ([BackupService.keySyncs]); the
/// recovery key is offered only when it does not. Invalidate to ask again.
final backupKeySyncsProvider = FutureProvider<bool?>((ref) => ref.watch(backupServiceProvider).keySyncs());

/// Whether the backup needs a password ([BackupService.passwordRequired]).
final backupPasswordRequiredProvider =
    FutureProvider<bool>((ref) => ref.watch(backupServiceProvider).passwordRequired());

/// This phone's recovery key ([BackupService.recoveryKeyStatus]).
/// Invalidated after a key is made, saved or removed.
final recoveryKeyStatusProvider = FutureProvider<({bool set, DateTime? savedAt})>(
  (ref) => ref.watch(backupServiceProvider).recoveryKeyStatus(),
);

/// The last weekly check ([BackupService.lastHealthCheck]). Invalidated
/// after a check.
final backupHealthCheckProvider = FutureProvider<BackupHealthCheck?>(
  (ref) => ref.watch(backupServiceProvider).lastHealthCheck(),
);

/// The record of pending deletions (see `BackupService._kPendingPurge`) as
/// resolved against the accounts still on the phone.
/// The second backup as it last stood.
typedef _Second = ({BackupTarget target, DateTime? at, int? bytes, SyncState state, String? message, bool owesKeys});

class _Pending {
  const _Pending({
    this.accounts = const {},
    this.erased = const {},
    this.done = false,
    this.wholeErase = false,
    this.unknown = false,
    this.unreadable = false,
    this.nothingLeft = false,
  });

  final bool nothingLeft;

  static const none = _Pending();
  static const unreadableRecord = _Pending(unreadable: true);

  /// The record was just dropped: the whole copy is erased and no account
  /// has data left on the phone, so there is nothing to back up now.
  static const settledEmpty = _Pending(nothingLeft: true);

  final Set<String> accounts;
  final Set<String> erased;
  final bool done;
  final bool wholeErase;

  /// The phone's accounts could not be told: run nothing.
  final bool unknown;

  _Pending asUnknown() => _Pending(accounts: accounts, erased: erased, done: done, unknown: true);
  final bool unreadable;

  /// The accounts to leave out of the copy.
  Set<String> get excluded => accounts;
}

/// The phone's accounts, or the backup's own among them, cannot be told.
class _OwnersUnknown implements Exception {
  const _OwnersUnknown();
}

/// One copy of a backup: backup [id] in [target], of [account] (null when
/// that was not recorded; it does not tell two copies apart).
@immutable
class _Copy {
  const _Copy(this.target, this.id, {this.account});

  static final _validId = RegExp(r'^[A-Za-z0-9-]+$');

  static _Copy? fromJson(Map<String, dynamic> json) {
    final target = BackupTarget.values.asNameMap()[json['target']];
    final id = json['id'];
    return target == null || id is! String || !_validId.hasMatch(id)
        ? null
        : _Copy(target, id, account: json['account'] as String?);
  }

  final BackupTarget target;
  final String id;
  final String? account;

  _Copy of(String account) => _Copy(target, id, account: account);

  Map<String, String> toJson() => {'target': target.name, 'id': id, if (account case final a?) 'account': a};

  @override
  bool operator ==(Object other) => other is _Copy && other.target == target && other.id == id;

  @override
  int get hashCode => Object.hash(target, id);
}
