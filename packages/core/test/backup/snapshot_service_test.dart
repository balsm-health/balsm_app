import 'package:core/core.dart';
import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late AppDatabase db;
  late SnapshotService service;

  setUp(() {
    db = AppDatabase(NativeDatabase.memory());
    service = SnapshotService(db);
  });
  tearDown(() => db.close());

  Map<String, dynamic> profile(String updatedAt, double weight) =>
      {'id': 'p1', 'user_id': 'u1', 'weight_kg': weight, 'updated_at': updatedAt};

  Future<void> importProfile(String updatedAt, double weight) => service.import({
        'tables': {
          'health_profile': [profile(updatedAt, weight)],
        },
      });

  Future<double?> weight() async =>
      (await db.customSelect('SELECT weight_kg FROM health_profile').getSingle()).read<double>('weight_kg');

  test('the profile row is last-writer-wins by updated_at', () async {
    await importProfile('2026-01-02T00:00:00Z', 1);
    await importProfile('2026-01-01T00:00:00Z', 2);
    expect(await weight(), 1, reason: 'older');
    await importProfile('2026-01-02T00:00:00Z', 3);
    expect(await weight(), 1, reason: 'same age');
    await importProfile('2026-01-03T00:00:00Z', 4);
    expect(await weight(), 4, reason: 'newer');
  });

  test('other tables keep the local row and add the missing ones; export reads them back', () async {
    await importProfile('2026-01-01T00:00:00Z', 1);
    Map<String, dynamic> allergy(String id, String name) => {
          'id': id,
          'health_profile_id': 'p1',
          'name': name,
          'severity': 'x',
          'created_at': '2026-01-01T00:00:00Z',
        };
    await service.import({
      'tables': {
        'allergy': [allergy('a1', 'first')],
      },
    });
    await service.import({
      'tables': {
        'allergy': [allergy('a1', 'changed'), allergy('a2', 'second')],
      },
    });

    final snapshot = await service.export();
    expect(snapshot['schemaVersion'], SnapshotService.schemaVersion);
    expect(DateTime.tryParse(snapshot['exportedAt'] as String), isNotNull);
    final rows = (snapshot['tables'] as Map)['allergy'] as List<Map<String, dynamic>>;
    expect(rows.map((r) => r['name']), ['first', 'second']);
  });

  test('a snapshot without tables imports nothing', () async {
    await service.import({});
    expect(await db.customSelect('SELECT * FROM health_profile').get(), isEmpty);
  });

  test('the provider builds on the app database', () async {
    final container = ProviderContainer(retry: noProviderRetry, overrides: [appDatabaseProvider.overrideWithValue(db)]);
    addTearDown(container.dispose);
    expect((await container.read(snapshotServiceProvider).export())['tables'], isNotEmpty);
  });
}
