import 'dart:io';
import 'dart:typed_data';

import 'package:core/core.dart';
import 'package:core/src/db/db_key.dart';
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late Directory dir;
  late Directory tempDir;
  late File dbFile;
  late AppDatabase db;
  final snapshotKey = Uint8List.fromList(List<int>.generate(32, (i) => i + 1));

  setUp(() async {
    dir = Directory.systemTemp.createTempSync('db_snapshotter');
    tempDir = Directory('${dir.path}/tmp')..createSync();
    dbFile = File('${dir.path}/$kDbFileName');
    db = AppDatabase(NativeDatabase(dbFile));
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

  // Encryption behaviour is tested in app/test/backup/db_snapshotter_sqlcipher_test.dart,
  // where SQLCipher is linked; packages/core tests get plain SQLite.
  group('DbSnapshotter without SQLCipher', () {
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

    test('importInto rejects a malformed clearTables name and creates no target', () async {
      final target = File('${dir.path}/target.db');
      await expectLater(
        snapshotter().importInto(
          snapshot: File('${dir.path}/none.db'),
          snapshotKey: snapshotKey,
          target: target,
          targetKeyHex: generateDbKeyHex(),
          clearTables: ['sync_outbox', 'x; DROP TABLE snap_a'],
        ),
        throwsArgumentError,
      );
      expect(target.existsSync(), isFalse);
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

    test('importInto with a missing snapshot throws and creates neither file', () async {
      final snap = File('${dir.path}/none.db');
      final target = File('${dir.path}/target.db');
      await expectLater(
        snapshotter().importInto(
          snapshot: snap,
          snapshotKey: snapshotKey,
          target: target,
          targetKeyHex: generateDbKeyHex(),
        ),
        throwsStateError,
      );
      expect(snap.existsSync(), isFalse);
      expect(target.existsSync(), isFalse);
    });

    test('a 0-byte snapshot is refused by importInto and schemaVersionOf', () async {
      final snap = File('${dir.path}/empty.db')..writeAsBytesSync([]);
      final target = File('${dir.path}/target.db');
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
      await expectLater(snapshotter().schemaVersionOf(snap, snapshotKey), throwsStateError);
    });

    test('schemaVersionOf a missing snapshot throws and creates no file', () async {
      final snap = File('${dir.path}/none.db');
      await expectLater(snapshotter().schemaVersionOf(snap, snapshotKey), throwsStateError);
      expect(snap.existsSync(), isFalse);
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
}
