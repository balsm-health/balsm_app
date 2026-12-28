import 'package:collection/collection.dart';
import 'package:core/core.dart';
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:medications/medications.dart';

import 'support.dart';

/// "The same medicine twice?", answered: one is kept, and never none.
/// Invented medicines only.
void main() {
  final x = testMed('x', dose: '5 mg');
  final y = testMed('y', dose: '10 mg');
  final z = testMed('z', dose: '20 mg');
  late AppDatabase db;
  late DriftMedicationsDataSource source;
  late KeepMedicationUseCase keep;

  setUp(() async {
    db = AppDatabase(NativeDatabase.memory());
    source = DriftMedicationsDataSource(db, () => testProfile);
    keep = KeepMedicationUseCase(dao: source);
    await source.putBulk({x.id: x, y.id: y, z.id: z});
  });
  tearDown(() => db.close());

  /// What sync leaves behind: [stopped] with the one that was kept instead.
  Future<void> stored(Map<String, String> stopped) => Future.forEach(
        stopped.entries,
        (e) => db.customStatement(
          "UPDATE medications SET end_date = '2026-01-01T00:00:00.000', replaced_by = '${e.value}' "
          "WHERE id = '${e.key}'",
        ),
      );
  Future<List<String>> running() async =>
      (await source.findAll()).where((m) => !m.isExpired()).map((m) => m.id.value).sorted().toList();
  Future<List<List<String>>> asked() async =>
      SameMedicine(await source.findAll()).undecided.map((g) => g.map((m) => m.id.value).toList()).toList();

  group('one is kept', () {
    setUp(() => keep.only(y, group: [x, y, z]));

    test('the others are stopped', () async => expect(await running(), ['y']));
    test('nothing is asked', () async => expect(await asked(), isEmpty));
    test('each says which one was kept instead', () async {
      expect((await source.findAll()).map((m) => m.replaced?.by.value), unorderedEquals(['y', null, 'y']));
    });
    test('and deleting that one later brings none back', () async {
      await DeleteMedicationUseCase(dao: source)(y.id);
      expect(await running(), isEmpty);
    });
  });

  for (final (what, links, ids, first) in [
    ('two phones each kept another one', {'x': 'y', 'y': 'x'}, ['x', 'y'], ['x', 'z']),
    ('three phones did', {'x': 'y', 'y': 'z', 'z': 'x'}, ['x', 'y', 'z'], ['x']),
    (
      'two did, and a third medicine was stopped by one of them',
      {'x': 'y', 'y': 'x', 'z': 'x'},
      ['x', 'y', 'z'],
      ['x']
    ),
    ('the lowest one was only stopped, never kept', {'x': 'y', 'y': 'z', 'z': 'y'}, ['y', 'x', 'z'], ['y']),
  ]) {
    group(what, () {
      setUp(() => stored(links));

      test('one of them runs on', () async => expect(await running(), first));
      test('and the patient is asked about all, that one first', () async => expect(await asked(), [ids]));
      test('it is running when it is looked up alone', () async {
        expect((await source.find(MedicationId.value(ids.first)))!.isExpired(), isFalse);
      });

      for (final chosen in ids) {
        test('"Keep only this one" of $chosen keeps it alone', () async {
          await keep.only((await source.find(MedicationId.value(chosen)))!, group: [x, y, z]);
          expect(await running(), [chosen]);
        });

        test('and ends the question: $chosen', () async {
          await keep.only((await source.find(MedicationId.value(chosen)))!, group: [x, y, z]);
          expect(await asked(), isEmpty);
        });
      }

      test('"Keep them all" does', () async {
        await keep.all([x, y, z]);
        expect(await running(), ['x', 'y', 'z']);
      });

      test('deleting the one that runs brings the others back', () async {
        await DeleteMedicationUseCase(dao: source)(MedicationId.value(ids.first));
        expect(await running(), containsAll(ids.skip(1)));
      });
    });
  }

  test('a medicine keeps the end it had of its own', () async {
    final end = DateTime(DateTime.now().year + 1);
    await source.put(x.id, testMed('x', dose: '5 mg', end: end));
    await keep.only(y, group: [x, y]);
    await keep.only(x, group: [x, y]);
    expect((await source.find(x.id))!.endDate, end);
  });

  test('one whose own time is over does not run for one that is still taken', () async {
    await source.put(x.id, testMed('x', dose: '5 mg', end: DateTime(2026)));
    await stored({'x': 'y', 'y': 'x'});
    await db.customStatement("UPDATE medications SET end_date_before = '2026-01-01T00:00:00.000' WHERE id = 'x'");
    expect(await running(), ['y', 'z']);
  });

  test('saving a stopped medicine anew has it run', () async {
    await keep.only(y, group: [x, y, z]);
    await source.put(x.id, x);
    expect(await running(), ['x', 'y']);
  });

  group('equal plans', () {
    final twin = testMed('twin', name: ' testamol ', dose: '5 mg');
    setUp(() => source.put(twin.id, twin));

    for (final chosen in [x, twin]) {
      test('always leave the same one, whichever is tapped: ${chosen.id.value}', () async {
        await keep.only(chosen, group: [x, twin]);
        expect(await running(), ['twin', 'y', 'z']);
      });
    }

    test('that were kept differently leave one', () async {
      await stored({'x': 'twin', 'twin': 'x'});
      expect(await running(), ['twin', 'y', 'z']);
    });

    test('and nothing to ask', () async {
      await stored({'x': 'twin', 'twin': 'x'});
      expect(await asked(), isEmpty);
    });

    test('are gone for good when that one is deleted', () async {
      await stored({'x': 'twin', 'twin': 'x'});
      await DeleteMedicationUseCase(dao: source)(twin.id);
      expect(await running(), ['y', 'z']);
    });
  });
}
