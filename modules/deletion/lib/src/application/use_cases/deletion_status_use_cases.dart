import 'package:balsm_api/balsm_api.dart';
import 'package:core/core.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../domain/value_objects/deletion_status.dart';
import '../../i18n/strings.dart';
import '../ports/backup_erasure_port.dart';
import 'deletion_failures.dart';

DeletionStatus _statusFrom(DeletionStatusResponse res) => DeletionStatus(
      state: DeletionStatusState.fromWire(res.state),
      emailSentTo: res.emailSentTo,
      expiresAt: res.expiresAt,
      graceUntil: res.graceUntil,
    );

/// Reads `GET /account/deletion/status`. A server without the endpoint (404)
/// is a failure the screen treats as "nothing known", not as an error.
///
/// A deletion seen as scheduled (e.g. the emailed link was confirmed outside
/// the app) erases the account from the encrypted cloud backup; one seen as
/// not pending (cancelled elsewhere) lets it back in. The backup side treats
/// repeats as harmless.
class LoadDeletionStatusUseCase {
  LoadDeletionStatusUseCase(this._api, this._backup, this._userId);

  final DeletionApi _api;
  final BackupErasurePort _backup;

  /// The signed-in account, null on the public entries.
  final String? Function() _userId;

  Future<AppResult<DeletionStatus>> call() async {
    final userId = _userId();
    try {
      final status = _statusFrom(await _api.status());
      switch (status.state) {
        case DeletionStatusState.scheduled:
          await eraseFromBackup(_backup, userId);
        case DeletionStatusState.none:
          // No deletion pending: one cancelled elsewhere (or while signed out)
          // lets the account back into the backup. A no-op if not excluded.
          if (userId case final id? when id.isNotEmpty)
            await settleBackupErasure(() => _backup.onDeletionCancelled(id));
        case DeletionStatusState.awaitingEmailConfirmation:
      }
      return AppResult.success(status);
    } on ApiException catch (e) {
      if (e.statusCode == 404) return AppResult.failure(const NotFoundFailure());
      return AppResult.failure(deletionFailureFor(e));
    }
  }
}

/// What a resend came to.
sealed class ResendOutcome {
  const ResendOutcome();
}

final class ResendSent extends ResendOutcome {
  const ResendSent(this.status);
  final DeletionStatus status;
}

/// Over the server's limit (3 an hour). [retryAfter] is the server's
/// `Retry-After` when it sent one.
final class ResendRateLimited extends ResendOutcome {
  const ResendRateLimited({this.retryAfter});
  final Duration? retryAfter;
}

/// Nothing is waiting for confirmation any more (404 `NoPendingConfirmation`):
/// the link was confirmed elsewhere, or the request was dropped.
final class ResendNothingPending extends ResendOutcome {
  const ResendNothingPending();
}

final class ResendFailed extends ResendOutcome {
  const ResendFailed(this.failure);
  final AppFailure failure;
}

/// `POST /account/deletion/resend`: a new link, the old one stops working.
class ResendDeletionEmailUseCase {
  ResendDeletionEmailUseCase(this._api);

  final DeletionApi _api;

  Future<ResendOutcome> call() async {
    try {
      return ResendSent(_statusFrom(await _api.resendConfirmation()));
    } on ApiException catch (e) {
      if (e.statusCode == 429) {
        final s = e.retryAfterSeconds;
        return ResendRateLimited(retryAfter: s == null ? null : Duration(seconds: s));
      }
      if (e.statusCode == 404) return const ResendNothingPending();
      return ResendFailed(deletionFailureFor(e));
    }
  }
}

/// `POST /account/deletion/cancel-pending`: drops a request whose link was
/// never confirmed.
class CancelPendingDeletionUseCase {
  CancelPendingDeletionUseCase(this._api);

  final DeletionApi _api;

  Future<AppResult<DeletionStatus>> call() async {
    try {
      return AppResult.success(_statusFrom(await _api.cancelPending()));
    } on ApiException catch (e) {
      return AppResult.failure(deletionFailureFor(e));
    }
  }
}

/// What the emailed link asks for.
enum DeletionLinkAction { confirm, cancel }

/// What following an emailed link came to.
sealed class LinkOutcome {
  const LinkOutcome();
}

/// Done. [graceUntil] is when the account will be deleted, for a confirm.
final class LinkDone extends LinkOutcome {
  const LinkDone({this.graceUntil});
  final DateTime? graceUntil;
}

/// 410: expired, already used, or unknown. The browser would say the same.
final class LinkGone extends LinkOutcome {
  const LinkGone();
}

/// Anything else. [message] is ready to show; the screen offers the browser.
final class LinkFailed extends LinkOutcome {
  const LinkFailed(this.message);
  final String message;
}

/// Follows an emailed deletion link in the app: confirm
/// (`POST /deletion/confirm`) or cancel (`POST /deletion/cancel`), each with
/// `{"token": …}` as JSON. No session is needed: the token is the proof. The
/// token is never logged.
class FollowDeletionLinkUseCase {
  FollowDeletionLinkUseCase(this._api);

  final DeletionApi _api;

  Future<LinkOutcome> call(DeletionLinkAction action, String token) async {
    try {
      switch (action) {
        case DeletionLinkAction.confirm:
          final res = await _api.confirmByLink(token);
          return LinkDone(graceUntil: res.graceUntil);
        case DeletionLinkAction.cancel:
          await _api.cancelByLink(token);
          return const LinkDone();
      }
    } on ApiException catch (e) {
      if (e.statusCode == 410) return const LinkGone();
      final m = deletionStrings.current;
      if (e.isOffline) return LinkFailed(m.offlineError);
      if (e.statusCode == 429) return LinkFailed(m.tooManyAttempts);
      return LinkFailed(m.linkFailed);
    }
  }
}

final loadDeletionStatusUseCaseProvider = Provider<LoadDeletionStatusUseCase>(
  (ref) => LoadDeletionStatusUseCase(
    ref.watch(deletionApiProvider),
    ref.watch(backupErasurePortProvider),
    () => ref.read(currentUserIdProvider)?.value,
  ),
);

final resendDeletionEmailUseCaseProvider =
    Provider<ResendDeletionEmailUseCase>((ref) => ResendDeletionEmailUseCase(ref.watch(deletionApiProvider)));

final cancelPendingDeletionUseCaseProvider =
    Provider<CancelPendingDeletionUseCase>((ref) => CancelPendingDeletionUseCase(ref.watch(deletionApiProvider)));

final followDeletionLinkUseCaseProvider =
    Provider<FollowDeletionLinkUseCase>((ref) => FollowDeletionLinkUseCase(ref.watch(deletionApiProvider)));

/// The server's deletion status for screens that only need a glance (the
/// explainer's button). Read afresh each time a screen opens; null when it
/// cannot be read.
final FutureProvider<DeletionStatus?> deletionStatusProvider = FutureProvider.autoDispose<DeletionStatus?>((ref) async {
  // Another person's answer is never shown: re-read when the session changes.
  ref.watch(currentUserIdProvider);
  final result = await ref.watch(loadDeletionStatusUseCaseProvider).call();
  return switch (result) {
    AppSuccess(:final value) => value,
    AppFailureResult() => null,
  };
});
