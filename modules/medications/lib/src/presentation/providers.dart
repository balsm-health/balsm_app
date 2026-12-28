import 'package:collection/collection.dart';
import 'package:core/core.dart';
import 'package:core/own_sync.dart' show kOwnCloudSyncFlag;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show FutureProviderFamily;
import 'package:material_ui/material_ui.dart' show DateUtils;

import '../application/ports/medications_data_source.dart';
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

/// Whether doses are shown and asked about by the rules for phones that log
/// the same medicine: what was logged outside the plan is listed, and a logged
/// dose can be changed. They come with own-cloud sync, and not without it,
/// until the clinical review approved them (docs/feature-flags.md). Whether a
/// dose was taken does not depend on it: [DoseLog] reads what is stored.
final syncedDoseRulesProvider = Provider<bool>((ref) {
  final flags = ref.watch(featureFlagsProvider)..addListener(ref.invalidateSelf);
  ref.onDispose(() => flags.removeListener(ref.invalidateSelf));
  return flags.isOn(kOwnCloudSyncFlag);
});

/// A dose that was logged as taken, as it was logged.
class TakenDose {
  TakenDose({required this.medication, required this.entry, DoseLog? log}) : log = log ?? DoseLog([entry]);

  /// The medicine as it is now; it may have been stopped or renamed since.
  final Medication medication;
  final DoseEvent entry;

  /// All that was logged for the dose; [entry] is what counts.
  final DoseLog log;

  String get name => entry.loggedName ?? medication.name;
  String? get doseAmount => _loggedAmount(entry, medication);

  /// When it was logged; for a check-in of another day, the time it is for.
  DateTime get at {
    final slot = entry.scheduledAt;
    final isThatDay = DateUtils.isSameDay(entry.recordedAt, slot);
    return isThatDay ? entry.recordedAt : slot;
  }

  /// Whether it is of a medicine called as [other] is, now or when it was
  /// logged: the same one may have been typed in on two phones.
  bool isNamedLike(Medication other) => {medication.name, name}.map(_plainName).contains(_plainName(other.name));
}

/// The amount [entry] was logged with; [medication]'s for one from before that
/// was kept.
String? _loggedAmount(DoseEvent entry, Medication medication) =>
    entry.loggedName == null ? entry.loggedDose ?? medication.doseAmount : entry.loggedDose;

String _plainName(String name) => name.trim().toLowerCase().replaceAll(RegExp(r'\s+'), ' ');

/// Those of [medications] that others have the name of, by that name.
Iterable<List<Medication>> sameNamed(Iterable<Medication> medications) =>
    medications.groupListsBy((m) => _plainName(m.name)).values.where((m) => m.length > 1);

/// A dose for "today" and what was logged for it.
class TodayDose {
  TodayDose({
    required this.medication,
    required this.scheduledAt,
    Iterable<DoseEvent> entries = const [],
    this.isInPlan = true,
    this.isShownAsLogged = true,
    this.logged = const [],
    this.alike = const [],
  }) : log = DoseLog(entries);

  final Medication medication;
  final DateTime scheduledAt;

  /// All the entries for this dose, read together.
  final DoseLog log;

  /// Whether the medicine is due at this time today. Otherwise it was logged
  /// at a time that is not one of its times: in a check-in, or for a plan that
  /// was changed since. It is listed so that nobody takes it again.
  final bool isInPlan;

  /// Whether a logged dose keeps the name and the amount of its day.
  final bool isShownAsLogged;

  /// Doses of this medicine taken today outside its times, which may be this
  /// one, for the patient to see before they log it.
  final List<TakenDose> logged;

  /// Doses taken today of other medicines with the same name.
  final List<TakenDose> alike;

  /// The entry that counts for this dose, or null if pending.
  DoseEvent? get event => log.entry;

  /// The name it was logged with, else the medicine's.
  String get name => (isShownAsLogged ? event?.loggedName : null) ?? medication.name;

  /// What was taken where the entry says so, else the amount in the plan.
  String? get doseAmount => switch (event) {
        final entry? when isShownAsLogged => _loggedAmount(entry, medication),
        _ => medication.doseAmount,
      };

