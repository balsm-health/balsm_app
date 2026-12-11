import 'package:balsm_api/balsm_api.dart' show AccountIdentity;
import 'package:core/core.dart';

import '../../i18n/strings.dart';
import '../../infrastructure/api/auth_exception.dart';
import '../../infrastructure/api/balsm_auth_adapter.dart';
import 'auth_failure.dart';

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
  const SignInMethod({required this.provider, required this.canDisconnect, this.email, this.hasPassword});

  final SignInMethodProvider provider;

  /// The address the provider reported, when it gave one. Display only —
  /// never log it.
  final String? email;

  /// False for the account's last remaining method (server rule
  /// `LastSignInMethod`); any other method, email included, can go.
  final bool canDisconnect;

  /// For the email identity: whether a password is set. False for the
  /// passwordless email identity a Google / Apple sign-up gets, so the row can
  /// offer Set password. Null when the server does not say (older server):
  /// treat as unknown and offer nothing new.
  final bool? hasPassword;
}

/// Lists, connects and disconnects the signed-in user's sign-in methods, and
/// adds email + password to an account that has none.
///
/// Every call answers with the account's methods after the change, so the
/// caller redraws from the result. Failures are values: a 409 becomes
/// [ConflictFailure] whose message names the rule (`IdentityInUse`,
/// `ProviderAlreadyLinked`, `LastSignInMethod`); a 401 [UnauthorizedFailure]
/// (the provider token did not check out); any 404 [NotFoundFailure] (see
/// [authFailureOf]).
///
/// PHI constraint: never log tokens, codes, nonces or emails.
class SignInMethodsUseCase {
  const SignInMethodsUseCase({required BalsmAuthAdapter adapter, Future<String> Function()? deviceId})
      : _adapter = adapter,
        _deviceId = deviceId;

  final BalsmAuthAdapter _adapter;

  /// The id this device signed in with (`SignInUseCase.deviceId`), sent with
  /// [setPassword] so the server keeps this device signed in.
  final Future<String> Function()? _deviceId;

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

  /// Sets a password on the signed-in account (POST /auth/password), for the
  /// passwordless email identity a Google / Apple sign-up has. It sends this
  /// device's id, so the server signs out only the other devices. A refused
  /// password is [ValidationFailure] (`WeakPassword`): the server answers a
  /// bare 400 ProblemDetails, with no code, for it. A 404 (no email identity)
  /// is [NotFoundFailure], a 401 [UnauthorizedFailure]. The caller re-reads
  /// [list] afterwards: this call answers no identities.
  Future<AppResult<void>> setPassword(String password) async {
    try {
      await _adapter.setPassword(password, deviceId: await _deviceId?.call());
      return AppResult.success(null);
    } on AuthException catch (e) {
      if (e.statusCode == 400 && (e.code == 'invalid_request' || e.code == 'validation_error')) {
        return AppResult.failure(ValidationFailure(authStrings.current.identity.weakPassword, code: 'WeakPassword'));
      }
      return AppResult.failure(_failure(e));
    } on Object catch (_) {
      return AppResult.failure(const NetworkFailure());
    }
  }

  Future<AppResult<List<SignInMethod>>> _run(Future<List<AccountIdentity>> Function() call) async {
    try {
      return AppResult.success(_toMethods(await call()));
    } on AuthException catch (e) {
      return AppResult.failure(_failure(e));
    } on Object catch (_) {
      return AppResult.failure(const NetworkFailure());
    }
  }

  static List<SignInMethod> _toMethods(List<AccountIdentity> identities) => identities
      .map(
        (i) => switch (_provider(i.provider)) {
          final provider? => SignInMethod(
              provider: provider,
              email: i.email,
              canDisconnect: i.canDisconnect,
              hasPassword: i.hasPassword,
            ),
          null => null,
        },
      )
      .nonNulls
      .toList();

  // Null for a provider this build does not know — skip it.
  static SignInMethodProvider? _provider(String wire) =>
      SignInMethodProvider.values.where((p) => p.wire == wire).firstOrNull;

  static AppFailure _failure(AuthException e) => authFailureOf(e);
}
