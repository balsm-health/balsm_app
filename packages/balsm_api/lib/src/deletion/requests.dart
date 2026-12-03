/// Proof of a recent sign-in, sent with a deletion request.
///
/// Holds a password or a provider ID token: never log it, never put it in an
/// analytics prop, and drop it as soon as the request is sent.
sealed class DeletionReauth {
  const DeletionReauth();

  Map<String, dynamic> toJson();
}

/// Email-identity accounts: the account password.
final class PasswordReauth extends DeletionReauth {
  const PasswordReauth(this.password);

  final String password;

  @override
  Map<String, dynamic> toJson() => {'method': 'password', 'password': password};

  @override
  String toString() => 'PasswordReauth(•••)';
}

/// Sign in with Apple: the ID token and the raw nonce whose SHA-256 Apple
/// embedded in it.
final class AppleReauth extends DeletionReauth {
  const AppleReauth({required this.idToken, required this.nonce});

  final String idToken;
  final String nonce;

  @override
  Map<String, dynamic> toJson() => {'method': 'apple', 'id_token': idToken, 'nonce': nonce};

  @override
  String toString() => 'AppleReauth(•••)';
}

/// Google sign-in: the ID token.
final class GoogleReauth extends DeletionReauth {
  const GoogleReauth({required this.idToken});

  final String idToken;

  @override
  Map<String, dynamic> toJson() => {'method': 'google', 'id_token': idToken};

  @override
  String toString() => 'GoogleReauth(•••)';
}

/// A 6-digit code the server emailed for this (`POST /account/deletion/reauth-code`).
/// Single use, short-lived; never log it.
final class EmailCodeReauth extends DeletionReauth {
  const EmailCodeReauth(this.code);

  final String code;

  @override
  Map<String, dynamic> toJson() => {'method': 'email_code', 'code': code};

  @override
  String toString() => 'EmailCodeReauth(•••)';
}
