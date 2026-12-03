import 'package:dio/dio.dart' show CancelToken, Options;

import '../api_routes.dart';
import '../transport/envelope.dart';
import '../transport/network_manager.dart';
import 'deletion_api.dart';
import 'requests.dart';
import 'responses.dart';

class DioDeletionApi implements DeletionApi {
  const DioDeletionApi({required NetworkManager net}) : _net = net;

  final NetworkManager _net;

  @override
  Future<DeletionIntakeResponse> requestIntake({DeletionReauth? reauth, CancelToken? cancelToken}) async {
    final res = await _net.post(
      ApiRoutes.deletion_intake,
      data: reauth == null ? null : {'reauth': reauth.toJson()},
      cancelToken: cancelToken,
    );
    return DeletionIntakeResponse.fromJson(unwrapEnvelope(res));
  }

  @override
  Future<DeletionCancelResponse> cancel({CancelToken? cancelToken}) async {
    final res = await _net.post(ApiRoutes.deletion_cancel, cancelToken: cancelToken);
    return DeletionCancelResponse.fromJson(unwrapEnvelope(res));
  }

  @override
  Future<void> deleteImmediately({DeletionReauth? reauth, CancelToken? cancelToken}) async {
    // 204, no envelope to unwrap.
    await _net.post(
      ApiRoutes.deletion_immediate,
      data: reauth == null ? null : {'reauth': reauth.toJson()},
      cancelToken: cancelToken,
    );
  }

  @override
  Future<DeletionStatusResponse> status({CancelToken? cancelToken}) async {
    final res = await _net.get(ApiRoutes.account_deletion_status, cancelToken: cancelToken);
    return DeletionStatusResponse.fromJson(unwrapEnvelope(res));
  }

  @override
  Future<DeletionStatusResponse> resendConfirmation({CancelToken? cancelToken}) async {
    final res = await _net.post(ApiRoutes.account_deletion_resend, cancelToken: cancelToken);
    return DeletionStatusResponse.fromJson(unwrapEnvelope(res));
  }

  @override
  Future<DeletionStatusResponse> cancelPending({CancelToken? cancelToken}) async {
    final res = await _net.post(ApiRoutes.account_deletion_cancel_pending, cancelToken: cancelToken);
    return DeletionStatusResponse.fromJson(unwrapEnvelope(res));
  }

  @override
  Future<DeletionReauthCodeResponse> sendReauthCode({CancelToken? cancelToken}) async {
    final res = await _net.post(ApiRoutes.account_deletion_reauth_code, cancelToken: cancelToken);
    return DeletionReauthCodeResponse.fromJson(unwrapEnvelope(res));
  }

  /// The emailed links work without a session: the token is the proof. Sent
  /// as public so no bearer is attached and a 401 never refreshes or signs out.
  static final _public = Options(extra: {kPublicRequest: true});

  @override
  Future<DeletionLinkConfirmResponse> confirmByLink(String token, {CancelToken? cancelToken}) async {
    // Token in the body, not the query: a query string ends up in access logs.
    final res = await _net.post(
      ApiRoutes.deletion_confirm,
      data: {'token': token},
      cancelToken: cancelToken,
      options: _public,
    );
    return DeletionLinkConfirmResponse.fromJson(unwrapEnvelope(res));
  }

  @override
  Future<DeletionStatusResponse> cancelByLink(String token, {CancelToken? cancelToken}) async {
    final res = await _net.post(
      ApiRoutes.deletion_cancel,
      data: {'token': token},
      cancelToken: cancelToken,
      options: _public,
    );
    return DeletionStatusResponse.fromJson(unwrapEnvelope(res));
  }
}
