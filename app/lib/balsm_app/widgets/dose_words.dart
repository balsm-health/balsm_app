import 'package:core/own_sync.dart' show SyncReview;
import 'package:medications/medications.dart';

import '../app_state.dart';

/// What was logged for a dose, in words, where doses are shown and logged.
extension DoseWords on PatientAppState {
  String doseWord(DoseOutcome outcome) => switch (outcome) {
        DoseOutcome.taken => strings.meds.taken,
        DoseOutcome.skipped => strings.meds.dose_skipped,
        DoseOutcome.snoozed => strings.meds.dose_snoozed,
        DoseOutcome.missed || DoseOutcome.correction => strings.meds.dose_missed,
      };

  String doseTimes(Iterable<DateTime> times) => times.map(doseTime).map(isolate).join(strings.own_sync.comma);

  /// What one word for a dose would hide: that the phones do not agree, that
  /// it was logged twice, doses taken outside the medicine's times or of
  /// another one with its name, and that it is called otherwise now. [isLate]:
  /// the word is about those doses already.
  List<String> doseNotes(TodayDose dose, {bool isLate = false}) {
    final m = strings.meds;
    return [
      if (dose.log.isDisputed)
        differsNote(dose.log)
      else if (dose.log.isTakenTwice)
        m.dose_twice(doseTimes(dose.log.standing.map((e) => e.recordedAt))),
      if (!dose.isInPlan) m.dose_off_plan,
      if (dose.name != dose.medication.name) m.dose_now_called(dose.medication.name),
      ...takenNotes(dose, isLate: isLate),
    ];
  }

  /// "Recorded differently: Taken 08:02, Skipped 08:05".
  String differsNote(DoseLog log) => strings.meds.dose_differs(
        log.standing
            .map((e) => '${doseWord(e.outcome)} ${isolate(doseTime(e.recordedAt))}')
            .join(strings.own_sync.comma),
      );

  /// "Also logged as taken today: 10:17", on a dose that is not taken.
  List<String> takenNotes(TodayDose dose, {bool isLate = false}) => [
        if (dose.log.outcome != DoseOutcome.taken) ...[
          if (dose.logged.isNotEmpty && !isLate) strings.meds.dose_also(doseTimes(dose.logged.map((d) => d.at))),
          ...dose.alike.map(alikeNote),
        ],
      ];

  /// "Inventol 10 mg was logged as taken today: 08:02".
  String alikeNote(TakenDose dose) => strings.meds.dose_same(
        [dose.name, if (dose.doseAmount case final amount? when amount.isNotEmpty) isolate(amount)].join(' '),
        isolate(doseTime(dose.at)),
      );

  /// What sync asks about a medicine, where its doses are logged.
  String askedThere(SyncReview asked) =>
      asked.deletedAt == null ? strings.own_sync.md_asked_there : strings.own_sync.md_deleted_there;
}
