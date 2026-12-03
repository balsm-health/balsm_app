import 'package:balsm_api/balsm_api.dart' show DeletionReauth;
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// A sign-in provider the person can re-authenticate with before deleting.
enum DeletionReauthProvider { apple, google }

/// Outcome of asking a provider for a fresh sign-in.
sealed class SocialReauthResult {
  const SocialReauthResult();
}

/// The provider signed the person in again. [proof] carries a token: never log it.
final class SocialReauthProof extends SocialReauthResult {
  const SocialReauthProof(this.proof);
  final DeletionReauth proof;
}

/// The person closed the provider sheet. Not an error: show nothing.
final class SocialReauthCancelled extends SocialReauthResult {
  const SocialReauthCancelled();
}

/// The provider flow failed.
final class SocialReauthFailed extends SocialReauthResult {
  const SocialReauthFailed();
}

/// Re-authentication before a deletion request: a recent sign-in proves the
/// person holding the phone owns the account.
///
/// `deletion` cannot depend on `auth`, so the app shell binds this over the same
/// credential ports sign-in uses (Apple with a fresh raw nonce, Google).
abstract interface class DeletionReauthPort {
  /// False for device-only accounts, which have no identity to prove: the
  /// sheet never opens for them. Every other account is asked by the server
  /// (403 `ReauthRequired`), which lists the methods it can use — an account
  /// with no password proves it with a code sent to its email.
  bool get isRequired;

  /// Providers this build can run on this device, in the order drawn. The
  /// sheet offers one only when the server also lists it for this account
  /// (the 403 `methods`): sign-in flags do not apply here, since an account
  /// that has an Apple or Google identity must be able to prove it.
  List<DeletionReauthProvider> get providers;

  Future<SocialReauthResult> obtain(DeletionReauthProvider provider);
}

class _PasswordOnlyReauthPort implements DeletionReauthPort {
  const _PasswordOnlyReauthPort();

  @override
  bool get isRequired => true;

  @override
  List<DeletionReauthProvider> get providers => const [];

  @override
  Future<SocialReauthResult> obtain(DeletionReauthProvider provider) async => const SocialReauthFailed();
}

/// Overridden by the app shell. The default still asks for the password:
/// re-auth is never skipped by forgetting to bind it.
final deletionReauthPortProvider = Provider<DeletionReauthPort>((ref) => const _PasswordOnlyReauthPort());
