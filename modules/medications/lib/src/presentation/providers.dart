import 'package:collection/collection.dart';
import 'package:core/core.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show FutureProviderFamily;

import '../domain/aggregates/medication.dart';
import '../domain/entities/dose_event.dart';
import '../domain/services/dose_log.dart';
import '../domain/services/dose_schedule.dart';
import '../domain/value_objects/ids.dart';
import '../infrastructure/drift/drift_medications_data_source.dart';

/// Reactive list of the active profile's medications. Uses core's
/// [currentProfileIdProvider] (self profile, ensured at session start).
final medicationListProvider = StreamProvider<List<Medication>>((ref) {
  final profileId = ref.watch(currentProfileIdProvider);
  if (profileId == null) return Stream.value(const <Medication>[]);
  return ref.watch(medicationsDataSourceProvider).watchAll(scope: profileId);
});

/// A dose for "today" and what was logged for it.
class TodayDose {
  TodayDose({
    required this.medication,
    required this.scheduledAt,
    Iterable<DoseEvent> entries = const [],
    this.isInPlan = true,
    this.logged = const [],
  }) : log = DoseLog(entries);

  final Medication medication;
  final DateTime scheduledAt;

  /// All the entries for this dose, read together.
  final DoseLog log;

  /// Whether the medicine is due at this time today. Otherwise it was logged
  /// at a time that is not one of its times: in a check-in, or for a plan that
  /// was changed since. It is listed so that nobody takes it again.
  final bool isInPlan;

  /// When this medicine was taken today outside its times, for the patient to
  /// see before they log this dose.
  final List<DateTime> logged;

  /// The entry that counts for this dose, or null if pending.
  DoseEvent? get event => log.entry;

  /// What was taken where the entry says so, else the amount in the plan.
  String? get doseAmount => event?.loggedDose ?? medication.doseAmount;

  /// Stable id used for highlight/scroll: medicationId@ISO8601(scheduledAt).
  String get slotId => '${medication.id}@${scheduledAt.toIso8601String()}';

  bool get isPending => event == null;
}

/// The entries of each dose, by the time it is scheduled at.
Map<DateTime, List<DoseEvent>> _bySlot(Iterable<DoseEvent> events) => events.groupListsBy((e) => e.scheduledAt);

/// Today's doses across all active medications, sorted by time: those that
/// are due, and those that were logged at another time.
final todayDosesProvider = FutureProvider<List<TodayDose>>((ref) async {
  final profileId = ref.watch(currentProfileIdProvider);
  if (profileId == null) return const <TodayDose>[];
  final dao = ref.watch(medicationsDataSourceProvider);
  final meds = await dao.findAll(scope: profileId);

  final now = DateTime.now();
  final dayStart = DateTime(now.year, now.month, now.day);
  // Calendar arithmetic, not Durations: a DST day is not 24 hours long.
  final dayEnd = DateTime(now.year, now.month, now.day + 1);

  final doses = await Future.wait(
    meds.where((med) => !med.isExpired()).map((med) async {
      final entries = _bySlot(await dao.getDoseEvents(med.id, from: dayStart, to: dayEnd));
      final due = dosesOn(med, dayStart).toSet();
      final others = entries.entries
          .where((e) => !due.contains(e.key))
          .map((e) => TodayDose(medication: med, scheduledAt: e.key, entries: e.value, isInPlan: false))
          .where((d) => !d.isPending)
          .toList();
      final taken = others.where((d) => d.log.outcome == DoseOutcome.taken).map((d) => d.scheduledAt).sorted();
      return [
        ...due.map(
          (at) => TodayDose(medication: med, scheduledAt: at, entries: entries[at] ?? const [], logged: taken),
        ),
        ...others,
      ];
    }),
  );
  return doses.flattened.sortedBy((d) => d.scheduledAt);
});

/// Taken ÷ scheduled over the last 7 calendar days, including today.
class WeekAdherence {
  const WeekAdherence({required this.scheduled, required this.taken});
  final int scheduled;
  final int taken;
  double get ratio => scheduled == 0 ? 0.0 : taken / scheduled;
  int get percent => (ratio * 100).round();
}

final weekAdherenceProvider = FutureProvider<WeekAdherence>((ref) async {
  final profileId = ref.watch(currentProfileIdProvider);
  if (profileId == null) return const WeekAdherence(scheduled: 0, taken: 0);
  final dao = ref.watch(medicationsDataSourceProvider);
  final meds = await dao.findAll(scope: profileId);

  final now = DateTime.now();
  final rangeStart = DateTime(now.year, now.month, now.day - 6);
  final rangeEnd = DateTime(now.year, now.month, now.day + 1);

  var scheduled = 0;
  var taken = 0;
  for (final med in meds) {
    final events = await dao.getDoseEvents(med.id, from: rangeStart, to: rangeEnd);
    final entries = _bySlot(events);
    final slots = Iterable<int>.generate(7)
        .map((i) => DateTime(rangeStart.year, rangeStart.month, rangeStart.day + i))
        .expand((dayStart) => dosesOn(med, dayStart))
        .toList();
    scheduled += slots.length;
    taken += slots.where((at) => DoseLog(entries[at] ?? const []).outcome == DoseOutcome.taken).length;
  }
  return WeekAdherence(scheduled: scheduled, taken: taken);
});

/// Dose history for a single medication (most recent first).
///
/// autoDispose: this is the only PHI cache keyed by something other than the
/// active profile, so nothing recomputes it when the profile changes. Held
/// past the screen it feeds it would both retain dose events in memory after
/// sign-out and re-serve a stale list on the next visit.
final FutureProviderFamily<List<DoseEvent>, MedicationId> doseHistoryProvider =
    FutureProvider.autoDispose.family<List<DoseEvent>, MedicationId>((ref, medicationId) {
  return ref.watch(medicationsDataSourceProvider).getDoseEvents(medicationId);
});
