import 'package:core/core.dart';
import 'package:flutter/foundation.dart' show immutable;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show ProviderFamily;

import '../../domain/aggregates/medication.dart';
import '../../infrastructure/drift/drift_medications_data_source.dart';
import '../ports/medications_data_source.dart';

/// Saves the edit form of a medication.
///
/// The stored history is kept whatever the edited copy carries, and when
/// someone other than the patient added, edited or shared the medication,
/// this edit is appended to it as the patient's own.
class EditMedicationUseCase {
  EditMedicationUseCase({required this.dao, DateTime Function() clock = DateTime.now}) : _clock = clock;

  final MedicationsDataSource dao;
  final DateTime Function() _clock;

  /// Stores [medication], the form as it was saved. [since] is the medication
  /// as the form opened on it: another phone may have changed it since.
  ///
  /// Then nothing is stored and the question is returned: only the patient
  /// knows which plan is right, and a plan and a note are never mixed. A form
  /// that was not touched has nothing to store, and asks only when the
  /// medication was stopped or deleted. Null when there is nothing to ask.
  Future<MedicationEditQuestion?> call(Medication medication, {Medication? since}) async {
    final stored = await dao.find(medication.id);
    if (since != null) {
      final isStopped = stored == null || (_hasEnded(stored) && !_hasEnded(since));
      final isUntouched = medication.saysTheSameAs(since);
      final isKept = stored != null && (stored.saysTheSameAs(since) || stored.saysTheSameAs(medication));
      if (isStopped || !isUntouched && !isKept) {
        return MedicationEditQuestion(mine: medication, stored: stored, isStopped: isStopped);
      }
      if (isUntouched) return null;
    }
    final history = (stored?.history ?? medication.history).stampSelfEdit(_clock());
    await dao.put(medication.id, medication.copyWith(history: history));
    return null;
  }

  bool _hasEnded(Medication m) => switch (m.endDate) { final end? => _clock().isAfter(end), null => false };
}

/// The medication changed on another phone while its form was open here. PHI.
@immutable
class MedicationEditQuestion {
  const MedicationEditQuestion({required this.mine, required this.stored, required this.isStopped});

  /// The form as it was saved. Storing it after all is the same call again,
  /// `since` [stored].
  final Medication mine;

  /// What is stored now; null when nothing is.
  final Medication? stored;

  /// Whether it was stopped or deleted meanwhile.
  final bool isStopped;

  @override
  String toString() => 'MedicationEditQuestion(hidden)';
}

// autoDispose: see [addMedicationUseCaseProvider].
final ProviderFamily<EditMedicationUseCase, UserId> editMedicationUseCaseProvider =
    Provider.autoDispose.family<EditMedicationUseCase, UserId>((ref, userId) {
  return EditMedicationUseCase(
    dao: ref.watch(medicationsDataSourceProvider),
  );
});
