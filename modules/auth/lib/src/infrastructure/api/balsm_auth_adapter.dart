import 'package:balsm_api/balsm_api.dart';
import 'package:core/core.dart'; // for authApiProvider; core does NOT re-export AuthApi, so no clash
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../domain/value_objects/account_link_offer.dart';
import '../../i18n/strings.dart';
import '../platform/device_time_zone.dart';
import 'auth_exception.dart';

/// ({String accessToken, String refreshToken, String userId, bool isNewUser,
/// bool linkedExisting})
///
/// [linkedExisting]: a first Apple/Google sign-in the server linked on its own
/// to the account its verified address already signs in to.
typedef AuthTokens = ({
  String accessToken,
  String refreshToken,
  String userId,
  bool isNewUser,
  bool linkedExisting,
});

/// ({String accessToken, String refreshToken})
typedef RefreshedTokens = ({
  String accessToken,
  String refreshToken,
});

/// Anti-corruption adapter — maps balsm_api DTOs/ApiException into the auth
/// module's records and AuthException.
/// PHI constraint: do not log email, userId, or tokens at any level.
class BalsmAuthAdapter {
  const BalsmAuthAdapter({required AuthApi api, String Function()? language, Future<String?> Function()? timeZone})
      : _api = api,
        _language = language,
        _timeZone = timeZone;

  final AuthApi _api;

  /// The device's IANA time zone (`Africa/Cairo`), sent where the server
  /// emails a "Google/Apple was linked" notice so it states local time.
  final Future<String?> Function()? _timeZone;

  /// The app's current language, sent with a code request so the email is
  /// written in it.
  final String Function()? _language;

  /// POST /auth/otp/request
  Future<void> requestOtp(
    String email,
    String countryCode, {
    required OtpPurpose purpose,
    CancelToken? cancelToken,
  }) =>
      _guard(
        () => _api.requestOtp(
          RequestOtpRequest(email: email, countryCode: countryCode, purpose: purpose, language: _language?.call()),
          cancelToken: cancelToken,
        ),
      );

  /// POST /auth/otp/verify
  Future<AuthTokens> verifyOtp(
    String email,
    String code,
    String deviceId,
    String deviceLabel, {
    CancelToken? cancelToken,
  }) =>
      _guard(
        () async => _toAuthTokens(
          await _api.verifyOtp(
            VerifyOtpRequest(
              email: email,
              code: code,
              deviceId: deviceId,
              deviceLabel: deviceLabel,
            ),
            cancelToken: cancelToken,
          ),
        ),
      );

  /// POST /auth/otp/verify for a device-only account going online. Returns
  /// whether the server kept the device's id.
  Future<({AuthTokens tokens, bool adoptedClientId})> verifyOtpClaim(
    String email,
    String code,
    String deviceId,
    String deviceLabel,
    String clientAccountId, {
    CancelToken? cancelToken,
  }) =>
      _guard(() async {
        final r = await _api.verifyOtp(
          VerifyOtpRequest(
            email: email,
            code: code,
            deviceId: deviceId,
            deviceLabel: deviceLabel,
            clientAccountId: clientAccountId,
          ),
          cancelToken: cancelToken,
        );
        return (tokens: _toAuthTokens(r), adoptedClientId: r.adoptedClientId);
      });

  /// POST /auth/otp/verify-link — redeem a magic sign-in link token.
  Future<AuthTokens> verifyLink(
    String token,
    String deviceId,
    String deviceLabel, {
    CancelToken? cancelToken,
  }) =>
      _guard(
        () async => _toAuthTokens(
          await _api.verifyLink(
            VerifyLinkRequest(
              token: token,
              deviceId: deviceId,
              deviceLabel: deviceLabel,
            ),
            cancelToken: cancelToken,
          ),
        ),
      );

