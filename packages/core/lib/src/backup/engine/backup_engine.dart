import 'dart:async';
import 'dart:convert';
import 'dart:io' show File;
import 'dart:typed_data';

import 'package:uuid/uuid.dart';

import '../../data_source/file_store.dart';
import '../../secure_storage/secure_storage_wrapper.dart';
import '../backup_exceptions.dart';
import '../backup_service.dart' show BackupTarget;
import '../keys/backup_key_vault.dart';
import '../keys/backup_keys.dart';
import '../keys/recovery_key.dart';
import '../manifest/backup_manifest.dart';
import '../manifest/backup_retention.dart';
import '../storage_usage.dart' show BackupContents;
import '../store/backup_store.dart';
import 'backup_run_lock.dart';
import 'db_snapshotter.dart';
import 'vault_backup.dart';

/// Supplies the accounts recorded in the manifest.
// An injectable port, not a function, so implementations can hold state.
// ignore: one_member_abstracts
abstract interface class BackupAccountsReader {
  Future<List<ManifestAccount>> accounts();
}

/// This installation, as written into the manifest header.
class DeviceIdentity {
  const DeviceIdentity({
    required this.installId,
    required this.model,
    required this.platform,
    required this.appVersion,
  });

  final String installId;
  final String model;

  /// 'ios' | 'android'.
  final String platform;
  final String appVersion;
}

/// Outcome of one [BackupEngine.run].
sealed class BackupRunResult {
  const BackupRunResult();
}

class BackupCompleted extends BackupRunResult {
  const BackupCompleted(this.at, this.totalBytes, this.filesUploaded, {this.backupId, this.collected = true});

  final DateTime at;

  /// The backup written (null only from test doubles).
  final String? backupId;

  /// Garbage collection finished: no object outside the new manifest (e.g.
  /// an older generation of a purged account) is left in the store.
  final bool collected;

  /// DB snapshot bytes plus the plaintext bytes of every distinct file object.
  final int totalBytes;

  /// File objects newly uploaded by this run.
  final int filesUploaded;
}

/// Another installation writes this backup; nothing was uploaded.
class BackupOwnedElsewhere extends BackupRunResult {
  const BackupOwnedElsewhere(this.deviceModel, this.lastAt);

  final String deviceModel;
  final DateTime lastAt;
}

/// A password is required but no wrapped key exists yet; nothing was uploaded.
class BackupNeedsPassword extends BackupRunResult {
  const BackupNeedsPassword();
}

/// Too little local space for the DB snapshot; nothing was uploaded.
class BackupInsufficientSpace extends BackupRunResult {
  const BackupInsufficientSpace(this.neededBytes);

  final int neededBytes;
}

/// Another isolate or process (e.g. the OS background task) is running a
/// backup operation; nothing was done.
class BackupBusy extends BackupRunResult {
  const BackupBusy();
}

/// One copy in the backup's history (`backup.jsx` BkHistory row).
class BackupVersion {
  const BackupVersion({
    required this.generation,
    required this.sizeBytes,
    required this.latest,
    this.createdAt,
    this.deviceModel,
    this.beforeRestore = false,
    this.cloud,
  });

  /// The same copy, known to be in [cloud].
  BackupVersion inCloud(BackupTarget cloud) => BackupVersion(
        generation: generation,
        sizeBytes: sizeBytes,
        latest: latest,
        createdAt: createdAt,
        deviceModel: deviceModel,
        beforeRestore: beforeRestore,
        cloud: cloud,
      );

  /// Where it is, when that is not the main backup's cloud: each cloud counts
  /// its generations for itself.
  final BackupTarget? cloud;

  /// Pass to `RestoreEngine.restore` / `merge` to restore this copy.
  final int generation;

  /// When it was made; null for an old copy written before history (the
  /// latest always has one: the manifest's own time).
  final DateTime? createdAt;
  final int sizeBytes;

  /// The phone that made it, when recorded.
  final String? deviceModel;

  /// The newest copy (what a plain restore brings back).
  final bool latest;

  /// The phone as it was just before a restore replaced it.
  final bool beforeRestore;
}

/// What the weekly check found ([BackupEngine.verify]).
enum BackupHealth {
  /// The manifest opened, the newest database snapshot opened with its key,
  /// and every file it needs is in the cloud.
  restorable,

  /// Something the newest copy needs is missing or does not open.
  problem,
}

/// A recovery key made by [BackupEngine.setRecoveryKey], to show once.
///
/// It does not open the backup yet: the previous key (if any) keeps working
/// until the patient confirms they saved this one
/// ([BackupEngine.markRecoveryKeySaved]), so a key nobody saw never replaces
/// one somebody saved.
class NewRecoveryKey {
  const NewRecoveryKey(this.key);

  final RecoveryKey key;
}

/// This phone's record of its backup's recovery key
/// ([BackupEngine.recoveryKeyStorageKey]).
class _RecoveryRecord {
  const _RecoveryRecord({this.active, this.revoked = false, this.savedAt, this.pending});

  /// The slot this phone wrote (its saved key), if any.
  final WrappedKey? active;

  /// Removed on purpose: no slot, whatever the header says.
  final bool revoked;
  final DateTime? savedAt;

  /// A key made and shown but not yet confirmed as saved.
  final WrappedKey? pending;

  /// This phone decided the slot (a saved key or a removal); otherwise the
  /// header's slot is carried.
  bool get decided => revoked || active != null;
}

/// Backups are paused on this phone ([BackupEngine.pausedStorageKey], e.g.
/// its data is being removed); no manifest was written.
class BackupPaused extends BackupRunResult {
  const BackupPaused();
}

