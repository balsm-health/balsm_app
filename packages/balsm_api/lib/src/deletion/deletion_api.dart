import 'package:dio/dio.dart' show CancelToken;

import '../../balsm_api.dart' show ApiException;
import '../transport/api_exception.dart' show ApiException;
import 'requests.dart';
import 'responses.dart';

/// Account-deletion endpoints (.NET module: Deletion).
/// All methods throw [ApiException] on transport or envelope errors.
/// Pass a [CancelToken] to abort the request; a cancelled request throws
/// [ApiException] with `isCancelled == true`.
abstract class DeletionApi {
  /// POST /deletion/intake with `{"reauth": …}` when [reauth] is given.
  /// 403 `ReauthRequired` / `ReauthFailed` when the proof is missing or wrong.
  Future<DeletionIntakeResponse> requestIntake({DeletionReauth? reauth, CancelToken? cancelToken});

  /// POST /deletion/cancel
  Future<DeletionCancelResponse> cancel({CancelToken? cancelToken});

  /// POST /deletion/immediate — erases the account now (204). Dev/staging
  /// servers only; a server that does not offer it answers 404. Takes the same
  /// re-authentication as [requestIntake].
  Future<void> deleteImmediately({DeletionReauth? reauth, CancelToken? cancelToken});

  /// GET /account/deletion/status — where this account's deletion stands.
  Future<DeletionStatusResponse> status({CancelToken? cancelToken});

  /// POST /account/deletion/resend — emails a new confirmation link and voids
  /// the previous one. 404 `NoPendingConfirmation`; 429 past 3 an hour.
  Future<DeletionStatusResponse> resendConfirmation({CancelToken? cancelToken});

  /// POST /account/deletion/cancel-pending — drops a request whose emailed
  /// link has not been confirmed yet.
  Future<DeletionStatusResponse> cancelPending({CancelToken? cancelToken});

  /// POST /account/deletion/reauth-code — emails a 6-digit code that proves a
  /// recent sign-in ([EmailCodeReauth]). 404 `NoEmailOnFile`; 429 past 3 in
  /// 15 minutes.
  Future<DeletionReauthCodeResponse> sendReauthCode({CancelToken? cancelToken});

  /// POST /deletion/confirm (JSON) — confirms by the emailed link's token. No
  /// session needed. 410 when the link expired, was used, or is unknown.
  Future<DeletionLinkConfirmResponse> confirmByLink(String token, {CancelToken? cancelToken});

  /// POST /deletion/cancel with `{"token": …}` — the emailed cancel link,
  /// anonymous. Drops the request; 410 when the link expired, was used, or is
  /// unknown. (Without a token the same endpoint is [cancel].)
  Future<DeletionStatusResponse> cancelByLink(String token, {CancelToken? cancelToken});
}
