import 'dart:io';
import 'dart:typed_data';

import 'package:core/core.dart';
import 'package:core/src/db/db_key.dart';
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqlite3/sqlite3.dart' as sqlite;

/// Runs in `app/`, where package:sqlite3's build hook links SQLCipher
/// (`hooks: user_defines: sqlite3: source: sqlcipher`); packages/core tests
/// get plain SQLite, so the encryption behaviour is tested here. The
/// non-crypto behaviour lives in packages/core/test/backup/db_snapshotter_test.dart.
void main() {
  late Directory dir;
  late Directory tempDir;
  late File dbFile;
  late AppDatabase db;
  final sourceKeyHex = generateDbKeyHex();
  final snapshotKey = Uint8List.fromList(List<int>.generate(32, (i) => i + 1));
  final wrongKey = Uint8List.fromList(List<int>.filled(32, 9));

  setUp(() async {
    dir = Directory.systemTemp.createTempSync('db_snapshotter_cipher');
    tempDir = Directory('${dir.path}/tmp')..createSync();
    dbFile = File('${dir.path}/$kDbFileName');
    db = AppDatabase(
      NativeDatabase(
        dbFile,
        setup: (raw) {
          raw.execute("PRAGMA key = \"x'$sourceKeyHex'\"");
          if (raw.select('PRAGMA cipher_version').isEmpty) throw StateError('SQLCipher not loaded');
        },
      ),
    );
    await db.customStatement('CREATE TABLE snap_a (id INTEGER PRIMARY KEY, v TEXT)');
    await db.customStatement('CREATE TABLE snap_b (id INTEGER PRIMARY KEY, v TEXT)');
    await db.customStatement("INSERT INTO snap_a (v) VALUES ('a1'), ('a2')");
    await db.customStatement("INSERT INTO snap_b (v) VALUES ('b1')");
    await db.customStatement('PRAGMA user_version = 7');
  });

  tearDown(() async {
    await db.close();
    dir.deleteSync(recursive: true);
  });

  DbSnapshotter snapshotter() => DbSnapshotter(db, dbFile: dbFile, tempDir: tempDir);

  String hexOf(Uint8List k) => k.map((b) => b.toRadixString(16).padLeft(2, '0')).join();

  sqlite.Database open(File f, String hex) {
    final raw = sqlite.sqlite3.open(f.path)..execute("PRAGMA key = \"x'$hex'\"");
    addTearDown(raw.dispose);
    return raw;
  }

  List<Object?> column(sqlite.Database raw, String sql) => raw.select(sql).map((r) => r.values.first).toList();

  test('export carries the same rows, readable with the snapshot key', () async {
    final snap = await snapshotter().export(snapshotKey);
    final raw = open(snap, hexOf(snapshotKey));
    expect(column(raw, 'SELECT v FROM snap_a ORDER BY id'), ['a1', 'a2']);
    expect(column(raw, 'SELECT v FROM snap_b ORDER BY id'), ['b1']);
    expect(column(raw, 'PRAGMA user_version'), [7]);
  });

  test('a different key cannot open the snapshot', () async {
    final snap = await snapshotter().export(snapshotKey);
    expect(
      () => open(snap, hexOf(wrongKey)).select('SELECT count(*) FROM sqlite_master'),
      throwsA(isA<sqlite.SqliteException>()),
    );
  });

  test('the snapshot is encrypted on disk', () async {
    final snap = await snapshotter().export(snapshotKey);
    final head = snap.openSync();
    final bytes = head.readSync(16);
    head.closeSync();
    expect(String.fromCharCodes(bytes), isNot('SQLite format 3\u0000'));
  });

  test('only snap.db is left in tempDir after export', () async {
    await snapshotter().export(snapshotKey);
    expect(tempDir.listSync().map((e) => e.uri.pathSegments.last), ['snap.db']);
  });

  test('export leaves the live database usable', () async {
    await snapshotter().export(snapshotKey);
    await db.customStatement("INSERT INTO snap_a (v) VALUES ('a3')");
    final rows = await db.customSelect('SELECT count(*) AS c FROM snap_a').getSingle();
    expect(rows.read<int>('c'), 3);
  });

  test('importInto re-keys into the target and preserves user_version', () async {
    final s = snapshotter();
    final snap = await s.export(snapshotKey);
    expect(await s.schemaVersionOf(snap, snapshotKey), 7);

    final target = File('${dir.path}/restored.db');
    final targetKey = generateDbKeyHex();
    await s.importInto(snapshot: snap, snapshotKey: snapshotKey, target: target, targetKeyHex: targetKey);

    final raw = open(target, targetKey);
    expect(column(raw, 'SELECT v FROM snap_a ORDER BY id'), ['a1', 'a2']);
    expect(column(raw, 'SELECT v FROM snap_b ORDER BY id'), ['b1']);
    expect(column(raw, 'PRAGMA user_version'), [7]);
  });

  test('importInto empties clearTables in the target only, skipping absent ones', () async {
    final s = snapshotter();
    final snap = await s.export(snapshotKey);
    final target = File('${dir.path}/restored.db');
    final targetKey = generateDbKeyHex();
    await s.importInto(
      snapshot: snap,
      snapshotKey: snapshotKey,
      target: target,
      targetKeyHex: targetKey,
      clearTables: ['snap_b', 'not_a_table'],
    );

    final raw = open(target, targetKey);
    expect(column(raw, 'SELECT v FROM snap_a ORDER BY id'), ['a1', 'a2']);
    expect(column(raw, 'SELECT count(*) FROM snap_b'), [0]);
    expect(column(open(snap, hexOf(snapshotKey)), 'SELECT count(*) FROM snap_b'), [1]);
  });

  test('a keyed snapshot with no tables is refused and leaves no target', () async {
    final snap = File('${dir.path}/no_tables.db');
    final raw = sqlite.sqlite3.open(snap.path)
      ..execute("PRAGMA key = \"x'${hexOf(snapshotKey)}'\"")
      ..execute('PRAGMA user_version = 3')
      ..execute('CREATE TABLE t (x)')
      ..execute('DROP TABLE t')
      ..dispose();
    expect(snap.lengthSync(), greaterThan(0));
    final target = File('${dir.path}/restored.db');
    await expectLater(
      snapshotter().importInto(
        snapshot: snap,
        snapshotKey: snapshotKey,
        target: target,
        targetKeyHex: generateDbKeyHex(),
      ),
      throwsStateError,
    );
    expect(target.existsSync(), isFalse);
  });

  test('importInto with the wrong snapshot key leaves no target behind', () async {
    final snap = await snapshotter().export(snapshotKey);
    final target = File('${dir.path}/restored.db');
    await expectLater(
      snapshotter().importInto(
        snapshot: snap,
        snapshotKey: wrongKey,
        target: target,
        targetKeyHex: generateDbKeyHex(),
      ),
      throwsA(isA<sqlite.SqliteException>()),
    );
    expect(target.existsSync(), isFalse);
  });
}