  /// Stable id used for highlight/scroll: medicationId@ISO8601(scheduledAt).
  String get slotId => '${medication.id}@${scheduledAt.toIso8601String()}';

  bool get isPending => event == null;

  /// Whether the medicine may have been taken for this dose already.
  bool get isMaybeTaken => isPending && (logged.isNotEmpty || alike.isNotEmpty);
}

/// The entries of each dose, by the time it is scheduled at.
Map<DateTime, List<DoseEvent>> _bySlot(Iterable<DoseEvent> events) => events.groupListsBy((e) => e.scheduledAt);

/// What was logged for the calendar day of [day], for each of [meds].
Future<List<({Medication medication, Map<DateTime, List<DoseEvent>> slots})>> _entriesOf(
  MedicationsDataSource dao,
  List<Medication> meds,
  DateTime day,
) =>
    Future.wait(
      meds.map(
        (m) async => (
          medication: m,
          slots: _bySlot(
            await dao.getDoseEvents(
              m.id,
              from: DateTime(day.year, day.month, day.day),
              // Calendar arithmetic, not Durations: a DST day is not 24 hours long.
              to: DateTime(day.year, day.month, day.day + 1),
            ),
          ),
        ),
      ),
    );

Iterable<TakenDose> _takenOf(Medication medication, Map<DateTime, List<DoseEvent>> slots) => slots.values
    .map(DoseLog.new)
    .where((log) => log.outcome == DoseOutcome.taken)
    .map((log) => TakenDose(medication: medication, entry: log.entry!, log: log));

/// Every dose of the active profile that was taken on a calendar day, those of
/// stopped medicines too, in the order they were logged.
// ignore: specify_nonobvious_property_types, the family's type is not exported
final takenDosesProvider = FutureProvider.autoDispose.family<List<TakenDose>, DateTime>((ref, day) async {
  final profileId = ref.watch(currentProfileIdProvider);
  if (profileId == null) return const <TakenDose>[];
  final dao = ref.watch(medicationsDataSourceProvider);
  final entries = await _entriesOf(dao, await dao.findAll(scope: profileId), day);
  return entries.expand((e) => _takenOf(e.medication, e.slots)).sortedBy((d) => d.at);
});

/// Today's doses across all active medications, sorted by time: those that
/// are due, and those that were logged at another time.
final todayDosesProvider = FutureProvider<List<TodayDose>>((ref) async {
  final profileId = ref.watch(currentProfileIdProvider);
  if (profileId == null) return const <TodayDose>[];
  final dao = ref.watch(medicationsDataSourceProvider);
  final isSynced = ref.watch(syncedDoseRulesProvider);
  final now = DateTime.now();
  final dayStart = DateTime(now.year, now.month, now.day);
  final entries = await _entriesOf(dao, await dao.findAll(scope: profileId), dayStart);
  final active = entries.where((e) => !e.medication.isExpired());

  if (!isSynced) {
    return active
        .expand(
          (e) => dosesOn(e.medication, dayStart).map(
            (at) => TodayDose(
              medication: e.medication,
              scheduledAt: at,
              entries: e.slots[at] ?? const [],
              isShownAsLogged: false,
            ),
          ),
        )
        .sortedBy((d) => d.scheduledAt);
  }

  final taken = entries.expand((e) => _takenOf(e.medication, e.slots)).sortedBy((d) => d.at);
  return active.expand((e) {
    final med = e.medication;
    final due = dosesOn(med, dayStart).toSet();
    final own = taken.where((d) => d.medication.id == med.id && !due.contains(d.entry.scheduledAt)).toList();
    final alike = taken.where((d) => d.medication.id != med.id && d.isNamedLike(med)).toList();
    return [
      ...due.map(
        (at) => TodayDose(
          medication: med,
          scheduledAt: at,
          entries: e.slots[at] ?? const [],
          logged: own,
          alike: alike,
        ),
      ),
      ...e.slots.entries
          .where((slot) => !due.contains(slot.key))
          .map((slot) => TodayDose(medication: med, scheduledAt: slot.key, entries: slot.value, isInPlan: false))
          .where((d) => !d.isPending),
    ];
  }).sortedBy((d) => d.scheduledAt);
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
