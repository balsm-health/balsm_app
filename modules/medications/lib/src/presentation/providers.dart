import 'package:core/core.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show FutureProviderFamily;

import '../domain/aggregates/medication.dart';
import '../domain/entities/dose_event.dart';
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

/// A scheduled dose for "today" plus its recorded outcome (if any).
class TodayDose {
  const TodayDose({
    required this.medication,
    required this.scheduledAt,
    this.event,
  });

  final Medication medication;
  final DateTime scheduledAt;

  /// The latest recorded event for this scheduled slot, or null if pending.
  final DoseEvent? event;

  /// Stable id used for highlight/scroll: medicationId@ISO8601(scheduledAt).
  String get slotId => '${medication.id}@${scheduledAt.toIso8601String()}';

  bool get isPending => event == null;
}

/// Today's scheduled doses (across all active medications), sorted by time,
/// joined with the latest recorded outcome per slot.
final todayDosesProvider = FutureProvider<List<TodayDose>>((ref) async {
  final profileId = ref.watch(currentProfileIdProvider);
  if (profileId == null) return const <TodayDose>[];
  final dao = ref.watch(medicationsDataSourceProvider);
  final meds = await dao.findAll(scope: profileId);

  final now = DateTime.now();
  final dayStart = DateTime(now.year, now.month, now.day);
  final dayEnd = dayStart.add(const Duration(days: 1));

  final doses = <TodayDose>[];
  // Sequential, in list order: one read per medication.
  await Future.forEach(meds.where((med) => !med.isExpired()), (med) async {
    final events = await dao.getDoseEvents(med.id, from: dayStart, to: dayEnd);
    // Latest event per scheduledAt wins (corrections supersede originals).
    // Ordering by recordedAt and letting the later entry overwrite expresses
    // that directly; on an exact recordedAt tie the later-listed row wins.
    final inOrder = [...events]..sort((a, b) => a.recordedAt.compareTo(b.recordedAt));
    final latestBySlot = Map.fromEntries(inOrder.map((e) => MapEntry(e.scheduledAt.toIso8601String(), e)));

    doses.addAll(
      dosesOn(med, dayStart).map(
        (at) => TodayDose(
          medication: med,
          scheduledAt: at,
          event: latestBySlot[at.toIso8601String()],
        ),
      ),
    );
  });

  doses.sort((a, b) => a.scheduledAt.compareTo(b.scheduledAt));
  return doses;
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
  final todayStart = DateTime(now.year, now.month, now.day);
  final rangeStart = todayStart.subtract(const Duration(days: 6));
  final rangeEnd = todayStart.add(const Duration(days: 1));

  var scheduled = 0;
  var taken = 0;
  await Future.forEach(meds, (med) async {
    final events = await dao.getDoseEvents(med.id, from: rangeStart, to: rangeEnd);
    final latestBySlot = events.fold(<String, DoseEvent>{}, (latest, e) {
      final key = e.scheduledAt.toIso8601String();
      final existing = latest[key];
      if (existing == null || e.recordedAt.isAfter(existing.recordedAt)) {
        latest[key] = e;
      }
      return latest;
    });
    final slots = Iterable<int>.generate(7)
        .map((i) => DateTime(rangeStart.year, rangeStart.month, rangeStart.day + i))
        .expand((dayStart) => dosesOn(med, dayStart))
        .toList();
    scheduled += slots.length;
    taken += slots.where((at) => latestBySlot[at.toIso8601String()]?.outcome == DoseOutcome.taken).length;
  });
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
