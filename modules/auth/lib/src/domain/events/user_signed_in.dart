import 'package:core/core.dart';

/// How a Google/Apple sign-in that found an existing account ended, for
/// analytics (`link_outcome`). Constants only: never an address or an id.
enum SignInLinkOutcome {
  /// The server linked Google on its own (a Gmail / Workspace address).
  autoLinked('auto_linked'),

  /// Linked to the existing account after the emailed code.
  linkedByCode('linked_by_code'),

  /// Linked after the code, replacing the account's other Google.
  replaced('replaced'),

  /// A separate, new account instead.
  separate('separate');

  const SignInLinkOutcome(this.wire);

  /// The value sent as `link_outcome`.
  final String wire;
}

/// Emitted when an existing user successfully signs in.
/// PHI constraint: userId and email are NOT included in toJson() log payload.
class UserSignedIn extends AppEvent {
  const UserSignedIn({
    required this.userId,
    required this.email,
    required this.provider,
    this.linkOutcome,
  });

  /// UUIDv7 user identifier. Not serialised to logs.
  final UserId userId;

  /// Email address. Not serialised to logs.
  final String email;

  /// Identity provider: 'email' | 'google' | 'apple'.
  final String provider;

  /// Set when the sign-in went through account linking; null for a plain one.
  final SignInLinkOutcome? linkOutcome;

  @override
  String get eventName => 'user_signed_in';

  @override
  Map<String, dynamic> toJson() => {
        'provider': provider,
        if (linkOutcome case final outcome?) 'link_outcome': outcome.wire,
        // userId and email omitted — PHI constraint FR-047
      };
}