  /// POST /auth/google
  Future<AuthTokens> signInWithGoogle(
    String idToken,
    String deviceId,
    String deviceLabel,
    String countryCode, {
    CancelToken? cancelToken,
  }) =>
      _guard(
        () async => _toAuthTokens(
          await _api.signInWithGoogle(
            GoogleSignInRequest(
              idToken: idToken,
              deviceId: deviceId,
              deviceLabel: deviceLabel,
              countryCode: countryCode,
              timeZone: await _zone(),
            ),
            cancelToken: cancelToken,
          ),
        ),
      );

  /// POST /auth/apple — [givenName] / [familyName] are what Apple handed the
  /// app (first authorization only); the server keeps them for a new account.
  Future<AuthTokens> signInWithApple(
    String idToken,
    String authCode,
    String nonce,
    String deviceId,
    String deviceLabel,
    String countryCode, {
    String? givenName,
    String? familyName,
    CancelToken? cancelToken,
  }) =>
      _guard(
        () async => _toAuthTokens(
          await _api.signInWithApple(
            AppleSignInRequest(
              idToken: idToken,
              authorizationCode: authCode,
              nonce: nonce,
              deviceId: deviceId,
              deviceLabel: deviceLabel,
              countryCode: countryCode,
              givenName: givenName,
              familyName: familyName,
              timeZone: await _zone(),
            ),
            cancelToken: cancelToken,
          ),
        ),
      );

  /// POST /auth/sign-out
  Future<void> signOut({CancelToken? cancelToken}) => _guard(() => _api.signOut(cancelToken: cancelToken));

  /// POST /auth/refresh
  Future<RefreshedTokens> refresh(String refreshToken, String deviceId, {CancelToken? cancelToken}) => _guard(() async {
        final r = await _api.refresh(
          RefreshTokenRequest(refreshToken: refreshToken, deviceId: deviceId),
          cancelToken: cancelToken,
        );
        return (accessToken: r.accessToken, refreshToken: r.refreshToken);
      });

  /// POST /auth/recovery/claim
  Future<RefreshedTokens> recoveryClaim(
    String recoveryToken,
    String newEmail,
    String deviceId,
    String deviceLabel, {
    CancelToken? cancelToken,
  }) =>
      _guard(() async {
        final r = await _api.recoveryClaim(
          RecoveryClaimRequest(
            recoveryToken: recoveryToken,
            newEmail: newEmail,
            deviceId: deviceId,
            deviceLabel: deviceLabel,
          ),
          cancelToken: cancelToken,
        );
        return (accessToken: r.accessToken, refreshToken: r.refreshToken);
      });

  /// POST /auth/password/sign-in
  Future<AuthTokens> passwordSignIn(
    String email,
    String password,
    String deviceId,
    String deviceLabel, {
    CancelToken? cancelToken,
  }) =>
      _guard(
        () async => _toAuthTokens(
          await _api.passwordSignIn(
            PasswordSignInRequest(
              email: email,
              password: password,
              deviceId: deviceId,
              deviceLabel: deviceLabel,
            ),
            cancelToken: cancelToken,
          ),
        ),
      );

  /// POST /auth/password — set/change the signed-in user's password.
  /// [deviceId] keeps this device signed in (the server signs out the rest).
  Future<void> setPassword(String password, {String? deviceId, CancelToken? cancelToken}) => _guard(
        () => _api.setPassword(
          SetPasswordRequest(password: password, deviceId: deviceId),
          cancelToken: cancelToken,
        ),
      );

  /// POST /auth/password/reset
  Future<void> resetPassword(
    String email,
    String code,
    String newPassword, {
    CancelToken? cancelToken,
  }) =>
      _guard(
        () => _api.resetPassword(
          ResetPasswordRequest(email: email, code: code, newPassword: newPassword),
          cancelToken: cancelToken,
        ),
      );

  /// GET /account/identities
  Future<List<AccountIdentity>> getIdentities({CancelToken? cancelToken}) =>
      _guard(() async => (await _api.getIdentities(cancelToken: cancelToken)).identities);

