import '../value_objects/ids.dart';

/// Outcome recorded for a single scheduled dose.
///
/// [correction] amends a previously recorded outcome and must reference the
/// original event via [DoseEvent.parentEventId] (history stays append-only).
enum DoseOutcome { taken, skipped, snoozed, missed, correction }

/// A single immutable record in a medication's APPEND-ONLY dose history.
///
/// Dose events are never updated or deleted. To change an outcome, append a new
/// event that names the one it answers in [parentEventId]; to undo one, a
/// [DoseOutcome.correction]. `DoseLog` reads them together.
class DoseEvent {
  const DoseEvent({
    required this.id,
    required this.medicationId,
    required this.scheduledAt,
    required this.recordedAt,
    required this.outcome,
    this.parentEventId,
    this.snoozeUntil,
    this.loggedName,
    this.loggedDose,
  });

  final DoseEventId id;
  final MedicationId medicationId;

  /// When this dose was scheduled to be taken.
  final DateTime scheduledAt;

  /// When the outcome was recorded by the user / system.
  final DateTime recordedAt;

  final DoseOutcome outcome;

  /// The entry the patient saw when they made this one, which this one
  /// answers. Always there for a [DoseOutcome.correction].
  final DoseEventId? parentEventId;

  /// For [DoseOutcome.snoozed], when the reminder should fire again.
  final DateTime? snoozeUntil;

  /// The medicine's name and amount when this was logged. The plan may change
  /// afterwards, or have changed on another phone; what was taken does not.
  /// Null in entries from before they were kept.
  final String? loggedName;
  final String? loggedDose;
}
