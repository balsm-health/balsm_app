import 'dart:ui' show Locale;

import 'package:core/core.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:medications/medications.dart';
import 'package:medications/src/i18n/strings.dart';
import 'package:medications/src/presentation/screens/schedule_format.dart';

import 'support.dart';

void main() {
  group('ids', () {
    test('new ids are local and prefixed', () {
      expect(MedicationId.uuid().isLocal, isTrue);
      expect(MedicationId.uuid().prefix, 'med');
      expect(DoseEventId.uuid().prefix, 'dose');
    });

    test('empty and fromString', () {
      // Through tear-offs, so the constructors run rather than fold to constants.
      expect([MedicationId.empty, DoseEventId.empty].map((make) => make().isEmpty), everyElement(isTrue));
      expect(MedicationId.fromString(null), isNull);
      expect(MedicationId.fromString('m1'), const MedicationId.value('m1'));
      expect(DoseEventId.fromString(null), isNull);
      expect(DoseEventId.fromString('d1'), const DoseEventId.value('d1'));
    });

    test('a store key round-trips with its provenance', () {
      final id = MedicationId.uuid();
      final back = MedicationId.fromJson(id.toJson());
      expect(back, id);
      expect(back.isLocal, isTrue);
      expect(back.prefix, 'med');
    });
  });

  group('ScheduleConfig', () {
    const config = ScheduleConfig(
      times: ['08:00'],
      days: [1],
      interval: 2,
      frequencyNote: 'note',
      durationKind: DurationKind.other,
      durationNote: 'until done',
    );

    test('round-trips every field through JSON with equal hash', () {
      final back = ScheduleConfig.fromJson(config.toJson());
      expect(back, config);
      expect(back.hashCode, config.hashCode);
    });

    test('copyWith replaces times and days and keeps the rest', () {
      final copy = config.copyWith(times: ['09:00'], days: [2]);
      expect(copy.times, ['09:00']);
      expect(copy.days, [2]);
      expect(copy.interval, 2);
      expect(copy.durationNote, 'until done');
      expect(config.copyWith(), config);
      expect(copy, isNot(config));
    });

    test('a daily config has no days, and an unknown duration reads as ongoing', () {
      final daily = ScheduleConfig.fromJson(const {
        'times': ['08:00'],
        'duration': 'nonsense',
      });
      expect(daily.days, isNull);
      expect(daily.durationKind, DurationKind.ongoing);
      expect(daily.hashCode, const ScheduleConfig(times: ['08:00']).hashCode);
    });
  });

  group('Medication', () {
    final med = testMed('m1');

    test('expires only once its end date has passed', () {
      expect(med.isExpired(), isFalse);
      expect(testMed('m2', end: DateTime(2999)).isExpired(), isFalse);
      expect(testMed('m3', end: DateTime(2001)).isExpired(), isTrue);
    });

    test('a correction must name the event it corrects', () {
      final at = DateTime(2026);
      expect(() => med.recordDose(testEvent('e', med, at, DoseOutcome.correction)), throwsArgumentError);
      med
        ..recordDose(testEvent('e', med, at, DoseOutcome.correction, parent: const DoseEventId.value('p')))
        ..recordDose(testEvent('e', med, at, DoseOutcome.taken));
    });

    test('copyWith keeps identity; equality is by id', () {
      final copy = med.copyWith(
        name: 'Placebex',
        doseAmount: '1',
        scheduleType: ScheduleType.once,
        scheduleConfig: const ScheduleConfig(times: ['10:00']),
        startDate: DateTime(2021),
        endDate: DateTime(2022),
        isControlled: true,
        notes: 'n',
        history: EntryHistory.none,
      );
      expect(copy, med);
      expect(copy.hashCode, med.hashCode);
      expect((copy.name, copy.doseAmount, copy.scheduleType), ('Placebex', '1', ScheduleType.once));
      expect(
        (copy.startDate, copy.endDate, copy.isControlled, copy.notes),
        (DateTime(2021), DateTime(2022), true, 'n'),
      );
      expect(med.copyWith().name, med.name);
    });
  });

  group('events serialize ids, names and times', () {
    final at = DateTime(2026, 1, 2, 8);
    final recorded = DateTime(2026, 1, 2, 8, 5);
    const event = DoseEventId.value('d1');
    const med = MedicationId.value('m1');
    final times = {'scheduledAt': at.toIso8601String(), 'recordedAt': recorded.toIso8601String()};
    final ids = {'doseEventId': 'd1', 'medicationId': 'm1'};

    test('dose outcomes', () {
      final cases = <(AppEvent, String, Map<String, dynamic>)>[
        (
          DoseTaken(doseEventId: event, medicationId: med, scheduledAt: at, recordedAt: recorded),
          'dose.taken',
          {...ids, ...times},
        ),
        (
          DoseSkipped(doseEventId: event, medicationId: med, scheduledAt: at, recordedAt: recorded),
          'dose.skipped',
          {...ids, ...times},
        ),
        (
          DoseMissed(doseEventId: event, medicationId: med, scheduledAt: at, recordedAt: recorded),
          'dose.missed',
          {...ids, ...times},
        ),
        (
          DoseSnoozed(
            doseEventId: event,
            medicationId: med,
            scheduledAt: at,
            recordedAt: recorded,
            snoozeUntil: DateTime(2026, 1, 2, 9),
          ),
          'dose.snoozed',
          {...ids, ...times, 'snoozeUntil': DateTime(2026, 1, 2, 9).toIso8601String()},
        ),
        (
          DoseCorrected(
            doseEventId: event,
            medicationId: med,
            parentEventId: const DoseEventId.value('p1'),
            newOutcome: DoseOutcome.taken,
            scheduledAt: at,
            recordedAt: recorded,
          ),
          'dose.corrected',
          {...ids, ...times, 'parentEventId': 'p1', 'newOutcome': 'taken'},
        ),
      ];
      for (final (e, name, json) in cases) {
        expect(e.eventName, name);
        expect(e.toJson(), json);
      }
    });

    test('medication added', () {
      final e = MedicationAdded(medicationId: med, userId: testUser, name: 'Testamol', occurredAt: at);
      expect(e.eventName, 'medication.added');
      expect(e.toJson(), {
        'medicationId': 'm1',
        'userId': 'u-test',
        'name': 'Testamol',
        'occurredAt': at.toIso8601String(),
      });
    });
  });

  group('formatSchedule', () {
    final m = medicationsMessagesOf('en-US');
    String format(ScheduleType type, {List<int>? days, int? interval}) =>
        formatSchedule(m, type, ScheduleConfig(times: const ['08:00', '20:00'], days: days, interval: interval));

    test('every schedule type', () {
      expect(format(ScheduleType.daily), m.scheduleDailyAt('08:00, 20:00'));
      expect(format(ScheduleType.weekly, days: [1, 7]), 'Mon, Sun · 08:00, 20:00');
      expect(format(ScheduleType.custom, days: [0, 8]), '?, ? · 08:00, 20:00');
      expect(format(ScheduleType.weekly), '${m.scheduleWeekly} · 08:00, 20:00');
      expect(format(ScheduleType.custom, days: []), '${m.scheduleCustom} · 08:00, 20:00');
      expect(format(ScheduleType.once), m.scheduleOnceAt('08:00, 20:00'));
      expect(format(ScheduleType.everyHours, interval: 8), m.scheduleEveryHours(8, '08:00, 20:00'));
      expect(format(ScheduleType.everyHours), m.scheduleEveryHours(1, '08:00, 20:00'));
      expect(format(ScheduleType.everyDays, interval: 3), m.scheduleEveryDays(3, '08:00, 20:00'));
      expect(format(ScheduleType.everyDays), m.scheduleEveryDays(1, '08:00, 20:00'));
    });
  });

  test('Arabic strings load on demand', () async {
    await medicationsStrings.loadFor(const Locale('ar'));
    expect(medicationsMessagesOf('ar_EG').add, isNot(medicationsMessagesOf('en').add));
  });
}
