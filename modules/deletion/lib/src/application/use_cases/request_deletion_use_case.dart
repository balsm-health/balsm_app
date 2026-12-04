import 'package:balsm_api/balsm_api.dart';
import 'package:core/core.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../domain/aggregates/deletion_request.dart';
import '../../domain/events/deletion_events.dart';
import 'deletion_failures.dart';

/// Result of a successful deletion intake.
class DeletionIntakeResult {
  const DeletionIntakeResult({required this.graceUntil, required this.state, this.awaitsEmailConfirmation = false});

  /// Null while [awaitsEmailConfirmation], or when the server sent no
  /// readable date (still scheduled).
  final DateTime? graceUntil;

  /// The server emailed a confirmation link; the grace period starts once it
  /// is confirmed (production).
  final bool awaitsEmailConfirmation;
  final DeletionState state;
}

/// Requests account deletion via `POST /deletion/intake`.
///
/// `reauth` is the proof of a recent sign-in the server requires (null only
/// for device-only accounts, which have nothing to prove). It is sent once and
/// not kept.
///
/// On success the server returns `{grace_until, deletion_state}`; the grace
/// deadline is surfaced to the UI and a [DeletionRequested] event is dispatched.
class RequestDeletionUseCase {
  RequestDeletionUseCase(this._api, this._bus);

  final DeletionApi _api;
  final EventBus _bus;

  Future<AppResult<DeletionIntakeResult>> call({DeletionReauth? reauth}) async {
    try {
      final res = await _api.requestIntake(reauth: reauth);
      final state = _parseState(res.deletionState);

      if (res.awaitsEmailConfirmation) {
        return AppResult.success(
          DeletionIntakeResult(graceUntil: null, state: state, awaitsEmailConfirmation: true),
        );
      }

      // Scheduled. A missing or unreadable date does not undo that: the
      // screen shows the scheduled state without a countdown.
      if (res.graceUntil case final grace?) _bus.publish(DeletionRequested(graceUntil: grace));

      return AppResult.success(
        DeletionIntakeResult(graceUntil: res.graceUntil, state: state),
      );
    } on ApiException catch (e) {
      return AppResult.failure(deletionFailureFor(e));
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
}

final requestDeletionUseCaseProvider = Provider<RequestDeletionUseCase>((ref) {
  return RequestDeletionUseCase(
    ref.watch(deletionApiProvider),
    ref.watch(eventBusProvider),
  );
});

/// True after this session's deletion request was answered with an emailed
/// confirmation link, so the deletion screen shows "check your email" when it
/// is reopened.
///
/// Belongs to the signed-in person: it resets whenever [currentUserIdProvider]
/// changes (sign-out, session expiry, another account signing in).
final deletionAwaitingEmailProvider = NotifierProvider<DeletionAwaitingEmail, bool>(DeletionAwaitingEmail.new);

class DeletionAwaitingEmail extends Notifier<bool> {
  @override
  bool build() {
    ref.watch(currentUserIdProvider);
    return false;
  }

  void markAwaiting() => state = true;

  void clear() => state = false;
}
