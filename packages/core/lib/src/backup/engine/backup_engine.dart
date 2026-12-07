import 'dart:async';
import 'dart:convert';
import 'dart:io' show File;
import 'dart:typed_data';

import 'package:uuid/uuid.dart';

import '../../data_source/file_store.dart';
import '../../secure_storage/secure_storage_wrapper.dart';
import '../keys/backup_key_vault.dart';
import '../keys/backup_keys.dart';
import '../manifest/backup_manifest.dart';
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
        _onProgress = onProgress,
        _now = now ?? DateTime.now;

  static const wrappedKeyStorageKey = 'balsm.backup.wrapped_key';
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
  final void Function(int done, int total)? _onProgress;
  final DateTime Function() _now;

  Future<void> _tail = Future.value();
  bool _running = false;

  Future<BackupRunResult> run({
    required bool passwordRequired,
    Set<String> purgeAccounts = const {},
    bool takeOver = false,
  }) {
    if (_running) return Future.error(StateError('backup already running'));
    _running = true;
    return _exclusive(() async {
      if (!await _lock.tryAcquire()) return const BackupBusy();
      try {
        return await _run(passwordRequired: passwordRequired, purgeAccounts: purgeAccounts, takeOver: takeOver);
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
  Future<void> setPassword(String? password) => _exclusiveLocked(() async {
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
        );
        final encoded = await ManifestCodec.encode(
          BackupManifest(header: header, accounts: current.accounts, generations: current.generations),
          manifestKey,
        );
        // Authenticated (decoded) before anything local changes.
        await _writeLocalWrappedKey(vaulted.backupId, wrapped);
        // Lease check; see the note on _ensureHeld.
        await _ensureHeld();
        await _store.put(path, encoded);
        if (takingOver) await _local.deleteToken(pendingTakeoverStorageKey);
      });

  /// Size of the backup in the store: the newest generation's database plus
  /// its files, from the manifest. Null when there is no backup, no key, or
  /// the manifest cannot be read; never throws. Read-only: takes no lock.
  Future<int?> storedBytes() async {
    try {
      final vaulted = await _keyVault.read();
      if (vaulted == null) return null;
      final bytes = await _store.get(BackupPaths.manifest(vaulted.backupId));
      if (bytes == null) return null;
      final manifest = await ManifestCodec.decode(bytes, await BackupKeys(vaulted.master).manifestKey());
      final latest = manifest.generations.firstOrNull;
      return latest == null ? null : latest.dbBytes + latest.files.values.fold<int>(0, (a, f) => a + f.bytes);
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
  /// the key material (vault, wrapped key, pending takeover).
  Future<void> deleteAll() => _exclusiveLocked(() async {
        await _deleteStored();
        await _keyVault.delete();
        await _local.deleteToken(wrappedKeyStorageKey);
        await _local.deleteToken(pendingTakeoverStorageKey);
      });

  /// The id of this phone's backup; null when it has none yet.
  Future<String?> backupId() async => (await _keyVault.read())?.backupId;

  /// Deletes backup [backupId] from this store: a copy this phone wrote or
  /// kept, other than the one it backs up to now. A copy another install has
  /// since taken over (its manifest names that install) is left to it. When
  /// [forgetKey], that backup's synced key entry goes too (never pass it for
  /// a backup still in use, e.g. this phone's own id kept in another store).
  Future<void> deleteCopy(String backupId, {required bool forgetKey}) => _exclusiveLocked(() async {
        final bytes = await _store.get(BackupPaths.manifest(backupId));
        if (bytes != null && _ownedElsewhere(bytes)) return;
        await _ensureHeld();
        await _store.deletePrefix(BackupPaths.root(backupId));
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
  /// store (e.g. after switching target, the old target's copy goes).
  Future<void> deleteStoredBackup() => _exclusiveLocked(_deleteStored);

  Future<void> _deleteStored() async {
    final vaulted = await _keyVault.read();
    await _ensureHeld();
    if (vaulted != null) await _store.deletePrefix(BackupPaths.root(vaulted.backupId));
    await _deleteLegacy();
  }

  /// Starts a fresh backup under a new master key and id; the old backup is
  /// left to its owner. The local wrapped key wrapped the old master, so it
  /// is dropped (a password must be set again).
  Future<void> startSeparateBackup() => _exclusiveLocked(() async {
        await _keyVault.write(_newKey());
        await _local.deleteToken(wrappedKeyStorageKey);
        await _local.deleteToken(pendingTakeoverStorageKey);
      });

  Future<BackupRunResult> _run({
    required bool passwordRequired,
    required Set<String> purgeAccounts,
    required bool takeOver,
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
      return BackupOwnedElsewhere(previousHeader.deviceModel, previousHeader.createdAt);
    }

    final takingOver = previousHeader != null && previousHeader.deviceInstallId != _device.installId;
    final wrappedKey =
        takingOver ? previousHeader.wrappedKey : await _localWrappedKey(id) ?? previousHeader?.wrappedKey;
    if (passwordRequired && wrappedKey == null) return const BackupNeedsPassword();

    final sourceBytes = await _db.sourceBytes();
    if (await _freeBytes() < sourceBytes) return BackupInsufficientSpace(sourceBytes);

    final manifestKey = await keys.manifestKey();
    final previous = previousBytes == null ? null : await ManifestCodec.decode(previousBytes, manifestKey);
    // The header is authenticated now; adopt the previous owner's key.
    if (takingOver) await _writeLocalWrappedKey(id, wrappedKey);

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
      excludeOwners: purgeAccounts,
      onProgress: _onProgress,
    );

    // 2. DB snapshot.
    final generation = (previous?.generations.firstOrNull?.generation ?? 0) + 1;
    await _ensureNotPaused();
    final snapshot = await _db.export(await keys.snapshotKey(), excludeOwners: purgeAccounts);
    final int dbBytes;
    try {
      final bytes = await snapshot.readAsBytes();
      dbBytes = bytes.length;
      // Lease check; see the note on _ensureHeld.
      await _ensureHeld();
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
    );
    final keep = purgeAccounts.isEmpty
        ? (previous?.generations ?? const <ManifestGeneration>[]).take(1)
        : const <ManifestGeneration>[];
    final distinct = Map.fromEntries(files.values.map((f) => MapEntry(f.objectName, f.bytes)));
    final totalBytes = dbBytes + distinct.values.fold<int>(0, (a, b) => a + b);
    // The accounts included, never a purged (pending-deletion) one; the
    // header tags them so a signed-in phone can find its own backup.
    final accounts = await _manifestAccounts(previous, purgeAccounts);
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
      ),
      accounts: accounts,
      generations: [current, ...keep],
    );
    final encoded = await ManifestCodec.encode(manifest, manifestKey);
    // A pause that came in during the upload (the phone's data may already
    // be going): the uploaded objects are orphans the next run collects.
    await _ensureNotPaused();
    // Lease check; see the note on _ensureHeld.
    await _ensureHeld();
    await _store.put(BackupPaths.manifest(id), encoded);
    await _local.deleteToken(pendingTakeoverStorageKey);

    // 4. GC; failures leave orphans for the next run. Skipped once the lock
    // is lost: the new holder's fresh objects must not be collected.
    var collected = false;
    try {
      if (await _lock.stillHeld()) {
        await _collectGarbage(id, manifest);
        collected = true;
      }
    } on Object {
      // The manifest is written and every object it needs exists.
    }

    return BackupCompleted(
      at,
      totalBytes,
      distinct.keys.where((o) => !alreadyUploaded.contains(o)).length,
      backupId: id,
      collected: collected,
    );
  }

  /// The accounts to record, never the purged ones. When none can be read
  /// (e.g. between a restore and its account being set up) the previous
  /// manifest's are carried: a manifest naming no account could not be
  /// restored into one.
  Future<List<ManifestAccount>> _manifestAccounts(BackupManifest? previous, Set<String> purge) async {
    final read = await _accounts.accounts();
    final source = read.isEmpty ? previous?.accounts ?? const <ManifestAccount>[] : read;
    return source.where((a) => !purge.contains(a.id)).toList();
  }

  Future<void> _collectGarbage(String id, BackupManifest manifest) async {
    final dbPrefix = '${BackupPaths.root(id)}db/';
    final filesPrefix = BackupPaths.file(id, '');
    final keepDb = manifest.generations.map((g) => g.dbObject).toSet();
    final keepFiles = manifest.generations.expand((g) => g.files.values).map((f) => f.objectName).toSet();
    final staleDb = (await _store.list(dbPrefix)).where((p) => !keepDb.contains(p.substring(dbPrefix.length)));
    final staleFiles =
        (await _store.list(filesPrefix)).where((p) => !keepFiles.contains(p.substring(filesPrefix.length)));
    await Future.forEach([...staleDb, ...staleFiles], _heldDelete);
    await _deleteLegacy();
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

class _LockLost implements Exception {
  const _LockLost();
}

class _Paused implements Exception {
  const _Paused();
}
