import 'package:core/core.dart';
import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:medications/medications.dart';

import 'support.dart';

/// The to-take list: Balsm has no notifications, so this list is what reminds
/// the patient. A dose missing from it is missed, and one that is there twice
/// is taken twice. Invented medicines only.
void main() {
  final now = DateTime.now();
  DateTime at(int hour, [int minute = 0]) => DateTime(now.year, now.month, now.day, hour, minute);
  late AppDatabase db;
  late ProviderContainer container;
  late MedicationsDataSource dao;
  late RecordDoseOutcomeUseCase record;

  setUp(() {
    db = AppDatabase(NativeDatabase.memory());
    container = ProviderContainer(
      retry: noProviderRetry,
      overrides: [
        appDatabaseProvider.overrideWithValue(db),
        currentUserIdProvider.overrideWithValue(testUser),
        currentProfileIdProvider.overrideWithValue(testProfile),
        syncedDoseRulesProvider.overrideWithValue(true),
      ],
    );
    dao = container.read(medicationsDataSourceProvider);
    record = container.read(recordDoseOutcomeUseCaseProvider);
  });
  tearDown(() {
    container.dispose();
    return db.close();
  });

  Medication med({String dose = '5 mg', List<String> times = const ['08:00'], DateTime? end}) =>
      testMed('m', dose: dose, config: ScheduleConfig(times: times), end: end);
  Future<void> save(Medication m) => dao.put(m.id, m);
  Future<List<TodayDose>> today() {
    container.invalidate(todayDosesProvider);
    return container.read(todayDosesProvider.future);
  }

  group('a dose logged for a plan that was changed meanwhile', () {
    setUp(() async {
      await save(med());
      await record(medication: med(), scheduledAt: at(8), outcome: DoseOutcome.taken);
      await save(med(dose: '10 mg', times: ['09:00']));
    });

    test('is still in the list, at its own time', () async {
      expect((await today()).map((d) => (d.scheduledAt, d.isInPlan, d.log.outcome)), [
        (at(8), false, DoseOutcome.taken),
        (at(9), true, null),
      ]);
    });

    test('with the amount it was logged with', () async {
      expect((await today()).map((d) => d.doseAmount), ['5 mg', '10 mg']);
    });

    test('and the open dose knows of it', () async {
      expect((await today()).last.logged.map((d) => d.entry.scheduledAt), [at(8)]);
    });

    test('and nothing of it changes in the history', () async {
      final entry = (await dao.getDoseEvents(med().id)).single;
      expect((entry.loggedName, entry.loggedDose, entry.scheduledAt), ('Testamol', '5 mg', at(8)));
    });
  });

  test('the amount changed at the same time: the logged one is shown', () async {
    await save(med(dose: '10 mg'));
    await record(medication: med(), scheduledAt: at(8), outcome: DoseOutcome.taken);
    expect((await today()).single.doseAmount, '5 mg');
  });

  group('taken in a check-in, which has no dose time', () {
    setUp(() async {
      await save(med());
      await record(medication: med(), scheduledAt: at(10, 17), outcome: DoseOutcome.taken);
    });

    test('is listed at the time it was logged', () async {
      expect((await today()).last.scheduledAt, at(10, 17));
    });

    test('does not count as the dose at 08:00: only the patient knows which it was', () async {
      expect((await today()).first.isPending, isTrue);
    });

    test('goes from the list when it is undone', () async {
      await record.undo(med(), (await today()).last.log.standing);
      expect((await today()).map((d) => d.scheduledAt), [at(8)]);
    });
  });

  group('undo', () {
    setUp(() => save(med()));

    test('opens the dose again', () async {
      await record(medication: med(), scheduledAt: at(8), outcome: DoseOutcome.taken);
      await record.undo(med(), (await today()).single.log.standing);
      expect((await today()).single.isPending, isTrue);
    });

    test('of entries from two phones opens it too', () async {
      await record(medication: med(), scheduledAt: at(8), outcome: DoseOutcome.taken);
      await record(medication: med(), scheduledAt: at(8), outcome: DoseOutcome.skipped);
      await record.undo(med(), (await today()).single.log.standing);
      expect((await today()).single.isPending, isTrue);
    });

    test('leaves all of it in the history', () async {
      await record(medication: med(), scheduledAt: at(8), outcome: DoseOutcome.taken);
      await record.undo(med(), (await today()).single.log.standing);
      expect(await dao.getDoseEvents(med().id), hasLength(2));
    });
  });

  test('an answer to two entries that differ settles both', () async {
    await save(med());
    await record(medication: med(), scheduledAt: at(8), outcome: DoseOutcome.taken);
    await record(medication: med(), scheduledAt: at(8), outcome: DoseOutcome.skipped);
    await record(
      medication: med(),
      scheduledAt: at(8),
      outcome: DoseOutcome.skipped,
      seen: (await today()).single.log.standing,
    );
    final log = (await today()).single.log;
    expect((log.outcome, log.isDisputed), (DoseOutcome.skipped, false));
  });

  group('when another phone changed the medicine', () {
    /// The open list after sync wrote [change] into the tables, and how often
    /// it was built for that.
    Future<(List<DateTime>, int)> after(String change) async {
      await save(med(times: ['08:00', '20:00']));
      await today();
      final built = <List<TodayDose>>[];
      container.listen(todayDosesProvider, (_, next) => next.whenData(next.isLoading ? (_) {} : built.add));
      await db.customStatement(change);
      container.read(dataRevisionProvider.notifier).dataChanged();
      final list = await container.read(todayDosesProvider.future);
      await pumpEventQueue();
      return (list.map((d) => d.scheduledAt).toList(), built.length);
    }

    const times = "UPDATE medications SET schedule_config = '{\"times\":[\"09:00\",\"20:00\"]}'";

    test('new times are there once, old ones are gone', () async {
      expect((await after(times)).$1, [at(9), at(20)]);
    });

    test('the list is built once', () async => expect((await after(times)).$2, 1));

    test('a stopped medicine has no dose', () async {
      expect((await after("UPDATE medications SET end_date = '2020-01-01T00:00:00.000'")).$1, isEmpty);
    });

    test('a new medicine has its doses', () async {
      final (list, _) = await after(
        'INSERT INTO medications (id, user_id, health_profile_id, name, schedule_type, schedule_config, start_date) '
        "VALUES ('n', 'u-test', 'hp-test', 'Placebex', 'daily', '{\"times\":[\"12:00\"]}', '2020-01-01')",
      );
      expect(list, [at(8), at(12), at(20)]);
    });
  });

  group('clocks', () {
    test('a dose logged in another time zone is the dose at that time on the wall', () async {
      await save(med());
      // As a phone nine hours east of here stores it.
      await db.customStatement(
        'INSERT INTO dose_events (id, medication_id, scheduled_at, recorded_at, outcome) VALUES (?, ?, ?, ?, ?)',
        [
          'x',
          'm',
          at(8).toIso8601String(),
          at(8).toUtc().subtract(const Duration(hours: 9)).toIso8601String(),
          'taken',
        ],
      );
      expect((await today()).map((d) => (d.scheduledAt, d.log.outcome)), [(at(8), DoseOutcome.taken)]);
    });

    test('when it was logged is the same moment everywhere', () async {
      await save(med());
      await record(medication: med(), scheduledAt: at(8), outcome: DoseOutcome.taken);
      final stored = await db.customSelect('SELECT recorded_at FROM dose_events').getSingle();
      expect(stored.read<String>('recorded_at'), endsWith('Z'));
    });

    // In Egypt the clocks went from 00:00 to 01:00 on this day.
    test('two times that are the same one on the day the clocks change are one dose', () {
      final slots = dosesOn(med(times: ['00:00', '01:00', '01:00']), DateTime(2026, 4, 24));
      expect(slots.toSet(), hasLength(slots.length));
    });

    for (final (what, day) in [
      ('forward', DateTime(2026, 4, 24)),
      ('back', DateTime(2026, 10, 30)),
    ]) {
      test('no dose is missing on the day they go $what', () {
        expect(dosesOn(med(times: ['08:00', '14:00', '22:00']), day).map((d) => d.hour), [8, 14, 22]);
      });
    }
  });

  group('a medicine typed in twice', () {
    final twin = testMed('twin', name: ' testamol', dose: '10 mg');
    setUp(() async {
      await save(med());
      await save(twin);
      await record(medication: twin, scheduledAt: at(8), outcome: DoseOutcome.taken);
    });
    Future<TodayDose> open() async => (await today()).firstWhere((d) => d.medication.id == med().id);

    test('has its open dose know of the one that was taken', () async {
      expect((await open()).alike.map((d) => (d.name, d.doseAmount)), [(' testamol', '10 mg')]);
    });

    test('also when the other one was stopped since', () async {
      await dao.delete(twin.id);
      expect((await open()).alike, hasLength(1));
    });

    test('also when the other one was renamed since', () async {
      await save(testMed('twin', name: 'Placebex'));
      expect((await open()).alike, hasLength(1));
    });

    test('is one pair to ask about', () async {
      expect(sameNamed(await dao.findAll(scope: testProfile)).single, hasLength(2));
    });
  });

  test('a medicine with another name is not asked about', () {
    expect(sameNamed([med(), testMed('p', name: 'Placebex')]), isEmpty);
  });

  test('a dose keeps the name it was logged with', () async {
    await save(med());
    await record(medication: med(), scheduledAt: at(8), outcome: DoseOutcome.taken);
    await save(testMed('m', name: 'Placebex'));
    expect((await today()).single.name, 'Testamol');
  });

  group('taken on one phone and skipped on the other, answered "Taken"', () {
    setUp(() async {
      await save(med());
      await dao.insertDoseEvent(testEvent('t', med(), at(8), DoseOutcome.taken, recordedAt: at(8, 2)));
      await dao.insertDoseEvent(testEvent('s', med(), at(8), DoseOutcome.skipped, recordedAt: at(8, 5)));
      await record(
        medication: med(),
        scheduledAt: at(8),
        outcome: DoseOutcome.taken,
        seen: (await today()).single.log.standing,
      );
    });

    test('keeps the time it was taken', () async {
      expect((await today()).single.log.standing.map((e) => e.recordedAt), [at(8, 2)]);
    });
  });

  test('"It was one dose" keeps the first of the two entries', () async {
    await save(med());
    await dao.insertDoseEvent(testEvent('b', med(), at(8), DoseOutcome.taken, recordedAt: at(8, 20)));
    await dao.insertDoseEvent(testEvent('a', med(), at(8), DoseOutcome.taken, recordedAt: at(8, 2)));
    await record.wasOneDose(med(), (await today()).single.log.standing);
    expect((await today()).single.log.standing.map((e) => e.recordedAt), [at(8, 2)]);
  });

  test('taken on a day is read for that day', () async {
    await save(med());
    final yesterday = DateTime(now.year, now.month, now.day - 1, 10, 17);
    await record(medication: med(), scheduledAt: yesterday, outcome: DoseOutcome.taken);
    final taken = await container.read(takenDosesProvider(DateTime(now.year, now.month, now.day - 1)).future);
    expect(taken.map((d) => d.at), [yesterday]);
  });

  group('without own-cloud sync', () {
    setUp(() {
      container.dispose();
      container = ProviderContainer(
        retry: noProviderRetry,
        overrides: [
          appDatabaseProvider.overrideWithValue(db),
          currentUserIdProvider.overrideWithValue(testUser),
          currentProfileIdProvider.overrideWithValue(testProfile),
        ],
      );
      dao = container.read(medicationsDataSourceProvider);
      record = container.read(recordDoseOutcomeUseCaseProvider);
      return save(med());
    });

    test('a dose logged in a check-in is not in the list', () async {
      await record(medication: med(), scheduledAt: at(10, 17), outcome: DoseOutcome.taken);
      expect((await today()).map((d) => (d.scheduledAt, d.isMaybeTaken)), [(at(8), false)]);
    });

    test('a taken dose counts though it was skipped on another phone', () async {
      await dao.insertDoseEvent(testEvent('t', med(), at(8), DoseOutcome.taken, recordedAt: at(8, 2)));
      await dao.insertDoseEvent(testEvent('s', med(), at(8), DoseOutcome.skipped, recordedAt: at(8, 5)));
      expect((await today()).single.log.standing.map((e) => e.outcome), [DoseOutcome.taken, DoseOutcome.skipped]);
    });

    test('and adherence counts it', () async {
      await dao.insertDoseEvent(testEvent('t', med(), at(8), DoseOutcome.taken, recordedAt: at(8, 2)));
      await dao.insertDoseEvent(testEvent('s', med(), at(8), DoseOutcome.skipped, recordedAt: at(8, 5)));
      expect((await container.read(weekAdherenceProvider.future)).taken, 1);
    });

    test('a dose has the name and amount of the plan', () async {
      await record(medication: med(), scheduledAt: at(8), outcome: DoseOutcome.taken);
      await save(testMed('m', name: 'Placebex', dose: '10 mg'));
      final dose = (await today()).single;
      expect((dose.name, dose.doseAmount), ('Placebex', '10 mg'));
    });
  });
}
