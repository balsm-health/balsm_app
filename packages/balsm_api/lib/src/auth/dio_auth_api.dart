import 'package:dio/dio.dart' show CancelToken;

import '../../balsm_api.dart' show ApiException;
import '../api_routes.dart';
import '../transport/api_exception.dart' show ApiException;
import '../transport/envelope.dart';
import '../transport/network_manager.dart';
import 'auth_api.dart';
import 'requests.dart';
import 'responses.dart';

class DioAuthApi implements AuthApi {
  const DioAuthApi({required NetworkManager net}) : _net = net;

  final NetworkManager _net;

  /// Auth responses use the same `{data, error}` envelope as the rest of the
  /// API — the .NET AuthController wraps every token payload in `{ data: … }`
  /// and every failure in `{ error: { code } }`. [unwrapEnvelope] returns the
  /// inner `data` map and throws [ApiException] on `error`.
  Future<Map<String, dynamic>> _post(
    String path,
    Map<String, dynamic> body, {
    CancelToken? cancelToken,
  }) async {
    final res = await _net.post(path, data: body, cancelToken: cancelToken);
    return unwrapEnvelope(res);
  }

  @override
  Future<void> requestOtp(RequestOtpRequest request, {CancelToken? cancelToken}) =>
      _post(ApiRoutes.auth_otp_request, request.toJson(), cancelToken: cancelToken);

  @override
  Future<AuthTokensResponse> verifyOtp(VerifyOtpRequest request, {CancelToken? cancelToken}) async =>
      AuthTokensResponse.fromJson(await _post(ApiRoutes.auth_otp_verify, request.toJson(), cancelToken: cancelToken));

  @override
  Future<AuthTokensResponse> verifyLink(VerifyLinkRequest request, {CancelToken? cancelToken}) async =>
      AuthTokensResponse.fromJson(
        await _post(ApiRoutes.auth_otp_verify_link, request.toJson(), cancelToken: cancelToken),
      );

  @override
  Future<AuthTokensResponse> signInWithGoogle(GoogleSignInRequest request, {CancelToken? cancelToken}) async =>
      AuthTokensResponse.fromJson(await _post(ApiRoutes.auth_google, request.toJson(), cancelToken: cancelToken));

  @override
  Future<AuthTokensResponse> signInWithApple(AppleSignInRequest request, {CancelToken? cancelToken}) async =>
      AuthTokensResponse.fromJson(await _post(ApiRoutes.auth_apple, request.toJson(), cancelToken: cancelToken));

  @override
  Future<SocialLinkCodeResponse> sendSocialLinkCode(
    SocialLinkCodeRequest request, {
    CancelToken? cancelToken,
  }) async =>
      SocialLinkCodeResponse.fromJson(
        await _post(ApiRoutes.auth_social_link_code, request.toJson(), cancelToken: cancelToken),
      );

  @override
  Future<AuthTokensResponse> verifySocialLink(SocialLinkVerifyRequest request, {CancelToken? cancelToken}) async =>
      AuthTokensResponse.fromJson(
        await _post(ApiRoutes.auth_social_link_verify, request.toJson(), cancelToken: cancelToken),
      );

  @override
  Future<AuthTokensResponse> createSeparateSocialAccount(
    SocialLinkSeparateRequest request, {
    CancelToken? cancelToken,
  }) async =>
      AuthTokensResponse.fromJson(
        await _post(ApiRoutes.auth_social_link_separate, request.toJson(), cancelToken: cancelToken),
      );

  @override
  Future<void> signOut({CancelToken? cancelToken}) => _post(ApiRoutes.auth_sign_out, {}, cancelToken: cancelToken);

  @override
  Future<RefreshedTokensResponse> refresh(RefreshTokenRequest request, {CancelToken? cancelToken}) async =>
      RefreshedTokensResponse.fromJson(await _post(ApiRoutes.auth_refresh, request.toJson(), cancelToken: cancelToken));

  @override
  Future<RefreshedTokensResponse> recoveryClaim(RecoveryClaimRequest request, {CancelToken? cancelToken}) async =>
      RefreshedTokensResponse.fromJson(
        await _post(ApiRoutes.auth_recovery_claim, request.toJson(), cancelToken: cancelToken),
      );

  @override
  Future<AuthTokensResponse> passwordSignIn(PasswordSignInRequest request, {CancelToken? cancelToken}) async =>
      AuthTokensResponse.fromJson(
        await _post(ApiRoutes.auth_password_sign_in, request.toJson(), cancelToken: cancelToken),
      );

  @override
  Future<void> setPassword(SetPasswordRequest request, {CancelToken? cancelToken}) =>
      _post(ApiRoutes.auth_password, request.toJson(), cancelToken: cancelToken);

  @override
  Future<void> resetPassword(ResetPasswordRequest request, {CancelToken? cancelToken}) =>
      _post(ApiRoutes.auth_password_reset, request.toJson(), cancelToken: cancelToken);

  @override
  Future<AuthProvidersResponse> getProviders({CancelToken? cancelToken}) async => AuthProvidersResponse.fromJson(
        unwrapEnvelope(await _net.get(ApiRoutes.auth_providers, cancelToken: cancelToken)),
      );

  @override
  Future<AccountIdentitiesResponse> getIdentities({CancelToken? cancelToken}) async =>
      AccountIdentitiesResponse.fromJson(
        unwrapEnvelope(await _net.get(ApiRoutes.account_identities, cancelToken: cancelToken)),
      );

  @override
  Future<AccountIdentitiesResponse> linkGoogle(LinkGoogleIdentityRequest request, {CancelToken? cancelToken}) async =>
      AccountIdentitiesResponse.fromJson(
        await _post(ApiRoutes.account_identities_google, request.toJson(), cancelToken: cancelToken),
      );

  @override
  Future<AccountIdentitiesResponse> linkApple(LinkAppleIdentityRequest request, {CancelToken? cancelToken}) async =>
      AccountIdentitiesResponse.fromJson(
        await _post(ApiRoutes.account_identities_apple, request.toJson(), cancelToken: cancelToken),
      );

  @override
  Future<AccountIdentitiesResponse> unlinkIdentity(String provider, {CancelToken? cancelToken}) async =>
      AccountIdentitiesResponse.fromJson(
        unwrapEnvelope(await _net.delete(ApiRoutes.accountIdentity(provider), cancelToken: cancelToken)),
      );

  @override
  Future<EmailIdentityStartResponse> startEmailIdentity(
    StartEmailIdentityRequest request, {
    CancelToken? cancelToken,
  }) async =>
      EmailIdentityStartResponse.fromJson(
        await _post(ApiRoutes.account_identities_email_start, request.toJson(), cancelToken: cancelToken),
      );

  @override
  Future<AccountIdentitiesResponse> completeEmailIdentity(
    CompleteEmailIdentityRequest request, {
    CancelToken? cancelToken,
  }) async =>
      AccountIdentitiesResponse.fromJson(
        await _post(ApiRoutes.account_identities_email_complete, request.toJson(), cancelToken: cancelToken),
      );
}