/// Performs one backup run against a [BackupStore]: files, then the DB
/// snapshot, then the manifest (last), then garbage collection.
///
/// Errors before the manifest write propagate and leave the previous manifest
/// untouched. GC errors after it are swallowed: the backup is already safe and
/// orphans are collected by the next run.
///
/// Only one [run] may be in flight; a second concurrent call throws
/// [StateError]. [setPassword], [deleteAll] and [startSeparateBackup] queue
/// behind any operation in progress.
///
/// Across isolates and processes every operation holds a [BackupRunLock] on
/// `lockFile` (shared by all engines of the app): two overlapping runs would
/// each garbage-collect the other's fresh objects. [run] returns [BackupBusy]
/// when the lock is held elsewhere; the other operations wait up to
/// `lockWait` for it, then throw [BackupBusyException].
///
/// `schemaVersion` is the app's DB schema version (drift `schemaVersion`),
/// recorded per generation so restore can refuse newer backups.
///
/// The local wrapped key (`balsm.backup.wrapped_key`, JSON
/// `{backupId, wrappedKey}`) is the source of truth for the owning device:
/// every run writes it into the header, so a [setPassword] whose manifest
/// rewrite failed is repaired by the next run. A local key bound to another
/// backupId is ignored and deleted. A takeover run (the manifest names another
/// install) adopts the header's key instead, so the previous owner's latest
/// password survives. The header's key is also carried when no local key
/// exists. Never logs keys, file names or data.
class BackupEngine {
  BackupEngine({
    required BackupStore store,
    required BackupKeyVault keyVault,
    required DbSnapshotter db,
    required UserFileStore vault,
    required BackupAccountsReader accounts,
    required DeviceIdentity device,
    required SecureStorageWrapper local,
    required Future<int> Function() freeBytes,
    required int schemaVersion,
    required File lockFile,
    Duration lockWait = const Duration(minutes: 2),
    Future<Set<String>> Function()? leftFiles,
    void Function(int done, int total)? onProgress,
    DateTime Function()? now,
  })  : _lock = BackupRunLock(lockFile),
        _lockWait = lockWait,
        _store = store,
        _keyVault = keyVault,
        _db = db,
        _vault = vault,
        _accounts = accounts,
        _device = device,
        _local = local,
        _freeBytes = freeBytes,
        _schemaVersion = schemaVersion,
        _leftFiles = leftFiles,
        _onProgress = onProgress,
        _now = now ?? DateTime.now;

  static const wrappedKeyStorageKey = 'balsm.backup.wrapped_key';

  /// JSON `{backupId, wrappedKey?, savedAt?, revoked?}`: this phone's
  /// recovery-key slot for its backup, the source of truth every run writes
  /// into the header (like [wrappedKeyStorageKey]). `revoked` means no slot
  /// (so a revoke whose manifest rewrite failed is not undone by carrying
  /// the header's); `savedAt` is when the patient said they saved the key.
  /// Never holds the key itself.
  static const recoveryKeyStorageKey = 'balsm.backup.recovery_wrapped_key';
  static const pendingTakeoverStorageKey = 'balsm.backup.pending_takeover';

  /// '1' while backups are paused (`BackupService.pauseAutomatic`). Read by
  /// every run under the lock, in whichever isolate it runs, right before the
  /// database export and again right before the manifest write.
  static const pausedStorageKey = 'balsm.backup.paused';

  final BackupRunLock _lock;
  final Duration _lockWait;
  final BackupStore _store;
  final BackupKeyVault _keyVault;
  final DbSnapshotter _db;
  final UserFileStore _vault;
  final BackupAccountsReader _accounts;
  final DeviceIdentity _device;
  final SecureStorageWrapper _local;
  final Future<int> Function() _freeBytes;
  final int _schemaVersion;

  /// Files no record uses, waiting to be deleted (`LeftFiles.waiting`).
  final Future<Set<String>> Function()? _leftFiles;
  final void Function(int done, int total)? _onProgress;
  final DateTime Function() _now;

  Future<void> _tail = Future.value();
  bool _running = false;

