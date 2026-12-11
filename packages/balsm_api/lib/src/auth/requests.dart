/// PHI constraint (all auth DTOs): never log or stringify these — they
/// carry emails, device identifiers, and tokens.
library;

/// Why an OTP email is requested.
///
/// [continueFlow] is the merged entry: the code that follows a failed
/// email+password attempt, for an address that may or may not have an account.
/// The server sends it either way and never says which — that is the point.
/// [reset] keeps its own path for forgot-password, where the server stays
/// silent for an address it does not know.
enum OtpPurpose {
  continueFlow,

  /// The sign-up screen. Sent like [continueFlow], except while the server
  /// holds sign-up strict (an email quota or abuse switch, flipped server-side):
  /// then an address that already has an account gets 409 `EmailRegistered`
  /// and no email. Servers older than the switch answer 400 `InvalidPurpose`.
  signUp,
  reset,

  /// Proving it is them before deleting their account. The server words the
  /// email accordingly, and sends nothing for an address with no account.
  deleteAccount;

  /// The spelling the server expects. `continue` is a Dart keyword, so the
  /// enum value cannot simply be named after it.
  String get wireName => switch (this) {
        continueFlow => 'continue',
        signUp => 'signup',
        reset => 'reset',
        deleteAccount => 'delete',
      };
}

class RequestOtpRequest {
  const RequestOtpRequest({
    required this.email,
    required this.countryCode,
    required this.purpose,
    this.language,
  });
  final String email;
  final String countryCode;
  final OtpPurpose purpose;

  /// The app's language (`ar`, `en`), which the email is written in. Omitted
  /// when unknown; the server then falls back to English.
  final String? language;
  Map<String, dynamic> toJson() => {
        'email': email,
        'country_code': countryCode,
        'purpose': purpose.wireName,
        if (language != null) 'language': language,
      };
}

class VerifyOtpRequest {
  const VerifyOtpRequest({
    required this.email,
    required this.code,
    required this.deviceId,
    required this.deviceLabel,
    this.clientAccountId,
  });
  final String email;
  final String code;
  final String deviceId;
  final String deviceLabel;

  /// Offline-created account id the server may adopt (new emails only).
  final String? clientAccountId;

  Map<String, dynamic> toJson() => {
        'email': email,
        'code': code,
        'device_id': deviceId,
        'device_label': deviceLabel,
        if (clientAccountId != null) 'client_account_id': clientAccountId,
      };
}

/// POST /auth/otp/verify-link — the magic sign-in link's single-use token
/// (extracted from the `balsm://auth/link?t=` deep link). No email: the token
/// alone identifies the challenge server-side.
class VerifyLinkRequest {
  const VerifyLinkRequest({
    required this.token,
    required this.deviceId,
    required this.deviceLabel,
  });
  final String token;
  final String deviceId;
  final String deviceLabel;
  Map<String, dynamic> toJson() => {
        'token': token,
        'device_id': deviceId,
        'device_label': deviceLabel,
      };
}

/// POST /auth/google — the Google ID token obtained natively.
///
/// [countryCode] is the jurisdiction the account is being created under; the
/// server geofences on it and stamps it on a first-time account, so it is
/// required on every call (not only sign-up).
class GoogleSignInRequest {
  const GoogleSignInRequest({
    required this.idToken,
    required this.deviceId,
    required this.deviceLabel,
    required this.countryCode,
    this.timeZone,
  });
  final String idToken;
  final String deviceId;
  final String deviceLabel;
  final String countryCode;

  /// The device's IANA time zone (`Africa/Cairo`), so the "Google/Apple was
  /// linked" email states the time where the person is. Omitted when unknown.
  final String? timeZone;
  Map<String, dynamic> toJson() => {
        'id_token': idToken,
        'device_id': deviceId,
        'device_label': deviceLabel,
        'country_code': countryCode,
        if (timeZone != null) 'time_zone': timeZone,
      };
}

/// POST /auth/apple — the Apple ID token plus its authorization code.
///
/// The server only validates the ID token today; [authorizationCode] is sent so
/// it can be exchanged for an Apple refresh token when account deletion ships
/// (Apple requires token revocation on delete).
class AppleSignInRequest {
  const AppleSignInRequest({
    required this.idToken,
    required this.authorizationCode,
    required this.nonce,
    required this.deviceId,
    required this.deviceLabel,
    required this.countryCode,
    this.givenName,
    this.familyName,
    this.timeZone,
  });
  final String idToken;
  final String authorizationCode;

  /// The RAW nonce; the server hashes it (SHA-256 hex) and compares it with the
  /// ID token's `nonce` claim. Never log it.
  final String nonce;
  final String deviceId;
  final String deviceLabel;
  final String countryCode;

  /// The name Apple hands the app on the first authorization only (it is not
  /// in the ID token). The server saves it to the profile when this sign-in
  /// creates the account. Omitted when Apple gave none.
  final String? givenName;
  final String? familyName;

  /// The device's IANA time zone (`Africa/Cairo`), so the "Google/Apple was
  /// linked" email states the time where the person is. Omitted when unknown.
  final String? timeZone;
  Map<String, dynamic> toJson() => {
        'id_token': idToken,
        'authorization_code': authorizationCode,
        'nonce': nonce,
        'device_id': deviceId,
        'device_label': deviceLabel,
        'country_code': countryCode,
        if (givenName case final given? when given.trim().isNotEmpty) 'given_name': given,
        if (familyName case final family? when family.trim().isNotEmpty) 'family_name': family,
        if (timeZone != null) 'time_zone': timeZone,
      };
}

