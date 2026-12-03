import 'package:balsm_api/balsm_api.dart';
import 'package:core/core.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'deletion_failures.dart';

/// What asking for an emailed re-auth code came to.
sealed class ReauthCodeOutcome {
  const ReauthCodeOutcome();
}

/// Sent. [sentTo] is masked by the server (`m***@p***.com`).
final class ReauthCodeSent extends ReauthCodeOutcome {
  const ReauthCodeSent({this.sentTo, this.expiresIn});
  final String? sentTo;
  final Duration? expiresIn;
}

/// Over the server's limit (3 in 15 minutes). [retryAfter] is the server's
/// `Retry-After` when it sent one.
final class ReauthCodeRateLimited extends ReauthCodeOutcome {
  const ReauthCodeRateLimited({this.retryAfter});
  final Duration? retryAfter;
}

/// 404 `NoEmailOnFile`: there is nowhere to send a code.
final class ReauthCodeNoEmail extends ReauthCodeOutcome {
  const ReauthCodeNoEmail();
}

final class ReauthCodeFailed extends ReauthCodeOutcome {
  const ReauthCodeFailed(this.failure);
  final AppFailure failure;
}

/// `POST /account/deletion/reauth-code`: emails a 6-digit code that proves a
/// recent sign-in. Neither the code nor the address is ever logged.
class SendDeletionReauthCodeUseCase {
  SendDeletionReauthCodeUseCase(this._api);

  final DeletionApi _api;

  Future<ReauthCodeOutcome> call() async {
    try {
      final res = await _api.sendReauthCode();
      return ReauthCodeSent(sentTo: res.sentTo, expiresIn: res.expiresIn);
    } on ApiException catch (e) {
      if (e.statusCode == 429) {
        final s = e.retryAfterSeconds;
        return ReauthCodeRateLimited(retryAfter: s == null ? null : Duration(seconds: s));
      }
      if (e.statusCode == 404) return const ReauthCodeNoEmail();
      return ReauthCodeFailed(deletionFailureFor(e));
    }
  }
}

final sendDeletionReauthCodeUseCaseProvider = Provider<SendDeletionReauthCodeUseCase>(
  (ref) => SendDeletionReauthCodeUseCase(ref.watch(deletionApiProvider)),
);
