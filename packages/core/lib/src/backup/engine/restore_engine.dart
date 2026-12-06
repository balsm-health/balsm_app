import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import '../../data_source/file_store.dart';
import '../../db/db_key.dart';
import '../../domain/value_objects/user_id.dart';
import '../../secure_storage/secure_storage_wrapper.dart';
import '../blob_codec.dart';
import '../keys/backup_key_vault.dart';
import '../keys/backup_keys.dart';
import '../manifest/backup_manifest.dart';
import '../store/backup_store.dart';
import 'backup_engine.dart';
import 'db_snapshotter.dart';
import 'vault_backup.dart';

/// A backup found in the store. [header] is untrusted until the manifest
/// decodes with the backup's key.
class BackupCandidate {
  const BackupCandidate({required this.backupId, required this.header});

  final String backupId;
  final ManifestHeader header;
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
  })  : _store = store,
        _keyVault = keyVault,
        _local = local,
        _vault = vault,
        _db = db,
        _workDir = workDir,
        _dbFile = dbFile,
        _closeDb = closeDb,
        _appSchemaVersion = appSchemaVersion,
        _freeBytes = freeBytes;

  /// Sync state belongs to the old installation; the restored device starts
  /// with an empty outbox and cursor.
  static const _syncTables = ['sync_outbox', 'sync_cursor'];

  /// The database file and the SQLite side files that travel with it.
  static const _dbSuffixes = ['', '-wal', '-shm', '-journal'];
  static const _preRestore = '.pre-restore';
  static const _staging = '.restoring';

  /// The restored database's key while the swap is in flight.
  static const stagingDbKeyStorageKey = '$kDbKeyStorageKey.restoring';

  static final _manifestPath = RegExp(r'^backup/([^/]+)/manifest$');
  static final _validId = RegExp(r'^[A-Za-z0-9-]+$');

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

  /// Every backup with a readable manifest header, newest first.
  Future<List<BackupCandidate>> discover() async {
    final ids = (await _store.list('backup/'))
        .map((p) => _manifestPath.firstMatch(p)?.group(1))
        .nonNulls
        .where(_validId.hasMatch)
        .toSet();
    final found = (await Future.wait(ids.map(_candidate))).nonNulls.toList()
      ..sort((a, b) => b.header.createdAt.compareTo(a.header.createdAt));
    return found;
  }

  /// A synced keychain copy for [c] wins; otherwise [password] unwraps the
  /// header's key ([RestoreWrongPasswordException] when it does not).
  Future<KeyResolution> resolveKey(BackupCandidate c, {String? password}) async {
    final vaulted = await _readKeychain();
    if (vaulted != null && vaulted.backupId == c.backupId) return KeyResolved(BackupKeys(vaulted.master));
    final wrapped = c.header.wrappedKey;
    if (wrapped == null) return const Unrecoverable();
    if (password == null) return const PasswordNeeded();
    try {
      return KeyResolved(BackupKeys(await unwrapMaster(wrapped, password)));
    } on BackupDecryptException {
      throw const RestoreWrongPasswordException();
    }
  }

  /// Replaces the local database and vault with backup [c]. Emits progress,
  /// then [RestoreDone]; errors end the stream after rolling back.
  Stream<RestoreProgress> restore(BackupCandidate c, BackupKeys keys) async* {
    final id = c.backupId;
    if (!_validId.hasMatch(id)) throw ArgumentError('invalid backup id');
    yield const RestoreStep('manifest', 0);
    final manifestBytes = await _store.get(BackupPaths.manifest(id));
    if (manifestBytes == null) throw StateError('backup manifest missing');
    final manifest = await ManifestCodec.decode(manifestBytes, await keys.manifestKey());
    final latest = manifest.generations.firstOrNull;
    if (latest == null) throw StateError('backup has no database snapshot');
    if (latest.schemaVersion > _appSchemaVersion) throw const RestoreNewerVersionException();

    final work = Directory(_join(_workDir.path, id));
    final fileBytes = latest.files.values.fold<int>(0, (a, f) => a + f.bytes);
    final needed = latest.dbBytes * 2 + fileBytes - await _cachedBytes(work);
    if (await _freeBytes() < needed) throw RestoreInsufficientSpaceException(needed);
    // Never overwrite what may be the only copy of the user's database.
    if (await _anyAside()) throw StateError('an interrupted restore must be recovered first');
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
      yield* Stream.fromIterable(pending.indexed).asyncMap((e) async {
        final (i, ref) = e;
        await restoreVault(
          files: {'${ref.owner}/${ref.fileName}': ref},
          vault: _vault,
          store: _store,
          backupId: id,
          keys: keys,
          cacheDir: cacheDir,
        );
        return RestoreStep('files', (i + 1) / pending.length);
      });

      await _keyVault.write(VaultedKey(id, keys.master));
      await _local.writeToken(BackupEngine.pendingTakeoverStorageKey, id);
      done = true;
    } finally {
      if (keyStaged && !done) await _rollBack(previousDbKey, swapped: swapped);
      await _deleteIfExists(staging);
    }

    await _cleanUp(work);
    yield RestoreDone(manifest.accounts);
  }

  Future<BackupCandidate?> _candidate(String id) async {
    final bytes = await _store.get(BackupPaths.manifest(id));
    if (bytes == null) return null;
    try {
      return BackupCandidate(backupId: id, header: ManifestCodec.readHeader(bytes));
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
  /// database is never deleted.
  Future<void> recoverInterruptedRestore() async {
    final stagedKey = await _local.readToken(stagingDbKeyStorageKey);
    // Async on purpose: the sync variant would block the UI isolate.
    // ignore: avoid_slow_async_io
    final swapCompleted = stagedKey != null && await _aside('').exists() && await _dbFile.exists();
    if (swapCompleted) {
      await _local.writeToken(kDbKeyStorageKey, stagedKey);
      await _deleteAsides();
    } else {
      await _moveAsidesBack();
    }
    await _deleteIfExists(File('${_dbFile.path}$_staging'));
    await _local.deleteToken(stagingDbKeyStorageKey);
  }

  /// Platform or format errors reading the keychain count as no copy.
  Future<VaultedKey?> _readKeychain() async {
    try {
      return await _keyVault.read();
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
    try {
      await _deleteIfExists(staging);
      await _db.importInto(
        snapshot: snapshot,
        snapshotKey: snapshotKey,
        target: staging,
        targetKeyHex: dbKey,
        clearTables: _syncTables,
      );
      return g;
    } on Object {
      // Corrupt or undecryptable: drop the cached copy, try the older one.
      await _deleteIfExists(snapshot);
      return next();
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

  Future<bool> _anyAside() async =>
      // Async on purpose: the sync variant would block the UI isolate.
      // ignore: avoid_slow_async_io
      (await Future.wait(_dbSuffixes.map((s) => _aside(s).exists()))).any((e) => e);

  Future<void> _deleteAsides() => Future.forEach(_dbSuffixes.map(_aside), _deleteIfExists);

  /// Moves the database and its side files (main file first) to
  /// `*.pre-restore`. [restore] has checked none of those exist.
  Future<void> _moveAside() => Future.forEach(_dbSuffixes, (suffix) async {
        final current = File('${_dbFile.path}$suffix');
        // Async on purpose: the sync variant would block the UI isolate.
        // ignore: avoid_slow_async_io
        if (await current.exists()) await current.rename(_aside(suffix).path);
      });

  /// Puts each moved-aside file back where nothing has taken its place.
  Future<void> _moveAsidesBack() => Future.forEach(_dbSuffixes, (suffix) async {
        final aside = _aside(suffix);
        final current = File('${_dbFile.path}$suffix');
        // Async on purpose: the sync variant would block the UI isolate.
        // ignore: avoid_slow_async_io
        if (await aside.exists() && !await current.exists()) await aside.rename(current.path);
      });

  /// Undoes the swap, ordered so a kill at any point is still recoverable:
  /// the previous key first (the staged key still marks a restored database
  /// in place as the one to keep), then the files, then the staged key.
  Future<void> _rollBack(String? previousDbKey, {required bool swapped}) async {
    await (previousDbKey == null
        ? _local.deleteToken(kDbKeyStorageKey)
        : _local.writeToken(kDbKeyStorageKey, previousDbKey));
    if (swapped) await _deleteIfExists(_dbFile);
    await _moveAsidesBack();
    await _local.deleteToken(stagingDbKeyStorageKey);
  }

  /// Best effort: the restore is complete, leftovers only cost space. The
  /// moved-aside files go before the staged key, so a kill in between still
  /// recovers forward.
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

  static Future<void> _deleteIfExists(File f) async {
    // Async on purpose: the sync variant would block the UI isolate.
    // ignore: avoid_slow_async_io
    if (await f.exists()) await f.delete();
  }

  static String _join(String a, String b) => '$a${Platform.pathSeparator}$b';
}
