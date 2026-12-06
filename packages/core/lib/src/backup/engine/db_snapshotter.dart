import 'dart:io';
import 'dart:typed_data';

import 'package:drift/drift.dart';
import 'package:sqlite3/sqlite3.dart' as sqlite;

import '../../db/db_key.dart';

/// Produces and consumes encrypted copies of the whole local database.
///
/// [export] writes a SQLCipher database keyed with the backup sub-key, via
/// `sqlcipher_export` from the live connection, so no plaintext copy ever
/// reaches disk. [importInto] re-keys such a snapshot into a fresh local
/// database. Neither method logs or retains key material.
class DbSnapshotter {
  DbSnapshotter(this._db, {required File dbFile, required Directory tempDir})
      : _dbFile = dbFile,
        _tempDir = tempDir;

  final GeneratedDatabase _db;
  final File _dbFile;
  final Directory _tempDir;

  static const _snapshotName = 'snap.db';
  static final _tableName = RegExp(r'^[a-z_]+$');

  /// Exports the live database into `<tempDir>/snap.db`, encrypted with
  /// [snapshotKey] (32 bytes). The caller deletes the returned file.
  Future<File> export(Uint8List snapshotKey) async {
    final hex = _rawKeyHex(snapshotKey);
    await _tempDir.create(recursive: true);
    final snapshot = File('${_tempDir.path}/$_snapshotName');
    _deleteIfExists(snapshot);

    final version = (await _db.customSelect('PRAGMA user_version').getSingle()).read<int>('user_version');
    var attached = false;
    try {
      await _db.customStatement("ATTACH DATABASE '${_quote(snapshot.path)}' AS bk KEY \"x'$hex'\"");
      attached = true;
      await _db.customStatement("SELECT sqlcipher_export('bk')");
      await _db.customStatement('PRAGMA bk.user_version = $version');
    } on Object {
      if (attached) await _detach();
      _deleteIfExists(snapshot);
      rethrow;
    }
    await _detach();
    return snapshot;
  }

  /// Re-keys [snapshot] (opened with [snapshotKey]) into a new database at
  /// [target] encrypted with [targetKeyHex], keeping `user_version`. [target]
  /// must not exist; it is removed again if the import fails.
  ///
  /// Every row of the tables named in [clearTables] is then deleted from
  /// [target] (e.g. sync state that belongs to the old installation); a
  /// named table the snapshot does not have is skipped. Names must match
  /// `^[a-z_]+$`.
  Future<void> importInto({
    required File snapshot,
    required Uint8List snapshotKey,
    required File target,
    required String targetKeyHex,
    List<String> clearTables = const [],
  }) async {
    final snapshotHex = _rawKeyHex(snapshotKey);
    if (!isValidDbKeyHex(targetKeyHex)) throw ArgumentError('target database key is malformed');
    if (!clearTables.every(_tableName.hasMatch)) throw ArgumentError('table name is malformed');
    if (target.existsSync()) throw StateError('import target already exists');

    final source = _openSnapshot(snapshot, snapshotHex);
    try {
      final version = _userVersion(source);
      source.execute("ATTACH DATABASE '${_quote(target.path)}' AS tgt KEY \"x'$targetKeyHex'\"");
      source.select("SELECT sqlcipher_export('tgt')");
      source.execute('PRAGMA tgt.user_version = $version');
      final present =
          source.select("SELECT name FROM tgt.sqlite_master WHERE type = 'table'").map((r) => r.values.first).toSet();
      clearTables.where(present.contains).map((t) => 'DELETE FROM tgt.$t').forEach(source.execute);
      source.execute('DETACH DATABASE tgt');
    } on Object {
      source.dispose();
      _deleteIfExists(target);
      rethrow;
    }
    source.dispose();
  }

  /// The `user_version` (drift schema version) stored in [snapshot].
  Future<int> schemaVersionOf(File snapshot, Uint8List snapshotKey) async {
    final source = _openSnapshot(snapshot, _rawKeyHex(snapshotKey));
    try {
      return _userVersion(source);
    } finally {
      source.dispose();
    }
  }

  /// Size in bytes of the live database file plus its `-wal` file, if any.
  Future<int> sourceBytes() async {
    final sizes = await Future.wait(
      [_dbFile, File('${_dbFile.path}-wal')].map((f) async => await f.exists() ? await f.length() : 0),
    );
    return sizes.fold<int>(0, (a, b) => a + b);
  }

  Future<void> _detach() => _db.customStatement('DETACH DATABASE bk');

  static int _userVersion(sqlite.Database db) => db.select('PRAGMA user_version').first.values.first! as int;

  /// Opens [snapshot] with its key and proves the key is right (a wrong key
  /// only surfaces on the first read).
  sqlite.Database _openSnapshot(File snapshot, String hex) {
    // A missing or page-less file would otherwise open as an empty database
    // and "restore" nothing over the user's data.
    // Default (create) mode on purpose: ATTACH inherits the main connection's
    // open flags, so read-only or no-create would stop it creating the target.
    if (!snapshot.existsSync() || snapshot.lengthSync() == 0) throw StateError('snapshot missing or empty');
    final db = sqlite.sqlite3.open(snapshot.path);
    try {
      db.execute("PRAGMA key = \"x'$hex'\"");
      if (db.select('SELECT count(*) FROM sqlite_master').first.values.first == 0) {
        throw StateError('snapshot has no tables');
      }
      return db;
    } on Object {
      db.dispose();
      rethrow;
    }
  }

  /// The 64-hex raw-key form, validated before it is spliced into SQL.
  static String _rawKeyHex(Uint8List key) {
    if (key.length != 32) throw ArgumentError('snapshot key must be 32 bytes');
    final hex = key.map((b) => b.toRadixString(16).padLeft(2, '0')).join();
    if (!isValidDbKeyHex(hex)) throw ArgumentError('snapshot key is malformed');
    return hex;
  }

  static String _quote(String path) => path.replaceAll("'", "''");

  static void _deleteIfExists(File f) {
    if (f.existsSync()) f.deleteSync();
  }
}