  /// POST /account/identities/google
  Future<List<AccountIdentity>> linkGoogle(String idToken, {CancelToken? cancelToken}) => _guard(
        () async =>
            (await _api.linkGoogle(LinkGoogleIdentityRequest(idToken: idToken), cancelToken: cancelToken)).identities,
      );

  /// POST /account/identities/apple — [nonce] is the raw nonce.
  Future<List<AccountIdentity>> linkApple(
    String idToken,
    String authorizationCode,
    String nonce, {
    CancelToken? cancelToken,
  }) =>
      _guard(
        () async => (await _api.linkApple(
          LinkAppleIdentityRequest(idToken: idToken, authorizationCode: authorizationCode, nonce: nonce),
          cancelToken: cancelToken,
        ))
            .identities,
      );

  /// DELETE /account/identities/{provider}
  Future<List<AccountIdentity>> unlinkIdentity(String provider, {CancelToken? cancelToken}) =>
      _guard(() async => (await _api.unlinkIdentity(provider, cancelToken: cancelToken)).identities);

  /// POST /account/identities/email/start — emails a code to [email]; the
  /// email is written in the app's language.
  Future<void> startEmailIdentity(String email, {CancelToken? cancelToken}) => _guard(
        () => _api.startEmailIdentity(
          StartEmailIdentityRequest(email: email, language: _language?.call()),
          cancelToken: cancelToken,
        ),
      );

  /// POST /account/identities/email/complete
  Future<List<AccountIdentity>> completeEmailIdentity(
    String email,
    String code,
    String password, {
    CancelToken? cancelToken,
  }) =>
      _guard(
        () async => (await _api.completeEmailIdentity(
          CompleteEmailIdentityRequest(email: email, code: code, password: password),
          cancelToken: cancelToken,
        ))
            .identities,
      );

  /// POST /auth/social/link/code — [email] only for a Hide My Email ticket.
  /// The email is written in the app's language.
  Future<Duration> sendSocialLinkCode(String ticket, {String? email, CancelToken? cancelToken}) => _guard(
        () async => Duration(
          seconds: (await _api.sendSocialLinkCode(
            SocialLinkCodeRequest(ticket: ticket, email: email, language: _language?.call()),
            cancelToken: cancelToken,
          ))
              .expiresInSeconds,
        ),
      );

  /// POST /auth/social/link/verify
  Future<AuthTokens> verifySocialLink(
    String ticket,
    String code,
    String deviceId,
    String deviceLabel, {
    CancelToken? cancelToken,
  }) =>
      _guard(
        () async => _toAuthTokens(
          await _api.verifySocialLink(
            SocialLinkVerifyRequest(
              ticket: ticket,
              code: code,
              deviceId: deviceId,
              deviceLabel: deviceLabel,
              timeZone: await _zone(),
            ),
            cancelToken: cancelToken,
          ),
        ),
      );

  /// POST /auth/social/link/separate
  Future<AuthTokens> createSeparateSocialAccount(
    String ticket,
    String deviceId,
    String deviceLabel, {
    CancelToken? cancelToken,
  }) =>
      _guard(
        () async => _toAuthTokens(
          await _api.createSeparateSocialAccount(
            SocialLinkSeparateRequest(ticket: ticket, deviceId: deviceId, deviceLabel: deviceLabel),
            cancelToken: cancelToken,
          ),
        ),
      );

  // ── Internals ─────────────────────────────────────────────────────────────

  /// An IANA zone id (`Africa/Cairo`, `UTC`) or null: unknown, failed, or not
  /// the shape of one. The time zone is optional; a failure never blocks
  /// signing in.
  Future<String?> _zone() async {
    try {
      final zone = (await _timeZone?.call())?.trim();
      if (zone == null || !_ianaZone.hasMatch(zone)) return null;
      return zone;
    } on Object catch (_) {
      return null;
    }
  }

  static final _ianaZone = RegExp(r'^[A-Za-z][A-Za-z0-9_+\-]*(/[A-Za-z0-9_+\-]+){0,2}$');

