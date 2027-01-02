import 'package:app/balsm_app/own_sync/own_sync_controller.dart';
import 'package:core/core.dart';
import 'package:core/own_sync.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:medications/medications.dart';

import 'support/sync_phone.dart';

/// Medicines and doses on two phones, written and read with the app's own use
/// cases. A wrong plan, or a taken dose that reads as open, is what must never
/// come out of it. Invented medicines only.
void main() {
  final now = DateTime.now();
  DateTime day(int offset, [int hour = 8]) => DateTime(now.year, now.month, now.day + offset, hour);
  late SyncPhone a;
  late SyncPhone b;

  const user = UserId.value('user');
  final plan = Medication(
    id: const MedicationId.value('m'),
    userId: user,
    name: 'Inventol',
    doseAmount: '5 mg',
    scheduleType: ScheduleType.daily,
    scheduleConfig: const ScheduleConfig(times: ['08:00']),
    startDate: day(-30, 0),
  );

  MedicationsDataSource source(SyncPhone p) => p.container.read(medicationsDataSourceProvider);
  Future<void> edit(SyncPhone p, Medication m) => p.container.read(editMedicationUseCaseProvider(user))(m);
  Future<void> sync(List<SyncPhone> phones) => Future.forEach(phones, (p) => p.controller.syncNow());
  Future<List<TodayDose>> today(SyncPhone p) {
    p.container.invalidate(todayDosesProvider);
    return p.container.read(todayDosesProvider.future);
  }

  Future<void> log(SyncPhone p, DoseOutcome outcome, {DateTime? at, List<DoseEvent> seen = const []}) async =>
      p.container.read(recordDoseOutcomeUseCaseProvider)(
        medication: (await source(p).find(plan.id))!,
        scheduledAt: at ?? day(0),
        outcome: outcome,
        snoozeUntil: day(1),
        seen: seen,
      );

  setUp(() async {
    var time = DateTime.now().toUtc();
    final cloud = MemorySyncStore(now: () => time = time.add(const Duration(milliseconds: 10)));
    a = await SyncPhone.create(cloud);
    b = await SyncPhone.create(cloud, name: 'b');
    await a.controller.turnOn(drive, password: 'invented-password');
    await a.controller.choose({drive: true}, [SyncKind.meds]);
    await b.joinWith();
    await a.container.read(activeProfileProvider.future);
    await b.container.read(activeProfileProvider.future);
    await source(a).put(plan.id, plan);
    await sync([a, b]);
  });

  /// The parts of a plan, to compare it as a whole.
  List<Object?> whole(Medication m) =>
      [m.name, m.doseAmount, m.scheduleType, m.scheduleConfig, m.startDate, m.endDate, m.isControlled];

  group('a plan arrives whole', () {
    for (final (type, config) in const [
      (ScheduleType.daily, ScheduleConfig(times: ['08:00', '14:30', '22:00'])),
      (ScheduleType.weekly, ScheduleConfig(times: ['09:00'], days: [1, 4])),
      (ScheduleType.custom, ScheduleConfig(times: ['09:00'], days: [6, 7], frequencyNote: 'Invented words')),
      (ScheduleType.once, ScheduleConfig(times: ['20:00'])),
      (ScheduleType.everyHours, ScheduleConfig(times: ['06:00'], interval: 8)),
      (ScheduleType.everyDays, ScheduleConfig(times: ['08:00'], interval: 3, durationKind: DurationKind.untilEmpty)),
    ]) {
      test(type.name, () async {
        final changed = plan.copyWith(
          scheduleType: type,
          scheduleConfig: config,
          doseAmount: '2.5 ml',
          endDate: day(20, 0),
          isControlled: true,
        );
        await edit(a, changed);
        await sync([a, b]);
        expect(whole((await source(b).find(plan.id))!), whole(changed));
      });
    }
  });

  group('an edit form that was open while the other phone’s change arrived', () {
    Future<void> saveOver(Future<void> Function() change) async {
      await change();
      await sync([b, a]);
      await a.container.read(editMedicationUseCaseProvider(user))(plan, since: plan);
      await sync([a, b]);
    }

    for (final (name, phone) in [('this phone', () => a), ('the other', () => b)]) {
      test('does not bring the old amount back on $name', () async {
        await saveOver(() => edit(b, plan.copyWith(doseAmount: '2 mg')));
        expect((await source(phone()).find(plan.id))!.doseAmount, '2 mg');
      });

      test('does not start a stopped medicine again on $name', () async {
        await saveOver(() => b.container.read(deleteMedicationUseCaseProvider(user))(plan.id));
        expect((await source(phone()).find(plan.id))!.isExpired(), isTrue);
      });
    }
  });

  group('both phones changed the plan', () {
    final one = plan.copyWith(doseAmount: '10 mg', scheduleConfig: const ScheduleConfig(times: ['09:00']));
    final two = plan.copyWith(
      doseAmount: '2 mg',
      scheduleType: ScheduleType.everyHours,
      scheduleConfig: const ScheduleConfig(times: ['06:00'], interval: 6),
    );

    setUp(() async {
      await edit(a, one);
      await edit(b, two);
      await sync([a, b, a, b]);
    });

    test('what is in use is one of them, never a mix', () async {
      expect(whole((await source(a).find(plan.id))!), anyOf(equals(whole(one)), equals(whole(two))));
    });

    test('and the same on both phones', () async {
      expect(whole((await source(b).find(plan.id))!), whole((await source(a).find(plan.id))!));
    });

    test('both phones ask', () {
      expect([a, b].map((p) => p.container.read(ownSyncProvider).reviews.length), [1, 1]);
    });

    test('with both plans in full', () {
      final versions = a.container.read(ownSyncProvider).reviews.single.versions['plan']!;
      expect(versions.map((v) => v.value['dose_amount']).toSet(), {'10 mg', '2 mg'});
    });

    test('one answer ends the question on both, with that plan', () async {
      final review = b.container.read(ownSyncProvider).reviews.single;
      final chosen = review.versions['plan']!.singleWhere((v) => v.value['dose_amount'] == '10 mg');
      await b.controller.answerReview(review, {'plan': chosen});
      await sync([b, a]);
      expect(
        [whole((await source(a).find(plan.id))!), a.container.read(ownSyncProvider).reviews],
        [whole(one), isEmpty],
      );
    });
  });

  group('stopped on one phone and changed on the other', () {
    setUp(() async {
      await edit(b, plan.copyWith(doseAmount: '10 mg'));
      await a.container.read(deleteMedicationUseCaseProvider(user))(plan.id);
      await sync([a, b, a]);
    });

    test('its doses stay in the list', () async => expect(await today(a), hasLength(1)));

    test('and the patient is asked', () {
      expect(a.container.read(ownSyncProvider).reviews, hasLength(1));
    });
  });

  group('"The same medicine twice?" answered on both phones before they synced', () {
    Medication other({String dose = '10 mg'}) => Medication(
          id: const MedicationId.value('n'),
          userId: user,
          name: 'Inventol',
          doseAmount: dose,
          scheduleType: ScheduleType.daily,
          scheduleConfig: const ScheduleConfig(times: ['08:00']),
          startDate: day(-30, 0),
        );
    Future<void> keep(SyncPhone p, String id) async {
      final group = (await source(p).findAll()).toList();
      await p.container
          .read(keepMedicationUseCaseProvider)
          .only(group.singleWhere((m) => m.id.value == id), group: group);
    }

    Future<List<String>> running(SyncPhone p) async =>
        (await source(p).findAll()).where((m) => !m.isExpired()).map((m) => m.id.value).toList();
    Future<int> asked(SyncPhone p) async => SameMedicine(await source(p).findAll()).undecided.length;
    Future<void> addOther([String dose = '10 mg']) async {
      await source(b).put(other().id, other(dose: dose));
      await sync([b, a]);
    }

    for (final (order, phones) in [
      ('a, b, a', () => [a, b, a]),
      ('b, a, b', () => [b, a, b]),
      ('b, a, a, b, a', () => [b, a, a, b, a]),
    ]) {
      for (final (byA, byB) in [('m', 'n'), ('n', 'm')]) {
        group('a kept $byA, b kept $byB, synced $order:', () {
          setUp(() async {
            await addOther();
            await keep(a, byA);
            await keep(b, byB);
            await sync(phones());
          });

          test('the same one runs on both', () async {
            expect([
              await running(a),
              await running(b),
            ], [
              ['m'],
              ['m'],
            ]);
          });

          test('both phones ask', () async => expect([await asked(a), await asked(b)], [1, 1]));
        });
      }
    }

    group('a kept one, b stopped just that one in the ordinary way:', () {
      Future<void> stop(SyncPhone p, String id) =>
          p.container.read(deleteMedicationUseCaseProvider(user))(MedicationId.value(id));
      Future<List<Medication>> stoppedOn(SyncPhone p) async =>
          SameMedicine(await source(p).findAll()).noneRunning.singleOrNull ?? const [];
      Future<List<List<String>>> state() async => [
            await running(a),
            await running(b),
            (await stoppedOn(a)).map((m) => m.id.value).toList(),
            (await stoppedOn(b)).map((m) => m.id.value).toList(),
          ];

      for (final (order, phones) in [
        ('a, b, a', () => [a, b, a]),
        ('b, a, b', () => [b, a, b]),
        ('b, a, a, b, a', () => [b, a, a, b, a]),
      ]) {
        for (final (kept, other) in [('m', 'n'), ('n', 'm')]) {
          test('none is started, and both phones ask: $kept, synced $order', () async {
            await addOther();
            await keep(a, kept);
            await stop(b, kept);
            await sync(phones());
            expect(await state(), [
              isEmpty,
              isEmpty,
              [kept, other],
              [kept, other],
            ]);
          });
        }
      }

      group('answered', () {
        setUp(() async {
          await addOther();
          await keep(a, 'm');
          await stop(b, 'm');
          await sync([a, b, a]);
        });

        test('"all stopped" on one phone, it is over on both', () async {
          await b.container.read(keepMedicationUseCaseProvider).none(await stoppedOn(b));
          await sync([b, a, b]);
          expect(await state(), [isEmpty, isEmpty, isEmpty, isEmpty]);
        });

        for (final back in ['m', 'n']) {
          Future<void> putBack() async {
            final group = await stoppedOn(b);
            await b.container
                .read(keepMedicationUseCaseProvider)
                .only(group.singleWhere((m) => m.id.value == back), group: group);
            await sync([b, a, b]);
          }

          test('with $back back in the list, it runs on both', () async {
            await putBack();
            expect(await state(), [
              [back],
              [back],
              isEmpty,
              isEmpty,
            ]);
          });

          test('and stopping $back later on purpose is not asked about', () async {
            await putBack();
            await stop(a, back);
            await sync([a, b, a]);
            expect(await state(), [isEmpty, isEmpty, isEmpty, isEmpty]);
          });
        }

        test('it is not asked about as "Changed on two phones"', () {
          expect([a, b].expand((p) => p.container.read(ownSyncProvider).reviews), isEmpty);
        });
      });

      test('stopped after the answer arrived there, it is meant and not asked about', () async {
        await addOther();
        await keep(a, 'm');
        await sync([a, b]);
        await stop(b, 'm');
        await sync([b, a, b]);
        expect(await state(), [isEmpty, isEmpty, isEmpty, isEmpty]);
      });
    });

    group('and both have it:', () {
      setUp(() async {
        await addOther();
        await keep(a, 'm');
        await keep(b, 'n');
        await sync([a, b, a]);
      });

      test('it has its dose today', () async => expect(await today(b), hasLength(1)));

      test('it is not asked about as "Changed on two phones"', () {
        expect([a, b].expand((p) => p.container.read(ownSyncProvider).reviews), isEmpty);
      });

      for (final answer in ['m', 'n']) {
        test('one answer, $answer, ends the question on both', () async {
          await keep(b, answer);
          await sync([b, a, b]);
          expect([
            await running(a),
            await running(b),
            await asked(a),
            await asked(b),
          ], [
            [answer],
            [answer],
            0,
            0,
          ]);
        });
      }
    });

    for (final (byA, byB) in [('m', 'n'), ('n', 'n')]) {
      test('equal plans leave the same one without a question: $byA, $byB', () async {
        await addOther('5 mg');
        await keep(a, byA);
        await keep(b, byB);
        await sync([a, b, a, b]);
        expect([
          await running(a),
          await running(b),
          await asked(a),
          await asked(b),
        ], [
          ['m'],
          ['m'],
          0,
          0,
        ]);
      });
    }

    test('both kept the same one: only that one runs', () async {
      await addOther();
      await keep(a, 'n');
      await keep(b, 'n');
      await sync([a, b, a, b]);
      expect([
        await running(a),
        await running(b),
      ], [
        ['n'],
        ['n'],
      ]);
    });

    test('asked again and again answered differently: both run, and none is lost', () async {
      await addOther();
      await keep(a, 'm');
      await keep(b, 'n');
      await sync([a, b, a, b]);
      await keep(a, 'm');
      await keep(b, 'n');
      await sync([a, b, a, b]);
      expect([
        await running(a),
        await running(b),
      ], [
        ['m', 'n'],
        ['m', 'n'],
      ]);
    });

    test('three phones that each kept another one have the same one', () async {
      final c = await SyncPhone.create(a.cloud, name: 'c');
      await c.joinWith();
      await c.container.read(activeProfileProvider.future);
      await addOther();
      const third = MedicationId.value('o');
      await source(b).put(
        third,
        Medication(
          id: third,
          userId: user,
          name: 'Inventol',
          doseAmount: '20 mg',
          scheduleType: ScheduleType.daily,
          scheduleConfig: const ScheduleConfig(times: ['08:00']),
          startDate: day(-30, 0),
        ),
      );
      await sync([b, a, c]);
      await keep(a, 'm');
      await keep(b, 'n');
      await keep(c, 'o');
      await sync([a, b, c, a, b, c]);
      final runs = await Future.wait([a, b, c].map(running));
      expect(runs.map((r) => (r.length, r.first == runs.first.first)), List.filled(3, (1, true)));
    });
  });

  test('stopped on one phone, it has no dose on the other', () async {
    await a.container.read(deleteMedicationUseCaseProvider(user))(plan.id);
    await sync([a, b]);
    expect(await today(b), isEmpty);
  });

  test('a dose taken here is taken there', () async {
    await log(a, DoseOutcome.taken);
    await sync([a, b]);
    expect((await today(b)).map((d) => d.log.outcome), [DoseOutcome.taken]);
  });

  group('taken on both, neither knowing', () {
    setUp(() async {
      await log(a, DoseOutcome.taken);
      await log(b, DoseOutcome.taken);
      await sync([a, b, a]);
    });

    for (final (name, phone) in [('one', () => a), ('the other', () => b)]) {
      test('is one dose on $name', () async => expect(await today(phone()), hasLength(1)));

      test('with both times in the history on $name', () async {
        expect(await source(phone()).getDoseEvents(plan.id), hasLength(2));
      });
    }
  });

  group('taken on one and skipped on the other, neither knowing', () {
    setUp(() async {
      await log(a, DoseOutcome.taken);
      await log(b, DoseOutcome.skipped);
      await sync([a, b, a]);
    });

    test('is taken on both, and said to differ', () async {
      final both = [...await today(a), ...await today(b)].map((d) => (d.log.outcome, d.log.isDisputed));
      expect(both, [(DoseOutcome.taken, true), (DoseOutcome.taken, true)]);
    });

    test('until the patient says which is right, for both phones', () async {
      await log(b, DoseOutcome.skipped, seen: (await today(b)).single.log.standing);
      await sync([b, a]);
      final dose = (await today(a)).single.log;
      expect((dose.outcome, dose.isDisputed), (DoseOutcome.skipped, false));
    });
  });

  test('skipped after seeing the other phone’s "taken" is skipped', () async {
    await log(a, DoseOutcome.taken);
    await sync([a, b]);
    await log(b, DoseOutcome.skipped, seen: (await today(b)).single.log.standing);
    await sync([b, a]);
    expect((await today(a)).single.log.outcome, DoseOutcome.skipped);
  });

  group('undone on the other phone', () {
    setUp(() async {
      await log(a, DoseOutcome.taken);
      await sync([a, b]);
      await b.container.read(recordDoseOutcomeUseCaseProvider).undo(plan, (await today(b)).single.log.standing);
    });

    test('it is open here', () async {
      await sync([b, a]);
      expect((await today(a)).single.isPending, isTrue);
    });

    test('but not when it was logged here once more meanwhile', () async {
      await log(a, DoseOutcome.taken);
      await sync([b, a]);
      expect((await today(a)).single.log.outcome, DoseOutcome.taken);
    });
  });

  group('logged for a plan the other phone had changed', () {
    setUp(() async {
      await edit(a, plan.copyWith(doseAmount: '10 mg', scheduleConfig: const ScheduleConfig(times: ['09:00'])));
      await log(b, DoseOutcome.taken);
      await sync([a, b, a]);
    });

    test('is listed beside the new time', () async {
      expect((await today(a)).map((d) => (d.scheduledAt, d.log.outcome)), [
        (day(0), DoseOutcome.taken),
        (day(0, 9), null),
      ]);
    });

    test('with the amount that was taken', () async {
      expect((await today(a)).map((d) => d.doseAmount), ['5 mg', '10 mg']);
    });
  });

  group('two phones apart for days', () {
    setUp(() async {
      await Future.forEach([-3, -2, -1, 0], (d) => log(a, DoseOutcome.taken, at: day(d)));
      await Future.forEach([-3, -1], (d) => log(b, DoseOutcome.skipped, at: day(d)));
      await sync([b, a, b, a, b]);
    });

    test('have every entry once', () async {
      expect(await source(b).getDoseEvents(plan.id), hasLength(6));
    });

    test('and count the same doses', () async {
      final weeks = await Future.wait([a, b].map((p) => p.container.read(weekAdherenceProvider.future)));
      expect(weeks.map((w) => (w.taken, w.scheduled)), [(4, 7), (4, 7)]);
    });
  });
}
