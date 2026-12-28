import 'package:core/core.dart';
import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:self_report/self_report.dart';

/// Use-case wiring, the scoped contract, the wizard plan and value equality.
/// Synthetic data only.
void main() {
  const user = UserId.value('u-report');
  const profile = HealthProfileId.value('hp-report');
  const a = CheckInId.value('chk-a');
  const b = CheckInId.value('chk-b');
  late AppDatabase db;

  setUp(() => db = AppDatabase(NativeDatabase.memory()));
  tearDown(() => db.close());

  CheckIn entry(CheckInId id, {Vitals vitals = const Vitals(heartRate: 70), int day = 1}) => CheckIn(
        id: id,
        healthProfileId: profile,
        recordedAt: DateTime.utc(2026, 1, day),
        painLevel: PainLevel.none,
        painSites: const {},
        symptoms: const {},
        vitals: vitals,
      );

  DriftCheckInsDataSource source({bool bound = true}) =>
      DriftCheckInsDataSource(db, () => [profile].where((_) => bound).firstOrNull);

  group('DriftCheckInsDataSource', () {
    test('bulk write, keyed reads, live watch, delete, clear and clearAll', () async {
      final ds = source();
      await ds.putBulk({a: entry(a), b: entry(b, day: 2)});

      expect([
        for (final c in await ds.findMany([a, const CheckInId.value('none'), b])) c.id,
      ], [
        a,
        b,
      ]);
      expect(await ds.exists(a), isTrue);
      final counts = <int>[];
      final sub = ds.watchAll().listen((l) => counts.add(l.length));
      final one = <CheckInId?>[];
      final sub2 = ds.watch(b).listen((c) => one.add(c?.id));
      await pumpEventQueue();
      await ds.deleteMany([b]);
      await pumpEventQueue();
      await ds.clear();
      await pumpEventQueue();
      await sub.cancel();
      await sub2.cancel();
      expect(counts, [2, 1, 0]);
      expect(one, [b, null, null]);

      await ds.put(a, entry(a));
      await ds.clearAll();
      expect(await ds.findAll(), isEmpty);
    });

    test('with no active profile reads are empty, clear is a no-op and writes throw', () async {
      await source().put(a, entry(a));
      final ds = source(bound: false);

      expect(await ds.find(a), isNull);
      expect(await ds.findAll(), isEmpty);
      expect(await ds.watch(a).first, isNull);
      expect(await ds.watchAll().first, isEmpty);
      await ds.clear();
      expect(await source().exists(a), isTrue);
      await expectLater(ds.delete(a), throwsA(isA<NoActiveProfileException>()));
    });
  });

  test('a check-in saved while the first read is in flight still reaches the watcher', () async {
    final ds = source();
    await ds.put(a, entry(a));
    final counts = <int>[];
    final sub = ds.watchAll().listen((l) => counts.add(l.length));
    addTearDown(sub.cancel);

    await ds.put(b, entry(b, day: 2));
    await pumpEventQueue();

    expect(counts.last, 2);
  });

  group('providers', () {
    ProviderContainer container({UserId? signedIn = user, HealthProfileId? active = profile}) {
      final c = ProviderContainer(
        overrides: [
          appDatabaseProvider.overrideWithValue(db),
          currentUserIdProvider.overrideWithValue(signedIn),
          currentProfileIdProvider.overrideWithValue(active),
        ],
      );
      addTearDown(c.dispose);
      return c;
    }

    test('saving announces the check-in and updates the watched history', () async {
      final c = container()
        ..listen(checkInHistoryProvider, (_, __) {})
        ..listen(profileCheckInsProvider(profile), (_, __) {});
      final events = <CheckInSaved>[];
      final sub = c.read(eventBusProvider).on<CheckInSaved>().listen(events.add);
      addTearDown(sub.cancel);

      await c.read(saveCheckInUseCaseProvider)(entry(a));
      await pumpEventQueue();

      expect(events.single.checkInId, a);
      expect(events.single.eventName, 'checkIn.saved');
      expect(events.single.toJson(), {'checkInId': 'chk-a', 'occurredAt': events.single.occurredAt.toIso8601String()});
      expect(c.read(checkInHistoryProvider).value!.single.id, a);
      expect(c.read(profileCheckInsProvider(profile)).value!.single.id, a);
      expect(await c.read(listCheckInsUseCaseProvider)(), hasLength(1));
    });

    test('editing and removing go through the same store', () async {
      final c = container();
      final original = entry(a);
      await c.read(saveCheckInUseCaseProvider)(original);

      final edited = await c.read(editCheckInReadingUseCaseProvider)(
        original,
        CheckInMetric.heartRate,
        entry(a, vitals: const Vitals(heartRate: 80)),
      );
      expect(edited!.vitals.heartRate, 80);
      final left = await c.read(removeCheckInReadingsUseCaseProvider)(edited.id, [CheckInMetric.heartRate]);
      expect(left!.isEmpty, isTrue, reason: 'an emptied check-in is deleted');
      expect(await c.read(listCheckInsUseCaseProvider)(), isEmpty);
    });

    test('no active profile or signed out reads as empty', () async {
      final c = container(signedIn: null, active: null)
        ..listen(checkInHistoryProvider, (_, __) {})
        ..listen(profileCheckInsProvider(profile), (_, __) {});

      expect(await c.read(checkInHistoryProvider.future), isEmpty);
      expect(await c.read(profileCheckInsProvider(profile).future), isEmpty);
      expect(c.read(trackedCheckInMetricsProvider), CheckInMetric.defaultFullCheckup);
    });
  });

  test('editing every symptom at once takes the edit’s symptoms, details and sites', () {
    final edit = CheckIn(
      id: a,
      healthProfileId: profile,
      recordedAt: DateTime.utc(2026),
      painLevel: PainLevel.none,
      painSites: {const PainSite(Muscle.chest)},
      symptoms: {SymptomId.stool},
      symptomDetails: {SymptomId.stool: const SymptomDetail(blood: true)},
      vitals: Vitals.empty,
    );

    for (final (metric, values) in [
      (CheckInMetric.weight, const Vitals(weightKg: 3)),
      (CheckInMetric.temperature, const Vitals(temperature: 37)),
    ]) {
      final edited = entry(a).withReading(metric, entry(a, vitals: values));
      expect(edited.vitals.toColumns(), {...values.toColumns(), 'heart_rate': 70}, reason: metric.id);
    }

    final result = entry(a).withReading(CheckInMetric.symptoms, edit);

    expect(result.symptoms, edit.symptoms);
    expect(result.symptomDetails, edit.symptomDetails);
    expect(result.painSites, edit.painSites);
    expect(result.vitals.heartRate, 70);
  });

  group('wizard plan', () {
    test('unknown or missing ids fall back to the default checkup', () {
      expect(resolveTrackedMetrics(null), CheckInMetric.defaultFullCheckup);
      expect(resolveTrackedMetrics(['gone']), CheckInMetric.defaultFullCheckup);
      expect(resolveTrackedMetrics(['mood']), [CheckInMetric.mood]);
    });

    test('medications go before the first journal page, else at the end', () {
      expect(
        fullCheckInSteps(tracked: [CheckInMetric.mood, CheckInMetric.symptoms], hasMeds: true),
        ['mood', kMedsCheckInStepId, 'symptoms'],
      );
      expect(fullCheckInSteps(tracked: [CheckInMetric.mood], hasMeds: true), ['mood', kMedsCheckInStepId]);
      expect(fullCheckInSteps(tracked: [CheckInMetric.mood], hasMeds: false), ['mood']);
    });
  });

  group('value objects', () {
    // Built at run time, not const, so equality is by value.
    int n(int value) => value;

    test('mood and pain compare by score and name their band', () {
      expect(Mood(n(1)), Mood.veryLow);
      expect(Mood(n(1)).hashCode, Mood.veryLow.hashCode);
      expect([for (var s = 1; s <= 5; s++) Mood(s).key], ['veryLow', 'low', 'ok', 'good', 'great']);
      expect(PainLevel(n(3)), const PainLevel(3));
      expect(PainLevel(n(3)).hashCode, const PainLevel(3).hashCode);
    });

    test('check-in ids parse from strings', () {
      expect(CheckInId.fromString('chk-a'), a);
      expect(CheckInId.fromString(null), isNull);
      expect(CheckInId.uuid(), isNot(CheckInId.uuid()));
      expect([CheckInId.empty].map((make) => make().value), ['']);
    });

    test('symptom detail copies, clears and compares', () {
      final full = SymptomDetail(urineColor: UrineColor.pale, urineMl: n(50), blood: true);

      expect(full.copyWith(), full);
      expect(full.copyWith().hashCode, full.hashCode);
      expect(full.copyWith(clearUrineColor: true, clearUrineMl: true, blood: false).isEmpty, isTrue);
      expect(full.copyWith(urineColor: UrineColor.red, urineMl: 100).urineColor, UrineColor.red);
      expect(UrineColor.values.where((c) => c.isLightSwatch), [UrineColor.pale, UrineColor.yellow]);
    });

    test('vitals map to their columns, sites and metrics compare by value', () {
      expect(const Vitals(systolic: 1, spo2: 2).toColumns(), containsPair('spo2', 2));
      expect(const Vitals(systolic: 1).toColumns(), hasLength(9));
      expect(const PainSite(Muscle.chest).hashCode, const PainSite(Muscle.chest).hashCode);
      expect(CheckInMetric.fromId('mood').hashCode, CheckInMetric.mood.hashCode);
      expect(Muscle.chest.tissue.labelForLang('en'), isNotEmpty);
      expect(Muscle.chest.isHeadExtra, isFalse);
      final messages = selfReportMessagesOf('en');
      expect(const PainSite(Muscle.chest).label(messages, mid: ' · '), contains(' · '));
    });
  });
}
