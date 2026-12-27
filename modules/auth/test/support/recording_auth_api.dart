import 'package:balsm_api/balsm_api.dart';

/// Records each call and answers it. Errors queued in [errors] are thrown, one
/// per call, before any answer.
class RecordingAuthApi implements AuthApi {
  final calls = <String>[];
  final requests = <Object>[];
  final errors = <Exception>[];

  AuthTokensResponse tokens = const AuthTokensResponse(accessToken: 'at', refreshToken: 'rt', userId: 'u1');
  List<AccountIdentity> identities = const [];

  Future<T> _answer<T>(String name, Object request, T value) async {
    calls.add(name);
    requests.add(request);
    if (errors.isNotEmpty) throw errors.removeAt(0);
    return value;
  }

  Future<AccountIdentitiesResponse> _identities(String name, Object request) =>
      _answer(name, request, AccountIdentitiesResponse(identities: identities));

  @override
  Future<void> requestOtp(RequestOtpRequest request, {CancelToken? cancelToken}) =>
      _answer<void>('requestOtp', request, null);

  @override
  Future<AuthTokensResponse> verifyOtp(VerifyOtpRequest request, {CancelToken? cancelToken}) =>
      _answer('verifyOtp', request, tokens);

  @override
  Future<AuthTokensResponse> verifyLink(VerifyLinkRequest request, {CancelToken? cancelToken}) =>
      _answer('verifyLink', request, tokens);

  @override
  Future<AuthTokensResponse> signInWithGoogle(GoogleSignInRequest request, {CancelToken? cancelToken}) =>
      _answer('signInWithGoogle', request, tokens);

  @override
  Future<AuthTokensResponse> signInWithApple(AppleSignInRequest request, {CancelToken? cancelToken}) =>
      _answer('signInWithApple', request, tokens);

  @override
  Future<SocialLinkCodeResponse> sendSocialLinkCode(SocialLinkCodeRequest request, {CancelToken? cancelToken}) =>
      _answer('sendSocialLinkCode', request, const SocialLinkCodeResponse(expiresInSeconds: 120));

  @override
  Future<AuthTokensResponse> verifySocialLink(SocialLinkVerifyRequest request, {CancelToken? cancelToken}) =>
      _answer('verifySocialLink', request, tokens);

  @override
  Future<AuthTokensResponse> createSeparateSocialAccount(
    SocialLinkSeparateRequest request, {
    CancelToken? cancelToken,
  }) =>
      _answer('createSeparateSocialAccount', request, tokens);

  @override
  Future<void> signOut({CancelToken? cancelToken}) => _answer<void>('signOut', 'signOut', null);

  @override
  Future<RefreshedTokensResponse> refresh(RefreshTokenRequest request, {CancelToken? cancelToken}) =>
      _answer('refresh', request, const RefreshedTokensResponse(accessToken: 'at2', refreshToken: 'rt2'));

  @override
  Future<RefreshedTokensResponse> recoveryClaim(RecoveryClaimRequest request, {CancelToken? cancelToken}) =>
      _answer('recoveryClaim', request, const RefreshedTokensResponse(accessToken: 'at2', refreshToken: 'rt2'));

  @override
  Future<AuthTokensResponse> passwordSignIn(PasswordSignInRequest request, {CancelToken? cancelToken}) =>
      _answer('passwordSignIn', request, tokens);

  @override
  Future<void> setPassword(SetPasswordRequest request, {CancelToken? cancelToken}) =>
      _answer<void>('setPassword', request, null);

  @override
  Future<void> resetPassword(ResetPasswordRequest request, {CancelToken? cancelToken}) =>
      _answer<void>('resetPassword', request, null);

  @override
  Future<AuthProvidersResponse> getProviders({CancelToken? cancelToken}) =>
      throw UnimplementedError('not used by the auth module');

  @override
  Future<AccountIdentitiesResponse> getIdentities({CancelToken? cancelToken}) =>
      _identities('getIdentities', 'getIdentities');

  @override
  Future<AccountIdentitiesResponse> linkGoogle(LinkGoogleIdentityRequest request, {CancelToken? cancelToken}) =>
      _identities('linkGoogle', request);

  @override
  Future<AccountIdentitiesResponse> linkApple(LinkAppleIdentityRequest request, {CancelToken? cancelToken}) =>
      _identities('linkApple', request);

  @override
  Future<AccountIdentitiesResponse> unlinkIdentity(String provider, {CancelToken? cancelToken}) =>
      _identities('unlinkIdentity', provider);

  @override
  Future<EmailIdentityStartResponse> startEmailIdentity(
    StartEmailIdentityRequest request, {
    CancelToken? cancelToken,
  }) =>
      _answer('startEmailIdentity', request, const EmailIdentityStartResponse(expiresInSeconds: 600));

  @override
  Future<AccountIdentitiesResponse> completeEmailIdentity(
    CompleteEmailIdentityRequest request, {
    CancelToken? cancelToken,
  }) =>
      _identities('completeEmailIdentity', request);
}
