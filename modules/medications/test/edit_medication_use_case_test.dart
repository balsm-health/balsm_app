import 'package:core/core.dart';
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:medications/medications.dart';

/// Editing a medication (prescriptions.jsx AddMedSheet `initial`, "Edit
/// medication") replaces the row in place: same id, new fields, and the
/// append-only dose history stays attached. Invented names only.
void main() {
  const user = UserId.value('u-edit-test');
  late AppDatabase db;
  late DriftMedicationsDataSource dao;

  setUp(() async {
    db = AppDatabase(NativeDatabase.memory());
    final profile = await db.ensureSelfHealthProfile(user);
    dao = DriftMedicationsDataSource(db, () => profile);
  });
  tearDown(() => db.close());

  final original = Medication(
    id: const MedicationId.value('med-edit'),
    userId: user,
    name: 'Testamol',
    doseAmount: '500 mg',
    scheduleType: ScheduleType.daily,
    scheduleConfig: const ScheduleConfig(times: ['08:00']),
    startDate: DateTime(2026, 11),
  );

  test('replaces the medication under the same id', () async {
    await dao.put(original.id, original);
    final edited = original.copyWith(
      name: 'Placebex',
      doseAmount: '250 mg',
      scheduleConfig: const ScheduleConfig(times: ['08:00', '20:00']),
    );

    await EditMedicationUseCase(dao: dao)(edited);

    final all = await dao.findAll();
    expect(all, hasLength(1));
    final stored = all.single;
    expect(stored.id, original.id);
    expect(stored.name, 'Placebex');
    expect(stored.doseAmount, '250 mg');
    expect(stored.scheduleConfig.times, ['08:00', '20:00']);
    expect(stored.startDate, original.startDate);
  });

  test('keeps the dose history recorded before the edit', () async {
    await dao.put(original.id, original);
    final at = DateTime(2026, 11, 2, 8);
    await dao.insertDoseEvent(
      DoseEvent(
        id: DoseEventId.uuid(),
        medicationId: original.id,
        scheduledAt: at,
        recordedAt: at,
        outcome: DoseOutcome.taken,
      ),
    );

    await EditMedicationUseCase(dao: dao)(original.copyWith(name: 'Placebex'));

    final events = await dao.getDoseEvents(original.id);
    expect(events, hasLength(1));
    expect(events.single.outcome, DoseOutcome.taken);
  });

  group('history', () {
    final doctor = ProvenanceActor.other(ProvenanceActorKind.doctor, careProviderId: 'cp-test');
    final addedByDoctor =
        ProvenanceEvent(id: 'p1', actor: doctor, action: ProvenanceAction.added, at: DateTime.utc(2026, 10, 30));

    test("editing a medication a doctor added appends the patient's edit", () async {
      await dao.put(original.id, original.copyWith(history: EntryHistory([addedByDoctor])));
      // The edit form builds a fresh copy that knows nothing of the history.
      final edited = original.copyWith(name: 'Placebex');
      await EditMedicationUseCase(dao: dao, clock: () => DateTime.utc(2026, 11, 3))(edited);

      final stored = (await dao.findAll()).single;
      expect(stored.name, 'Placebex');
      expect(stored.history.events.first, addedByDoctor);
      expect(stored.history.events.last.actor.isSelf, isTrue);
      expect(stored.history.events.last.at, DateTime.utc(2026, 11, 3));
      expect(stored.history.attribution, addedByDoctor);
    });

    test("editing the patient's own medication records no history", () async {
      await dao.put(original.id, original);
      await EditMedicationUseCase(dao: dao)(original.copyWith(name: 'Placebex'));
      expect((await dao.find(original.id))!.history.isEmpty, isTrue);
    });

    test('the medication list stream carries each history', () async {
      await dao.put(original.id, original.copyWith(history: EntryHistory([addedByDoctor])));
      final listed = await dao.watchAll().first;
      expect(listed.single.history.attribution, addedByDoctor);
    });
  });

  /// Another phone changes the medication while the form is open on
  /// [original]; then the form is saved with [mine].
  group('changed by another phone while the form was open:', () {
    final lowered = original.copyWith(doseAmount: '200 mg');
    final yesterday = DateTime.now().subtract(const Duration(days: 1));
    late EditMedicationUseCase edit;
    setUp(() async {
      edit = EditMedicationUseCase(dao: dao);
      await dao.put(original.id, original);
    });

    Future<String?> amount() async => (await dao.find(original.id))?.doseAmount;

    test('saving a form that was not touched keeps the lower amount', () async {
      await dao.put(original.id, lowered);
      await edit(original, since: original);
      expect(await amount(), '200 mg');
    });

    test('saving a form that was not touched asks nothing', () async {
      await dao.put(original.id, lowered);
      expect(await edit(original, since: original), isNull);
    });

    test('a form that was touched stores nothing yet', () async {
      await dao.put(original.id, lowered);
      await edit(original.copyWith(name: 'Placebex'), since: original);
      expect((await dao.find(original.id))!.name, 'Testamol');
    });

    test('and asks, with both plans', () async {
      await dao.put(original.id, lowered);
      final question = await edit(original.copyWith(name: 'Placebex'), since: original);
      expect(
        (question!.mine.name, question.mine.doseAmount, question.stored?.name, question.stored?.doseAmount),
        ('Placebex', '500 mg', 'Testamol', '200 mg'),
      );
    });

    test('a changed note asks too: it may belong to the plan', () async {
      await dao.put(original.id, original.copyWith(notes: 'Two tablets'));
      expect(await edit(original.copyWith(doseAmount: '250 mg'), since: original), isNotNull);
    });

    test('the same change on both asks nothing', () async {
      await dao.put(original.id, lowered);
      expect(await edit(lowered, since: original), isNull);
    });

    test('the answer "mine" is stored', () async {
      await dao.put(original.id, lowered);
      final question = await edit(original.copyWith(name: 'Placebex'), since: original);
      await edit(question!.mine, since: question.stored);
      expect((await dao.find(original.id))!.name, 'Placebex');
    });

    for (final (what, form) in [('untouched', original), ('changed', original.copyWith(name: 'Placebex'))]) {
      test('stopped meanwhile, an $what form asks', () async {
        await dao.put(original.id, original.copyWith(endDate: yesterday));
        expect((await edit(form, since: original))?.isStopped, isTrue);
      });

      test('stopped meanwhile, an $what form does not start it again', () async {
        await dao.put(original.id, original.copyWith(endDate: yesterday));
        await edit(form, since: original);
        expect((await dao.find(original.id))!.isExpired(), isTrue);
      });
    }

    test('removed meanwhile, it asks', () async {
      await db.customStatement('DELETE FROM medications');
      expect((await edit(original, since: original))?.isStopped, isTrue);
    });

    test('removed meanwhile, it is not added again', () async {
      await db.customStatement('DELETE FROM medications');
      await edit(original, since: original);
      expect(await dao.find(original.id), isNull);
    });

    test('taking it again after all starts it with the plan of the form', () async {
      await dao.put(original.id, original.copyWith(endDate: yesterday));
      final question = await edit(original, since: original);
      await edit(question!.mine, since: question.stored);
      expect((await dao.find(original.id))!.endDate, isNull);
    });
  });

  test('a form that was not touched leaves no trace in the history', () async {
    final shared = ProvenanceEvent(
      id: 'p1',
      actor: ProvenanceActor.other(ProvenanceActorKind.doctor, careProviderId: 'cp-test'),
      action: ProvenanceAction.added,
      at: DateTime.utc(2026, 10, 30),
    );
    await dao.put(original.id, original.copyWith(history: EntryHistory([shared])));
    await EditMedicationUseCase(dao: dao)(original, since: original);
    expect((await dao.find(original.id))!.history.events, [shared]);
  });
}