  /// [beforeRestore]: the generation written is the phone as it is just
  /// before a restore replaces it; history keeps it for its whole window.
  /// [isSecond]: the copy in the patient's second cloud; the takeover a
  /// restore left pending belongs to the main one and is not used up here.
  /// [keysChanged]: the password was changed or removed on this phone since
  /// that copy was written, so its header's is never carried on.
  /// [keepGeneration]: an older generation this run must not drop (the copy
  /// about to be restored), even if history would let it go now.
  /// [keepHistory]: the erasure of [purgeAccounts] is already confirmed (an
  /// earlier run left them out and collected every older copy), so history
  /// is kept as usual; otherwise a run with [purgeAccounts] keeps no older
  /// generation.
  /// [account]: whose backup this is; no other account is named in it. Null:
  /// every account on the phone.
  /// [otherAccounts]: the accounts whose rows and files are never put in it,
  /// asked again right before the database is copied, as one may have signed
  /// in since. Nothing is owed for them, so history stays as it is.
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
  }) {
    if (_running) return Future.error(StateError('backup already running'));
    _running = true;
    return _exclusive(() async {
      if (!await _lock.tryAcquire()) return const BackupBusy();
      try {
        return await _run(
          passwordRequired: passwordRequired,
          purgeAccounts: purgeAccounts,
          takeOver: takeOver,
          beforeRestore: beforeRestore,
          keepGeneration: keepGeneration,
          keepHistory: keepHistory,
          isSecond: isSecond,
          keysChanged: keysChanged,
          account: account,
          otherAccounts: otherAccounts ?? () async => const {},
        );
      } on _TakenOver catch (e) {
        // Another phone restored this backup meanwhile and writes it now:
        // what it wrote stands, as in a run started after that.
        await _local.deleteToken(recoveryKeyStorageKey);
        return BackupOwnedElsewhere(e.by.deviceModel, e.by.createdAt);
      } on _LockLost {
        // Taken over mid-run (e.g. this app was suspended): nothing more was
        // written; the other holder's run stands.
        return const BackupBusy();
      } on _Paused {
        // Paused (e.g. the phone's data is being removed): the backup in the
        // cloud stays as it was.
        return const BackupPaused();
      } finally {
        await _lock.release();
        await _closeStore();
      }
    }).whenComplete(() => _running = false);
  }

  /// Wraps the master key with [password] (null removes the wrapped key),
  /// stores it locally and, when a manifest exists, re-encodes it with the
  /// new header. DB and file objects are not touched. Throws [StateError]
  /// when the manifest belongs to another install: only the owner may change
  /// the password. A backup this phone has just restored (its takeover is
  /// pending) counts as its own: the header is adopted, names this install
  /// from now on, and the pending takeover is done.
  Future<void> setPassword(String? password) => _exclusiveLocked(() => _setPassword(password));

  /// Removes the password once [current] is shown to be it: it must unwrap
  /// this phone's wrapped key (else the manifest's) to this phone's master
  /// key. Throws [BackupDecryptException] otherwise, changing nothing; with
  /// no password set there is nothing to remove.
  Future<void> removePassword(String current) => _exclusiveLocked(() async {
        if (await _isPassword(current)) await _setPassword(null);
      });

  /// Whether [password] opens this phone's backup; true when the backup has
  /// no password. Changes nothing.
  Future<bool> checkPassword(String password) async {
    try {
      await _isPassword(password);
      return true;
    } on BackupDecryptException {
      return false;
    }
  }

  /// False when there is no password to check. Throws
  /// [BackupDecryptException] when [password] is not it.
  Future<bool> _isPassword(String password) async {
    final vaulted = await _keyVault.read();
    if (vaulted == null) return false;
    var wrapped = await _localWrappedKey(vaulted.backupId);
    if (wrapped == null) {
      final bytes = await _store.get(BackupPaths.manifest(vaulted.backupId));
      wrapped = bytes == null ? null : ManifestCodec.readHeader(bytes).wrappedKey;
    }
    if (wrapped == null) return false;
    final master = await unwrapMaster(wrapped, password);
    if (master.length != vaulted.master.length ||
        !Iterable<int>.generate(master.length).every((i) => master[i] == vaulted.master[i])) {
      throw const BackupDecryptException('password opens another key');
    }
    return true;
  }

  Future<void> _setPassword(String? password) async {
    final vaulted = await _ensureKey();
    final path = BackupPaths.manifest(vaulted.backupId);
    final bytes = await _store.get(path);
    final takingOver = bytes != null && ManifestCodec.readHeader(bytes).deviceInstallId != _device.installId;
    if (takingOver && await _local.readToken(pendingTakeoverStorageKey) != vaulted.backupId) {
      throw StateError('backup is owned by another device');
    }
    final wrapped = password == null ? null : await wrapMaster(vaulted.master, password);
    if (bytes == null) return _writeLocalWrappedKey(vaulted.backupId, wrapped);
    final manifestKey = await BackupKeys(vaulted.master).manifestKey();
    final current = await ManifestCodec.decode(bytes, manifestKey);
    final h = current.header;
    final header = ManifestHeader(
      createdAt: h.createdAt,
      deviceInstallId: takingOver ? _device.installId : h.deviceInstallId,
      deviceModel: takingOver ? _device.model : h.deviceModel,
      platform: takingOver ? _device.platform : h.platform,
      appVersion: takingOver ? _device.appVersion : h.appVersion,
      wrappedKey: wrapped,
      sizeBytes: h.sizeBytes,
      ownerTags: await backupOwnerTags(current.accounts),
      recoveryKey: await _recoverySlot(vaulted.backupId, h.recoveryKey),
    );
    final encoded = await ManifestCodec.encode(
      BackupManifest(header: header, accounts: current.accounts, generations: current.generations),
      manifestKey,
    );
    // Authenticated (decoded) before anything local changes. Not written to
    // the cloud, it is not changed here either: the caller says so, and a
    // later run must not bring the change in after all.
    final before = await _localWrappedKey(vaulted.backupId);
    await _writeLocalWrappedKey(vaulted.backupId, wrapped);
    try {
      // Lease check; see the note on _ensureHeld.
      await _ensureHeld();
      await _ensureStillOurs(vaulted.backupId, h);
      await _store.put(path, encoded);
    } on _TakenOver {
      await _writeLocalWrappedKey(vaulted.backupId, before);
      throw StateError('backup is owned by another device');
    } on Object {
      await _writeLocalWrappedKey(vaulted.backupId, before);
      rethrow;
    }
    if (takingOver) await _local.deleteToken(pendingTakeoverStorageKey);
  }

  /// Makes a new recovery key for this phone's backup, replacing any earlier
  /// one, and returns it to show once (it is never stored: only the master
  /// key wrapped under it is). Only the backup's owner may change it (see
  /// [setPassword]).
  ///
  /// Two steps, so a key that never reached the patient can never be the
  /// only one: this makes it and keeps it on this phone as pending (wrapped
  /// only); [markRecoveryKeySaved] makes it the backup's key. Until then any
  /// earlier key keeps working; making another key drops the pending one.
  Future<NewRecoveryKey> setRecoveryKey() async {
    final key = RecoveryKey.generate();
    await _exclusiveLocked(() async {
      final vaulted = await _ensureKey();
      await _ensureOwner(vaulted.backupId);
      final wrapped = await wrapMaster(vaulted.master, key.value);
      final current = await _localRecovery(vaulted.backupId) ?? const _RecoveryRecord();
      await _writeRecovery(
        vaulted.backupId,
        _RecoveryRecord(active: current.active, revoked: current.revoked, savedAt: current.savedAt, pending: wrapped),
      );
    });
    return NewRecoveryKey(key);
  }

  /// Removes the recovery-key slot: the backup no longer opens with any
  /// recovery key. Recorded on this phone first (so a failed rewrite is
  /// finished by the next backup), then the manifest is rewritten.
  /// Returns whether the backup was rewritten; false: the old key opens it
  /// until the next run.
  Future<bool> revokeRecoveryKey() async {
    var isRewritten = false;
    await _exclusiveLocked(() async {
      final vaulted = await _ensureKey();
      await _ensureOwner(vaulted.backupId);
      await _writeRecovery(vaulted.backupId, const _RecoveryRecord(revoked: true));
      isRewritten = await _rewriteKeys(vaulted, recovery: null);
    });
    return isRewritten;
  }

  /// "I've saved the key somewhere safe": the key [setRecoveryKey] made
  /// becomes the backup's recovery key, replacing any earlier one. Recorded on
  /// this phone first (every run writes it), then the manifest is rewritten
  /// so it opens the backup straight away (`applied`; false: the next backup
  /// puts it in, the earlier key works until then). Null when no key is
  /// waiting. Only the backup's owner may do it.
  Future<({DateTime at, bool applied})?> markRecoveryKeySaved() async {
    ({DateTime at, bool applied})? result;
    await _exclusiveLocked(() async {
      final vaulted = await _keyVault.read();
      if (vaulted == null) return;
      final pending = (await _localRecovery(vaulted.backupId))?.pending;
      if (pending == null) return;
      await _ensureOwner(vaulted.backupId);
      final at = _now();
      await _writeRecovery(vaulted.backupId, _RecoveryRecord(active: pending, savedAt: at));
      result = (at: at, applied: await _rewriteKeys(vaulted, recovery: pending));
    });
    return result;
  }

  /// This phone's recovery key: whether one is set for its backup, and when
  /// the patient said they saved it. Reads the phone only.
  Future<({bool set, DateTime? savedAt})> recoveryKeyStatus() async {
    final vaulted = await _keyVault.read();
    if (vaulted == null) return (set: false, savedAt: null);
    final slot = await _localRecovery(vaulted.backupId);
    return (set: slot?.active != null, savedAt: slot?.savedAt);
  }

  /// The copies in this phone's backup, newest first (`BkHistory`). Empty
  /// when the phone has no backup yet. Read-only: takes no lock. Throws when
  /// the store cannot be read or the manifest does not open.
  Future<List<BackupVersion>> history() async {
    try {
      final vaulted = await _keyVault.read();
      if (vaulted == null) return const [];
      final bytes = await _store.get(BackupPaths.manifest(vaulted.backupId));
      if (bytes == null) return const [];
      final manifest = await ManifestCodec.decode(bytes, await BackupKeys(vaulted.master).manifestKey());
      return manifest.generations.indexed
          .map(
            (e) => BackupVersion(
              generation: e.$2.generation,
              createdAt: e.$2.createdAt ?? (e.$1 == 0 ? manifest.header.createdAt : null),
              sizeBytes: e.$2.sizeBytes,
              deviceModel: e.$2.deviceModel ?? (e.$1 == 0 ? manifest.header.deviceModel : null),
              latest: e.$1 == 0,
              beforeRestore: e.$2.beforeRestore,
            ),
          )
          .toList();
    } finally {
      await _closeStore();
    }
  }

  /// The weekly check that the backup can really be restored, done quietly:
  /// the manifest is downloaded and decrypted, the newest database snapshot
  /// is downloaded and opened with its key (on a temporary file, deleted
  /// again; nothing on the phone changes), and every file object it needs is
  /// listed in the store. Null when this phone has no backup in this store.
  /// Store or network failures throw: the check could not be made, which is
  /// not a problem with the backup.
  Future<BackupHealth?> verify() async {
    try {
      final vaulted = await _keyVault.read();
      if (vaulted == null) return null;
      final id = vaulted.backupId;
      final keys = BackupKeys(vaulted.master);
      final bytes = await _store.get(BackupPaths.manifest(id));
      if (bytes == null) return null;
      final BackupManifest manifest;
      try {
        manifest = await ManifestCodec.decode(bytes, await keys.manifestKey());
      } on BackupDecryptException {
        return BackupHealth.problem;
      }
      final latest = manifest.generations.firstOrNull;
      final gen = latest == null ? null : int.tryParse(latest.dbObject);
      if (latest == null || gen == null) return BackupHealth.problem;
      final snapshot = await _store.get(BackupPaths.db(id, gen));
      if (snapshot != null && !await latest.wrote(snapshot)) return BackupHealth.problem;
      if (snapshot == null || !await _db.canOpen(snapshot, await keys.snapshotKey())) return BackupHealth.problem;
      final filesPrefix = BackupPaths.file(id, '');
      final stored = (await _store.list(filesPrefix)).map((p) => p.substring(filesPrefix.length)).toSet();
      final complete = latest.files.values.every((f) => stored.contains(f.objectName));
      return complete ? BackupHealth.restorable : BackupHealth.problem;
    } finally {
      await _closeStore();
    }
  }

  /// Size of the backup in the store: the newest generation's database plus
  /// its files, from the manifest. Null when there is no backup, no key, or
  /// the manifest cannot be read; never throws. Read-only: takes no lock.
  Future<int?> storedBytes() async => switch (await contents()) {
        null => null,
        final c => c.dbBytes + c.files.values.fold<int>(0, (a, b) => a + b),
      };

  /// What the newest copy holds, as [storedBytes] counts it; null likewise.
  Future<BackupContents?> contents() async {
    try {
      final vaulted = await _keyVault.read();
      if (vaulted == null) return null;
      final bytes = await _store.get(BackupPaths.manifest(vaulted.backupId));
      if (bytes == null) return null;
      final manifest = await ManifestCodec.decode(bytes, await BackupKeys(vaulted.master).manifestKey());
      final latest = manifest.generations.firstOrNull;
      return latest == null
          ? null
          : (dbBytes: latest.dbBytes, files: latest.files.map((name, f) => MapEntry(name, f.bytes)));
    } on Object {
      return null;
    } finally {
      await _closeStore();
    }
  }

  /// Releases the store's connection after an operation; never throws (the
  /// operation's own outcome stands).
  Future<void> _closeStore() async {
    try {
      await _store.close();
    } on Object {
      // Nothing to release, or it is already gone.
    }
  }

  /// Deletes this backup's objects, legacy objects and every local copy of
  /// the key material (vault, wrapped key, pending takeover). A backup that
  /// another install writes now is left to it, with its synced key, unless
  /// [evenIfTakenOver] (the account it holds is being erased).
  /// Returns whether the backup was deleted.
  Future<bool> deleteAll({bool evenIfTakenOver = false}) async {
    var isDeleted = false;
    await _exclusiveLocked(() async {
      isDeleted = await _deleteStored(evenIfTakenOver: evenIfTakenOver);
      await (isDeleted ? _keyVault.delete() : _keyVault.forgetLocal());
      await _local.deleteToken(wrappedKeyStorageKey);
      await _local.deleteToken(recoveryKeyStorageKey);
      await _local.deleteToken(pendingTakeoverStorageKey);
    });
    return isDeleted;
  }

  /// The id of this phone's backup; null when it has none yet.
  Future<String?> backupId() async => (await _keyVault.read())?.backupId;

  /// Deletes backup [backupId] from this store: a copy this phone wrote or
  /// kept, other than the one it backs up to now. A copy another install has
  /// since taken over (its manifest names that install) is left to it. When
  /// [forgetKey], that backup's synced key entry goes too (never pass it for
  /// a backup still in use, e.g. this phone's own id kept in another store).
  Future<void> deleteCopy(String backupId, {required bool forgetKey, bool evenIfTakenOver = false}) =>
      _exclusiveLocked(() async {
        final bytes = evenIfTakenOver ? null : await _store.get(BackupPaths.manifest(backupId));
        if (bytes != null && _ownedElsewhere(bytes)) return;
        await _deleteObjects(backupId);
        if (forgetKey) await _keyVault.deleteFor(backupId);
      });

  bool _ownedElsewhere(Uint8List manifest) {
    try {
      return ManifestCodec.readHeader(manifest).deviceInstallId != _device.installId;
    } on Object {
      // Unreadable: it is still the copy this phone recorded as its own.
      return false;
    }
  }

  /// Deletes this backup's objects and legacy objects from this store only.
  /// The key material is kept, so the same backup can carry on in another
  /// store (e.g. after switching target, the old target's copy goes). A
  /// backup that another install writes now is left to it (false), unless
  /// [evenIfTakenOver].
  Future<bool> deleteStoredBackup({bool evenIfTakenOver = false}) async {
    var isDeleted = false;
    await _exclusiveLocked(() async => isDeleted = await _deleteStored(evenIfTakenOver: evenIfTakenOver));
    return isDeleted;
  }

  Future<bool> _deleteStored({required bool evenIfTakenOver}) async {
    final id = (await _keyVault.read())?.backupId;
    if (id != null) {
      final bytes = evenIfTakenOver ? null : await _store.get(BackupPaths.manifest(id));
      final isTheirs = bytes != null && _ownedElsewhere(bytes);
      if (isTheirs && await _local.readToken(pendingTakeoverStorageKey) != id) return false;
      await _deleteObjects(id);
    }
    await _deleteLegacy();
    return true;
  }

  /// Deletes every object of backup [id]. The store's listing can lag behind
  /// its writes (CloudKit's query index does, by about a second), so a prefix
  /// delete alone would leave a backup made just before, with its key gone:
  /// what the manifest names is deleted by path as well, before the manifest
  /// itself, so a delete that stops there can still name the rest.
  Future<void> _deleteObjects(String id) async {
    final root = BackupPaths.root(id);
    final listed = await _store.list(root);
    await Future.forEach((await _namedObjects(id)).difference(listed), _heldDelete);
    await _ensureHeld();
    await _store.deletePrefix(root);
    await _heldDelete(BackupPaths.manifest(id));
  }

  /// The snapshots and files backup [id]'s manifest names; none when there is
  /// no manifest or it cannot be opened with the key at hand.
  Future<Set<String>> _namedObjects(String id) async {
    final bytes = await _store.get(BackupPaths.manifest(id));
    final vaulted = await _keyVault.readFor(id);
    if (bytes == null || vaulted == null) return {};
    final BackupManifest manifest;
    try {
      manifest = await ManifestCodec.decode(bytes, await BackupKeys(vaulted.master).manifestKey());
    } on Object {
      return {};
    }
    return manifest.generations
        .expand(
          (g) => [
            '${BackupPaths.root(id)}db/${g.dbObject}',
            ...g.files.values.map((f) => BackupPaths.file(id, f.objectName)),
          ],
        )
        .toSet();
  }

  /// Starts a fresh backup under a new master key and id; the old backup is
  /// left to its owner. The local wrapped key wrapped the old master, so it
  /// is dropped (a password must be set again).
  Future<void> startSeparateBackup() => _exclusiveLocked(() async {
        await _keyVault.write(_newKey());
        await _local.deleteToken(wrappedKeyStorageKey);
        await _local.deleteToken(recoveryKeyStorageKey);
        await _local.deleteToken(pendingTakeoverStorageKey);
      });

  Future<BackupRunResult> _run({
    required bool passwordRequired,
    required Set<String> purgeAccounts,
    required bool takeOver,
    required bool beforeRestore,
    required int? keepGeneration,
    required bool keepHistory,
    required bool isSecond,
    required bool keysChanged,
    required String? account,
    required Future<Set<String>> Function() otherAccounts,
  }) async {
    await _ensureNotPaused();
    final vaulted = await _ensureKey();
    final id = vaulted.backupId;
    final keys = BackupKeys(vaulted.master);

    final previousBytes = await _store.get(BackupPaths.manifest(id));
    final previousHeader = previousBytes == null ? null : ManifestCodec.readHeader(previousBytes);

    if (previousHeader != null &&
        previousHeader.deviceInstallId != _device.installId &&
        !takeOver &&
        await _local.readToken(pendingTakeoverStorageKey) != id) {
      // The other phone may change the recovery key from now on: this
      // phone's record of it no longer describes the backup.
      await _local.deleteToken(recoveryKeyStorageKey);
      return BackupOwnedElsewhere(previousHeader.deviceModel, previousHeader.createdAt);
    }

    final takingOver = previousHeader != null && previousHeader.deviceInstallId != _device.installId;
    final carried = keysChanged ? null : previousHeader;
    final wrappedKey = takingOver ? previousHeader.wrappedKey : await _localWrappedKey(id) ?? carried?.wrappedKey;
    if (passwordRequired && wrappedKey == null) return const BackupNeedsPassword();
    // This phone's recovery record wins (one made after a restore, before
    // this first run took the backup over, included); else the header's.
    final recoveryKey = await _recoverySlot(id, previousHeader?.recoveryKey);

    final sourceBytes = await _db.sourceBytes();
    if (await _freeBytes() < sourceBytes) return BackupInsufficientSpace(sourceBytes);

    final manifestKey = await keys.manifestKey();
    final previous = previousBytes == null ? null : await ManifestCodec.decode(previousBytes, manifestKey);
    // The header is authenticated now; adopt the previous owner's key.
    if (takingOver) await _writeLocalWrappedKey(id, wrappedKey);
    // So the copy in the second cloud, whose header may lack it (its first
    // write after a restore), gets the recovery key too.
    if (!isSecond) await _rememberRecovery(id, recoveryKey);

    // 1. Files.
    final filesPrefix = BackupPaths.file(id, '');
    final stored = (await _store.list(filesPrefix)).map((p) => p.substring(filesPrefix.length)).toSet();
    final previouslyReferenced =
        (previous?.generations ?? const <ManifestGeneration>[]).expand((g) => g.files.values).map((f) => f.objectName);
    final alreadyUploaded = previouslyReferenced.toSet().intersection(stored);
    final files = await uploadVault(
      vault: _vault,
      store: _store,
      backupId: id,
      keys: keys,
      alreadyUploaded: alreadyUploaded,
      excludeOwners: {...purgeAccounts, ...await otherAccounts()},
      leaveOut: await _leftFiles?.call() ?? const {},
      onProgress: _onProgress,
    );

    // 2. DB snapshot.
    final generation = (previous?.generations.firstOrNull?.generation ?? 0) + 1;
    await _ensureNotPaused();
    final snapshot = await _db.export(
      await keys.snapshotKey(),
      excludeOwners: {...purgeAccounts, ...await otherAccounts()},
    );
    final int dbBytes;
    final String dbHash;
    try {
      final bytes = await snapshot.readAsBytes();
      dbBytes = bytes.length;
      dbHash = await ManifestGeneration.hashOf(bytes);
      // Lease check; see the note on _ensureHeld.
      await _ensureHeld();
      // Another phone's next snapshot would have the same number.
      await _ensureStillOurs(id, previousHeader);
      await _store.put(BackupPaths.db(id, generation), bytes);
    } finally {
      // Async on purpose: the sync variant would block the UI isolate.
      // ignore: avoid_slow_async_io
      if (await snapshot.exists()) await snapshot.delete();
    }

    // 3. Manifest, last.
    final at = _now();
    final current = ManifestGeneration(
      generation: generation,
      dbObject: '$generation',
      dbBytes: dbBytes,
      schemaVersion: _schemaVersion,
      files: files,
      createdAt: at,
      deviceModel: _device.model,
      beforeRestore: beforeRestore,
      dbHash: dbHash,
    );
    // History (7 daily + 4 weekly copies, see retainGenerations). Erasure
    // owed: no older generation is kept, so no copy of a deleted account
    // survives anywhere in the history.
    final all = [current, ...?previous?.generations];
    final retained = retainGenerations(all, at);
    // [purgeAccounts] are always left out of the new copy; history is
    // dropped while their erasure is unconfirmed (older copies may still hold
    // them), and kept again once it is ([keepHistory]: every copy since was
    // written without them).
    // Before a restore one of those may be the copy about to be brought back:
    // they stay until that is over, and the erasure stays owed meanwhile.
    final generations = purgeAccounts.isEmpty || keepHistory || beforeRestore
        ? all.where((g) => retained.contains(g) || g.generation == keepGeneration).toList()
        : [current];
    final keepsErased = purgeAccounts.isNotEmpty && !keepHistory && generations.length > 1;
    final distinct = Map.fromEntries(files.values.map((f) => MapEntry(f.objectName, f.bytes)));
    final totalBytes = dbBytes + distinct.values.fold<int>(0, (a, b) => a + b);
    // The accounts included, never a purged (pending-deletion) one; the
    // header tags them so a signed-in phone can find its own backup.
    final accounts = await _manifestAccounts(previous, purgeAccounts, account);
    final manifest = BackupManifest(
      header: ManifestHeader(
        createdAt: at,
        deviceInstallId: _device.installId,
        deviceModel: _device.model,
        platform: _device.platform,
        appVersion: _device.appVersion,
        wrappedKey: wrappedKey,
        sizeBytes: totalBytes,
        ownerTags: await backupOwnerTags(accounts),
        recoveryKey: recoveryKey,
      ),
      accounts: accounts,
      generations: generations,
    );
    final encoded = await ManifestCodec.encode(manifest, manifestKey);
    // A pause that came in during the upload (the phone's data may already
    // be going): the uploaded objects are orphans the next run collects.
    await _ensureNotPaused();
    // Lease check; see the note on _ensureHeld.
    await _ensureHeld();
    await _ensureStillOurs(id, previousHeader);
    await _store.put(BackupPaths.manifest(id), encoded);
    if (!isSecond) await _local.deleteToken(pendingTakeoverStorageKey);

    // 4. GC; failures leave orphans for the next run. Skipped once the lock
    // is lost: the new holder's fresh objects must not be collected.
    var collected = false;
    try {
      if (await _lock.stillHeld()) collected = await _collectGarbage(id, manifest);
    } on Object {
      // The manifest is written and every object it needs exists.
    }

    return BackupCompleted(
      at,
      totalBytes,
      distinct.keys.where((o) => !alreadyUploaded.contains(o)).length,
      backupId: id,
      collected: collected && !keepsErased,
    );
  }

  /// The accounts to record, never the purged ones, and only [account] when
  /// the backup is one account's. When none can be read (e.g. between a
  /// restore and its account being set up) the previous manifest's are
  /// carried: a manifest naming no account could not be restored into one.
  Future<List<ManifestAccount>> _manifestAccounts(
    BackupManifest? previous,
    Set<String> purge,
    String? account,
  ) async {
    bool isIncluded(ManifestAccount a) => account == null || a.id == account;
    final read = (await _accounts.accounts()).where(isIncluded).toList();
    final carried = previous?.accounts ?? const <ManifestAccount>[];
    final source = read.isEmpty ? carried.where(isIncluded) : read;
    return source.where((a) => !purge.contains(a.id)).toList();
  }

  /// Deletes what [manifest] no longer needs. False, nothing deleted, when
  /// another phone has written the manifest since: it needs other objects.
  Future<bool> _collectGarbage(String id, BackupManifest manifest) async {
    final dbPrefix = '${BackupPaths.root(id)}db/';
    final filesPrefix = BackupPaths.file(id, '');
    final keepDb = manifest.generations.map((g) => g.dbObject).toSet();
    final keepFiles = manifest.generations.expand((g) => g.files.values).map((f) => f.objectName).toSet();
    final staleDb = (await _store.list(dbPrefix)).where((p) => !keepDb.contains(p.substring(dbPrefix.length)));
    final staleFiles =
        (await _store.list(filesPrefix)).where((p) => !keepFiles.contains(p.substring(filesPrefix.length)));
    // Listed before this is asked, so nothing written later is in the list.
    final stale = [...staleDb, ...staleFiles];
    final stored = await _store.get(BackupPaths.manifest(id));
    if (stored != null && _ownedElsewhere(stored)) return false;
    await Future.forEach(stale, _heldDelete);
    await _deleteLegacy();
    return true;
  }

  Future<void> _deleteLegacy() async => Future.forEach(await _store.list(BackupPaths.legacyPrefix), _heldDelete);

  /// Deletes [path] only while this engine still owns the lock, so a holder
  /// that lost it stops collecting at once (the new holder's fresh objects
  /// are never touched).
  Future<void> _heldDelete(String path) async {
    await _ensureHeld();
    await _store.delete(path);
  }

  /// The local wrapped key if it is bound to [backupId]; a key for another
  /// backup (or in an unreadable form) is deleted.
  Future<WrappedKey?> _localWrappedKey(String backupId) async {
    final raw = await _local.readToken(wrappedKeyStorageKey);
    if (raw == null) return null;
    try {
      final json = jsonDecode(raw) as Map<String, dynamic>;
      if (json['backupId'] == backupId) return WrappedKey.fromJson(json['wrappedKey'] as Map<String, dynamic>);
    } on Object {
      // Unreadable: treated like a key for another backup.
    }
    await _local.deleteToken(wrappedKeyStorageKey);
    return null;
  }

  /// This phone's recovery record for [backupId]; null when it has none (or
  /// one for another backup, which is deleted).
  Future<_RecoveryRecord?> _localRecovery(String backupId) async {
    final raw = await _local.readToken(recoveryKeyStorageKey);
    if (raw == null) return null;
    try {
      final json = jsonDecode(raw) as Map<String, dynamic>;
      WrappedKey? key(String name) => switch (json[name]) {
            final Map<String, dynamic> m => WrappedKey.fromJson(m),
            _ => null,
          };
      if (json['backupId'] == backupId) {
        return _RecoveryRecord(
          active: key('wrappedKey'),
          revoked: json['revoked'] == true,
          savedAt: DateTime.tryParse(json['savedAt'] as String? ?? '')?.toUtc(),
          pending: key('pending'),
        );
      }
    } on Object {
      // Unreadable: treated like a record for another backup.
    }
    await _local.deleteToken(recoveryKeyStorageKey);
    return null;
  }

  /// The recovery slot to write for [backupId]: this phone's record when it
  /// has one (a revoke included), else the header's [fromHeader].
  Future<WrappedKey?> _recoverySlot(String backupId, WrappedKey? fromHeader) async {
    final local = await _localRecovery(backupId);
    return local == null || !local.decided ? fromHeader : local.active;
  }

  /// Records the recovery key [slot] the backup carries, unless this phone
  /// already has its own record.
  Future<void> _rememberRecovery(String backupId, WrappedKey? slot) async {
    final local = await _localRecovery(backupId);
    if (slot == null || (local?.decided ?? false)) return;
    await _writeRecovery(backupId, _RecoveryRecord(active: slot, pending: local?.pending));
  }

  Future<void> _writeRecovery(String backupId, _RecoveryRecord r) => _local.writeToken(
        recoveryKeyStorageKey,
        jsonEncode({
          'backupId': backupId,
          if (r.revoked) 'revoked': true,
          if (!r.revoked && r.active != null) 'wrappedKey': r.active!.toJson(),
          if (!r.revoked && r.savedAt != null) 'savedAt': r.savedAt!.toUtc().toIso8601String(),
          if (r.pending != null) 'pending': r.pending!.toJson(),
        }),
      );

  /// Throws [StateError] when [backupId]'s manifest names another install
  /// and this phone is not taking it over: only the owner changes its keys.
  Future<void> _ensureOwner(String backupId) async {
    final bytes = await _store.get(BackupPaths.manifest(backupId));
    if (bytes == null) return;
    if (ManifestCodec.readHeader(bytes).deviceInstallId == _device.installId) return;
    if (await _local.readToken(pendingTakeoverStorageKey) == backupId) return;
    throw StateError('backup is owned by another device');
  }

  /// Rewrites the manifest of [vaulted]'s backup with [recovery] in its
  /// recovery slot, nothing else changed. False when there is no manifest
  /// yet, it is not yet this install's (a restored backup before its first
  /// run here), or it could not be written: the next run writes the slot
  /// from this phone's record. A manifest that does not decode throws.
  Future<bool> _rewriteKeys(VaultedKey vaulted, {required WrappedKey? recovery}) async {
    final path = BackupPaths.manifest(vaulted.backupId);
    final Uint8List? bytes;
    try {
      bytes = await _store.get(path);
    } on Object {
      return false;
    }
    if (bytes == null) return false;
    final manifestKey = await BackupKeys(vaulted.master).manifestKey();
    final current = await ManifestCodec.decode(bytes, manifestKey);
    if (current.header.deviceInstallId != _device.installId) return false;
    final encoded = await ManifestCodec.encode(
      BackupManifest(
        header: current.header.withKeys(wrappedKey: current.header.wrappedKey, recoveryKey: recovery),
        accounts: current.accounts,
        generations: current.generations,
      ),
      manifestKey,
    );
    // Lease check; see the note on _ensureHeld.
    await _ensureHeld();
    try {
      await _ensureStillOurs(vaulted.backupId, current.header);
      await _store.put(path, encoded);
      return true;
    } on Object {
      return false;
    }
  }

  Future<void> _writeLocalWrappedKey(String backupId, WrappedKey? key) => key == null
      ? _local.deleteToken(wrappedKeyStorageKey)
      : _local.writeToken(wrappedKeyStorageKey, jsonEncode({'backupId': backupId, 'wrappedKey': key.toJson()}));

  Future<VaultedKey> _ensureKey() async {
    final existing = await _keyVault.read();
    if (existing != null) return existing;
    final created = _newKey();
    await _keyVault.write(created);
    return created;
  }

  static VaultedKey _newKey() => VaultedKey(const Uuid().v4(), BackupKeys.generate().master);

  /// Throws [_LockLost] when another holder has taken the lock over. Called
  /// right before each store write or delete that must not race a new holder.
  ///
  /// Accepted lease limit: the check and the write are not atomic. A put or
  /// delete already in flight when a suspended holder's lock is taken over
  /// can still land afterwards. Full fencing would need conditional writes in
  /// the store (Drive etag / CloudKit change tag), which is out of scope.
  Future<void> _ensureHeld() async {
    if (!await _lock.stillHeld()) throw const _LockLost();
  }

  /// Throws [_TakenOver] when backup [id]'s manifest names another install
  /// that it did not name when it was read ([seen]): that phone has restored
  /// the backup and writes it from now on. The one named in [seen] is the
  /// one this phone is taking over from. Called right before each write that
  /// the other phone's would clash with (the limit of [_ensureHeld] applies).
  Future<void> _ensureStillOurs(String id, ManifestHeader? seen) async {
    final bytes = await _store.get(BackupPaths.manifest(id));
    if (bytes == null) return;
    final now = ManifestCodec.readHeader(bytes);
    if (now.deviceInstallId == _device.installId || now.deviceInstallId == seen?.deviceInstallId) return;
    throw _TakenOver(now);
  }

  /// Throws [_Paused] when backups are paused ([pausedStorageKey]). Called
  /// under the lock, so a pauser that then waits for the lock
  /// ([waitUntilIdle]) knows no run can write a manifest afterwards.
  Future<void> _ensureNotPaused() async {
    if (await _local.readToken(pausedStorageKey) == '1') throw const _Paused();
  }

  /// Returns once no backup operation holds the cross-isolate lock (in this
  /// isolate or another, e.g. the OS background task). Waits up to
  /// `lockWait`, then throws [BackupBusyException].
  Future<void> waitUntilIdle() => _exclusiveLocked(() async {});

  /// [_exclusive], also holding the cross-isolate lock: waits up to
  /// `lockWait` for it, then throws [BackupBusyException].
  Future<void> _exclusiveLocked(Future<void> Function() op) => _exclusive(() async {
        await _acquireWithin(DateTime.now().add(_lockWait));
        try {
          await op();
        } on _LockLost {
          throw const BackupBusyException();
        } finally {
          await _lock.release();
          await _closeStore();
        }
      });

  Future<void> _acquireWithin(DateTime deadline) async {
    if (await _lock.tryAcquire()) return;
    if (DateTime.now().isAfter(deadline)) throw const BackupBusyException();
    await Future<void>.delayed(const Duration(milliseconds: 250));
    return _acquireWithin(deadline);
  }

  /// Runs [op] after every previously queued operation has settled.
  Future<T> _exclusive<T>(Future<T> Function() op) {
    final result = _tail.then((_) => op());
    _tail = result.then<void>((_) {}, onError: (Object _) {});
    return result;
  }
}

class _TakenOver implements Exception {
  const _TakenOver(this.by);

  final ManifestHeader by;
}

class _LockLost implements Exception {
  const _LockLost();
}

class _Paused implements Exception {
  const _Paused();
}
