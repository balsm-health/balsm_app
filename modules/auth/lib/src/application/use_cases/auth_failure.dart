import 'package:core/core.dart';

import '../../infrastructure/api/auth_exception.dart';

/// The [AppFailure] for an auth API refusal, shared by sign-in and the
/// account's sign-in methods so a server code means the same thing on both.
///
/// - 409 rules (`IdentityInUse`, `ProviderAlreadyLinked`, `LastSignInMethod`,
///   `EmailInUse`) → [ConflictFailure], whose message names the rule;
/// - a provider token, Apple nonce or emailed code that did not check out
///   (401, or 422 on the account routes) → [UnauthorizedFailure];
/// - refused as sent or for now (`WeakPassword`, `InvalidEmail`, a lock, too
///   many requests) → [ValidationFailure] carrying the server's code;
/// - `CountryDenied` (403) → [GeofenceFailure];
/// - any 404 (`IdentityNotLinked`, a provider switched off, …) →
///   [NotFoundFailure];
/// - anything else → [NetworkFailure].
///
/// The message is the adapter's, already in the app's language; never the
/// server's text.
AppFailure authFailureOf(AuthException e) => switch (e.code) {
      'IdentityInUse' ||
      'ProviderAlreadyLinked' ||
      'LastSignInMethod' ||
      'EmailInUse' ||
      'conflict' =>
        ConflictFailure(e.message),
      'unauthorized' || 'InvalidProviderToken' || 'InvalidCode' => UnauthorizedFailure(e.message),
      'WeakPassword' ||
      'InvalidEmail' ||
      'account_locked' ||
      'RateLimitExceeded' ||
      'rate_limited' =>
        ValidationFailure(e.message, code: e.code),
      'CountryDenied' => GeofenceFailure(e.message),
      'not_found' || 'IdentityNotLinked' => NotFoundFailure(e.message),
      _ when e.statusCode == 404 => NotFoundFailure(e.message),
      _ => NetworkFailure(e.message),
    };
