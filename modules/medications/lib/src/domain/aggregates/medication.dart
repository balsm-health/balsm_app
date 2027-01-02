import 'package:collection/collection.dart';
import 'package:core/core.dart';
import 'package:flutter/foundation.dart' show immutable;

import '../entities/dose_event.dart';
import '../value_objects/ids.dart';

/// How a medication's schedule repeats.
///
/// - [daily]: every day, at each of [ScheduleConfig.times].
/// - [weekly] / [custom]: on [ScheduleConfig.days], at each of the times.
/// - [once]: a single dose, on the start date only.
/// - [everyHours]: every [ScheduleConfig.interval] hours, counted from the
///   first time on the start date (so 8h from 08:00 → 08:00, 16:00, 00:00).
/// - [everyDays]: every [ScheduleConfig.interval] days from the start date,
///   at each of the times.
enum ScheduleType { daily, weekly, custom, once, everyHours, everyDays }

/// How long a medication is taken. Only [period] ends on its own: it is stored
/// as [Medication.endDate]. The others are kept so the patient's own words
/// survive a round trip ("until the pack is finished").
enum DurationKind { ongoing, period, untilEmpty, other }

/// Schedule configuration for a [Medication].
///
/// [times] are local clock times in `HH:mm` 24-hour format (e.g. `08:00`).
/// [days] is only meaningful for [ScheduleType.weekly] / [ScheduleType.custom]
/// and uses ISO-8601 weekday numbering: 1 = Monday … 7 = Sunday.
@immutable
class ScheduleConfig {
  const ScheduleConfig({
    required this.times,
    this.days,
    this.interval,
    this.frequencyNote,
    this.durationKind = DurationKind.ongoing,
    this.durationNote,
  });

  /// Rows written before interval/duration existed decode as before: no
  /// interval, ongoing.
  factory ScheduleConfig.fromJson(Map<String, dynamic> json) => ScheduleConfig(
        times: (json['times'] as List).map((e) => e as String).toList(),
        days: (json['days'] as List?)?.map((e) => e as int).toList(),
        interval: json['interval'] as int?,
        frequencyNote: json['frequency_note'] as String?,
        durationKind: DurationKind.values.asNameMap()[json['duration']] ?? DurationKind.ongoing,
        durationNote: json['duration_note'] as String?,
      );

  /// Local times in `HH:mm` 24-hour format.
  final List<String> times;

  /// ISO-8601 weekdays (1=Mon..7=Sun). Null for daily schedules.
  final List<int>? days;

  /// Hours between doses for [ScheduleType.everyHours], days for
  /// [ScheduleType.everyDays]. Null otherwise.
  final int? interval;

  /// The patient's own description when the frequency is "other". Display
  /// only; the schedule itself is [times].
  final String? frequencyNote;

  final DurationKind durationKind;

  /// The patient's own description when [durationKind] is [DurationKind.other].
  final String? durationNote;

  ScheduleConfig copyWith({List<String>? times, List<int>? days}) => ScheduleConfig(
        times: times ?? this.times,
        days: days ?? this.days,
        interval: interval,
        frequencyNote: frequencyNote,
        durationKind: durationKind,
        durationNote: durationNote,
      );

  Map<String, dynamic> toJson() => {
        'times': times,
        if (days != null) 'days': days,
        if (interval != null) 'interval': interval,
        if (frequencyNote != null) 'frequency_note': frequencyNote,
        if (durationKind != DurationKind.ongoing) 'duration': durationKind.name,
        if (durationNote != null) 'duration_note': durationNote,
      };

  @override
  bool operator ==(Object other) =>
      other is ScheduleConfig &&
      const ListEquality<String>().equals(other.times, times) &&
      const ListEquality<int>().equals(other.days, days) &&
      other.interval == interval &&
      other.frequencyNote == frequencyNote &&
      other.durationKind == durationKind &&
      other.durationNote == durationNote;

  @override
  int get hashCode => Object.hash(
        Object.hashAll(times),
        switch (days) { final days? => Object.hashAll(days), _ => null },
        interval,
        frequencyNote,
        durationKind,
        durationNote,
      );
}

/// The answer to "The same medicine twice?" that stopped a medication.
@immutable
class Replaced {
  const Replaced({required this.by, this.endDate});

  /// The one that was kept instead.
  final MedicationId by;

