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
  Future<List<List<String>>> askedIfNone() async =>
      SameMedicine(await source.findAll()).noneRunning.map((g) => g.map((m) => m.id.value).toList()).toList();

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

  group('the one that was kept was stopped by a phone that did not know of the answer', () {
    /// What sync leaves behind: x stopped plainly, y and z because x was kept.
    setUp(() async {
      await DeleteMedicationUseCase(dao: source)(x.id);
      await stored({'y': 'x', 'z': 'x'});
    });

    test('none is started by itself', () async => expect(await running(), isEmpty));
    test('the patient is asked about all, that one first', () async {
      expect(await askedIfNone(), [
        ['x', 'y', 'z'],
      ]);
    });
    test('with the plans as they were before', () async {
      expect(SameMedicine(await source.findAll()).noneRunning.single.map((m) => m.endDate), [null, null, null]);
    });
    test('it is not a question about what was kept differently', () async => expect(await asked(), isEmpty));

    test('"Yes, they are all stopped" ends the question', () async {
      await keep.none(SameMedicine(await source.findAll()).noneRunning.single);
      expect(await askedIfNone(), isEmpty);
    });
    test('and starts none', () async {
      await keep.none(SameMedicine(await source.findAll()).noneRunning.single);
      expect(await running(), isEmpty);
    });
    test('and changes no last day', () async {
      final before = (await source.find(x.id))!.endDate;
      await keep.none(SameMedicine(await source.findAll()).noneRunning.single);
      expect((await source.find(x.id))!.endDate, before);
    });

    for (final chosen in ['x', 'y', 'z']) {
      test('putting $chosen back has it run alone', () async {
        final group = SameMedicine(await source.findAll()).noneRunning.single;
        await keep.only(group.singleWhere((m) => m.id.value == chosen), group: group);
        expect(await running(), [chosen]);
      });
      test('and ends the question: $chosen', () async {
        final group = SameMedicine(await source.findAll()).noneRunning.single;
        await keep.only(group.singleWhere((m) => m.id.value == chosen), group: group);
        expect(await askedIfNone(), isEmpty);
      });
      test('and stopping it later on purpose asks nothing: $chosen', () async {
        final group = SameMedicine(await source.findAll()).noneRunning.single;
        await keep.only(group.singleWhere((m) => m.id.value == chosen), group: group);
        await DeleteMedicationUseCase(dao: source)(MedicationId.value(chosen));
        expect([await running(), await askedIfNone()], [isEmpty, isEmpty]);
      });
    }

    test('a note that is saved meanwhile leaves the question', () async {
      final stopped = (await source.find(x.id))!;
      await source.put(x.id, stopped.copyWith(notes: 'Invented words'));
      expect(await askedIfNone(), hasLength(1));
    });

    test('saving one of the others with its end leaves the question', () async {
      final stopped = (await source.find(y.id))!;
      await source.put(y.id, stopped.copyWith(notes: 'Invented words'));
      expect((await askedIfNone()).single, contains('y'));
    });

    test('saving it with a new end answers it', () async {
      await source.put(x.id, x);
      expect([
        await running(),
        await askedIfNone(),
      ], [
        ['x'],
        isEmpty,
      ]);
    });

    test('nothing is asked once all are cleared away', () async {
      await source.clear();
      expect(await askedIfNone(), isEmpty);
    });
  });

  test('stopped through another one that was kept, it is asked about too', () async {
    await DeleteMedicationUseCase(dao: source)(x.id);
    await stored({'y': 'x', 'z': 'y'});
    expect(await askedIfNone(), [
      ['x', 'y', 'z'],
    ]);
  });

  test('stopping the kept one on purpose asks nothing, whatever it was kept instead of', () async {
    await keep.only(y, group: [y, z]);
    await keep.only(x, group: [x, y]);
    await DeleteMedicationUseCase(dao: source)(x.id);
    expect(await askedIfNone(), isEmpty);
  });

  test('nor does a kept one whose own time is over', () async {
    await source.put(x.id, testMed('x', dose: '5 mg', end: DateTime(2026)));
    await stored({'y': 'x'});
    expect(await askedIfNone(), isEmpty);
  });

  test('nor medicines whose own time was over before', () async {
    await source.put(x.id, testMed('x', dose: '5 mg', end: DateTime(2026)));
    await source.put(y.id, testMed('y', dose: '10 mg', end: DateTime(2026)));
    await DeleteMedicationUseCase(dao: source)(x.id);
    await stored({'y': 'x'});
    await db.customStatement('UPDATE medications SET end_date_before = end_date WHERE replaced_by IS NOT NULL');
    expect(await askedIfNone(), isEmpty);
  });

  test('nor a medicine that was simply stopped', () async {
    await DeleteMedicationUseCase(dao: source)(x.id);
    expect(await askedIfNone(), isEmpty);
  });

  test('one that an older Balsm started again can be stopped', () async {
    await DeleteMedicationUseCase(dao: source)(x.id);
    await db.customStatement("UPDATE medications SET end_date = NULL WHERE id = 'x'");
    await DeleteMedicationUseCase(dao: source)(x.id);
    expect(await running(), ['y', 'z']);
  });

  test('stopped on a phone in another time zone and again here, it can still be put back', () async {
    await DeleteMedicationUseCase(dao: source)(x.id);
    final ahead = DateTime.now().subtract(const Duration(hours: 22)).toIso8601String();
    await db.customStatement("UPDATE medications SET end_date = '$ahead' WHERE id = 'x'");
    await DeleteMedicationUseCase(dao: source)(x.id);
    await source.resume([x.id]);
    expect(await running(), ['x', 'y', 'z']);
  });

  test('stopping it twice keeps its last day', () async {
    await DeleteMedicationUseCase(dao: source)(x.id);
    await db.customStatement("UPDATE medications SET end_date = '2026-01-01T00:00:00.000' WHERE id = 'x'");
    await DeleteMedicationUseCase(dao: source)(x.id);
    expect((await source.find(x.id))!.endDate, DateTime(2026));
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
