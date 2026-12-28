import 'dart:convert';

import 'package:collection/collection.dart';
import 'package:medications/medications.dart' show DurationKind, Medication, ScheduleConfig, ScheduleType;

import '../../app_state.dart';
import 'own_sync_words.dart';

/// [medicine]'s plan and note the way sync stores them.
Map<String, Object?> planOfMedicine(Medication medicine) => {
      'name': medicine.name,
      'dose_amount': medicine.doseAmount,
      'schedule_type': medicine.scheduleType.name,
      'schedule_config': jsonEncode(medicine.scheduleConfig.toJson()),
      'start_date': medicine.startDate.toIso8601String(),
      'end_date': medicine.endDate?.toIso8601String(),
      'is_controlled': medicine.isControlled ? 1 : 0,
      'notes': medicine.notes,
    };

/// A medicine's plan as sync stores it, in full and in the same order for
/// every version, so that two of them can be compared line by line. PHI: for
/// the screen only.
extension OwnSyncPlanWords on PatientAppState {
  /// "Inventol · 5 mg", "Every day at 08:00, 20:00", "First day: May 3, 2026",
  /// "No end date". [weekdays] are the full names, Sunday first.
  List<String> planWords(Map<String, Object?> value, {required List<String> weekdays, DateTime? now}) {
    final t = strings.own_sync;
    bool has(String column) => value.containsKey(column);
    final name = [
      if (value['name'] case final String name) name,
      if (has('dose_amount'))
        switch (value['dose_amount']) {
          final String dose when dose.trim().isNotEmpty => isolate(dose),
          _ => t.md_no_dose
        },
    ].join(' · ');
    final config = _configOf(value['schedule_config']);
    return [
      if (name.isNotEmpty) name,
      if (_timesOf(value, config, weekdays) case final times?) times,
      if (config?.frequencyNote case final note?) '«$note»',
      if (_dayOf(value['start_date']) case final day?) t.md_first(syncDay(day)),
      if (has('end_date')) _endOf(value['end_date'], config, now ?? DateTime.now()),
      if (config?.durationNote case final note?) '«$note»',
      if (value['is_controlled'] == 1) strings.meds.controlled,
      if (value['notes'] case final String note when note.trim().isNotEmpty) t.md_note(note.trim()),
    ];
  }

  /// What [plans] do not agree on: "amount, times".
  String planDifferences(Iterable<Map<String, Object?>> plans) {
    final t = strings.own_sync;
    bool differs(String column) => plans.map((p) => p[column]).toSet().length > 1;
    final fields = [
      if (differs('name')) t.rv_plan_name,
      if (differs('dose_amount')) t.rv_plan_dose,
      if (differs('schedule_type') || differs('schedule_config')) t.rv_plan_times,
      if (differs('start_date') || differs('end_date')) t.rv_plan_dates,
      if (differs('is_controlled')) t.rv_plan_controlled,
      if (differs('notes')) t.rv_plan_note,
    ];
    return fields.isEmpty ? t.rv_plan_nothing : fields.join(t.comma);
  }

  String? _timesOf(Map<String, Object?> value, ScheduleConfig? config, List<String> weekdays) {
    final t = strings.own_sync;
    final type = ScheduleType.values.asNameMap()[value['schedule_type']];
    // Written by a version this one does not know: as it is, never a guess.
    if (type == null || config == null) {
      final raw = [value['schedule_type'], value['schedule_config']].nonNulls.join(' · ');
      return raw.isEmpty ? null : raw;
    }
    final times = config.times.sorted((a, b) => a.compareTo(b)).map(isolate).join(t.comma);
    return switch (type) {
      ScheduleType.daily => t.md_daily(times),
      ScheduleType.weekly || ScheduleType.custom => t.md_days(
          (config.days ?? const []).sorted((a, b) => a.compareTo(b)).map((d) => weekdays[d % 7]).join(t.comma),
          times,
        ),
      ScheduleType.once => t.md_once(times),
      ScheduleType.everyHours => t.md_hours(config.interval ?? 1, times),
      ScheduleType.everyDays => t.md_every(config.interval ?? 1, times),
    };
  }

  /// The end is the first moment without a dose: the last day is before it.
  String _endOf(Object? stored, ScheduleConfig? config, DateTime now) {
    final t = strings.own_sync;
    final end = _dayOf(stored);
    if (end == null) return config?.durationKind == DurationKind.untilEmpty ? strings.meds.dur_until_empty : t.md_open;
    final last = syncDay(end.subtract(const Duration(microseconds: 1)));
    return end.isAfter(now) ? t.md_last(last) : t.md_stopped(last);
  }

  static DateTime? _dayOf(Object? stored) => stored is String ? DateTime.tryParse(stored) : null;

  static ScheduleConfig? _configOf(Object? stored) {
    try {
      return ScheduleConfig.fromJson((jsonDecode(stored! as String) as Map).cast());
    } on Object {
      return null;
    }
  }
}
