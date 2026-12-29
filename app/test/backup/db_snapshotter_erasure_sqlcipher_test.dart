import 'dart:io';
import 'dart:typed_data';

import 'package:core/core.dart';
import 'package:core/src/db/db_key.dart';
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqlite3/sqlite3.dart' as sqlite;

/// GDPR: a pending-deletion account's rows never reach the uploaded snapshot.
/// Runs on the app's real schema with SQLCipher (see
/// db_snapshotter_sqlcipher_test.dart for why it lives in `app/`).
void main() {
  late Directory dir;
  late File dbFile;
  late AppDatabase db;
  final sourceKeyHex = generateDbKeyHex();
  final snapshotKey = Uint8List.fromList(List<int>.generate(32, (i) => i + 3));
  final snapshotHex = snapshotKey.map((b) => b.toRadixString(16).padLeft(2, '0')).join();

  /// Rows for [owner] in tables keyed by user_id, by health_profile_id and
  /// only by a foreign key (dose events, check-in symptoms, provider files).
  Future<void> seed(String owner) async {
    final p = 'p_$owner';
    final statements = [
      "INSERT INTO health_profile (id, user_id, updated_at, is_self) VALUES ('$p', '$owner', 'now', 1)",
      "INSERT INTO account_details (user_id, first_name, updated_at) VALUES ('$owner', 'Test', 'now')",
      "INSERT INTO active_profile (user_id, health_profile_id, selected_at) VALUES ('$owner', '$p', 1)",
      "INSERT INTO member_group (id, user_id, name, created_at) VALUES ('g_$owner', '$owner', 'Family', 1)",
      "INSERT INTO medications (id, user_id, health_profile_id, name, schedule_type, schedule_config, start_date) VALUES ('m_$owner', '$owner', '$p', 'Med', 'daily', '{}', '2026-01-01')",
      "INSERT INTO dose_events (id, medication_id, scheduled_at, recorded_at, outcome) VALUES ('d_$owner', 'm_$owner', 'a', 'b', 'taken')",
      "INSERT INTO check_in (id, health_profile_id, recorded_at, mood) VALUES ('c_$owner', '$p', 'now', 3)",
      "INSERT INTO check_in_symptom (check_in_id, symptom_id) VALUES ('c_$owner', 'headache')",
      "INSERT INTO care_provider (id, health_profile_id, type, name, created_at) VALUES ('cp_$owner', '$p', 'doctor', 'Dr', 1)",
      "INSERT INTO care_provider_file (id, care_provider_id, path, created_at) VALUES ('cf_$owner', 'cp_$owner', 'x', 1)",
      "INSERT INTO sync_outbox (entity, entity_id, op, payload, created_at, user_id) VALUES ('med', 'm_$owner', 'upsert', '{}', 1, '$owner')",
    ];
    await Future.forEach(statements, db.customStatement);
  }

  setUp(() async {
    dir = Directory.systemTemp.createTempSync('db_snapshot_erasure');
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
    await seed('gone');
    await seed('kept');
    await db.customStatement(
      'INSERT INTO cache_entry (namespace, key, payload, fetched_at) '
      "VALUES ('account', 'gone', '{\"displayName\":\"Gone\"}', 1)",
    );
  });

  tearDown(() async {
    await db.close();
    dir.deleteSync(recursive: true);
  });

  sqlite.Database openSnapshot(File f) {
    final raw = sqlite.sqlite3.open(f.path)..execute("PRAGMA key = \"x'$snapshotHex'\"");
    addTearDown(raw.close);
    return raw;
  }

  List<String> tablesWith(sqlite.Database raw, String column) => raw
      .select(
        "SELECT m.name FROM sqlite_master m WHERE m.type = 'table' AND m.name NOT LIKE 'sqlite_%' "
        'AND EXISTS (SELECT 1 FROM pragma_table_info(m.name) c WHERE c.name = ?)',
        [column],
      )
      .map((r) => r.values.first! as String)
      .toList();

  int count(sqlite.Database raw, String sql, [List<Object?> args = const []]) =>
      raw.select(sql, args).first.values.first! as int;

  /// Every row of [owner] (directly or through a foreign key) in [raw]. The
  /// sync outbox is emptied whole whenever an owner is left out, so it is
  /// checked on its own.
  Map<String, int> rowsOf(sqlite.Database raw, String owner) => {
        ...Map.fromEntries(
          tablesWith(raw, 'user_id').where((t) => t != 'sync_outbox').map(
                (t) => MapEntry(t, count(raw, 'SELECT count(*) FROM "$t" WHERE user_id = ?', [owner])),
              ),
        ),
        ...Map.fromEntries(
          tablesWith(raw, 'health_profile_id').map(
            (t) => MapEntry(
              '$t.profile',
              count(raw, 'SELECT count(*) FROM "$t" WHERE health_profile_id = ?', ['p_$owner']),
            ),
          ),
        ),
        'dose_events': count(raw, 'SELECT count(*) FROM dose_events WHERE medication_id = ?', ['m_$owner']),
        'check_in_symptom': count(raw, 'SELECT count(*) FROM check_in_symptom WHERE check_in_id = ?', ['c_$owner']),
        'care_provider_file':
            count(raw, 'SELECT count(*) FROM care_provider_file WHERE care_provider_id = ?', ['cp_$owner']),
      };

  DbSnapshotter snapshotter() => DbSnapshotter(db, dbFile: dbFile, tempDir: Directory('${dir.path}/tmp'));

  /// [owner]'s rows in a snapshot that leaves no one out.
  Future<Map<String, int>> baseline(String owner) async {
    final raw = sqlite.sqlite3.open((await snapshotter().export(snapshotKey)).path)
      ..execute("PRAGMA key = \"x'$snapshotHex'\"");
    try {
      return rowsOf(raw, owner);
    } finally {
      raw.close();
    }
  }

  test('an excluded owner has no row in any owned or child table of the snapshot', () async {
    final kept = await baseline('kept');
    final gone = await baseline('gone');
    final snap = await snapshotter().export(snapshotKey, excludeOwners: {'gone'});
    final raw = openSnapshot(snap);

    expect(gone.values.fold<int>(0, (a, b) => a + b), greaterThan(10));
    expect(rowsOf(raw, 'gone').values.where((n) => n != 0), isEmpty);
    expect(count(raw, 'SELECT count(*) FROM cache_entry'), 0);
    expect(count(raw, 'SELECT count(*) FROM sync_outbox'), 0);
    // The other owner is intact, the append-only guard is back in place.
    expect(rowsOf(raw, 'kept'), kept);
    expect(
      raw.select("SELECT name FROM sqlite_master WHERE type = 'trigger' AND name = 'dose_events_no_delete'"),
      hasLength(1),
    );
    // The live database still holds both owners.
    final live = await db.customSelect("SELECT count(*) AS c FROM health_profile WHERE user_id = 'gone'").getSingle();
    expect(live.read<int>('c'), 1);
  });

  group("own-cloud sync's marks of changed items, when an owner is left out", () {
    late sqlite.Database raw;
    setUp(() async {
      for (final statement in [
        "INSERT INTO own_sync_account (user_id) VALUES ('kept')",
        "INSERT INTO own_sync_version (user_id, kind, entity, item_id, profile, bucket, state, rev) VALUES ('kept', 'care', 'care_provider', 'deleted_kept', 'self', 1, '{}', 1)",
        "INSERT INTO own_sync_version (user_id, kind, entity, item_id, profile, bucket, state, rev) VALUES ('gone', 'care', 'care_provider', 'deleted_gone', 'self', 1, '{}', 1)",
        "INSERT INTO own_sync_dirty (tbl, item_id, at) VALUES ('care_provider', 'cp_kept', 5), ('care_provider', 'deleted_kept', 6)",
        "INSERT INTO own_sync_dirty (tbl, item_id, at) VALUES ('care_provider', 'cp_gone', 5), ('care_provider', 'deleted_gone', 6)",
      ]) {
        await db.customStatement(statement);
      }
      raw = openSnapshot(await snapshotter().export(snapshotKey, excludeOwners: {'gone'}));
    });

    int? markedAt(String id) =>
        raw.select('SELECT at FROM own_sync_dirty WHERE item_id = ?', [id]).firstOrNull?.values.first as int?;

    test('keep the time of a change of the others', () => expect(markedAt('cp_kept'), 5));
    test('keep the time of a deletion of the others', () => expect(markedAt('deleted_kept'), 6));
    test("name no row of the left-out owner's", () => expect(markedAt('cp_gone'), isNull));
    test('name nothing the left-out owner deleted', () => expect(markedAt('deleted_gone'), isNull));
  });

  test('without exclusions the snapshot keeps every owner and the cache', () async {
    final kept = await baseline('kept');
    final raw = openSnapshot(await snapshotter().export(snapshotKey));
    // Both owners were seeded alike.
    expect(rowsOf(raw, 'gone'), kept);
    expect(kept.values.fold<int>(0, (a, b) => a + b), greaterThan(10));
    expect(count(raw, 'SELECT count(*) FROM cache_entry'), 1);
  });

  test('the snapshot keeps no free pages that could still hold erased rows', () async {
    final snap = await snapshotter().export(snapshotKey, excludeOwners: {'gone'});
    final raw = openSnapshot(snap);
    expect(count(raw, 'PRAGMA freelist_count'), 0);
  });
}
