/// What a step of linking Apple/Google to an existing account came to
/// ([SignInUseCase.sendLinkCode], [SignInUseCase.verifyLinkCode],
/// [SignInUseCase.createSeparateAccount]). Every refusal the server can give
/// has its own case, so the screens never parse codes or messages.
library;

import 'sign_in_use_case.dart' show SignInUseCase;

sealed class AccountLinkOutcome {
  const AccountLinkOutcome();
}

/// A code was emailed (or, for a Hide My Email address no account uses,
/// deliberately not — the answer is the same). It lives for [expiresIn].
final class LinkCodeSent extends AccountLinkOutcome {
  const LinkCodeSent(this.expiresIn);
  final Duration expiresIn;
}

/// Linked and signed in (or a separate account created): the session is
/// stored. [isNewUser] is true for the separate account.
final class LinkSignedIn extends AccountLinkOutcome {
  const LinkSignedIn({required this.isNewUser});
  final bool isNewUser;
}

/// 401 `InvalidCode`: the code did not match; [attemptsLeft] when the server
/// said how many tries remain.
final class LinkWrongCode extends AccountLinkOutcome {
  const LinkWrongCode(this.attemptsLeft);
  final int? attemptsLeft;
}

/// 423: three wrong codes paused linking; try again after [retryAfter].
final class LinkLocked extends AccountLinkOutcome {
  const LinkLocked(this.retryAfter);
  final Duration retryAfter;
}

/// 429: one code per 30 seconds, five per ticket; wait [retryAfter].
final class LinkRateLimited extends AccountLinkOutcome {
  const LinkRateLimited(this.retryAfter);
  final Duration retryAfter;
}

/// 410 `LinkExpired`: the ten minutes ran out; start over from the provider.
final class LinkExpired extends AccountLinkOutcome {
  const LinkExpired();
}

/// 409: this provider account now signs in to another Balsm account
/// ([identityInUse] true, `IdentityInUse`), or — from a server older than
/// replace-on-link — the account already has a different one of this provider
/// ([identityInUse] false, `ProviderAlreadyLinked`).
final class LinkConflict extends AccountLinkOutcome {
  const LinkConflict({required this.identityInUse});
  final bool identityInUse;
}

/// 400 `InvalidEmail`: the address typed for a Hide My Email ticket.
final class LinkInvalidEmail extends AccountLinkOutcome {
  const LinkInvalidEmail();
}

/// 404: not offered (the separate-account route switched off).
final class LinkUnavailable extends AccountLinkOutcome {
  const LinkUnavailable();
}

/// No answer, or one this flow does not know: nothing changed; try again.
final class LinkNetworkError extends AccountLinkOutcome {
  const LinkNetworkError();
}
