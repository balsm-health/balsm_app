import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:sqlite3/sqlite3.dart' show SqliteException;

import '../../data_source/file_store.dart';
import '../../db/db_key.dart';
import '../../domain/value_objects/user_id.dart';
import '../../secure_storage/secure_storage_wrapper.dart';
import '../backup_exceptions.dart';
import '../keys/backup_key_vault.dart';
import '../keys/backup_keys.dart';
import '../manifest/backup_manifest.dart';
import '../store/backup_store.dart';
import 'backup_engine.dart';
import 'backup_run_lock.dart';
import 'db_snapshotter.dart';
import 'vault_backup.dart';

/// A backup found in the store. [header] is untrusted until the manifest
/// decodes with the backup's key.
class BackupCandidate {
  const BackupCandidate({required this.backupId, required this.header, this.thisDevice = false});

  final String backupId;
  final ManifestHeader header;

  /// Last written by this installation (its header names this phone's
  /// install id). A reinstall gets a new install id, so a backup from before
  /// it is never claimed.
  final bool thisDevice;

  /// Whose backup this is for the account whose [backupOwnerTag] is [tag].
  BackupOwnership ownershipFor(String tag) => switch (header.ownerTags) {
        null => BackupOwnership.unknown,
        final tags when tags.contains(tag) => BackupOwnership.yours,
        _ => BackupOwnership.others,
      };
}

/// Whose backup a [BackupCandidate] is, as far as its header tells before
/// the key is known.
enum BackupOwnership {
  /// The header tags the account asked about.
  yours,

  /// The header tags other accounts only.
  others,

  /// A header written before owners were tagged: unknown until unlocked.
  unknown,
}

/// The backups found, split by whether they are [userId]'s own
/// ([BackupOwnership.yours]) or not (`others`: other accounts' and those of
/// unknown owner). Order is kept. The split is a hint for what to offer: the
/// header is untrusted until the manifest decodes, so the restore still
/// checks the decoded owner before anything is written.
Future<({List<BackupCandidate> yours, List<BackupCandidate> others})> partitionBackupsByOwner(
  List<BackupCandidate> found,
  String userId,
) async {
  final tag = await backupOwnerTag(userId);
  final yours = found.where((c) => c.ownershipFor(tag) == BackupOwnership.yours).toList();
  return (yours: yours, others: found.where((c) => !yours.contains(c)).toList());
}

/// How the master key of a [BackupCandidate] can be obtained.
sealed class KeyResolution {
  const KeyResolution();
}

class KeyResolved extends KeyResolution {
  const KeyResolved(this.keys);

  final BackupKeys keys;
}

/// The backup has a password-wrapped key; ask the user for the password.
class PasswordNeeded extends KeyResolution {
  const PasswordNeeded();
}

/// No synced keychain copy and no wrapped key: the backup cannot be opened.
class Unrecoverable extends KeyResolution {
  const Unrecoverable();
}

sealed class RestoreProgress {
  const RestoreProgress();
}

class RestoreStep extends RestoreProgress {
  const RestoreStep(this.stage, this.fraction);

  /// 'manifest' | 'database' | 'files'.
  final String stage;

  /// 0..1 within [stage].
  final double fraction;
}

class RestoreDone extends RestoreProgress {
  const RestoreDone(this.accounts);

  final List<ManifestAccount> accounts;
}

/// The backup was written by a newer app (higher DB schema version).
class RestoreNewerVersionException implements Exception {
  const RestoreNewerVersionException();
  @override
  String toString() => 'RestoreNewerVersionException';
}

/// The password does not unwrap the backup's key.
class RestoreWrongPasswordException implements Exception {
  const RestoreWrongPasswordException();
  @override
  String toString() => 'RestoreWrongPasswordException';
}

/// Too little local space to restore; [neededBytes] more are required.
class RestoreInsufficientSpaceException implements Exception {
  const RestoreInsufficientSpaceException(this.neededBytes);

  final int neededBytes;
  @override
  String toString() => 'RestoreInsufficientSpaceException($neededBytes)';
}

