import 'package:dio/dio.dart' show CancelToken;

import '../../balsm_api.dart' show ApiException;
import '../transport/api_exception.dart' show ApiException;
import 'requests.dart';
import 'responses.dart';

/// Auth endpoints (.NET module: Auth). Flat response bodies.
/// All methods throw [ApiException] on transport errors.
/// PHI constraint: implementations must never log emails, ids, or tokens.
/// Pass a [CancelToken] to abort the request; a cancelled request throws
/// [ApiException] with `isCancelled == true`.
abstract class AuthApi {
  /// POST /auth/otp/request
  Future<void> requestOtp(RequestOtpRequest request, {CancelToken? cancelToken});

  /// POST /auth/otp/verify — 423 lockout surfaces code 'account_locked'
  /// with [ApiException.retryAfterSeconds] from the Retry-After header.
  Future<AuthTokensResponse> verifyOtp(VerifyOtpRequest request, {CancelToken? cancelToken});

  /// POST /auth/otp/verify-link — redeems a magic sign-in link token for a
  /// session (same envelope as [verifyOtp]).
  Future<AuthTokensResponse> verifyLink(VerifyLinkRequest request, {CancelToken? cancelToken});

  /// POST /auth/google. A first sign-in whose email belongs to an existing
  /// account answers 409 `AccountLinkRequired`; read the challenge with
  /// [AccountLinkChallenge.tryFromError] on [ApiException.details].
  /// [AuthTokensResponse.linkedExisting] reports a Gmail address linked on its own.
  Future<AuthTokensResponse> signInWithGoogle(GoogleSignInRequest request, {CancelToken? cancelToken});

  /// POST /auth/apple — same 409 `AccountLinkRequired` and
  /// [AuthTokensResponse.linkedExisting] as [signInWithGoogle] (an iCloud,
  /// Gmail or Outlook address linked on its own).
  Future<AuthTokensResponse> signInWithApple(AppleSignInRequest request, {CancelToken? cancelToken});

  /// POST /auth/social/link/code — 400 'InvalidEmail', 410 'LinkExpired', 423
  /// 'AccountLocked' and 429 'RateLimitExceeded' (both with Retry-After).
  Future<SocialLinkCodeResponse> sendSocialLinkCode(SocialLinkCodeRequest request, {CancelToken? cancelToken});

  /// POST /auth/social/link/verify — links the provider and signs in. When the
  /// account already has a different account of this provider, a correct code
  /// replaces it. 401 'InvalidCode' ([ApiException.attemptsLeft]), 423
  /// 'AccountLocked', 409 'IdentityInUse' (or 'ProviderAlreadyLinked' from a
  /// server older than replace-on-link), 410 'LinkExpired'.
  Future<AuthTokensResponse> verifySocialLink(SocialLinkVerifyRequest request, {CancelToken? cancelToken});

  /// POST /auth/social/link/separate — a new account instead (`is_new_user`
  /// true). 404 when switched off, 409 'IdentityInUse', 410 'LinkExpired'.
  Future<AuthTokensResponse> createSeparateSocialAccount(
    SocialLinkSeparateRequest request, {
    CancelToken? cancelToken,
  });

  /// POST /auth/sign-out
  Future<void> signOut({CancelToken? cancelToken});

  /// POST /auth/refresh
  Future<RefreshedTokensResponse> refresh(RefreshTokenRequest request, {CancelToken? cancelToken});

  /// POST /auth/recovery/claim
  Future<RefreshedTokensResponse> recoveryClaim(RecoveryClaimRequest request, {CancelToken? cancelToken});

  /// POST /auth/password/sign-in — email + password. Uniform 401 (code
  /// 'unauthorized') on unknown account / no password / wrong password.
  Future<AuthTokensResponse> passwordSignIn(PasswordSignInRequest request, {CancelToken? cancelToken});

  /// POST /auth/password — set/change the signed-in user's password (auth'd).
  Future<void> setPassword(SetPasswordRequest request, {CancelToken? cancelToken});

  /// POST /auth/password/reset — reset with the emailed OTP code as the reset
  /// token (send it first via [requestOtp]).
  Future<void> resetPassword(ResetPasswordRequest request, {CancelToken? cancelToken});

  /// GET /auth/providers — which social providers this server accepts
  /// (anonymous). A server older than the route answers 404.
  Future<AuthProvidersResponse> getProviders({CancelToken? cancelToken});

  /// GET /account/identities — the signed-in user's sign-in methods.
  Future<AccountIdentitiesResponse> getIdentities({CancelToken? cancelToken});

  /// POST /account/identities/google — connect Google to the signed-in user.
  /// 409 codes: 'IdentityInUse' (another account owns it),
  /// 'ProviderAlreadyLinked' (a different Google account is connected).
  Future<AccountIdentitiesResponse> linkGoogle(LinkGoogleIdentityRequest request, {CancelToken? cancelToken});

  /// POST /account/identities/apple — connect Apple; same 409 codes as
  /// [linkGoogle].
  Future<AccountIdentitiesResponse> linkApple(LinkAppleIdentityRequest request, {CancelToken? cancelToken});

  /// DELETE /account/identities/{provider} (`email` | `apple` | `google`). 409
  /// 'LastSignInMethod' when it is the account's only way in; 404 when not
  /// linked.
  Future<AccountIdentitiesResponse> unlinkIdentity(String provider, {CancelToken? cancelToken});

  /// POST /account/identities/email/start — email a code to add email +
  /// password. 400 'InvalidEmail'; 409 'EmailInUse' (another account's
  /// mailbox) or 'ProviderAlreadyLinked'; 423 locked; 429 rate limited.
  Future<EmailIdentityStartResponse> startEmailIdentity(
    StartEmailIdentityRequest request, {
    CancelToken? cancelToken,
  });

  /// POST /account/identities/email/complete — redeem the code and add the
  /// email identity with the password. 400 'WeakPassword' / 'InvalidEmail';
  /// 422 'InvalidCode'; 409 'EmailInUse' / 'ProviderAlreadyLinked'; 423 locked.
  Future<AccountIdentitiesResponse> completeEmailIdentity(
    CompleteEmailIdentityRequest request, {
    CancelToken? cancelToken,
  });
}
