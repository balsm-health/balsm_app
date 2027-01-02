import 'dart:io';
import 'dart:typed_data';

import 'package:core/core.dart';
import 'package:core/src/own_sync/model/sync_table_map.dart';
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late Directory root;
  late AppDatabase db;
  late EncryptedFileStore vault;
  final start = DateTime.utc(2020, 6);

  setUp(() async {
    root = await Directory.systemTemp.createTemp('left_files');
    db = AppDatabase(NativeDatabase.memory());
    await db.customStatement('PRAGMA foreign_keys = OFF');
    vault = EncryptedFileStore(
      root: root,
      activeUser: () => const UserId.value('u'),
      keyFor: (_) async => List.filled(32, 7),
    );
  });
  tearDown(() async {
    await db.close();
    await root.delete(recursive: true);
  });

  Future<String> save(String name) => vault.save(name, Uint8List.fromList([1, 2, 3]));
  Future<void> tidy(int day) => LeftFiles(db, vault).tidy(start.add(Duration(days: day)));

  /// A look on each of [days], as when Balsm is opened daily.
  Future<void> tidyOn(Iterable<int> days) => Future.forEach(days, tidy);
  Iterable<int> daysTo(int last, {int from = 0}) => Iterable.generate(last - from + 1, (i) => from + i);
  Future<List<String>> files() async => (await vault.listAll()).map((f) => f.fileName).toList()..sort();
  Future<void> record(String id, String path) => db.customStatement(
        'INSERT INTO health_record (id, user_id, type, title, tags, source, file_path, taken_at, created_at) '
        "VALUES (?, 'u', 'lab', 'Invented Result', '[]', 'self', ?, 'x', 'x')",
        [id, path],
      );
  Future<void> removeRecord(String id) => db.customStatement('DELETE FROM health_record WHERE id = ?', [id]);

  test('a file nothing uses is kept at first', () async {
    await save('a.pdf');
    await tidyOn(daysTo(29));
    expect(await files(), ['a.pdf']);
  });

  test('a file nothing has used for the whole waiting time is deleted', () async {
    await save('a.pdf');
    await tidyOn(daysTo(30));
    expect(await files(), isEmpty);
  });

  test('a file first seen unused after a long time away is not deleted at once', () async {
    await save('a.pdf');
    await tidy(400);
    expect(await files(), ['a.pdf']);
  });

  test('a file whose record is there is never deleted', () async {
    await record('r', await save('a.pdf'));
    await tidyOn([0, 400, 401, 402, 403, 404]);
    expect(await files(), ['a.pdf']);
  });

  test('a file two records share stays while one of them is there', () async {
    final path = await save('a.pdf');
    await record('r1', path);
    await record('r2', path);
    await removeRecord('r1');
    await tidyOn([0, 400, 401, 402, 403, 404]);
    expect(await files(), ['a.pdf']);
  });

  test('a file that was used again in between waits the whole time anew', () async {
    final path = await save('a.pdf');
    await tidy(0);
    await record('r', path);
    await tidy(20);
    await removeRecord('r');
    await tidyOn(daysTo(60, from: 31));
    expect(await files(), ['a.pdf']);
  });

  test('one look by a clock that is months ahead deletes nothing', () async {
    await save('a.pdf');
    await tidyOn([0, 1, 200]);
    expect(await files(), ['a.pdf']);
  });

  test('nor do many looks on that one day', () async {
    await save('a.pdf');
    await tidyOn([0, 1, 200, 200, 200, 200]);
    expect(await files(), ['a.pdf']);
  });

  test('a file used and left again between two looks waits the whole time anew', () async {
    final path = await save('a.pdf');
    await tidyOn(daysTo(20));
    await record('r', path);
    await removeRecord('r');
    await tidyOn(daysTo(45, from: 21));
    expect(await files(), ['a.pdf']);
  });

  test('so does one a record takes back that had another', () async {
    final path = await save('a.pdf');
    await record('r', await save('b.pdf'));
    await tidyOn(daysTo(20));
    await db.customStatement('UPDATE health_record SET file_path = ?', [path]);
    await db.customStatement("UPDATE health_record SET file_path = 'u/b.pdf.enc'");
    await tidyOn(daysTo(45, from: 21));
    expect(await files(), ['a.pdf', 'b.pdf']);
  });

  test('noted by a clock that was ahead, it waits the whole time from now', () async {
    await save('a.pdf');
    await tidy(1000);
    await tidyOn(daysTo(29));
    expect(await files(), ['a.pdf']);
  });

  test('noted by a clock that was ahead, it is deleted in the end', () async {
    await save('a.pdf');
    await tidy(1000);
    await tidyOn(daysTo(30));
    expect(await files(), isEmpty);
  });

  test('rows that still name the account from before it went online keep their files', () async {
    await record('r', (await save('a.pdf')).replaceFirst('u/', 'before/'));
    await tidyOn([0, 400, 401, 402, 403, 404]);
    expect(await files(), ['a.pdf']);
  });

  final uses = {
    'a scan of a pregnancy':
        'INSERT INTO pregnancy_item (id, pregnancy_id, about, kind, recorded_on, attachment_ref, created_at) '
            "VALUES ('p', 'preg', 'baby', 'scan', 'x', ?, 1)",
    'a prescription':
        'INSERT INTO prescription (id, user_id, clinician, items, issued_at, created_at, attachment_kind, '
            "attachment_path) VALUES ('rx', 'u', 'Invented', '[]', 'x', 'x', 'image', ?)",
    'an older prescription, of an unknown kind':
        'INSERT INTO prescription (id, user_id, clinician, items, issued_at, created_at, attachment_path) '
            "VALUES ('rx', 'u', 'Invented', '[]', 'x', 'x', ?)",
    'a care team member':
        "INSERT INTO care_provider_file (id, care_provider_id, path, created_at) VALUES ('c', 'cp', ?, 1)",
  };
  uses.entries.map((e) => (e.key, e.value)).forEach((use) {
    final (name, sql) = use;
    test('the file of $name is used', () async {
      await db.customStatement(sql, [await save('a.pdf')]);
      await tidy(0);
      await tidy(400);
      expect(await files(), ['a.pdf']);
    });
  });

  test('the file of a pregnancy item the patient deleted is left behind too', () async {
    await db.customStatement(uses['a scan of a pregnancy']!, [await save('a.pdf')]);
    await db.customStatement('UPDATE pregnancy_item SET deleted_at = 1');
    await tidyOn(daysTo(30));
    expect(await files(), isEmpty);
  });

  test('what waits to be deleted is named, for the backup to leave out', () async {
    await save('a.pdf');
    await tidy(0);
    expect(await LeftFiles(db, vault).waiting(), {'u/a.pdf'});
  });

  test('a file used again is not left out of the backup, even before the next look', () async {
    final path = await save('a.pdf');
    await tidy(0);
    await record('r', path);
    expect(await LeftFiles(db, vault).waiting(), isEmpty);
  });

  test('a file nobody has looked at yet is not left out of the backup', () async {
    await save('a.pdf');
    expect(await LeftFiles(db, vault).waiting(), isEmpty);
  });

  test('every file column that syncs is one the rule knows', () {
    final synced = kSyncEntities.expand((e) => e.fileColumns.map((c) => '${e.table}.$c')).toSet();
    expect(synced.difference(kVaultColumns.map((c) => '${c.table}.${c.column}').toSet()), isEmpty);
  });

  test('every column that looks like a file is one the rule knows', () async {
    final found = await db
        .customSelect(
          "SELECT m.name || '.' || c.name AS n FROM sqlite_master m, pragma_table_info(m.name) c "
          "WHERE m.type = 'table' AND (c.name LIKE '%path%' OR c.name LIKE '%attachment_ref%') "
          "AND m.name NOT LIKE 'map_pack%' AND m.name NOT LIKE 'own_sync%'",
        )
        .get();
    expect(
      found.map((r) => r.read<String>('n')).toSet(),
      kVaultColumns.map((c) => '${c.table}.${c.column}').toSet(),
    );
  });

  test('what sync knows of a file that is gone is forgotten', () async {
    await db.customStatement(
      "INSERT INTO own_sync_file (user_id, path, hash, size, name) VALUES ('u', 'u/gone.enc', 'h', 1, 'n')",
    );
    await LeftFiles(db, vault).tidy(DateTime.utc(2020));
    expect(await db.customSelect('SELECT 1 FROM own_sync_file').get(), isEmpty);
  });
}