/// A restore cut short earlier left the user's previous database moved aside
/// (`.pre-restore`) or its staged key behind, and boot recovery kept them on
/// purpose: restoring over them could lose the only copy of the user's data.
/// Nothing in the app may delete them; the user is sent to support.
class RestoreInterruptedException extends StateError {
  RestoreInterruptedException() : super('an interrupted restore must be recovered first');
}

/// Restores a backup onto this device: discovers backups, resolves the
/// master key, then replaces the local database and vault with the backup.
///
/// Restore is resumable: downloads are cached under `workDir/<backupId>`
/// until the restore completes, and vault files already restored with the
/// same content are not fetched again. It never leaves the user with a
/// half-restored database: the snapshot is first imported into a staging
/// file next to the database file (a corrupt generation falls back to the previous
/// one), only then is the live database closed and moved aside as
/// `<dbFile>.pre-restore`. Any later failure (or cancellation) puts that file
/// and the previous [kDbKeyStorageKey] back.
///
/// The swap survives the app being killed: the new database key is first
/// written to [stagingDbKeyStorageKey], which marks the restored database as
/// the one to keep once it is in place. [recoverInterruptedRestore] (run at
/// boot, before the database opens) finishes or undoes a swap cut short.
///
/// [restore] holds the [BackupRunLock] on `lockFile` (the one every
/// `BackupEngine` of the app shares) from start to finish, so no backup runs
/// over a restore; when a backup holds it, [restore] throws
/// [BackupBusyException] before touching anything.
/// Never logs keys, file names or data.
class RestoreEngine {
  RestoreEngine({
    required BackupStore store,
    required BackupKeyVault keyVault,
    required SecureStorageWrapper local,
    required UserFileStore vault,
    required DbSnapshotter db,
    required Directory workDir,
    required File dbFile,
    required Future<void> Function() closeDb,
    required int appSchemaVersion,
    required Future<int> Function() freeBytes,
    required File lockFile,
    String? installId,
  })  : _lock = BackupRunLock(lockFile),
        _store = store,
        _keyVault = keyVault,
        _local = local,
        _vault = vault,
        _db = db,
        _workDir = workDir,
        _dbFile = dbFile,
        _closeDb = closeDb,
        _appSchemaVersion = appSchemaVersion,
        _freeBytes = freeBytes,
        _installId = installId;

  /// Sync state belongs to the old installation; the restored device starts
  /// with an empty outbox and cursor.
  static const _syncTables = ['sync_outbox', 'sync_cursor'];

  /// The SQLite side files that travel with the database file. A side file
  /// is only ever valid next to the main file it was moved aside with.
  static const _sideSuffixes = ['-wal', '-shm', '-journal'];
  static const _preRestore = '.pre-restore';
  static const _staging = '.restoring';

  /// The restored database's key while the swap is in flight.
  static const stagingDbKeyStorageKey = '$kDbKeyStorageKey.restoring';

  /// The backupId of a restore whose database swap happened but which has
  /// not reached [RestoreDone] (see [incompleteRestore]).
  static const restoreIncompleteStorageKey = 'balsm.backup.restore_incomplete';

  static final _manifestPath = RegExp(r'^backup/([^/]+)/manifest$');
  static final _validId = RegExp(r'^[A-Za-z0-9-]+$');

  final BackupRunLock _lock;
  final BackupStore _store;
  final BackupKeyVault _keyVault;
  final SecureStorageWrapper _local;
  final UserFileStore _vault;
  final DbSnapshotter _db;
  final Directory _workDir;
  final File _dbFile;
  final Future<void> Function() _closeDb;
  final int _appSchemaVersion;
  final Future<int> Function() _freeBytes;

  /// This installation's id (`DeviceIdentity.installId`), to mark the backup
  /// it wrote ([BackupCandidate.thisDevice]); null marks none.
  final String? _installId;

  /// Every backup with a readable manifest header, newest first.
  Future<List<BackupCandidate>> discover() async {
    try {
      final ids = (await _store.list('backup/'))
          .map((p) => _manifestPath.firstMatch(p)?.group(1))
          .nonNulls
          .where(_validId.hasMatch)
          .toSet();
      final found = (await Future.wait(ids.map(_candidate))).nonNulls.toList()
        ..sort((a, b) => b.header.createdAt.compareTo(a.header.createdAt));
      return found;
    } finally {
      await _closeStore();
    }
  }

