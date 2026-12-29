import 'dart:io';

import 'package:drift/drift.dart';
import 'package:sqlite3/common.dart' show CommonDatabase;

import '../../db/database_connection_io.dart' if (dart.library.js_interop) '../../db/database_connection_web.dart';
import '../../db/db_key.dart';
import '../../own_sync/model/sync_table_map.dart';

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
  ///
  /// Every row of the accounts in [excludeOwners] (accounts whose deletion
  /// is pending) is then erased from the snapshot only: rows in any table
  /// with a `user_id`, rows keyed to one of their health profiles, and every
  /// row reached from those through a foreign key. Caches and Balsm Cloud's
  /// sync state (which may name them) are emptied too, and own-cloud sync's
  /// marks of changed items lose those of the erased rows. The snapshot is then rebuilt
  /// (`secure_delete` + `VACUUM`) so no freed page keeps an erased row. The
  /// live database is untouched.
  Future<File> export(Uint8List snapshotKey, {Set<String> excludeOwners = const {}}) async {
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
    if (excludeOwners.isNotEmpty) {
      try {
        _eraseOwners(snapshot, hex, excludeOwners);
      } on Object {
        _deleteIfExists(snapshot);
        rethrow;
      }
    }
    return snapshot;
  }

  /// Tables emptied whole in a snapshot that leaves accounts out: they have
  /// no owner column but may hold the left-out accounts' data (cached
  /// account summaries, queued sync payloads). Restore never needs them.
  static const _clearedWhenExcluding = ['cache_entry', 'sync_outbox', 'sync_cursor', 'own_sync_left_file'];

  static void _eraseOwners(File snapshot, String hex, Set<String> owners) {
    final db = _openSnapshot(snapshot, hex);
    try {
      db
        ..execute('PRAGMA secure_delete = ON')
        ..execute('BEGIN');
      try {
        final ids = owners.toList();
        final marks = List.filled(ids.length, '?').join(', ');
        void Function(String table) deleting(String where) => (t) => _deleteWhere(db, t, where, ids, const []);
        final owned = _tablesWith(db, 'user_id');
        if (owned.contains('health_profile')) {
          _tablesWith(db, 'health_profile_id')
              .forEach(deleting('health_profile_id IN (SELECT id FROM health_profile WHERE user_id IN ($marks))'));
        }
        owned.forEach(deleting('user_id IN ($marks)'));
        final present = _tablesWith(db, null).toSet();
        _clearedWhenExcluding.where(present.contains).map((t) => 'DELETE FROM "$t"').forEach(db.execute);
        if (present.containsAll(const ['own_sync_dirty', 'own_sync_version'])) _dropMarksOfNobody(db, present);
        db.execute('COMMIT');
      } on Object {
        db.execute('ROLLBACK');
        rethrow;
      }
      db.execute('VACUUM');
    } finally {
      db.dispose();
    }
  }

  /// Marks name no account. Once the left-out accounts' rows are erased, those
  /// that match no row and nothing the other accounts' sync knows are dropped.
  /// The rest must stay: without its mark a change has no time, and after a
  /// restore could not be told from a newer one.
  static void _dropMarksOfNobody(CommonDatabase db, Set<String> present) {
    final ids = {for (final e in kSyncEntities) e.table: e.idColumn};
    final marked = db.select('SELECT DISTINCT tbl FROM own_sync_dirty').map((r) => r.values.first! as String).toList();
    for (final table in marked) {
      final hasRow = present.contains(table) ? 'item_id IN (SELECT "${ids[table] ?? 'id'}" FROM "$table") OR ' : '';
      db.execute(
        'DELETE FROM own_sync_dirty WHERE tbl = ? AND NOT ($hasRow item_id IN (SELECT item_id FROM own_sync_version))',
        [table],
      );
    }
  }

  /// Every table, or every table with a column named [column].
  static List<String> _tablesWith(CommonDatabase db, String? column) => db
      .select(
        "SELECT m.name FROM sqlite_master m WHERE m.type = 'table' AND m.name NOT LIKE 'sqlite_%'"
        '${column == null ? '' : ' AND EXISTS (SELECT 1 FROM pragma_table_info(m.name) c WHERE c.name = ?)'}',
        [if (column != null) column],
      )
      .map((r) => r.values.first! as String)
      .toList();

  /// Deletes the rows of [table] matching [where], after first deleting (the
  /// same way) every row of another table whose foreign key points at them.
  /// [path] guards against reference cycles. A delete guard (an append-only
  /// trigger such as the dose history's) is lifted for the statement and put
  /// back straight after, inside the transaction: this is the uploaded copy,
  /// erasing a deleted account from it is a legal duty, and the phone's own
  /// database keeps its guard untouched.
  static void _deleteWhere(CommonDatabase db, String table, String where, List<Object?> args, List<String> path) {
    db
        .select(
          'SELECT m.name AS child, f."from" AS col, f."to" AS parent_col '
          'FROM sqlite_master m, pragma_foreign_key_list(m.name) f '
          "WHERE m.type = 'table' AND lower(f.\"table\") = lower(?)",
          [table],
        )
        .map((r) => (child: r['child'] as String, col: r['col'] as String, parentCol: r['parent_col'] as String?))
        .where((r) => r.child != table && !path.contains(r.child))
        .toList()
        .forEach(
          (r) => _deleteWhere(
            db,
            r.child,
            '"${r.col}" IN (SELECT "${r.parentCol ?? _primaryKey(db, table)}" FROM "$table" WHERE $where)',
            args,
            [...path, table],
          ),
        );
    final guards = db
        .select("SELECT name, sql FROM sqlite_master WHERE type = 'trigger' AND lower(tbl_name) = lower(?)", [table])
        .map((r) => (name: r['name'] as String, sql: r['sql'] as String))
        .where((g) => _isDeleteGuard(g.sql))
        .toList();
    guards.map((g) => 'DROP TRIGGER "${g.name}"').forEach(db.execute);
    db.execute('DELETE FROM "$table" WHERE $where', args);
    guards.map((g) => g.sql).forEach(db.execute);
  }

  static bool _isDeleteGuard(String sql) {
    final s = sql.toUpperCase().replaceAll(RegExp(r'\s+'), ' ');
    return s.contains('BEFORE DELETE ON') && s.contains('RAISE(ABORT');
  }

  /// The single-column primary key of [table]; `rowid` when there is none.
  static String _primaryKey(CommonDatabase db, String table) {
    final rows = db.select('SELECT name FROM pragma_table_info(?) WHERE pk = 1', [table]);
    return rows.isEmpty ? 'rowid' : rows.first.values.first! as String;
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
      source
        ..execute("ATTACH DATABASE '${_quote(target.path)}' AS tgt KEY \"x'$targetKeyHex'\"")
        ..select("SELECT sqlcipher_export('tgt')")
        ..execute('PRAGMA tgt.user_version = $version');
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

  /// Whether [snapshotBytes] (a backup's database snapshot) opens with
  /// [snapshotKey] and holds tables: written to `<tempDir>/check.db`, opened,
  /// then deleted again. The live database is untouched. A snapshot that
  /// does not open is false; local I/O errors throw.
  Future<bool> canOpen(Uint8List snapshotBytes, Uint8List snapshotKey) async {
    await _tempDir.create(recursive: true);
    final check = File('${_tempDir.path}/check.db');
    _deleteIfExists(check);
    await check.writeAsBytes(snapshotBytes, flush: true);
    try {
      _openSnapshot(check, _rawKeyHex(snapshotKey)).dispose();
      return true;
    } on Object {
      return false;
    } finally {
      _deleteIfExists(check);
    }
  }

  /// Size in bytes of the live database file plus its `-wal` file, if any.
  Future<int> sourceBytes() async {
    return [_dbFile, File('${_dbFile.path}-wal')].fold<int>(0, (a, f) => a + (f.existsSync() ? f.lengthSync() : 0));
  }

  Future<void> _detach() => _db.customStatement('DETACH DATABASE bk');

  static int _userVersion(CommonDatabase db) => db.select('PRAGMA user_version').first.values.first! as int;

  /// Opens [snapshot] with its key and proves the key is right (a wrong key
  /// only surfaces on the first read).
  static CommonDatabase _openSnapshot(File snapshot, String hex) {
    // A missing or page-less file would otherwise open as an empty database
    // and "restore" nothing over the user's data.
    // Default (create) mode on purpose: ATTACH inherits the main connection's
    // open flags, so read-only or no-create would stop it creating the target.
    if (!snapshot.existsSync() || snapshot.lengthSync() == 0) throw StateError('snapshot missing or empty');
    final db = openRawDatabase(snapshot.path);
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
