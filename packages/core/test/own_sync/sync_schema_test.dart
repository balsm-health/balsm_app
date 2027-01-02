import 'package:core/core.dart';
import 'package:core/src/own_sync/track/sync_schema.dart';
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late AppDatabase db;
  setUp(() async {
    db = AppDatabase(NativeDatabase.memory());
    await db.customStatement("INSERT INTO health_profile (id, user_id, is_self, updated_at) VALUES ('p', 'u', 1, '1')");
  });
  tearDown(() => db.close());

  Future<Set<String>> dirty() async => (await db.customSelect('SELECT tbl, item_id FROM own_sync_dirty').get())
      .map((r) => '${r.read<String>('tbl')}/${r.read<String>('item_id')}')
      .toSet();
  Future<void> turnOn() => db.customStatement("INSERT INTO own_sync_account (user_id) VALUES ('u')");
  Future<void> clean() => db.customStatement('DELETE FROM own_sync_dirty');
  Future<void> allergy(String id, {String verb = 'INSERT'}) => db.customStatement(
        '$verb INTO allergy (id, health_profile_id, name, severity, created_at) '
        "VALUES ('$id', 'p', 'Invented', 'mild', '2020-01-01')",
      );
  Future<void> checkIn(String id, {String verb = 'INSERT'}) => db.customStatement(
        "$verb INTO check_in (id, health_profile_id, recorded_at, mood) VALUES ('$id', 'p', '2020-01-01', 3)",
      );

  test('nothing is recorded while sync is off', () async {
    await allergy('a');
    expect(await dirty(), isEmpty);
  });

  test('a new row is recorded', () async {
    await turnOn();
    await allergy('a');
    expect(await dirty(), {'allergy/a'});
  });

  test('a changed row is recorded', () async {
    await allergy('a');
    await turnOn();
    await db.customStatement("UPDATE allergy SET severity = 'severe'");
    expect(await dirty(), {'allergy/a'});
  });

  test('a deleted row is recorded', () async {
    await allergy('a');
    await turnOn();
    await db.customStatement('DELETE FROM allergy');
    expect(await dirty(), {'allergy/a'});
  });

  test('a child row records its item', () async {
    await checkIn('c');
    await turnOn();
    await db.customStatement("INSERT INTO check_in_symptom (check_in_id, symptom_id) VALUES ('c', 's')");
    expect(await dirty(), {'check_in/c'});
  });

  test('replacing an item whose children cascade away records it', () async {
    await checkIn('c');
    await db.customStatement("INSERT INTO check_in_symptom (check_in_id, symptom_id) VALUES ('c', 's')");
    await turnOn();
    await checkIn('c', verb: 'INSERT OR REPLACE');
    expect(await dirty(), {'check_in/c'});
  });

  test('an "added by" row records the item it describes', () async {
    await turnOn();
    await db.customStatement(
      'INSERT INTO entry_provenance (id, health_profile_id, entry_kind, entry_id, actor_kind, action, occurred_at) '
      "VALUES ('e', 'p', 'check_in', 'c', 'self', 'added', '2020-01-01')",
    );
    expect(await dirty(), {'check_in/c'});
  });

  test('deleting an item records the rows that go with it', () async {
    await db.customStatement(
      "INSERT INTO care_provider (id, health_profile_id, type, name, created_at) VALUES ('d', 'p', 'doctor', 'X', 1)",
    );
    await db.customStatement(
      "INSERT INTO care_provider_file (id, care_provider_id, path, kind, created_at) VALUES ('l', 'd', 'x', 'link', 1)",
    );
    await turnOn();
    await db.customStatement('DELETE FROM care_provider');
    expect(await dirty(), {'care_provider/d', 'care_provider_file/l'});
  });

  test('an item is recorded once, with the time of its last change', () async {
    await turnOn();
    await allergy('a');
    await db.customStatement('UPDATE own_sync_dirty SET at = 1');
    await db.customStatement("UPDATE allergy SET severity = 'severe'");
    final at = await db.customSelect('SELECT at FROM own_sync_dirty').get();
    expect(at.map((r) => r.read<int>('at') > 1), [true]);
  });

  test('the time recorded is now', () async {
    await turnOn();
    await allergy('a');
    final at = (await db.customSelect('SELECT at FROM own_sync_dirty').getSingle()).read<int>('at');
    expect(DateTime.now().millisecondsSinceEpoch - at, inInclusiveRange(-1000, 60000));
  });

  test('nothing is recorded while tracking is suspended', () async {
    await turnOn();
    await withoutSyncTracking(db, () => allergy('a'));
    expect(await dirty(), isEmpty);
  });

  test('tracking is back afterwards', () async {
    await turnOn();
    await withoutSyncTracking(db, () => allergy('a'));
    await allergy('b');
    expect(await dirty(), {'allergy/b'});
  });

  test('tracking is back after a failure', () async {
    await turnOn();
    await expectLater(withoutSyncTracking<void>(db, () => throw StateError('invented')), throwsStateError);
    await allergy('b');
    expect(await dirty(), {'allergy/b'});
  });

  test('suspending inside a suspension keeps it until the outer one ends', () async {
    await turnOn();
    await withoutSyncTracking(db, () async {
      await withoutSyncTracking(db, () => allergy('a'));
      await allergy('b');
    });
    expect(await dirty(), isEmpty);
  });

  test('suspending works on a database that has no sync tables', () async {
    await clean();
    await db.customStatement('DROP TABLE own_sync_suspended');
    expect(await withoutSyncTracking(db, () async => 7), 7);
  });

  test('a database from an earlier build gets the columns added since', () async {
    await Future.forEach(
      ['header', 'missing_since', 'gone'].map((c) => 'ALTER TABLE own_sync_cloud DROP COLUMN $c'),
      db.customStatement,
    );
    await ensureSyncSchema(db);
    final columns = await db.customSelect('PRAGMA table_info(own_sync_cloud)').get();
    expect(columns.map((c) => c.read<String>('name')), containsAll(['header', 'missing_since', 'gone']));
  });

  test('and the one for files that nothing explains', () async {
    await db.customStatement('ALTER TABLE own_sync_object DROP COLUMN unexplained_since');
    await ensureSyncSchema(db);
    final columns = await db.customSelect('PRAGMA table_info(own_sync_object)').get();
    expect(columns.map((c) => c.read<String>('name')), contains('unexplained_since'));
  });

  test('and those that count on how many days a file was unused', () async {
    await Future.forEach(
      ['days', 'seen_on'].map((c) => 'ALTER TABLE own_sync_left_file DROP COLUMN $c'),
      db.customStatement,
    );
    await ensureSyncSchema(db);
    final columns = await db.customSelect('PRAGMA table_info(own_sync_left_file)').get();
    expect(columns.map((c) => c.read<String>('name')), containsAll(['days', 'seen_on']));
  });

  test('a changed trigger is put in place when the app opens', () async {
    const name = 'own_sync_allergy_insert';
    await db.customStatement('DROP TRIGGER $name');
    await db.customStatement('CREATE TRIGGER $name AFTER INSERT ON allergy BEGIN SELECT 1; END');
    await ensureSyncSchema(db);
    await turnOn();
    await allergy('a');
    expect(await dirty(), {'allergy/a'});
  });
}
