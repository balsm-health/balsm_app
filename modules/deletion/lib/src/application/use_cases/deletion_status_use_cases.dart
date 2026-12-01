import 'package:balsm_api/balsm_api.dart';
import 'package:core/core.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../domain/value_objects/deletion_status.dart';
import '../../i18n/strings.dart';
import 'deletion_failures.dart';

DeletionStatus _statusFrom(DeletionStatusResponse res) => DeletionStatus(
      state: DeletionStatusState.fromWire(res.state),
      emailSentTo: res.emailSentTo,
      expiresAt: res.expiresAt,
      graceUntil: res.graceUntil,
    );

/// Reads `GET /account/deletion/status`. A server without the endpoint (404)
/// is a failure the screen treats as "nothing known", not as an error.
class LoadDeletionStatusUseCase {
  LoadDeletionStatusUseCase(this._api);

  final DeletionApi _api;

  Future<AppResult<DeletionStatus>> call() async {
    try {
      return AppResult.success(_statusFrom(await _api.status()));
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

/// What confirming by the emailed link came to.
sealed class LinkConfirmOutcome {
  const LinkConfirmOutcome();
}

final class LinkConfirmed extends LinkConfirmOutcome {
  const LinkConfirmed({this.graceUntil});

  /// Null when the server answered without it.
  final DateTime? graceUntil;
}

/// 410: expired, already used, or unknown. The browser would say the same.
final class LinkGone extends LinkConfirmOutcome {
  const LinkGone();
}

/// Anything else. [message] is ready to show; the screen offers the browser.
final class LinkConfirmFailed extends LinkConfirmOutcome {
  const LinkConfirmFailed(this.message);
  final String message;
}

/// Confirms a deletion by the emailed link's token (`POST /deletion/confirm`,
/// JSON). No session is needed: the token is the proof. The token is never
/// logged.
class ConfirmDeletionLinkUseCase {
  ConfirmDeletionLinkUseCase(this._api);

  final DeletionApi _api;

  Future<LinkConfirmOutcome> call(String token) async {
    try {
      final res = await _api.confirmByLink(token);
      return LinkConfirmed(graceUntil: res.graceUntil);
    } on ApiException catch (e) {
      if (e.statusCode == 410) return const LinkGone();
      final m = deletionStrings.current;
      return LinkConfirmFailed(e.isOffline ? m.offlineError : m.linkFailed);
    }
  }
}

final loadDeletionStatusUseCaseProvider =
    Provider<LoadDeletionStatusUseCase>((ref) => LoadDeletionStatusUseCase(ref.watch(deletionApiProvider)));

final resendDeletionEmailUseCaseProvider =
    Provider<ResendDeletionEmailUseCase>((ref) => ResendDeletionEmailUseCase(ref.watch(deletionApiProvider)));

final cancelPendingDeletionUseCaseProvider =
    Provider<CancelPendingDeletionUseCase>((ref) => CancelPendingDeletionUseCase(ref.watch(deletionApiProvider)));

final confirmDeletionLinkUseCaseProvider =
    Provider<ConfirmDeletionLinkUseCase>((ref) => ConfirmDeletionLinkUseCase(ref.watch(deletionApiProvider)));

/// The server's deletion status for screens that only need a glance (the
/// explainer's button). Read afresh each time a screen opens; null when it
/// cannot be read.
final FutureProvider<DeletionStatus?> deletionStatusProvider = FutureProvider.autoDispose<DeletionStatus?>((ref) async {
  final result = await ref.watch(loadDeletionStatusUseCaseProvider).call();
  return switch (result) {
    AppSuccess(:final value) => value,
    AppFailureResult() => null,
  };
});