  /// Releases the store's connection after an operation; never throws.
  Future<void> _closeStore() async {
    try {
      await _store.close();
    } on Object {
      // Nothing to release, or it is already gone.
    }
  }

  /// A synced keychain copy for [c] wins; otherwise [password] unwraps the
  /// header's key ([RestoreWrongPasswordException] when it does not).
  Future<KeyResolution> resolveKey(BackupCandidate c, {String? password}) async {
    final vaulted = await _readKeychain(c.backupId);
    if (vaulted != null) return KeyResolved(BackupKeys(vaulted.master));
    final wrapped = c.header.wrappedKey;
    if (wrapped == null) return const Unrecoverable();
    if (password == null) return const PasswordNeeded();
    try {
      return KeyResolved(BackupKeys(await unwrapMaster(wrapped, password)));
    } on BackupDecryptException {
      throw const RestoreWrongPasswordException();
    }
  }

  /// Checks, before anything is replaced, that backup [c] can be restored
  /// here: throws [RestoreNewerVersionException] for a backup from a newer
  /// app and [RestoreInsufficientSpaceException] when the phone is too full.
  /// Downloads only the manifest; [restore] checks the same again. Returns
  /// the accounts the manifest holds, so the caller can tell whose backup it
  /// is before anything is replaced.
  Future<List<ManifestAccount>> preflight(BackupCandidate c, BackupKeys keys) async {
    final id = c.backupId;
    if (!_validId.hasMatch(id)) throw ArgumentError('invalid backup id');
    try {
      final manifest = await _manifest(id, keys);
      await _checkRestorable(id, manifest);
      return manifest.accounts;
    } finally {
      await _closeStore();
    }
  }

  /// Replaces the local database and vault with backup [c]. Emits progress,
  /// then [RestoreDone]; errors end the stream after rolling back.
  Stream<RestoreProgress> restore(BackupCandidate c, BackupKeys keys) async* {
    final id = c.backupId;
    if (!_validId.hasMatch(id)) throw ArgumentError('invalid backup id');
    if (!await _lock.tryAcquire()) throw const BackupBusyException();
    try {
      yield* _restoreLocked(id, keys);
    } finally {
      await _lock.release();
      await _closeStore();
    }
  }

  Future<BackupManifest> _manifest(String id, BackupKeys keys) async {
    final manifestBytes = await _store.get(BackupPaths.manifest(id));
    if (manifestBytes == null) throw StateError('backup manifest missing');
    return ManifestCodec.decode(manifestBytes, await keys.manifestKey());
  }

  /// Throws unless the newest generation of [manifest] fits this app and
  /// this phone.
  Future<void> _checkRestorable(String id, BackupManifest manifest) async {
    final latest = manifest.generations.firstOrNull;
    if (latest == null) throw StateError('backup has no database snapshot');
    if (latest.schemaVersion > _appSchemaVersion) throw const RestoreNewerVersionException();
    final work = Directory(_join(_workDir.path, id));
    final fileBytes = latest.files.values.fold<int>(0, (a, f) => a + f.bytes);
    final needed = latest.dbBytes * 2 + fileBytes - await _cachedBytes(work);
    if (await _freeBytes() < needed) throw RestoreInsufficientSpaceException(needed);
  }