class RefreshTokenRequest {
  const RefreshTokenRequest({required this.refreshToken, required this.deviceId});
  final String refreshToken;
  final String deviceId;
  Map<String, dynamic> toJson() => {'refresh_token': refreshToken, 'device_id': deviceId};
}

class RecoveryClaimRequest {
  const RecoveryClaimRequest({
    required this.recoveryToken,
    required this.newEmail,
    required this.deviceId,
    required this.deviceLabel,
  });
  final String recoveryToken;
  final String newEmail;
  final String deviceId;
  final String deviceLabel;
  Map<String, dynamic> toJson() => {
        'recovery_token': recoveryToken,
        'new_email': newEmail,
        'device_id': deviceId,
        'device_label': deviceLabel,
      };
}

class PasswordSignInRequest {
  const PasswordSignInRequest({
    required this.email,
    required this.password,
    required this.deviceId,
    required this.deviceLabel,
  });
  final String email;
  final String password;
  final String deviceId;
  final String deviceLabel;
  Map<String, dynamic> toJson() => {
        'email': email,
        'password': password,
        'device_id': deviceId,
        'device_label': deviceLabel,
      };
}

/// POST /auth/password. The server signs out every device except [deviceId]
/// (the id this device signed in with); without it the current device is
/// signed out too.
class SetPasswordRequest {
  const SetPasswordRequest({required this.password, this.deviceId});
  final String password;
  final String? deviceId;
  Map<String, dynamic> toJson() => {'password': password, if (deviceId != null) 'device_id': deviceId};
}

class ResetPasswordRequest {
  const ResetPasswordRequest({
    required this.email,
    required this.code,
    required this.newPassword,
  });
  final String email;
  final String code;
  final String newPassword;
  Map<String, dynamic> toJson() => {'email': email, 'code': code, 'new_password': newPassword};
}

/// POST /account/identities/google — connect Google to the signed-in user.
class LinkGoogleIdentityRequest {
  const LinkGoogleIdentityRequest({required this.idToken});
  final String idToken;
  Map<String, dynamic> toJson() => {'id_token': idToken};
}

/// POST /account/identities/apple — connect Apple to the signed-in user.
/// [nonce] is the RAW nonce; the server compares its SHA-256 hex with the
/// token's `nonce` claim.
class LinkAppleIdentityRequest {
  const LinkAppleIdentityRequest({required this.idToken, required this.authorizationCode, required this.nonce});
  final String idToken;
  final String authorizationCode;
  final String nonce;
  Map<String, dynamic> toJson() => {'id_token': idToken, 'authorization_code': authorizationCode, 'nonce': nonce};
}

/// POST /account/identities/email/start — email a code to [email] so it can be
/// added, with a password, to the signed-in account. [language] picks the
/// email's language.
class StartEmailIdentityRequest {
  const StartEmailIdentityRequest({required this.email, this.language});
  final String email;
  final String? language;
  Map<String, dynamic> toJson() => {'email': email, if (language != null) 'language': language};
}

/// POST /account/identities/email/complete — the emailed [code] and the
/// [password] to sign in with. Never log any of them.
class CompleteEmailIdentityRequest {
  const CompleteEmailIdentityRequest({required this.email, required this.code, required this.password});
  final String email;
  final String code;
  final String password;
  Map<String, dynamic> toJson() => {'email': email, 'code': code, 'password': password};
}

/// POST /auth/social/link/code — email a code that proves the person owns the
/// existing account the [ticket] points at.
///
/// [email] only for a `hidden_email` ticket (Apple's Hide My Email): the address
/// the person says their account uses. The server answers the same whether or
/// not an account uses it, and sends nothing when none does.
class SocialLinkCodeRequest {
  const SocialLinkCodeRequest({required this.ticket, this.email, this.language});
  final String ticket;
  final String? email;

  /// The app's language (`ar`, `en`), which the email is written in.
  final String? language;
  Map<String, dynamic> toJson() => {
        'ticket': ticket,
        if (email != null) 'email': email,
        if (language != null) 'language': language,
      };
}

/// POST /auth/social/link/verify — redeem the emailed code: links the provider
/// to the existing account and signs this device in to it.
class SocialLinkVerifyRequest {
  const SocialLinkVerifyRequest({
    required this.ticket,
    required this.code,
    required this.deviceId,
    required this.deviceLabel,
    this.timeZone,
  });
  final String ticket;
  final String code;
  final String deviceId;
  final String deviceLabel;

  /// The device's IANA time zone (`Africa/Cairo`), so the "Google/Apple was
  /// linked" email states the time where the person is. Omitted when unknown.
  final String? timeZone;
  Map<String, dynamic> toJson() => {
        'ticket': ticket,
        'code': code,
        'device_id': deviceId,
        'device_label': deviceLabel,
        if (timeZone != null) 'time_zone': timeZone,
      };
}

/// POST /auth/social/link/separate — create a new, empty account that signs in
/// with the provider only; the existing account is not touched.
class SocialLinkSeparateRequest {
  const SocialLinkSeparateRequest({required this.ticket, required this.deviceId, required this.deviceLabel});
  final String ticket;
  final String deviceId;
  final String deviceLabel;
  Map<String, dynamic> toJson() => {
        'ticket': ticket,
        'device_id': deviceId,
        'device_label': deviceLabel,
      };
}
