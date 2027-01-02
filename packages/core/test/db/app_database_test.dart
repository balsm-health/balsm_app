import 'dart:io';

import 'package:core/core.dart';
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqlite3/sqlite3.dart';

void main() {
  // The PHI schema + column patches + convergent backfill all run in
  // `beforeOpen`, which drift triggers on the first statement.
  late AppDatabase db;

  setUp(() => db = AppDatabase(NativeDatabase.memory()));
  tearDown(() => db.close());

  test('opens a legacy DB whose medications table predates health_profile_id', () async {
    // Reproduces the crash: a pre-existing file DB with the OLD medications
    // schema (no health_profile_id). beforeOpen must ADD the column before
    // indexing it — indexing a missing column raised "no such column".
    final dir = await Directory.systemTemp.createTemp('balsm_legacy_db');
    final file = File('${dir.path}/legacy.db');
    addTearDown(() => dir.delete(recursive: true));

    // Seed the legacy table with a raw sqlite3 connection, then close it.
    sqlite3.open(file.path)
      ..execute(
        'CREATE TABLE medications (id TEXT PRIMARY KEY, user_id TEXT NOT NULL, '
        'name TEXT NOT NULL, schedule_type TEXT NOT NULL, '
        'schedule_config TEXT NOT NULL, start_date TEXT NOT NULL)',
      )
      ..dispose();

    // Opening AppDatabase over the legacy file must not throw.
    final legacy = AppDatabase(NativeDatabase(file));
    addTearDown(legacy.close);
    final cols = await legacy.customSelect('PRAGMA table_info(medications)').get();
    expect(cols.map((r) => r.read<String>('name')), contains('health_profile_id'));
    final idx = await legacy
        .customSelect("SELECT name FROM sqlite_master WHERE type='index' AND name='idx_medications_profile'")
        .get();
    expect(idx, isNotEmpty, reason: 'index created after the column patch');
  });

  test('opens a legacy DB whose sync_outbox predates user_id', () async {
    // The crash a device hit after the outbox gained user scoping: the table
    // already existed from an earlier build, so `CREATE TABLE IF NOT EXISTS`
    // left it alone and the new index referenced a column that was still one
    // patch away. Indexing belongs after the patch block, never in _phiSchema.
    final dir = await Directory.systemTemp.createTemp('balsm_legacy_outbox');
    final file = File('${dir.path}/legacy.db');
    addTearDown(() => dir.delete(recursive: true));

    sqlite3.open(file.path)
      ..execute(
        'CREATE TABLE sync_outbox (id INTEGER PRIMARY KEY AUTOINCREMENT, '
        'entity TEXT NOT NULL, entity_id TEXT NOT NULL, op TEXT NOT NULL, '
        'payload TEXT NOT NULL, created_at INTEGER NOT NULL, '
        'attempts INTEGER NOT NULL DEFAULT 0, last_error TEXT)',
      )
      ..dispose();

    final legacy = AppDatabase(NativeDatabase(file));
    addTearDown(legacy.close);
    final cols = await legacy.customSelect('PRAGMA table_info(sync_outbox)').get();
    expect(cols.map((r) => r.read<String>('name')), contains('user_id'));
    final idx = await legacy
        .customSelect("SELECT name FROM sqlite_master WHERE type='index' AND name='idx_sync_outbox_user'")
        .get();
    expect(idx, isNotEmpty, reason: 'index created after the column patch');
  });

  test('PHI schema creates the profile-anchor columns and indexes', () async {
    for (final table in ['medications', 'health_record']) {
      final cols = await db.customSelect('PRAGMA table_info($table)').get();
      expect(
        cols.map((r) => r.read<String>('name')),
        contains('health_profile_id'),
        reason: '$table must carry the dependants profile anchor',
      );
    }
    final idx = await db.customSelect("SELECT name FROM sqlite_master WHERE type = 'index'").get();
    final names = idx.map((r) => r.read<String>('name')).toList();
    expect(names, contains('idx_medications_profile'));
    expect(names, contains('idx_health_record_profile'));
  });

  test('insert before any profile row stores NULL, not a wrong anchor', () async {
    // A medication written BEFORE any health_profile row (lazy creation) —
    // the subselect resolves to NULL; the convergent backfill fixes it later.
    await db.customStatement('''
      INSERT INTO medications (id, user_id, health_profile_id, name,
        schedule_type, schedule_config, start_date)
      VALUES ('m1', 'u1',
        (SELECT id FROM health_profile WHERE user_id = 'u1'),
        'Glipizide', 'daily', '{}', '2026-01-01')''');
    final row = await db.customSelect('SELECT health_profile_id FROM medications').getSingle();
    expect(row.readNullable<String>('health_profile_id'), isNull);
  });

  test('inserts anchor immediately when the profile row already exists', () async {
    await db.customStatement('''
      INSERT INTO health_profile (id, user_id, updated_at)
      VALUES ('hp1', 'u1', '2026-01-01')''');
    await db.customStatement('''
      INSERT INTO medications (id, user_id, health_profile_id, name,
        schedule_type, schedule_config, start_date)
      VALUES ('m1', 'u1',
        (SELECT id FROM health_profile WHERE user_id = 'u1'),
        'Glipizide', 'daily', '{}', '2026-01-01')''');
    final row = await db.customSelect('SELECT health_profile_id FROM medications').getSingle();
    expect(row.read<String>('health_profile_id'), 'hp1');
  });

  test(
      'ensureSelfHealthProfile creates once, is idempotent, and anchors '
      'orphan rows immediately', () async {
    // Orphan row written before any profile existed.
    await db.customStatement('''
      INSERT INTO medications (id, user_id, health_profile_id, name,
        schedule_type, schedule_config, start_date)
      VALUES ('m1', 'u1', NULL, 'A', 'daily', '{}', 't')''');

    final id = await db.ensureSelfHealthProfile(const UserId.value('u1'));
    expect(id.value, isNotEmpty);

    // Idempotent — same id on every later call, no duplicate rows.
    final again = await db.ensureSelfHealthProfile(const UserId.value('u1'));
    expect(again.value, id.value);
    final rows = await db.customSelect("SELECT id FROM health_profile WHERE user_id = 'u1'").get();
    expect(rows.length, 1);

    // The orphan medication got anchored by the post-ensure backfill.
    final med = await db.customSelect('SELECT health_profile_id FROM medications').getSingle();
    expect(med.read<String>('health_profile_id'), id.value);

    // The row hydrates through the profile DAO shape (updated_at is int).
    final hp = await db.customSelect('SELECT updated_at FROM health_profile').getSingle();
    expect(hp.read<int>('updated_at'), isA<int>());

    final cols = await db.customSelect('PRAGMA table_info(health_profile)').get();
    expect(cols.map((r) => r.read<String>('name')), containsAll(['weight_kg', 'height_cm']));
  });

  test('backfill statement anchors NULL rows and never overwrites', () async {
    await db.customStatement("INSERT INTO health_profile (id, user_id, is_self, updated_at) VALUES ('hp1','u1',1,'t')");
    // A dependent of the same account must never be picked as the anchor.
    await db.customStatement(
      "INSERT INTO health_profile (id, user_id, is_self, kind, updated_at) VALUES ('hp0','u1',0,'dependent','t')",
    );
    await db.customStatement('''
      INSERT INTO medications (id, user_id, health_profile_id, name,
        schedule_type, schedule_config, start_date)
      VALUES ('m1', 'u1', NULL, 'A', 'daily', '{}', 't'),
             ('m2', 'u1', 'hp-existing', 'B', 'daily', '{}', 't')''');
    await db.runProfileAnchorBackfill();
    final rows = await db.customSelect('SELECT id, health_profile_id FROM medications ORDER BY id').get();
    expect(rows[0].read<String>('health_profile_id'), 'hp1');
    expect(rows[1].read<String>('health_profile_id'), 'hp-existing');
  });

  test('legacy check_in_pain_region rebuilds with tissue_id PK', () async {
    final dir = await Directory.systemTemp.createTemp('balsm_pain_site');
    final file = File('${dir.path}/legacy.db');
    addTearDown(() => dir.delete(recursive: true));

    sqlite3.open(file.path)
      ..execute(
        'CREATE TABLE check_in (id TEXT PRIMARY KEY, health_profile_id TEXT NOT NULL, '
        'recorded_at TEXT NOT NULL, mood INTEGER NOT NULL, pain_level INTEGER NOT NULL)',
      )
      ..execute(
        'CREATE TABLE check_in_pain_region ( '
        'check_in_id TEXT NOT NULL REFERENCES check_in(id) ON DELETE CASCADE, '
        'region_id TEXT NOT NULL, PRIMARY KEY (check_in_id, region_id))',
      )
      ..execute('INSERT INTO check_in (id, health_profile_id, recorded_at, mood, pain_level) '
          "VALUES ('c1', 'hp1', '2026-01-01', 0, 4)")
      ..execute("INSERT INTO check_in_pain_region (check_in_id, region_id) VALUES ('c1', 'chest')")
      ..dispose();

    final legacy = AppDatabase(NativeDatabase(file));
    addTearDown(legacy.close);
    final cols = await legacy.customSelect('PRAGMA table_info(check_in_pain_region)').get();
    expect(cols.map((r) => r.read<String>('name')), containsAll(['region_id', 'tissue_id']));
    final pk = cols.where((r) => r.read<int>('pk') > 0).map((r) => r.read<String>('name')).toSet();
    expect(pk, {'check_in_id', 'region_id', 'tissue_id'});
    final row = await legacy.customSelect('SELECT tissue_id FROM check_in_pain_region').getSingle();
    expect(row.read<String>('tissue_id'), 'muscle');
  });

  test('medicines from before one could be kept instead of another open as not replaced', () async {
    final dir = await Directory.systemTemp.createTemp('balsm_replaced');
    addTearDown(() => dir.delete(recursive: true));
    final file = File('${dir.path}/legacy.db');
    sqlite3.open(file.path)
      ..execute(
        'CREATE TABLE medications (id TEXT PRIMARY KEY, user_id TEXT NOT NULL, health_profile_id TEXT, '
        'name TEXT NOT NULL, dose_amount TEXT, schedule_type TEXT NOT NULL, schedule_config TEXT NOT NULL, '
        'start_date TEXT NOT NULL, end_date TEXT, is_controlled INTEGER NOT NULL DEFAULT 0, notes TEXT)',
      )
      ..execute(
        'INSERT INTO medications (id, user_id, name, schedule_type, schedule_config, start_date) '
        "VALUES ('m', 'u', 'Inventol', 'daily', '{}', '2026-01-01')",
      )
      ..dispose();

    final legacy = AppDatabase(NativeDatabase(file));
    addTearDown(legacy.close);
    final row = await legacy
        .customSelect('SELECT name, replaced_by, end_date_before, stopped_knowing FROM medications')
        .getSingle();
    expect(row.data, {'name': 'Inventol', 'replaced_by': null, 'end_date_before': null, 'stopped_knowing': null});
  });

  test('doses logged before the plan was kept with them open without one', () async {
    final dir = await Directory.systemTemp.createTemp('balsm_dose_plan');
    addTearDown(() => dir.delete(recursive: true));
    final file = File('${dir.path}/legacy.db');
    sqlite3.open(file.path)
      ..execute(
        'CREATE TABLE dose_events (id TEXT PRIMARY KEY, medication_id TEXT NOT NULL, scheduled_at TEXT NOT NULL, '
        'recorded_at TEXT NOT NULL, outcome TEXT NOT NULL, parent_event_id TEXT, snooze_until TEXT)',
      )
      ..execute("INSERT INTO dose_events VALUES ('d', 'm', 't', 't', 'taken', NULL, NULL)")
      ..dispose();

    final legacy = AppDatabase(NativeDatabase(file));
    addTearDown(legacy.close);
    final row = await legacy.customSelect('SELECT outcome, medication_name, dose_amount FROM dose_events').getSingle();
    expect(row.data, {'outcome': 'taken', 'medication_name': null, 'dose_amount': null});
  });
}