  Stream<RestoreProgress> _restoreLocked(String id, BackupKeys keys) async* {
    // A staged key means a swap was cut short; restoring over it could drop
    // the only copy of the user's database. Boot recovery clears it.
    if (await _local.readToken(stagingDbKeyStorageKey) != null) throw RestoreInterruptedException();
    yield const RestoreStep('manifest', 0);
    final manifest = await _manifest(id, keys);
    await _checkRestorable(id, manifest);
    final work = Directory(_join(_workDir.path, id));
    // Never overwrite what may be the only copy of the user's database.
    if (await _anyAside()) throw RestoreInterruptedException();
    yield const RestoreStep('manifest', 1);

    yield const RestoreStep('database', 0);
    final staging = File('${_dbFile.path}$_staging');
    final dbKey = generateDbKeyHex();
    final previousDbKey = await _local.readToken(kDbKeyStorageKey);
    var keyStaged = false;
    var swapped = false;
    var done = false;
    try {
      final generation = await _stageFirstUsable(
        manifest.generations.where((g) => g.schemaVersion <= _appSchemaVersion).toList(),
        id: id,
        work: work,
        staging: staging,
        snapshotKey: await keys.snapshotKey(),
        dbKey: dbKey,
      );
      yield const RestoreStep('database', 0.5);

      await _local.writeToken(restoreIncompleteStorageKey, id);
      keyStaged = true;
      await _local.writeToken(stagingDbKeyStorageKey, dbKey);
      await _closeDb();
      await _moveAside();
      await staging.rename(_dbFile.path);
      swapped = true;
      await _local.writeToken(kDbKeyStorageKey, dbKey);
      yield const RestoreStep('database', 1);

      final pending = await _notYetRestored(generation.files.values, keys);
      final cacheDir = Directory(_join(work.path, 'files'));
      yield RestoreStep('files', pending.isEmpty ? 1 : 0);
      // `yield*` forwards an error event and carries on, so the first
      // failure is captured, the remaining files are skipped, and it is
      // rethrown here to stop the restore.
      (Object, StackTrace)? failure;
      yield* Stream.fromIterable(pending.indexed)
          .asyncMap<RestoreStep?>((e) async {
            if (failure != null) return null;
            final (i, ref) = e;
            try {
              await restoreVault(
                files: {'${ref.owner}/${ref.fileName}': ref},
                vault: _vault,
                store: _store,
                backupId: id,
                keys: keys,
                cacheDir: cacheDir,
              );
              return RestoreStep('files', (i + 1) / pending.length);
            } on Object catch (error, trace) {
              failure = (error, trace);
              return null;
            }
          })
          .where((step) => step != null)
          .cast<RestoreStep>();
      if (failure case (final error, final trace)) Error.throwWithStackTrace(error, trace);

      await _keyVault.write(VaultedKey(id, keys.master));
      await _local.writeToken(BackupEngine.pendingTakeoverStorageKey, id);
      done = true;
    } finally {
      if (keyStaged && !done) await _rollBack(previousDbKey, swapped: swapped);
      await _deleteIfExists(staging);
    }

    await _cleanUp(work);
    await _local.deleteToken(restoreIncompleteStorageKey);
    yield RestoreDone(manifest.accounts);
  }

  /// The backupId of a restore that swapped the database in but did not
  /// finish (e.g. the app was killed while files were restoring); null when
  /// there is none. Running [restore] for it again finishes it: the cached
  /// snapshot is reused and files already restored are skipped.
  Future<String?> incompleteRestore() => _local.readToken(restoreIncompleteStorageKey);

  Future<BackupCandidate?> _candidate(String id) async {
    final bytes = await _store.get(BackupPaths.manifest(id));
    if (bytes == null) return null;
    try {
      final header = ManifestCodec.readHeader(bytes);
      return BackupCandidate(
        backupId: id,
        header: header,
        thisDevice: _installId != null && header.deviceInstallId == _installId,
      );
    } on BackupDecryptException {
      return null;
    }
  }

  /// Finishes or undoes a restore swap the app was killed in the middle of,
  /// so the database file and [kDbKeyStorageKey] match again. Call at boot,
  /// before the database opens.
  ///
  /// A restored database in place with its staged key is kept (the staged
  /// key becomes the database key); otherwise the moved-aside database goes
  /// back where it was. A file that might be the only copy of the user's
  /// database is never deleted. [incompleteRestore] tells whether the kept
  /// restore still has files to finish.
  Future<void> recoverInterruptedRestore() async {
    final stagedKey = await _local.readToken(stagingDbKeyStorageKey);
    // The staged key outlives the swap only while the restored database is
    // in place (rollback drops it before moving anything back). A
    // `.restoring` file means the rename never happened, so whatever sits at
    // the database path (even a freshly created empty one) is not it.
    final swapCompleted =
        stagedKey != null && await _exists(_dbFile) && !await _exists(File('${_dbFile.path}$_staging'));
    if (swapCompleted) {
      await _local.writeToken(kDbKeyStorageKey, stagedKey);
      await _deleteAsides();
    } else if (await _exists(_aside(''))) {
      await _moveAsidesBack();
    } else {
      // Side files without their main file are never moved in: replayed
      // next to another database they would corrupt it.
      await Future.forEach(_sideSuffixes.map(_aside), _deleteIfExists);
    }
    await _deleteIfExists(File('${_dbFile.path}$_staging'));
    await _local.deleteToken(stagingDbKeyStorageKey);
  }

