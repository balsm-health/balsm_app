import 'dart:io';

import 'package:core/core.dart';
import 'package:core/src/db/db_key.dart';
import 'package:flutter_test/flutter_test.dart';

/// Own-cloud sync learns what changed from database triggers. What a trigger
/// sees depends on the SQLite build, so this repeats the checks the design
/// rests on with the SQLCipher the app ships (core's tests get plain SQLite).
void main() {
  late Directory dir;
  late AppDatabase db;

  setUp(() async {
    dir = Directory.systemTemp.createTempSync('own_sync_triggers');
    db = AppDatabase.openKeyed('${dir.path}/balsm.db', generateDbKeyHex());
    await db.customStatement("INSERT INTO health_profile (id, user_id, is_self, updated_at) VALUES ('p', 'u', 1, '1')");
    await db.customStatement(
      "INSERT INTO check_in (id, health_profile_id, recorded_at, mood) VALUES ('c', 'p', '2020-01-01', 3)",
    );
    await db.customStatement("INSERT INTO check_in_symptom (check_in_id, symptom_id) VALUES ('c', 's')");
    await db.customStatement("INSERT INTO own_sync_account (user_id) VALUES ('u')");
  });
  tearDown(() async {
    await db.close();
    dir.deleteSync(recursive: true);
  });

  Future<Set<String>> dirty() async => (await db.customSelect('SELECT tbl, item_id FROM own_sync_dirty').get())
      .map((r) => '${r.read<String>('tbl')}/${r.read<String>('item_id')}')
      .toSet();
  Future<void> checkIn(String verb, {String tail = ''}) => db.customStatement(
        "$verb INTO check_in (id, health_profile_id, recorded_at, mood) VALUES ('c', 'p', '2020-01-01', 4) $tail",
      );

  test('this database is SQLCipher', () async {
    expect(await db.customSelect('PRAGMA cipher_version').get(), isNotEmpty);
  });

  test('INSERT OR REPLACE records the item', () async {
    await checkIn('INSERT OR REPLACE');
    expect(await dirty(), {'check_in/c'});
  });

  test('INSERT OR REPLACE cascades to the child rows', () async {
    await checkIn('INSERT OR REPLACE');
    expect(await db.customSelect('SELECT 1 FROM check_in_symptom').get(), isEmpty);
  });

  test('ON CONFLICT DO UPDATE records the item', () async {
    await checkIn('INSERT', tail: 'ON CONFLICT(id) DO UPDATE SET mood = excluded.mood');
    expect(await dirty(), {'check_in/c'});
  });

  test('INSERT OR IGNORE on an existing row records nothing', () async {
    await checkIn('INSERT OR IGNORE');
    expect(await dirty(), isEmpty);
  });

  test('a cascading delete records the item once', () async {
    await db.customStatement('DELETE FROM check_in');
    expect(await dirty(), {'check_in/c'});
  });

  test('a write under INSERT OR IGNORE still updates an item recorded before', () async {
    await checkIn('INSERT OR REPLACE');
    await db.customStatement('UPDATE own_sync_dirty SET at = 1');
    await db.customStatement("INSERT OR IGNORE INTO check_in_symptom (check_in_id, symptom_id) VALUES ('c', 't')");
    final at = (await db.customSelect('SELECT at FROM own_sync_dirty').getSingle()).read<int>('at');
    expect(at, greaterThan(1));
  });

  test('the number of rows a statement reports does not count the triggers', () async {
    expect(await db.customUpdate("UPDATE check_in SET mood = 5 WHERE id = 'c'"), 1);
  });
}
