import '../../balsm_api.dart' show VerifyOtpRequest;
import 'requests.dart' show VerifyOtpRequest;

/// Auth token payloads. The wire body is enveloped (`{ data: { access_token,
/// … } }`); `DioAuthApi` unwraps the envelope, so these `fromJson` factories
/// receive the inner `data` map with the token fields at the top level.
class AuthTokensResponse {
  const AuthTokensResponse({
    required this.accessToken,
    required this.refreshToken,
    required this.userId,
    this.isNewUser = false,
    this.adoptedClientId = false,
  });

  factory AuthTokensResponse.fromJson(Map<String, dynamic> json) => AuthTokensResponse(
        accessToken: json['access_token'] as String,
        refreshToken: json['refresh_token'] as String,
        userId: json['user_id'] as String,
        isNewUser: (json['is_new_user'] as bool?) ?? false,
        adoptedClientId: (json['adopted_client_id'] as bool?) ?? false,
      );

  final String accessToken;
  final String refreshToken;
  final String userId;
  final bool isNewUser;

  /// Whether the server kept the client-supplied `client_account_id` as the
  /// account's id (see [VerifyOtpRequest.clientAccountId]).
  final bool adoptedClientId;
}

class RefreshedTokensResponse {
  const RefreshedTokensResponse({
    required this.accessToken,
    required this.refreshToken,
  });

  factory RefreshedTokensResponse.fromJson(Map<String, dynamic> json) => RefreshedTokensResponse(
        accessToken: json['access_token'] as String,
        refreshToken: json['refresh_token'] as String,
      );

  final String accessToken;
  final String refreshToken;
}

/// One sign-in method on the account (`provider` is `email`, `apple` or
/// `google`). [email] may be null (Apple private relay withheld, etc.).
class AccountIdentity {
  const AccountIdentity({
    required this.provider,
    required this.canDisconnect,
    this.email,
    this.linkedAt,
    this.hasPassword,
  });

  factory AccountIdentity.fromJson(Map<String, dynamic> json) => AccountIdentity(
        provider: json['provider'] as String,
        email: json['email'] as String?,
        linkedAt: DateTime.tryParse((json['linked_at'] as String?) ?? ''),
        canDisconnect: (json['can_disconnect'] as bool?) ?? false,
        hasPassword: json['has_password'] as bool?,
      );

  final String provider;
  final String? email;
  final DateTime? linkedAt;
  final bool canDisconnect;

  /// Whether this identity signs in with a password: true only for `email`
  /// with one set. Null when the server is older than the field (unknown).
  final bool? hasPassword;
}

/// GET/POST/DELETE /account/identities* — the account's sign-in methods after
/// the call (the inner `data` map: `{identities: [...]}`).
class AccountIdentitiesResponse {
  const AccountIdentitiesResponse({required this.identities});

  factory AccountIdentitiesResponse.fromJson(Map<String, dynamic> json) => AccountIdentitiesResponse(
        identities: [
          for (final e in (json['identities'] as List<dynamic>? ?? const []))
            AccountIdentity.fromJson(e as Map<String, dynamic>),
        ],
      );

  final List<AccountIdentity> identities;
}

/// POST /account/identities/email/start — how long the emailed code lives
/// (the inner `data` map).
class EmailIdentityStartResponse {
  const EmailIdentityStartResponse({required this.expiresInSeconds});

  factory EmailIdentityStartResponse.fromJson(Map<String, dynamic> json) =>
      EmailIdentityStartResponse(expiresInSeconds: (json['expires_in_seconds'] as num?)?.toInt() ?? 600);

  final int expiresInSeconds;
}

/// GET /auth/providers — whether this server accepts Sign in with Apple and
/// with Google (the inner `data` map). A provider the answer leaves out is off.
class AuthProvidersResponse {
  const AuthProvidersResponse({required this.apple, required this.google});

  factory AuthProvidersResponse.fromJson(Map<String, dynamic> json) =>
      AuthProvidersResponse(apple: json['apple'] == true, google: json['google'] == true);

  final bool apple;
  final bool google;
}
