import 'package:core/core.dart';
import 'package:core/src/own_sync/track/sync_schema.dart';
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';

/// Moving, merging or removing an account's rows is never a deletion or an
/// edit by the patient, so sync must not hear of it as one.
void main() {
  late AppDatabase db;

  Future<void> sql(String statement) => db.customStatement(statement);
  Future<List<Object?>> values(String query) async =>
      (await db.customSelect(query).get()).map((r) => r.data.values.first).toList();
  Future<void> person(String user) async {
    await sql("INSERT INTO health_profile (id, user_id, is_self, updated_at) VALUES ('p-$user', '$user', 1, '1')");
    await sql(
      'INSERT INTO allergy (id, health_profile_id, name, severity, created_at) '
      "VALUES ('a-$user', 'p-$user', 'Invented', 'mild', '2020-01-01')",
    );
  }

  Future<void> syncs(String user) async {
    await sql("INSERT INTO own_sync_account (user_id, full_scan) VALUES ('$user', 0)");
    await sql("INSERT INTO own_sync_cloud (user_id, cloud, set_id, policy) VALUES ('$user', 'drive', 's-$user', '{}')");
    await sql(
      'INSERT INTO own_sync_version (user_id, kind, entity, item_id, profile, bucket, state, rev) '
      "VALUES ('$user', 'medical', 'allergy', 'a-$user', 'self', 1, '{}', 1)",
    );
  }

  setUp(() async {
    db = AppDatabase(NativeDatabase.memory());
    await person('from');
    await person('to');
  });
  tearDown(() => db.close());

  final moves = <String, Future<void> Function()>{
    'going online': () => rekeyOwner(db, from: 'from', to: 'new', dropOutbox: false),
    'merging into an account': () => mergeOwner(db, from: 'from', to: 'to'),
    'adding as a family profile': () => adoptOwnerAsDependent(db, from: 'from', to: 'to', displayName: 'Invented'),
    'removing the account': () => discardOwner(db, owner: 'from'),
  };
  moves.entries.map((e) => (e.key, e.value)).forEach((move) {
    final (name, run) = move;
    test('$name records nothing', () async {
      await syncs('from');
      await syncs('to');
      await run();
      expect(await values('SELECT item_id FROM own_sync_dirty'), isEmpty);
    });
    test('$name leaves tracking on', () async {
      await syncs('from');
      await syncs('to');
      await run();
      expect(await values('SELECT id FROM own_sync_suspended'), isEmpty);
    });
  });

  test('going online carries the synced copy over', () async {
    await syncs('from');
    await moves['going online']!();
    expect(await values('SELECT set_id FROM own_sync_cloud WHERE user_id = \'new\''), ['s-from']);
  });

  test('going online does not pause sync', () async {
    await syncs('from');
    await moves['going online']!();
    expect(await values("SELECT paused FROM own_sync_account WHERE user_id = 'new'"), [null]);
  });

  test('removing the account ends its sync on this phone', () async {
    await syncs('from');
    await syncs('to');
    await moves['removing the account']!();
    expect(await values('SELECT user_id FROM own_sync_cloud'), ['to']);
  });

  test('merging two accounts that sync keeps the copy of the one that stays', () async {
    await syncs('from');
    await syncs('to');
    await moves['merging into an account']!();
    expect(await values('SELECT set_id FROM own_sync_cloud'), ['s-to']);
  });

  test('merging pauses until the choices have been shown again', () async {
    await syncs('to');
    await moves['merging into an account']!();
    expect(await values('SELECT paused FROM own_sync_account'), ['account']);
  });

  test('merging a syncing account into one that does not carries it over, paused', () async {
    await syncs('from');
    await moves['merging into an account']!();
    expect(await values("SELECT paused FROM own_sync_account WHERE user_id = 'to'"), ['account']);
  });

  test('a family profile added from another account is found by the next look', () async {
    await syncs('to');
    await moves['adding as a family profile']!();
    expect(await values('SELECT full_scan FROM own_sync_account'), [1]);
  });

  test("adding someone's rows as a family profile ends that account's sync here", () async {
    await syncs('from');
    await moves['adding as a family profile']!();
    expect(await values('SELECT user_id FROM own_sync_cloud'), isEmpty);
  });

  group('"Add what is missing" from a backup', () {
    test("leaves the backup's sync records behind", () async {
      final backup = AppDatabase(NativeDatabase.memory());
      addTearDown(backup.close);
      await backup.customStatement("INSERT INTO own_sync_account (user_id) VALUES ('other')");
      await mergeDatabase(into: db, from: backup);
      expect(await values('SELECT user_id FROM own_sync_account'), isEmpty);
    });
  });
}
