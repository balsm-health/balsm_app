import 'package:core/core.dart';
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:self_report/self_report.dart';

void main() {
  late AppDatabase db;
  late DriftCheckInsDataSource ds;
  late RemoveCheckInReadingsUseCase remove;
  const profile = HealthProfileId.value('hp-1');

  setUp(() {
    db = AppDatabase(NativeDatabase.memory());
    ds = DriftCheckInsDataSource(db, () => profile);
    remove = RemoveCheckInReadingsUseCase(dao: ds);
  });
  tearDown(() => db.close());

  CheckIn entry(String id) => CheckIn(
        id: CheckInId.value(id),
        healthProfileId: profile,
        recordedAt: DateTime.utc(2026, 7, 24, 9),
        mood: Mood.good,
        painLevel: const PainLevel(5),
        painSites: {const PainSite(Muscle.chest)},
        symptoms: {SymptomId.headache},
        vitals: const Vitals(systolic: 118, diastolic: 76, glucoseFasting: 95),
      );

  test('removing one reading keeps the rest of the check-in', () async {
    final c = entry('chk-1');
    await ds.put(c.id, c);

    expect((await remove(c.id, [CheckInMetric.bloodPressure]))!.isEmpty, isFalse);

    final got = (await ds.find(c.id))!;
    expect(got.vitals.systolic, isNull);
    expect(got.vitals.diastolic, isNull);
    expect(got.vitals.glucoseFasting, 95);
    expect(got.mood, Mood.good);
  });

  test('removing pain clears the marked sites too', () async {
    final c = entry('chk-1').without(CheckInMetric.pain);
    expect(c.reportsPain, isFalse);
    expect(c.painSites, isEmpty);
  });

  test('a check-in emptied reading by reading is deleted', () async {
    final keep = entry('chk-keep');
    final c = entry('chk-drop');
    await ds.put(keep.id, keep);
    await ds.put(c.id, c);
    final left = await remove(c.id, [
      CheckInMetric.mood,
      CheckInMetric.bloodPressure,
      CheckInMetric.glucose,
      CheckInMetric.pain,
      CheckInMetric.symptoms,
    ]);

    expect(left!.isEmpty, isTrue);
    expect(await ds.find(c.id), isNull);
    expect((await ds.findAll()).map((x) => x.id), [keep.id]);
  });

  group('changed by another phone since the screen was opened:', () {
    late CheckIn left;
    setUp(() async {
      final c = entry('chk-1');
      await ds.put(c.id, c);
      final edit = CheckIn(
        id: c.id,
        healthProfileId: profile,
        recordedAt: c.recordedAt,
        painLevel: PainLevel.none,
        painSites: const {},
        symptoms: const {},
        vitals: const Vitals(glucoseFasting: 155),
        note: 'Invented note',
      );
      await ds.put(c.id, c.withReading(CheckInMetric.glucose, edit));
      left = (await remove(c.id, [CheckInMetric.bloodPressure]))!;
    });

    test('its new reading stays', () => expect(left.vitals.glucoseFasting, 155));
    test('its note stays', () => expect(left.note, 'Invented note'));
    test('the deleted reading goes', () => expect(left.vitals.systolic, isNull));
  });

  test('a check-in that is already gone is not brought back', () async {
    await remove(const CheckInId.value('chk-gone'), [CheckInMetric.mood]);
    expect(await ds.findAll(), isEmpty);
  });

  test('an emptied check-in is still there while its photo is removed', () async {
    final c = entry('chk-1');
    await ds.put(c.id, c);
    final there = <CheckIn?>[];
    await remove(
      c.id,
      [
        CheckInMetric.mood,
        CheckInMetric.bloodPressure,
        CheckInMetric.glucose,
        CheckInMetric.pain,
        CheckInMetric.symptoms,
      ],
      beforeDelete: (_) async => there.add(await ds.find(c.id)),
    );
    expect(there.single, isNotNull);
  });

  group('history', () {
    final family = ProvenanceActor.other(ProvenanceActorKind.family, displayName: 'Member A');
    final addedByFamily =
        ProvenanceEvent(id: 'p1', actor: family, action: ProvenanceAction.added, at: DateTime.utc(2026, 7, 24, 9));

    test("removing a reading from a check-in someone else added appends the patient's edit", () async {
      final c = entry('chk-1').withHistory(EntryHistory([addedByFamily]));
      await ds.put(c.id, c);
      final stamped = RemoveCheckInReadingsUseCase(dao: ds, clock: () => DateTime.utc(2026, 7, 25));

      await stamped(c.id, [CheckInMetric.bloodPressure]);

      final got = (await ds.findAll()).single;
      expect(got.history.events, hasLength(2));
      expect(got.history.events.first, addedByFamily);
      expect(got.history.events.last.action, ProvenanceAction.edited);
      expect(got.history.events.last.actor.isSelf, isTrue);
    });

    test("without() keeps the check-in's history", () {
      final c = entry('chk-1').withHistory(EntryHistory([addedByFamily]));
      expect(c.without(CheckInMetric.mood).history, c.history);
    });

    test("the patient's own check-in stays without history when edited", () async {
      final c = entry('chk-1');
      await ds.put(c.id, c);
      await remove(c.id, [CheckInMetric.bloodPressure]);
      expect((await ds.find(c.id))!.history.isEmpty, isTrue);
    });
  });
}
