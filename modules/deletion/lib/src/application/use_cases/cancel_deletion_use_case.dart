import 'package:balsm_api/balsm_api.dart';
import 'package:core/core.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../domain/aggregates/deletion_request.dart';
import '../../domain/events/deletion_events.dart';
import '../ports/backup_erasure_port.dart';

/// Cancels a pending account deletion via `POST /deletion/cancel`.
///
/// On success the server returns `{deletion_state}` and a [DeletionCancelled]
/// event is dispatched. Cancellation is only valid while the account is still
/// within the grace window (server-enforced; FSM-guarded client-side too).
class CancelDeletionUseCase {
  CancelDeletionUseCase(this._api, this._bus, this._backup, this._userId);

  final DeletionApi _api;
  final EventBus _bus;
  final BackupErasurePort _backup;

  /// The signed-in account.
  final String? Function() _userId;

  Future<AppResult<DeletionState>> call() async {
    try {
      final res = await _api.cancel();
      final state = _parseState(res.deletionState);

      _bus.publish(const DeletionCancelled());
      // The backup was purged when the deletion was requested.
      if (_userId() case final id? when id.isNotEmpty) {
        await settleBackupErasure(() => _backup.onDeletionCancelled(id));
      }

      return AppResult.success(state);
    } on ApiException catch (e) {
      return AppResult.failure(_failureFor(e));
    }
  }

  DeletionState _parseState(String? raw) {
    switch (raw) {
      case 'DELETION_REQUESTED':
        return DeletionState.deletionRequested;
      case 'DELETION_CANCELLED':
        return DeletionState.deletionCancelled;
      default:
        return DeletionState.active;
    }
  }

  AppFailure _failureFor(ApiException e) {
    // First: an offline failure carries a null statusCode, which is also
    // what an unmapped status looks like further down.
    if (e.isOffline) return const OfflineFailure();
    if (e.fromEnvelope) {
      return ValidationFailure(e.serverMessage ?? 'Unable to cancel account deletion.');
    }
    if (e.isUnauthorized) return const UnauthorizedFailure();
    if (e.statusCode == 409) {
      return const ConflictFailure('Deletion can no longer be cancelled.');
    }
    return const NetworkFailure();
  }
}

final cancelDeletionUseCaseProvider = Provider<CancelDeletionUseCase>((ref) {
  return CancelDeletionUseCase(
    ref.watch(deletionApiProvider),
    ref.watch(eventBusProvider),
    ref.watch(backupErasurePortProvider),
    () => ref.read(currentUserIdProvider)?.value,
  );
});
