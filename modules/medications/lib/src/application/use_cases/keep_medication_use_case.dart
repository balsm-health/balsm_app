import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../domain/aggregates/medication.dart';
import '../../domain/services/same_medicine.dart';
import '../../infrastructure/drift/drift_medications_data_source.dart';
import '../ports/medications_data_source.dart';

/// Carries out the answers to "The same medicine twice?" and to "Is this
/// medicine stopped?".
class KeepMedicationUseCase {
  const KeepMedicationUseCase({required this.dao});

  final MedicationsDataSource dao;

  /// Keeps [chosen] of [group] and stops the others, each with what was kept
  /// instead. Their dose history stays.
  Future<void> only(Medication chosen, {required List<Medication> group}) async {
    final kept = SameMedicine.toKeep(group, chosen);
    await dao.keepInstead(kept.id, of: group.map((m) => m.id).where((id) => id != kept.id).toList());
  }

  /// None of [group] is to run: the one that had been kept is stopped, now
  /// knowing of the others.
  Future<void> none(List<Medication> group) => dao.delete(group.first.id);

  /// Keeps all of [group]: those that an answer had stopped run on.
  Future<void> all(List<Medication> group) => dao.resume(group.map((m) => m.id).toList());
}

// ignore: specify_nonobvious_property_types, the provider's type is not exported
final keepMedicationUseCaseProvider = Provider.autoDispose<KeepMedicationUseCase>(
  (ref) => KeepMedicationUseCase(dao: ref.watch(medicationsDataSourceProvider)),
);
