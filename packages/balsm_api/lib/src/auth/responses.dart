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
    this.linkedExisting = false,
  });

  factory AuthTokensResponse.fromJson(Map<String, dynamic> json) => AuthTokensResponse(
        accessToken: json['access_token'] as String,
        refreshToken: json['refresh_token'] as String,
        userId: json['user_id'] as String,
        isNewUser: (json['is_new_user'] as bool?) ?? false,
        adoptedClientId: (json['adopted_client_id'] as bool?) ?? false,
        linkedExisting: (json['linked_existing'] as bool?) ?? false,
      );

  final String accessToken;
  final String refreshToken;
  final String userId;
  final bool isNewUser;

  /// Whether the server kept the client-supplied `client_account_id` as the
  /// account's id (see [VerifyOtpRequest.clientAccountId]).
  final bool adoptedClientId;

  /// A first Apple/Google sign-in that the server linked on its own to the
  /// account its verified address (Gmail / Workspace, iCloud, Outlook…)
  /// already signs in to ([isNewUser] is false).
  final bool linkedExisting;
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
        identities: (json['identities'] as List<dynamic>? ?? const [])
            .map((e) => AccountIdentity.fromJson(e as Map<String, dynamic>))
            .toList(),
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

/// Why a first Apple/Google sign-in stopped at "you already have an account".
enum AccountLinkReason {
  /// The provider's verified email is an existing account's email.
  emailMatch,

  /// Apple's Hide My Email: the relay address cannot match, so the person is
  /// asked whether they have an account.
  hiddenEmail;

  static AccountLinkReason fromWire(Object? raw) => raw == 'hidden_email' ? hiddenEmail : emailMatch;
}

/// The `link` object of a 409 `AccountLinkRequired` from POST /auth/google or
/// /auth/apple. Nothing was created; [ticket] carries the provider sign-in
/// (and Apple's name) to the link endpoints.
///
/// PHI: holds an email; never log or stringify it.
class AccountLinkChallenge {
  const AccountLinkChallenge({
    required this.ticket,
    required this.reason,
    required this.provider,
    this.email,
    this.accountSince,
    this.signInMethods = const [],
    this.hasPassword = false,
    this.providerAlreadyLinked = false,
    this.linkedProviderEmail,
    this.expiresInSeconds = 600,
  });

  factory AccountLinkChallenge.fromJson(Map<String, dynamic> json) => AccountLinkChallenge(
        ticket: json['ticket'] as String,
        reason: AccountLinkReason.fromWire(json['reason']),
        provider: (json['provider'] as String?) ?? 'google',
        email: json['email'] as String?,
        accountSince: _yearMonth(json['account_since']),
        signInMethods: List<String>.unmodifiable(
          (json['sign_in_methods'] as List<dynamic>? ?? const []).whereType<String>(),
        ),
        hasPassword: json['has_password'] == true,
        providerAlreadyLinked: json['provider_already_linked'] == true,
        linkedProviderEmail: json['linked_provider_email'] as String?,
        expiresInSeconds: (json['expires_in_seconds'] as num?)?.toInt() ?? 600,
      );

  /// The challenge in a refusal, or null when [details] (an `error` object) is
  /// not an `AccountLinkRequired` with a usable `link`.
  static AccountLinkChallenge? tryFromError(Map<String, dynamic>? details) {
    if (details == null || details['code'] != 'AccountLinkRequired') return null;
    final link = details['link'];
    if (link is! Map<String, dynamic> || link['ticket'] is! String) return null;
    return AccountLinkChallenge.fromJson(link);
  }

  /// `yyyy-MM` → the first of that month (UTC); null when absent or malformed.
  static DateTime? _yearMonth(Object? raw) {
    if (raw is! String) return null;
    final m = RegExp(r'^(\d{4})-(\d{2})$').firstMatch(raw);
    if (m == null) return null;
    final month = int.parse(m.group(2)!); // the pattern matched two digits
    if (month < 1 || month > 12) return null;
    return DateTime.utc(int.parse(m.group(1)!), month);
  }

  final String ticket;
  final AccountLinkReason reason;

  /// `google` or `apple`.
  final String provider;

  /// The existing account's email (`email_match`); null for `hidden_email`.
  final String? email;

  /// The month the existing account was created.
  final DateTime? accountSince;

  /// How the existing account signs in today (`email`, `google`, `apple`).
  final List<String> signInMethods;
  final bool hasPassword;

  /// The account already has a different account of this provider linked.
  final bool providerAlreadyLinked;

  /// That other provider account's email, masked by the server.
  final String? linkedProviderEmail;
  final int expiresInSeconds;
}

/// POST /auth/social/link/code — how long the emailed code lives.
class SocialLinkCodeResponse {
  const SocialLinkCodeResponse({required this.expiresInSeconds});

  factory SocialLinkCodeResponse.fromJson(Map<String, dynamic> json) =>
      SocialLinkCodeResponse(expiresInSeconds: (json['expires_in_seconds'] as num?)?.toInt() ?? 600);

  final int expiresInSeconds;
}
