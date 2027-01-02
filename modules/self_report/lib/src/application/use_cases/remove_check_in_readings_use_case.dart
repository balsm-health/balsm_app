import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../domain/aggregates/check_in.dart';
import '../../domain/value_objects/check_in_metric.dart';
import '../../domain/value_objects/ids.dart';
import '../../infrastructure/drift/drift_check_ins_data_source.dart';
import '../ports/check_ins_data_source.dart';

/// Removes readings from a check-in, as the patient deletes them on the day
/// screen ([CheckIn.without]). A check-in left with nothing in it is deleted;
/// its symptom and pain-region rows cascade.
///
/// Everything else stays as it is stored now: a screen left open may show
/// what another phone has changed since.
///
/// When someone other than the patient added, edited or shared the check-in,
/// the edit is appended to its history as the patient's own.
///
/// Any photo lives in the records vault and is removed by the call site
/// through the records module, the same way the flow saved it.
class RemoveCheckInReadingsUseCase {
  RemoveCheckInReadingsUseCase({required this.dao, DateTime Function() clock = DateTime.now}) : _clock = clock;

  final CheckInsDataSource dao;
  final DateTime Function() _clock;

  /// Returns the check-in as it is now, empty when it was deleted; null when
  /// it was already gone.
  ///
  /// [beforeDelete] is waited for before an emptied check-in goes, so its
  /// photo never stays behind with nothing pointing at it.
  Future<CheckIn?> call(
    CheckInId id,
    Iterable<CheckInMetric> metrics, {
    Future<void> Function(CheckIn emptied)? beforeDelete,
  }) async {
    final stored = await dao.find(id);
    if (stored == null) return null;
    final left = metrics.fold(stored, (checkIn, metric) => checkIn.without(metric));
    if (left.isEmpty) {
      await beforeDelete?.call(left);
      await dao.delete(id);
      return left;
    }
    final edited = left.withHistory(left.history.stampSelfEdit(_clock()));
    await dao.put(id, edited);
    return edited;
  }
}

final removeCheckInReadingsUseCaseProvider = Provider<RemoveCheckInReadingsUseCase>(
  (ref) => RemoveCheckInReadingsUseCase(dao: ref.watch(checkInsDataSourceProvider)),
);
