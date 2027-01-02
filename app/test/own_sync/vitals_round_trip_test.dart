import 'package:core/core.dart';
import 'package:core/own_sync.dart';
import 'package:family/family.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:self_report/self_report.dart';

import 'support/sync_phone.dart';

/// Readings and check-ins logged on one phone and read on the other, both
/// through the app's own use cases: the value, unit, moment and person must
/// be what was logged. Invented data only.
void main() {
  late SyncPhone a;
  late SyncPhone b;

  setUp(() async {
    var time = DateTime.utc(2026, 5);
    final cloud = MemorySyncStore(now: () => time = time.add(const Duration(milliseconds: 10)));
    a = await SyncPhone.create(cloud);
    b = await SyncPhone.create(cloud, name: 'b');
    await a.addMember('child', born: '2020-01-01');
    await a.controller.turnOn(drive, password: 'invented-password');
    await a.controller.choose({drive: true}, [SyncKind.vitals, SyncKind.checkins]);
    await b.joinWith();
  });

  DriftCheckInsDataSource checkIns(SyncPhone phone, String profile) =>
      DriftCheckInsDataSource(phone.db, () => HealthProfileId.value(profile));

  CheckIn entry(
    String id, {
    String profile = 'self-a',
    DateTime? at,
    Vitals vitals = Vitals.empty,
    Mood? mood,
    PainLevel pain = PainLevel.none,
    Set<PainSite> sites = const {},
    Set<SymptomId> symptoms = const {},
    Map<SymptomId, SymptomDetail> details = const {},
    String? note,
  }) =>
      CheckIn(
        id: CheckInId.value(id),
        healthProfileId: HealthProfileId.value(profile),
        recordedAt: at ?? DateTime(2026, 4, 3, 23, 30),
        mood: mood,
        painLevel: pain,
        painSites: sites,
        symptoms: symptoms,
        symptomDetails: details,
        vitals: vitals,
        note: note,
      );

  /// What the other phone reads after [logged] was stored on the first.
  Future<List<CheckIn>> across(List<CheckIn> logged, {String profile = 'self-a', String there = 'self-b'}) async {
    await Future.forEach(logged, (c) => checkIns(a, profile).put(c.id, c));
    await a.controller.syncNow();
    await b.controller.syncNow();
    return checkIns(b, there).findAll();
  }

  group('a reading arrives as it was logged', () {
    for (final (what, vitals) in const [
      ('blood pressure', Vitals(systolic: 121, diastolic: 79)),
      ('pulse', Vitals(heartRate: 61)),
      ('temperature', Vitals(temperature: 36.65)),
      ('weight', Vitals(weightKg: 71.25)),
      ('oxygen', Vitals(spo2: 97)),
      ('sugar, fasting', Vitals(glucoseFasting: 91)),
      ('sugar after a meal', Vitals(glucosePostMeal: 131)),
      ('sugar at any time', Vitals(glucoseRandom: 111)),
    ]) {
      test(what, () async {
        expect((await across([entry('x', vitals: vitals)])).single.vitals, vitals);
      });
    }
  });

  test('a check-in arrives with all of it', () async {
    final logged = entry(
      'x',
      mood: Mood.low,
      pain: const PainLevel(4),
      symptoms: {SymptomId.urine, SymptomId.headache},
      details: {SymptomId.urine: const SymptomDetail(urineColor: UrineColor.dark, urineMl: 150, blood: true)},
      vitals: const Vitals(spo2: 97),
      note: 'Invented note',
    );
    final there = (await across([logged])).single;
    expect(
      [there.mood, there.painLevel, there.symptoms, there.symptomDetails, there.vitals, there.note],
      [logged.mood, logged.painLevel, logged.symptoms, logged.symptomDetails, logged.vitals, logged.note],
    );
  });

  group('the moment is the same', () {
    for (final (what, at) in [
      ('just before midnight', DateTime(2026, 4, 3, 23, 59, 59)),
      ('just after midnight', DateTime(2026, 4, 4)),
      ('on 29 February', DateTime(2024, 2, 29, 12)),
      ('to the millisecond', DateTime(2026, 4, 3, 9, 0, 0, 123)),
      ('logged in universal time', DateTime.utc(2026, 4, 3, 22)),
    ]) {
      test(what, () async {
        final there = (await across([entry('x', at: at, mood: Mood.good)])).single;
        expect(there.recordedAt.isAtSameMomentAs(at), isTrue);
      });
    }
  });

  group('two readings at the same moment', () {
    List<CheckIn> two() => [
          entry('x', vitals: const Vitals(heartRate: 61)),
          entry('y', vitals: const Vitals(heartRate: 62)),
        ];

    test('both arrive', () async {
      expect((await across(two())).map((c) => c.vitals.heartRate).toSet(), {61, 62});
    });

    test('and never twice, however often it syncs', () async {
      await across(two());
      await Future.forEach([a, b, a, b], (p) => p.controller.syncNow());
      expect(await checkIns(b, 'self-b').findAll(), hasLength(2));
    });

    test('the same two phones show them in the same order', () async {
      final there = await across(two());
      final here = await checkIns(a, 'self-a').findAll();
      expect(there.map((c) => c.id), here.map((c) => c.id));
    });
  });

  group("a child's reading", () {
    List<CheckIn> childs() => [entry('x', profile: 'child', vitals: const Vitals(temperature: 38.2))];

    test('is still the child’s', () async {
      expect((await across(childs(), profile: 'child', there: 'child')).single.vitals.temperature, 38.2);
    });

    test('and not the patient’s', () async {
      expect(await across(childs(), profile: 'child'), isEmpty);
    });
  });

  test('ten years of daily check-ins and readings all arrive, as they were', () async {
    await a.sql(
      'WITH RECURSIVE days(d) AS (SELECT 0 UNION ALL SELECT d + 1 FROM days WHERE d < 7299) '
      'INSERT INTO check_in (id, health_profile_id, recorded_at, mood, pain_level, heart_rate, weight_kg) '
      "SELECT 'x' || d, 'self-a', strftime('%Y-%m-%dT%H:%M:%fZ', '2016-05-01', '+' || (d * 12) || ' hours'), "
      'd % 6, d % 11, 60 + d % 40, 70 + (d % 100) / 10.0 FROM days',
    );
    final there = await across(const []);
    final here = await checkIns(a, 'self-a').findAll();
    List<Object?> all(List<CheckIn> list) =>
        list.map((c) => (c.id, c.recordedAt, c.mood, c.painLevel, c.vitals)).toList();
    expect(all(there), all(here));
  });

  test('growth arrives on its day', () async {
    final growth = a.container.read(recordGrowthEntryUseCaseProvider);
    await growth(
      measuredOn: DateTime(2026, 4, 3),
      weightKg: 12.45,
      heightCm: 88.5,
      now: DateTime(2026, 4, 3),
      profileId: const HealthProfileId.value('child'),
    );
    await a.controller.syncNow();
    await b.controller.syncNow();
    final there =
        await b.container.read(growthLogDataSourceProvider).watchAll(scope: const HealthProfileId.value('child')).first;
    expect(
      there.map((e) => (e.measuredOn, e.weightKg, e.heightCm)),
      [(DateTime.utc(2026, 4, 3), 12.45, 88.5)],
    );
  });

  test('a reading deleted on the other phone goes here, and the mood stays', () async {
    final there = (await across([entry('x', mood: Mood.good, vitals: const Vitals(spo2: 97))])).single;
    await checkIns(b, 'self-b').put(there.id, there.without(CheckInMetric.spo2));
    await b.controller.syncNow();
    await a.controller.syncNow();
    final here = (await checkIns(a, 'self-a').findAll()).single;
    expect((here.mood, here.vitals), (Mood.good, Vitals.empty));
  });

  test('with check-ins off, the reading arrives without a mood', () async {
    await a.controller.choose({drive: false}, [SyncKind.checkins]);
    final there = (await across([entry('x', mood: Mood.good, vitals: const Vitals(spo2: 97))])).single;
    expect((there.mood, there.vitals.spo2), (null, 97));
  });
}
