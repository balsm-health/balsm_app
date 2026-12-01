import 'package:balsm_api/balsm_api.dart' show AccountIdentity;
import 'package:core/core.dart';

import '../../infrastructure/api/auth_exception.dart';
import '../../infrastructure/api/balsm_auth_adapter.dart';

/// A way into the account: the email identity (password or emailed code),
/// Apple, or Google.
enum SignInMethodProvider {
  email('email'),
  apple('apple'),
  google('google');

  const SignInMethodProvider(this.wire);

  /// The API's `provider` value.
  final String wire;
}

/// One sign-in method on the signed-in account.
class SignInMethod {
  const SignInMethod({required this.provider, required this.canDisconnect, this.email});

  final SignInMethodProvider provider;

  /// The address the provider reported, when it gave one. Display only —
  /// never log it.
  final String? email;

  /// False for the account's last remaining method (server rule
  /// `LastSignInMethod`); any other method, email included, can go.
  final bool canDisconnect;
}

/// Lists, connects and disconnects the signed-in user's sign-in methods, and
/// adds email + password to an account that has none.
///
/// Every call answers with the account's methods after the change, so the
/// caller redraws from the result. Failures are values: a 409 becomes
/// [ConflictFailure] whose message names the rule (`IdentityInUse`,
/// `ProviderAlreadyLinked`, `LastSignInMethod`); a 401 [UnauthorizedFailure]
/// (the provider token did not check out); a 404 [NotFoundFailure].
///
/// PHI constraint: never log tokens, codes, nonces or emails.
class SignInMethodsUseCase {
  const SignInMethodsUseCase({required BalsmAuthAdapter adapter}) : _adapter = adapter;

  final BalsmAuthAdapter _adapter;

  Future<AppResult<List<SignInMethod>>> list() => _run(_adapter.getIdentities);

  Future<AppResult<List<SignInMethod>>> connectGoogle({required String idToken}) =>
      _run(() => _adapter.linkGoogle(idToken));

  /// [nonce] is the RAW nonce the Apple request was made with.
  Future<AppResult<List<SignInMethod>>> connectApple({
    required String idToken,
    required String authorizationCode,
    required String nonce,
  }) =>
      _run(() => _adapter.linkApple(idToken, authorizationCode, nonce));

  Future<AppResult<List<SignInMethod>>> disconnect(SignInMethodProvider provider) =>
      _run(() => _adapter.unlinkIdentity(provider.wire));

  /// Step one of adding email + password: the server emails a code to
  /// [email]. Fails with [ConflictFailure] when the mailbox signs in to another
  /// account (`EmailInUse`) or the account already has email
  /// (`ProviderAlreadyLinked`); [ValidationFailure] for a bad address, too many
  /// codes or a lock.
  Future<AppResult<void>> startEmail(String email) async {
    try {
      await _adapter.startEmailIdentity(email.trim());
      return AppResult.success(null);
    } on AuthException catch (e) {
      return AppResult.failure(_failure(e));
    } on Object catch (_) {
      return AppResult.failure(const NetworkFailure());
    }
  }

  /// Step two: redeem the emailed [code] and add the email identity with
  /// [password]. A wrong or expired code is [UnauthorizedFailure]
  /// (`InvalidCode`); a refused password [ValidationFailure] (`WeakPassword`).
  Future<AppResult<List<SignInMethod>>> completeEmail({
    required String email,
    required String code,
    required String password,
  }) =>
      _run(() => _adapter.completeEmailIdentity(email.trim(), code.trim(), password));

  Future<AppResult<List<SignInMethod>>> _run(Future<List<AccountIdentity>> Function() call) async {
    try {
      return AppResult.success(_toMethods(await call()));
    } on AuthException catch (e) {
      return AppResult.failure(_failure(e));
    } on Object catch (_) {
      return AppResult.failure(const NetworkFailure());
    }
  }

  static List<SignInMethod> _toMethods(List<AccountIdentity> identities) => [
        for (final i in identities)
          if (_provider(i.provider) case final provider?)
            SignInMethod(provider: provider, email: i.email, canDisconnect: i.canDisconnect),
      ];

  static SignInMethodProvider? _provider(String wire) {
    for (final p in SignInMethodProvider.values) {
      if (p.wire == wire) return p;
    }
    return null; // A provider this build does not know — skip it.
  }

  static AppFailure _failure(AuthException e) => switch (e.code) {
        'IdentityInUse' ||
        'ProviderAlreadyLinked' ||
        'LastSignInMethod' ||
        'EmailInUse' ||
        'conflict' =>
          ConflictFailure(e.message),
        // A provider token (or Apple nonce), or the emailed code, that did not
        // check out: 422 on the account routes, 401 elsewhere.
        'unauthorized' || 'InvalidProviderToken' || 'InvalidCode' => UnauthorizedFailure(e.message),
        // Refused as sent or for now; the adapter's message says which, in the
        // app's language (a lock names the wait).
        'WeakPassword' ||
        'InvalidEmail' ||
        'account_locked' ||
        'RateLimitExceeded' ||
        'rate_limited' =>
          ValidationFailure(e.message),
        'not_found' => NotFoundFailure(e.message),
        _ => NetworkFailure(e.message),
      };
}
