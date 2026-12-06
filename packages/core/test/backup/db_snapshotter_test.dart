import 'dart:io';
import 'dart:typed_data';

import 'package:core/core.dart';
import 'package:core/src/db/db_key.dart';
import 'package:drift/drift.dart';
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqlite3/sqlite3.dart' as sqlite;

/// Host `flutter test` loads plain SQLite unless the SQLCipher build hook runs
/// (it does not for packages/core), so the encryption tests need a runtime
/// probe. The key-validation, file-size and guard tests below run everywhere.
final bool _hasSqlCipher = () {
  final db = sqlite.sqlite3.openInMemory();
  try {
    return db.select('PRAGMA cipher_version').isNotEmpty;
  } finally {
    db.dispose();
  }
}();

const _noCipherReason = 'host sqlite has no SQLCipher (PRAGMA cipher_version returns no row)';

void main() {
  late Directory dir;
  late Directory tempDir;
  late File dbFile;
  late AppDatabase db;
  final sourceKeyHex = generateDbKeyHex();
  final snapshotKey = Uint8List.fromList(List<int>.generate(32, (i) => i + 1));

  setUp(() async {
    dir = Directory.systemTemp.createTempSync('db_snapshotter');
    tempDir = Directory('${dir.path}/tmp')..createSync();
    dbFile = File('${dir.path}/$kDbFileName');
    db = AppDatabase(
      NativeDatabase(
        dbFile,
        setup: (raw) {
          if (_hasSqlCipher) raw.execute("PRAGMA key = \"x'$sourceKeyHex'\"");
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

  sqlite.Database open(File f, String hex) {
    final raw = sqlite.sqlite3.open(f.path);
    raw.execute("PRAGMA key = \"x'$hex'\"");
    return raw;
  }

  String hexOf(Uint8List k) => k.map((b) => b.toRadixString(16).padLeft(2, '0')).join();

  List<Object?> column(sqlite.Database raw, String sql) => raw.select(sql).map((r) => r.values.first).toList();

  group('without SQLCipher', () {
    test('export rejects a key that is not 32 bytes, before touching SQL', () async {
      await expectLater(snapshotter().export(Uint8List(31)), throwsArgumentError);
      expect(tempDir.listSync(), isEmpty);
    });

    test('importInto rejects a malformed target key', () async {
      await expectLater(
        snapshotter().importInto(
          snapshot: File('${dir.path}/none.db'),
          snapshotKey: snapshotKey,
          target: File('${dir.path}/target.db'),
          targetKeyHex: "x'; DROP TABLE t; --",
        ),
        throwsArgumentError,
      );
    });

    test('importInto refuses an existing target and leaves it alone', () async {
      final target = File('${dir.path}/target.db')..writeAsStringSync('keep');
      await expectLater(
        snapshotter().importInto(
          snapshot: File('${dir.path}/none.db'),
          snapshotKey: snapshotKey,
          target: target,
          targetKeyHex: generateDbKeyHex(),
        ),
        throwsStateError,
      );
      expect(target.readAsStringSync(), 'keep');
    });

    test('sourceBytes is the main file plus its -wal', () async {
      final bare =
          DbSnapshotter(db, dbFile: File('${dir.path}/x.db')..writeAsBytesSync(Uint8List(100)), tempDir: tempDir);
      expect(await bare.sourceBytes(), 100);
      File('${dir.path}/x.db-wal').writeAsBytesSync(Uint8List(40));
      expect(await bare.sourceBytes(), 140);
    });

    test('sourceBytes is 0 when neither file exists', () async {
      final none = DbSnapshotter(db, dbFile: File('${dir.path}/missing.db'), tempDir: tempDir);
      expect(await none.sourceBytes(), 0);
    });
  });

  group('SQLCipher export / import', () {
    void skipIfNoCipher(String name, Future<void> Function() body) =>
        test(name, body, skip: _hasSqlCipher ? false : _noCipherReason);

    skipIfNoCipher('export carries the same rows, readable with the snapshot key', () async {
      final snap = await snapshotter().export(snapshotKey);
      final raw = open(snap, hexOf(snapshotKey));
      addTearDown(raw.dispose);
      expect(column(raw, 'SELECT v FROM snap_a ORDER BY id'), ['a1', 'a2']);
      expect(column(raw, 'SELECT v FROM snap_b ORDER BY id'), ['b1']);
      expect(column(raw, 'PRAGMA user_version'), [7]);
    });

    skipIfNoCipher('a different key cannot open the snapshot', () async {
      final snap = await snapshotter().export(snapshotKey);
      final wrong = Uint8List.fromList(List<int>.filled(32, 9));
      expect(() {
        final raw = open(snap, hexOf(wrong));
        addTearDown(raw.dispose);
        raw.select('SELECT count(*) FROM sqlite_master');
      }, throwsA(isA<sqlite.SqliteException>()));
    });

    skipIfNoCipher('the snapshot is encrypted on disk', () async {
      final snap = await snapshotter().export(snapshotKey);
      final head = snap.openSync()..setPositionSync(0);
      final bytes = head.readSync(16);
      head.closeSync();
      expect(String.fromCharCodes(bytes), isNot('SQLite format 3\u0000'));
    });

    skipIfNoCipher('only snap.db is left in tempDir after export', () async {
      await snapshotter().export(snapshotKey);
      expect(tempDir.listSync().map((e) => e.uri.pathSegments.last), ['snap.db']);
    });

    skipIfNoCipher('export leaves the live database usable', () async {
      await snapshotter().export(snapshotKey);
      await db.customStatement("INSERT INTO snap_a (v) VALUES ('a3')");
      final rows = await db.customSelect('SELECT count(*) AS c FROM snap_a').getSingle();
      expect(rows.read<int>('c'), 3);
    });

    skipIfNoCipher('importInto re-keys into the target and preserves user_version', () async {
      final s = snapshotter();
      final snap = await s.export(snapshotKey);
      expect(await s.schemaVersionOf(snap, snapshotKey), 7);

      final target = File('${dir.path}/restored.db');
      final targetKey = generateDbKeyHex();
      await s.importInto(snapshot: snap, snapshotKey: snapshotKey, target: target, targetKeyHex: targetKey);

      final raw = open(target, targetKey);
      addTearDown(raw.dispose);
      expect(column(raw, 'SELECT v FROM snap_a ORDER BY id'), ['a1', 'a2']);
      expect(column(raw, 'SELECT v FROM snap_b ORDER BY id'), ['b1']);
      expect(column(raw, 'PRAGMA user_version'), [7]);
    });

    skipIfNoCipher('importInto with the wrong snapshot key leaves no target behind', () async {
      final snap = await snapshotter().export(snapshotKey);
      final target = File('${dir.path}/restored.db');
      await expectLater(
        snapshotter().importInto(
          snapshot: snap,
          snapshotKey: Uint8List.fromList(List<int>.filled(32, 9)),
          target: target,
          targetKeyHex: generateDbKeyHex(),
        ),
        throwsA(isA<sqlite.SqliteException>()),
      );
      expect(target.existsSync(), isFalse);
    });
  });
}