  /// This phone's key or the synced keychain entry for [backupId]. Platform
  /// or format errors reading the keychain count as no copy.
  Future<VaultedKey?> _readKeychain(String backupId) async {
    try {
      return await _keyVault.readFor(backupId);
    } on Object {
      return null;
    }
  }

  /// Downloads (or reuses) each generation's snapshot, newest first, and
  /// imports the first one that opens into [staging]. Store errors propagate;
  /// a missing or unusable snapshot falls back to the next generation.
  Future<ManifestGeneration> _stageFirstUsable(
    List<ManifestGeneration> generations, {
    required String id,
    required Directory work,
    required File staging,
    required Uint8List snapshotKey,
    required String dbKey,
  }) async {
    final g = generations.firstOrNull;
    if (g == null) throw StateError('no usable database snapshot in backup');
    Future<ManifestGeneration> next() => _stageFirstUsable(
          generations.skip(1).toList(),
          id: id,
          work: work,
          staging: staging,
          snapshotKey: snapshotKey,
          dbKey: dbKey,
        );

    final snapshot = await _downloadDb(id, g, work);
    if (snapshot == null) return next();
    await _deleteIfExists(staging);
    Future<ManifestGeneration> unusable() async {
      // Corrupt or undecryptable: drop the cached copy, try the older one.
      await _deleteIfExists(snapshot);
      return next();
    }

    // Only snapshot faults fall back; local I/O errors (no space,
    // permissions) propagate, since an older generation would fail the same.
    try {
      await _db.importInto(
        snapshot: snapshot,
        snapshotKey: snapshotKey,
        target: staging,
        targetKeyHex: dbKey,
        clearTables: _syncTables,
      );
      return g;
    } on BackupDecryptException {
      return unusable();
    } on SqliteException {
      return unusable();
      // DbSnapshotter reports a missing, empty or table-less snapshot as StateError.
      // ignore: avoid_catching_errors
    } on StateError {
      return unusable();
    }
  }

  /// The cached snapshot of [g], downloaded first if needed; null when the
  /// store has no such object.
  Future<File?> _downloadDb(String id, ManifestGeneration g, Directory work) async {
    final gen = int.tryParse(g.dbObject);
    if (gen == null || '$gen' != g.dbObject) return null;
    final cached = File(_join(work.path, 'db_$gen'));
    // Async on purpose: the sync variant would block the UI isolate.
    // ignore: avoid_slow_async_io
    if (await cached.exists()) return cached;
    final raw = await _store.get(BackupPaths.db(id, gen));
    if (raw == null) return null;
    await work.create(recursive: true);
    // Write-then-rename so an interrupted download never leaves a truncated cache entry.
    final part = File('${cached.path}.part');
    await part.writeAsBytes(raw, flush: true);
    await part.rename(cached.path);
    return cached;
  }

  /// [files] minus those already in the vault with the same content (from an
  /// interrupted earlier attempt).
  Future<List<FileRef>> _notYetRestored(Iterable<FileRef> files, BackupKeys keys) async {
    final namingKey = await keys.namingKey();
    final existing = Map.fromEntries((await _vault.listAll()).map((f) => MapEntry('${f.owner}/${f.fileName}', f)));
    final restored = await Stream.fromIterable(files)
        .asyncMap((ref) => _hasContent(existing['${ref.owner}/${ref.fileName}'], ref, namingKey))
        .toList();
    return files.indexed.where((e) => !restored[e.$1]).map((e) => e.$2).toList();
  }

