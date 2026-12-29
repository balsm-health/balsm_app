import 'package:core/core.dart';
import 'package:core/src/own_sync/model/sync_entity.dart';
import 'package:core/src/own_sync/model/sync_kind.dart';
import 'package:core/src/own_sync/model/sync_table_map.dart';
import 'package:core/src/own_sync/track/sync_schema.dart';
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late AppDatabase db;
  setUp(() => db = AppDatabase(NativeDatabase.memory()));
  tearDown(() => db.close());

  Future<Set<String>> names(String sql) async =>
      (await db.customSelect(sql).get()).map((r) => r.data.values.first! as String).toSet();

  final children = kSyncEntities.expand((e) => e.groups).expand((g) => g.children);
  final synced = {...kSyncEntities.map((e) => e.table), ...children.map((c) => c.table), kProvenanceTable};

  test('every table is decided: it syncs, or is listed as never synced', () async {
    final tables = await names("SELECT name FROM sqlite_master WHERE type = 'table' AND name NOT LIKE 'sqlite_%'");
    expect(tables.difference({...synced, ...kNeverSyncedTables, ...kSyncTables}), isEmpty);
  });

  test('no table is both', () => expect(synced.intersection({...kNeverSyncedTables, ...kSyncTables}), isEmpty));

  final decided = kSyncEntities.fold(<String, Set<String>>{}, (all, e) {
    final columns = {...e.columns, ...e.localColumns, ...e.fileColumns};
    return {
      ...all,
      e.table: {...?all[e.table], ...columns},
    };
  });
  decided.entries.map((e) => (e.key, e.value)).forEach((entry) {
    final (table, columns) = entry;
    test('every column of $table is decided, and exists', () async {
      expect(await names("SELECT name FROM pragma_table_info('$table')"), columns);
    });
  });

  void isDecided(SyncChild child) => test('every column of ${child.table} is decided, and exists', () async {
        expect(
          await names("SELECT name FROM pragma_table_info('${child.table}')"),
          {child.parentColumn, ...child.columns},
        );
      });
  children.forEach(isDecided);

  test('every column of $kProvenanceTable is decided, and exists', () async {
    expect(
      await names("SELECT name FROM pragma_table_info('$kProvenanceTable')"),
      {'id', 'health_profile_id', 'entry_kind', 'entry_id', ...kProvenanceColumns},
    );
  });

  group('whether a medicine had ended is the same in every time zone:', () {
    final medicine = kSyncEntities.firstWhere((e) => e.name == 'medication');
    bool isRunning(DateTime at) => medicine.useFirst!('plan', const {'end_date': '2020-05-31T12:00:00.000'}, at);

    test('not ended a second before, by UTC', () => expect(isRunning(DateTime.utc(2020, 5, 31, 11, 59, 59)), isTrue));
    test('ended at that moment, by UTC', () => expect(isRunning(DateTime.utc(2020, 5, 31, 12)), isFalse));
  });

  test('no file path is ever part of what is sent', () {
    expect(kSyncEntities.where((e) => e.fileColumns.any(e.columns.contains)), isEmpty);
  });

  test('the patient chooses between ten kinds', () => expect(SyncKind.choices, hasLength(10)));

  test('every kind the patient can choose has something mapped to it', () {
    final rows = [
      <String, Object?>{},
      ...['lab', 'scan', 'report'].map((t) => {'type': t, 'source': 'self'}),
      {'type': 'scan', 'source': 'check-in'},
    ];
    final kinds = kSyncEntities.expand((e) => rows.map(e.kindOf)).toSet();
    expect(kinds, SyncKind.values.toSet());
  });
}
