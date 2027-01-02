import 'package:core/core.dart';
import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show ProviderListenable;
import 'package:flutter_test/flutter_test.dart';
import 'package:medications/medications.dart';

import 'support.dart';

void main() {
  late AppDatabase db;
  late HealthProfileId profile;
  late DriftMedicationsDataSource dao;
  HealthProfileId? active;

  setUp(() async {
    db = AppDatabase(NativeDatabase.memory());
    profile = await db.ensureSelfHealthProfile(testUser);
    active = profile;
    dao = DriftMedicationsDataSource(db, () => active);
  });
  tearDown(() => db.close());

  Future<void> save(Medication m) => dao.put(m.id, m);

  group('data source', () {
    final full = testMed('a', name: 'beta', dose: '1', controlled: true, end: DateTime(2999));
    final other = testMed('b', name: 'Alpha');

    test('stores, finds, lists by name and watches', () async {
      await dao.putBulk({full.id: full, other.id: other});

      final found = (await dao.find(full.id))!;
      expect((found.name, found.doseAmount, found.isControlled, found.endDate), ('beta', '1', true, DateTime(2999)));
      expect((await dao.findAll()).map((m) => m.name), ['Alpha', 'beta']);
      expect((await dao.findMany([other.id])).single.name, 'Alpha');
      expect(await dao.findMany(const []), isEmpty);
      expect(await dao.exists(full.id), isTrue);
      expect(await dao.exists(const MedicationId.value('none')), isFalse);
      expect((await dao.watch(full.id).first)!.name, 'beta');
      expect(await dao.watch(const MedicationId.value('none')).first, isNull);
      expect(await dao.watchAll().first, hasLength(2));
    });

    test('with no active profile reads are empty and writes are refused', () async {
      await save(full);
      active = null;

      expect(await dao.find(full.id), isNull);
      expect(await dao.findAll(), isEmpty);
      expect(await dao.findMany([full.id]), isEmpty);
      expect(await dao.watch(full.id).first, isNull);
      expect(await dao.watchAll().first, isEmpty);
      await expectLater(save(full), throwsA(isA<NoActiveProfileException>()));
      await expectLater(dao.delete(full.id), throwsA(isA<NoActiveProfileException>()));
      await dao.clear();
      expect((await dao.findAll(scope: profile)).single.isExpired(), isFalse);
    });

    test('another profile sees none of them', () async {
      await save(full);
      const stranger = HealthProfileId.value('hp-other');
      expect(await dao.find(full.id, scope: stranger), isNull);
      expect(await dao.findAll(scope: stranger), isEmpty);
    });

    test('delete retires the medication but keeps the row and its doses', () async {
      await dao.putBulk({full.id: full, other.id: other});
      await dao.insertDoseEvent(testEvent('e1', full, DateTime(2026, 1, 1, 8), DoseOutcome.taken));

      await dao.deleteMany([full.id]);

      expect((await dao.find(full.id))!.isExpired(), isTrue);
      expect((await dao.find(other.id))!.isExpired(), isFalse);
      expect(await dao.getDoseEvents(full.id), hasLength(1));
    });

    test('clear retires the active profile, clearAll everything', () async {
      await save(full);
      await dao.clear();
      expect((await dao.find(full.id))!.isExpired(), isTrue);

      await save(other);
      await dao.clearAll();
      expect((await dao.find(other.id))!.isExpired(), isTrue);
    });

    test('dose events: from is inclusive, to exclusive, newest first, all fields kept', () async {
      await save(full);
      final d1 = DateTime(2026);
      final d2 = DateTime(2026, 1, 2);
      final d3 = DateTime(2026, 1, 3);
      await dao.insertDoseEvent(testEvent('e1', full, d1, DoseOutcome.missed));
      await dao.insertDoseEvent(
        testEvent('e2', full, d2, DoseOutcome.snoozed, snoozeUntil: d3, parent: const DoseEventId.value('e1')),
      );
      await dao.insertDoseEvent(testEvent('e3', full, d3, DoseOutcome.missed));

      expect((await dao.getDoseEvents(full.id)).map((e) => e.id.value), ['e3', 'e2', 'e1']);
      final window = await dao.getDoseEvents(full.id, from: d2, to: d3);
      expect(window.single.snoozeUntil, d3);
      expect(window.single.parentEventId, const DoseEventId.value('e1'));
      expect((await dao.getMissedEvents(d3)).map((e) => e.id.value), ['e1']);
    });
  });

  group('use cases', () {
    late EventBus bus;
    late List<AppEvent> events;
    setUp(() {
      bus = EventBus();
      events = [];
      bus.events.listen(events.add);
    });
    tearDown(() => bus.dispose());

    test('add stores and announces; delete retires', () async {
      final med = testMed('a');
      await AddMedicationUseCase(dao: dao, bus: bus)(med);
      await pumpEventQueue();
      expect(await dao.exists(med.id), isTrue);
      expect((events.single as MedicationAdded).medicationId, med.id);

      await DeleteMedicationUseCase(dao: dao)(med.id);
      expect((await dao.find(med.id))!.isExpired(), isTrue);
    });

    test('editing something never stored keeps the history it carries', () async {
      await EditMedicationUseCase(dao: dao)(testMed('new'));
      expect((await dao.find(const MedicationId.value('new')))!.history.isEmpty, isTrue);
    });

    Future<DoseEvent> record(DoseOutcome outcome, {DateTime? snooze, DoseEventId? parent}) =>
        RecordDoseOutcomeUseCase(dao: dao, bus: bus)(
          medication: testMed('a'),
          scheduledAt: DateTime(2026, 1, 1, 8),
          outcome: outcome,
          snoozeUntil: snooze,
          parentEventId: parent,
        );

    test('each recorded outcome is appended and published', () async {
      await save(testMed('a'));
      final taken = await record(DoseOutcome.taken);
      await record(DoseOutcome.skipped);
      await record(DoseOutcome.snoozed, snooze: DateTime(2026, 1, 1, 9));
      await record(DoseOutcome.correction, parent: taken.id);
      await pumpEventQueue();

      expect(events.map((e) => e.eventName), ['dose.taken', 'dose.skipped', 'dose.snoozed', 'dose.corrected']);
      expect(await dao.getDoseEvents(const MedicationId.value('a')), hasLength(4));
    });

    test('a refused outcome leaves no trace in the append-only history', () async {
      await save(testMed('a'));
      await expectLater(record(DoseOutcome.correction), throwsArgumentError);
      await expectLater(record(DoseOutcome.snoozed), throwsArgumentError);
      await expectLater(record(DoseOutcome.missed), throwsArgumentError);
      await pumpEventQueue();

      expect(events, isEmpty);
      expect(await dao.getDoseEvents(const MedicationId.value('a')), isEmpty);
    });
  });

  group('providers', () {
    ProviderContainer container({HealthProfileId? as}) {
      final c = ProviderContainer(
        retry: noProviderRetry,
        overrides: [
          appDatabaseProvider.overrideWithValue(db),
          currentUserIdProvider.overrideWithValue(testUser),
          currentProfileIdProvider.overrideWithValue(as),
          syncedDoseRulesProvider.overrideWithValue(true),
        ],
      );
      addTearDown(c.dispose);
      return c;
    }

    Future<T> read<T>(ProviderContainer c, ProviderListenable<AsyncValue<T>> p) async {
      final sub = c.listen(p, (_, __) {});
      addTearDown(sub.close);
      await pumpEventQueue();
      return sub.read().requireValue;
    }

    test('use case providers are wired to the database', () async {
      final c = container(as: profile);
      final med = testMed('a');
      await c.read(addMedicationUseCaseProvider(testUser))(med);
      await c.read(editMedicationUseCaseProvider(testUser))(med.copyWith(name: 'Placebex'));
      await c.read(recordDoseOutcomeUseCaseProvider)(
        medication: med,
        scheduledAt: DateTime(2026),
        outcome: DoseOutcome.taken,
      );
      await c.read(deleteMedicationUseCaseProvider(testUser))(med.id);

      expect((await c.read(medicationsDataSourceProvider).find(med.id))!.name, 'Placebex');
      expect(await read(c, doseHistoryProvider(med.id)), hasLength(1));
    });

    test('with no profile everything is empty', () async {
      final c = container();
      expect(await read(c, medicationListProvider), isEmpty);
      expect(await read(c, todayDosesProvider), isEmpty);
      final week = await read(c, weekAdherenceProvider);
      expect((week.scheduled, week.taken, week.ratio, week.percent), (0, 0, 0.0, 0));
    });

    final now = DateTime.now();
    DateTime day(int offset, [int hour = 0, int minute = 0]) =>
        DateTime(now.year, now.month, now.day + offset, hour, minute);

    test('today lists active doses in time order with what counts per slot', () async {
      final late = testMed('late', config: const ScheduleConfig(times: ['23:59']));
      final early = testMed('early', config: const ScheduleConfig(times: ['00:00']));
      await save(late);
      await save(early);
      await save(testMed('gone', end: DateTime(2001)));
      await dao.insertDoseEvent(testEvent('first', early, day(0), DoseOutcome.skipped, recordedAt: day(0, 1)));
      await dao.insertDoseEvent(testEvent('second', early, day(0), DoseOutcome.taken, recordedAt: day(0, 2)));
      await dao.insertDoseEvent(testEvent('yesterday', late, day(-1, 23, 59), DoseOutcome.taken));

      final c = container(as: profile);
      expect(await read(c, medicationListProvider), hasLength(3));
      final doses = await read(c, todayDosesProvider);

      expect(doses.map((d) => d.scheduledAt), [day(0), day(0, 23, 59)]);
      expect(doses.first.event!.outcome, DoseOutcome.taken);
      expect(doses.first.isPending, isFalse);
      expect(doses.last.isPending, isTrue);
      expect(doses.first.slotId, 'early@${day(0).toIso8601String()}');
    });

    test('adherence covers exactly today and the six days before, by what counts', () async {
      final med = testMed('a', config: const ScheduleConfig(times: ['00:00']));
      await save(med);
      // Outside the window: must not count.
      await dao.insertDoseEvent(testEvent('old', med, day(-7), DoseOutcome.taken));
      await dao.insertDoseEvent(testEvent('edge', med, day(-6), DoseOutcome.taken));
      await dao.insertDoseEvent(testEvent('today', med, day(0), DoseOutcome.taken));
      // Two entries that do not know of each other: taken counts.
      await dao.insertDoseEvent(testEvent('a1', med, day(-1), DoseOutcome.taken, recordedAt: day(-1, 1)));
      await dao.insertDoseEvent(testEvent('a2', med, day(-1), DoseOutcome.skipped, recordedAt: day(-1, 2)));

      final week = await read(container(as: profile), weekAdherenceProvider);

      expect((week.scheduled, week.taken, week.percent), (7, 3, 43));
    });
  });
}
