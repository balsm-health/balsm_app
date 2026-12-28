import 'package:collection/collection.dart';
import 'package:core/core.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../domain/aggregates/medication.dart';
import '../../domain/entities/dose_event.dart';
import '../../domain/events/dose_corrected.dart';
import '../../domain/events/dose_skipped.dart';
import '../../domain/events/dose_snoozed.dart';
import '../../domain/events/dose_taken.dart';
import '../../domain/value_objects/ids.dart';
import '../../infrastructure/drift/drift_medications_data_source.dart';
import '../ports/medications_data_source.dart';

/// Records a dose outcome by appending a new (immutable) dose event and
/// dispatching the matching domain event.
///
/// History is APPEND-ONLY — a change of mind is a new event naming the ones it
/// answers, never an update of the original.
class RecordDoseOutcomeUseCase {
  RecordDoseOutcomeUseCase({required this.dao, required this.bus});

  final MedicationsDataSource dao;
  final EventBus bus;

  /// [medication] as the patient saw it: the entry keeps its name and amount.
  /// [seen]: the entries for this dose that were on the screen, which this one
  /// answers. What the patient did not see stays beside it. One of them that
  /// says the same stays as it is, with its time: only the others are undone.
  Future<DoseEvent> call({
    required Medication medication,
    required DateTime scheduledAt,
    required DoseOutcome outcome,
    DateTime? snoozeUntil,
    DoseEventId? parentEventId,
    List<DoseEvent> seen = const [],
  }) async {
    final same = outcome == DoseOutcome.snoozed ? null : seen.firstWhereOrNull((e) => e.outcome == outcome);
    if (same != null) {
      await undo(medication, seen.where((e) => e.outcome != outcome));
      return same;
    }
    final event = await _append(
      medication: medication,
      scheduledAt: scheduledAt,
      outcome: outcome,
      snoozeUntil: snoozeUntil,
      parentEventId: parentEventId ?? seen.firstOrNull?.id,
    );
    await undo(medication, seen.skip(1));
    return event;
  }

  /// Two phones logged one dose: the first of [entries] stays, with the time
  /// the medicine was taken at.
  Future<void> wasOneDose(Medication medication, Iterable<DoseEvent> entries) =>
      undo(medication, entries.sorted((a, b) => a.recordedAt.compareTo(b.recordedAt)).skip(1));

  /// Takes back [entries]: the dose is as if they were never logged. They stay
  /// in the history.
  Future<void> undo(Medication medication, Iterable<DoseEvent> entries) async {
    for (final e in entries) {
      await _append(
        medication: medication,
        scheduledAt: e.scheduledAt,
        outcome: DoseOutcome.correction,
        parentEventId: e.id,
      );
    }
  }

  Future<DoseEvent> _append({
    required Medication medication,
    required DateTime scheduledAt,
    required DoseOutcome outcome,
    DateTime? snoozeUntil,
    DoseEventId? parentEventId,
  }) async {
    if (outcome == DoseOutcome.correction && parentEventId == null) {
      throw ArgumentError('correction needs parent');
    }
    if (outcome == DoseOutcome.snoozed && snoozeUntil == null) {
      throw ArgumentError('snoozed needs snoozeUntil');
    }

    final now = DateTime.now();
    final event = DoseEvent(
      id: DoseEventId.uuid(),
      medicationId: medication.id,
      scheduledAt: scheduledAt,
      recordedAt: now,
      outcome: outcome,
      parentEventId: parentEventId,
      snoozeUntil: snoozeUntil,
      loggedName: medication.name,
      loggedDose: medication.doseAmount,
    );

    // Built before the insert so a refused outcome throws first: the history is append-only.
    final published = _eventFor(event);
    await dao.insertDoseEvent(event);
    bus.publish(published);
    return event;
  }

  AppEvent _eventFor(DoseEvent e) {
    switch (e.outcome) {
      case DoseOutcome.taken:
        return DoseTaken(
          doseEventId: e.id,
          medicationId: e.medicationId,
          scheduledAt: e.scheduledAt,
          recordedAt: e.recordedAt,
        );
      case DoseOutcome.skipped:
        return DoseSkipped(
          doseEventId: e.id,
          medicationId: e.medicationId,
          scheduledAt: e.scheduledAt,
          recordedAt: e.recordedAt,
        );
      case DoseOutcome.snoozed:
        return DoseSnoozed(
          doseEventId: e.id,
          medicationId: e.medicationId,
          scheduledAt: e.scheduledAt,
          recordedAt: e.recordedAt,
          snoozeUntil: e.snoozeUntil!,
        );
      case DoseOutcome.correction:
        return DoseCorrected(
          doseEventId: e.id,
          medicationId: e.medicationId,
          parentEventId: e.parentEventId!,
          newOutcome: e.outcome,
          scheduledAt: e.scheduledAt,
          recordedAt: e.recordedAt,
        );
      case DoseOutcome.missed:
        // Missed outcomes are produced by the detector, not user actions.
        throw ArgumentError(
          'missed outcomes are recorded by MissedDoseDetector',
        );
    }
  }
}

final recordDoseOutcomeUseCaseProvider = Provider<RecordDoseOutcomeUseCase>((ref) {
  return RecordDoseOutcomeUseCase(
    dao: ref.watch(medicationsDataSourceProvider),
    bus: ref.watch(eventBusProvider),
  );
});
