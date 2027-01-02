import 'package:core/core.dart';

import '../../domain/aggregates/medication.dart';
import '../../domain/entities/dose_event.dart';
import '../../domain/value_objects/ids.dart';

/// Persistence port for medications + their APPEND-ONLY dose history.
///
/// Pure contract — core's [ProfileDataSource] scope semantics (partitioned by
/// the person the medication belongs to; null scope = the active profile)
/// plus the dose-event operations. No storage technology leaks here: the
/// drift-backed implementation lives in `infrastructure/drift/` and is bound
/// via `medicationsDataSourceProvider`.
///
/// Contract deviations carried by every implementation, both deliberate:
/// - `delete`/`clear`/`clearAll` RETIRE (end-date) rather than erase: the
///   append-only dose history (FR-019) must outlive the medication row.
///   Physical PHI wipe is a database-level operation owned by the deletion
///   flow, not a row-level contract op.
///
/// `delete` stores with the medication which others it knew to be stopped
/// because this one was kept. Deleting it again only brings that up to date.
/// `put` keeps why a medication was stopped as long as its end stays the same.
///
/// Medications that two phones each kept instead of the other are read with
/// one of them running (`SameMedicine`).
abstract class MedicationsDataSource extends ProfileDataSource<MedicationId, Medication>
    implements WatchableScopedDataSource<MedicationId, Medication, HealthProfileId> {
  /// Stops [of] because [kept] was kept instead, and has [kept] run when it
  /// was stopped that way itself. All of it or nothing.
  Future<void> keepInstead(MedicationId kept, {required List<MedicationId> of, HealthProfileId? scope});

  /// Has those of [keys] run on that were stopped, by the patient or because
  /// another one was kept, with the end they had before.
  Future<void> resume(List<MedicationId> keys, {HealthProfileId? scope});

  /// Appends a dose event. Never updates or deletes existing rows.
  Future<void> insertDoseEvent(DoseEvent e);

  /// Dose events for a medication, optionally bounded by [from]/[to]
  /// (inclusive of [from], exclusive of [to]) on the scheduled time.
  Future<List<DoseEvent>> getDoseEvents(
    MedicationId medicationId, {
    DateTime? from,
    DateTime? to,
  });

  /// Dose events recorded with the `missed` outcome scheduled before [cutoff].
  Future<List<DoseEvent>> getMissedEvents(DateTime cutoff);
}