  Future<bool> _hasContent(VaultFile? file, FileRef ref, Uint8List namingKey) async {
    if (file == null) return false;
    try {
      final plain = await _vault.read(file.path, scope: UserId.value(file.owner));
      return plain != null && await objectNameFor(namingKey, plain) == ref.objectName;
    } on Object {
      return false;
    }
  }

  File _aside(String suffix) => File('${_dbFile.path}$suffix$_preRestore');

  File _current(String suffix) => File('${_dbFile.path}$suffix');

  Future<bool> _anyAside() async =>
      // Async on purpose: the sync variant would block the UI isolate.
      // ignore: avoid_slow_async_io
      (await Future.wait(['', ..._sideSuffixes].map((s) => _aside(s).exists()))).any((e) => e);

  /// Side files first, the main file last: a kill part-way never leaves a
  /// side file without its main file.
  Future<void> _deleteAsides() => Future.forEach([..._sideSuffixes, ''].map(_aside), _deleteIfExists);

  /// Moves the database (main file first) and its side files to
  /// `*.pre-restore`. [restore] has checked none of those exist.
  Future<void> _moveAside() => Future.forEach(['', ..._sideSuffixes], (suffix) async {
        // Async on purpose: the sync variant would block the UI isolate.
        // ignore: avoid_slow_async_io
        if (await _current(suffix).exists()) await _current(suffix).rename(_aside(suffix).path);
      });

  /// Puts the moved-aside database back, side files first and the main file
  /// last (so a kill part-way leaves the main aside to resume from), and only
  /// when the database path is free: whatever is there might be the only
  /// copy. Each side file goes back only into an empty slot.
  Future<void> _moveAsidesBack() async {
    // Async on purpose: the sync variant would block the UI isolate.
    // ignore: avoid_slow_async_io
    if (!await _aside('').exists() || await _dbFile.exists()) return;
    await Future.forEach([..._sideSuffixes, ''], (suffix) async {
      // Async on purpose: the sync variant would block the UI isolate.
      // ignore: avoid_slow_async_io
      if (await _aside(suffix).exists() && !await _current(suffix).exists()) {
        await _aside(suffix).rename(_current(suffix).path);
      }
    });
  }

  /// Undoes the swap, ordered so a kill at any point is still recoverable:
  /// the previous key first (while the staged key still marks a restored
  /// database in place as the one to keep), then the restored file, then the
  /// staged key, and only then the move back.
  Future<void> _rollBack(String? previousDbKey, {required bool swapped}) async {
    await (previousDbKey == null
        ? _local.deleteToken(kDbKeyStorageKey)
        : _local.writeToken(kDbKeyStorageKey, previousDbKey));
    if (swapped) await _deleteIfExists(_dbFile);
    await _local.deleteToken(stagingDbKeyStorageKey);
    await _moveAsidesBack();
  }

  /// Best effort: the restore is complete, leftovers only cost space. The
  /// moved-aside files go before the staged key, so a kill in between still
  /// recovers forward; the download cache goes last, just before the
  /// incomplete-restore marker.
  Future<void> _cleanUp(Directory work) async {
    try {
      await _deleteAsides();
      await _local.deleteToken(stagingDbKeyStorageKey);
      // Async on purpose: the sync variant would block the UI isolate.
      // ignore: avoid_slow_async_io
      if (await work.exists()) await work.delete(recursive: true);
    } on Object {
      // Ignored: see above.
    }
  }

  static Future<int> _cachedBytes(Directory work) async {
    // Async on purpose: the sync variant would block the UI isolate.
    // ignore: avoid_slow_async_io
    if (!await work.exists()) return 0;
    final files = await work.list(recursive: true).where((e) => e is File).cast<File>().toList();
    final sizes = await Future.wait(files.map((f) => f.length()));
    return sizes.fold<int>(0, (a, b) => a + b);
  }

  // Async on purpose: the sync variant would block the UI isolate.
  // ignore: avoid_slow_async_io
  static Future<bool> _exists(File f) => f.exists();

  static Future<void> _deleteIfExists(File f) async {
    // Async on purpose: the sync variant would block the UI isolate.
    // ignore: avoid_slow_async_io
    if (await f.exists()) await f.delete();
  }

  static String _join(String a, String b) => '$a${Platform.pathSeparator}$b';
}