  Future<T> _guard<T>(Future<T> Function() run) async {
    try {
      return await run();
    } on ApiException catch (e) {
      throw _toAuthException(e);
    }
  }

  AuthTokens _toAuthTokens(AuthTokensResponse r) => (
        accessToken: r.accessToken,
        refreshToken: r.refreshToken,
        userId: r.userId,
        isNewUser: r.isNewUser,
        linkedExisting: r.linkedExisting,
      );

  static AccountLinkOffer _toOffer(AccountLinkChallenge c) => AccountLinkOffer(
        ticket: c.ticket,
        provider: LinkProvider.fromWire(c.provider),
        hiddenEmail: c.reason == AccountLinkReason.hiddenEmail,
        email: c.email,
        accountSince: c.accountSince,
        signInMethods: c.signInMethods,
        hasPassword: c.hasPassword,
        providerAlreadyLinked: c.providerAlreadyLinked,
        linkedProviderEmail: c.linkedProviderEmail,
        expiresIn: Duration(seconds: c.expiresInSeconds),
      );

  AuthException _toAuthException(ApiException e) {
    if (e.statusCode == 423) {
      final retryAfter = e.retryAfterSeconds ?? 60;
      return AuthException(
        code: 'account_locked',
        message: authStrings.current.errorLockedFor(retryAfter),
        statusCode: 423,
        retryAfterSeconds: retryAfter,
      );
    }
    if (AccountLinkChallenge.tryFromError(e.details) case final challenge?) {
      return AuthException(
        code: e.code,
        message: authStrings.current.errorConflict,
        statusCode: e.statusCode,
        linkOffer: _toOffer(challenge),
      );
    }
    // Use generic message; never echo server text (may contain PII). The code
    // stays the server's, since callers branch on names like EmailRegistered;
    // only the message falls back to the status when the name is not one we
    // know (CountryDenied → 403 → "Access denied.").
    final message = _messageFromCode(e.code) ?? _messageFromCode(ApiException.codeForStatus(e.statusCode));
    return AuthException(
      code: e.code,
      message: message ?? authStrings.current.errorUnexpected,
      statusCode: e.statusCode,
      retryAfterSeconds: e.retryAfterSeconds,
      attemptsLeft: e.attemptsLeft,
    );
  }

  /// The user-facing message for an API error [code], in the active language, or null for a code this
  /// adapter does not know. Infrastructure reads the module bundle synchronously (`authStrings.current`),
  /// as its docs allow outside presentation.
  String? _messageFromCode(String code) {
    final m = authStrings.current;
    return switch (code) {
      'invalid_request' => m.errorInvalidRequest,
      'unauthorized' => m.errorUnauthorized,
      'forbidden' => m.errorForbidden,
      'not_found' => m.errorNotFound,
      'conflict' => m.errorConflict,
      'validation_error' => m.errorValidation,
      'account_locked' => m.errorLocked,
      'rate_limited' || 'RateLimitExceeded' => m.errorRateLimited,
      'server_error' => m.errorServer,
      'otp_expired' => m.errorOtpExpired,
      'otp_invalid' => m.errorOtpInvalid,
      'IdentityInUse' => m.identity.inUse,
      'ProviderAlreadyLinked' => m.identity.alreadyLinked,
      'LastSignInMethod' => m.identity.lastMethod,
      'EmailInUse' => m.identity.emailInUse,
      'InvalidCode' => m.identity.invalidCode,
      'WeakPassword' => m.identity.weakPassword,
      'InvalidEmail' => m.identity.invalidEmail,
      _ => null,
    };
  }
}

// ── Riverpod provider ────────────────────────────────────────────────────────

final balsmAuthAdapterProvider = Provider<BalsmAuthAdapter>((ref) {
  return BalsmAuthAdapter(
    api: ref.watch(authApiProvider),
    language: ref.watch(apiLanguageProvider),
    timeZone: ref.watch(deviceTimeZoneProvider),
  );
});
