import 'package:core/core.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show ProviderFamily;

import '../../domain/services/same_medicine.dart';
import '../../domain/value_objects/ids.dart';
import '../../infrastructure/drift/drift_medications_data_source.dart';
import '../ports/medications_data_source.dart';

/// Soft-deletes a medication (sets end date to yesterday) and rebuilds the OS
/// reminder schedule so future triggers stop. Dose history is preserved.
class DeleteMedicationUseCase {
  DeleteMedicationUseCase({required this.dao});

  final MedicationsDataSource dao;

  /// When two phones each kept another of two, only one of them is in the list.
  /// Without it the others are there again: the patient said no to one.
  Future<void> call(MedicationId medicationId) async {
    final choice = SameMedicine(await dao.findAll()).undecided.where((g) => g.any((m) => m.id == medicationId));
    await dao.resume(choice.expand((g) => g).map((m) => m.id).where((id) => id != medicationId).toList());
    await dao.delete(medicationId);
  }
}

// autoDispose: see [addMedicationUseCaseProvider].
final ProviderFamily<DeleteMedicationUseCase, UserId> deleteMedicationUseCaseProvider =
    Provider.autoDispose.family<DeleteMedicationUseCase, UserId>((ref, userId) {
  return DeleteMedicationUseCase(
    dao: ref.watch(medicationsDataSourceProvider),
  );
});
