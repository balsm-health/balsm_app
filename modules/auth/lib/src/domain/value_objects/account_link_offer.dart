/// The provider a first Apple/Google sign-in came from.
enum LinkProvider {
  google,
  apple;

  /// `google` / `apple` on the wire; anything else reads as Google.
  static LinkProvider fromWire(String raw) => raw == 'apple' ? apple : google;

  /// The brand name people see ("Google", "Apple"), never translated.
  String get displayName => switch (this) { google => 'Google', apple => 'Apple' };
}

/// A first Apple/Google sign-in whose person may already have a Balsm account
/// (409 `AccountLinkRequired`). Nothing was created: the person chooses to link
/// the provider to that account (after an emailed code) or to start a separate
/// one. [ticket] carries the provider sign-in to those calls.
///
/// PHI: [email] and [linkedProviderEmail] are personal data; never log them.
class AccountLinkOffer {
  const AccountLinkOffer({
    required this.ticket,
    required this.provider,
    required this.expiresIn,
    this.hiddenEmail = false,
    this.email,
    this.accountSince,
    this.signInMethods = const [],
    this.hasPassword = false,
    this.providerAlreadyLinked = false,
    this.linkedProviderEmail,
  });

  final String ticket;
  final LinkProvider provider;

  /// Apple's Hide My Email: the relay address cannot match an account, so the
  /// person is asked whether they have one, and which email it uses.
  final bool hiddenEmail;

  /// The existing account's email; null when [hiddenEmail].
  final String? email;

  /// The month the existing account was created.
  final DateTime? accountSince;

  /// How the existing account signs in today: `email`, `google`, `apple`.
  final List<String> signInMethods;

  /// Whether its `email` method has a password.
  final bool hasPassword;

  /// The account already has a different account of [provider] linked; it can
  /// have one, so linking replaces it (after the emailed code).
  final bool providerAlreadyLinked;

  /// That other account's email, masked by the server (`ja•••8@…`).
  final String? linkedProviderEmail;

  /// How long the ticket lives (10 minutes).
  final Duration expiresIn;
}