  /// The end the medication had of its own, before it was stopped.
  final DateTime? endDate;
}

/// The patient stopped a medication themselves, not by keeping another one.
@immutable
class Stopped {
  const Stopped({required this.knowing, this.endDate});

  /// Those that were stopped because this one was kept, as far as the phone
  /// knew at that moment. One that is missing here was stopped on another
  /// phone, for a medication that no longer runs.
  final Set<MedicationId> knowing;

  /// The end the medication had of its own, before it was stopped.
  final DateTime? endDate;
}

/// Medication aggregate root.
///
/// PHI — lives on-device only. Dose history is APPEND-ONLY: [DoseEvent]s are
/// never mutated or deleted, only added.
@immutable
class Medication {
  const Medication({
    required this.id,
    required this.userId,
    required this.name,
    required this.scheduleType,
    required this.scheduleConfig,
    required this.startDate,
    this.doseAmount,
    this.endDate,
    this.isControlled = false,
    this.notes,
    this.history = EntryHistory.none,
    this.replaced,
    this.stopped,
  });

  final MedicationId id;
  final UserId userId;
  final String name;
  final String? doseAmount;
  final ScheduleType scheduleType;
  final ScheduleConfig scheduleConfig;
  final DateTime startDate;
  final DateTime? endDate;
  final bool isControlled;

  /// Free-text notes from the patient ("with food"). PHI, on-device only.
  final String? notes;

  /// Who other than the patient added, edited or shared this medication, and
  /// the patient's own edits since. Append-only; empty for the patient's own.
  final EntryHistory history;

  /// Set while it is stopped because another one was kept. Saving the plan
  /// anew ends that.
  final Replaced? replaced;

  /// Set while it is stopped because the patient stopped it. A plan that ended
  /// on its own day has none.
  final Stopped? stopped;

  /// The same medication with the end it had before it was stopped, in either
  /// way.
  Medication get asBeforeStopped => switch ((replaced, stopped)) {
        (Replaced(:final endDate), _) || (_, Stopped(:final endDate)) => Medication(
            id: id,
            userId: userId,
            name: name,
            doseAmount: doseAmount,
            scheduleType: scheduleType,
            scheduleConfig: scheduleConfig,
            startDate: startDate,
            endDate: endDate,
            isControlled: isControlled,
            notes: notes,
            history: history,
            replaced: replaced,
            stopped: stopped,
          ),
        _ => this,
      };

  /// True when an end date is set and has passed (medication no longer active).
  bool isExpired() => endDate != null && DateTime.now().isAfter(endDate!);

  /// Whether [other] says the same of the medication: every field a form can
  /// change, and not who changed it.
  bool saysTheSameAs(Medication other) =>
      other.name == name &&
      other.doseAmount == doseAmount &&
      other.scheduleType == scheduleType &&
      other.scheduleConfig == scheduleConfig &&
      other.startDate == startDate &&
      other.endDate == endDate &&
      other.isControlled == isControlled &&
      other.notes == notes;

  /// Validates the invariants of a dose event before it is appended to history.
  ///
  /// A [DoseOutcome.correction] event must reference the original event it
  /// corrects via [DoseEvent.parentEventId].
  void recordDose(DoseEvent e) {
    if (e.outcome == DoseOutcome.correction && e.parentEventId == null) {
      throw ArgumentError('correction needs parent');
    }
  }

  Medication copyWith({
    String? name,
    String? doseAmount,
    ScheduleType? scheduleType,
    ScheduleConfig? scheduleConfig,
    DateTime? startDate,
    DateTime? endDate,
    bool? isControlled,
    String? notes,
    EntryHistory? history,
  }) =>
      Medication(
        id: id,
        userId: userId,
        name: name ?? this.name,
        doseAmount: doseAmount ?? this.doseAmount,
        scheduleType: scheduleType ?? this.scheduleType,
        scheduleConfig: scheduleConfig ?? this.scheduleConfig,
        startDate: startDate ?? this.startDate,
        endDate: endDate ?? this.endDate,
        isControlled: isControlled ?? this.isControlled,
        notes: notes ?? this.notes,
        history: history ?? this.history,
        replaced: replaced,
        stopped: stopped,
      );

  @override
  bool operator ==(Object other) => other is Medication && other.id == id;

  @override
  int get hashCode => id.hashCode;
}
