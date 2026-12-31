import 'package:balsm_api/balsm_api.dart' show OtpPurpose;
import 'package:core/core.dart';

import '../../../auth.dart' show SignUpUseCase, UserSignedUp;
import '../../domain/aggregates/auth_session.dart';
import '../../domain/events/lockout_triggered.dart';
import '../../domain/events/user_signed_in.dart';
import '../../domain/value_objects/account_link_offer.dart';
import '../../infrastructure/api/auth_exception.dart';
import '../../infrastructure/api/balsm_auth_adapter.dart';
import 'account_link_outcome.dart';
import 'auth_failure.dart';

const _kAccessToken = 'balsm.access_token';
const _kRefreshToken = 'balsm.refresh_token';
const _kUserId = 'balsm.user_id';
const _kDeviceId = 'balsm.device_id';

/// Result of a sign-in attempt; carries the session on lockout for UI display.
sealed class SignInResult {
  const SignInResult();
}

class SignInSuccess extends SignInResult {
  const SignInSuccess({this.isNewUser = false, this.linkedExisting = false});

  /// True when this sign-in created the account (first OTP verify / social
  /// sign-up). The UI routes new users to profile setup (where the age gate
  /// runs); returning users skip it.
  final bool isNewUser;

  /// A first Apple/Google sign-in the server linked on its own to the existing
  /// account its verified address (Gmail, iCloud, Outlook…) already signs in
  /// to. The UI says so once.
  final bool linkedExisting;
}

/// A first Apple/Google sign-in found an existing account (409
/// `AccountLinkRequired`). Nothing was created or stored; the person chooses
/// to link ([SignInUseCase.sendLinkCode] → [SignInUseCase.verifyLinkCode]) or
/// to start a separate account ([SignInUseCase.createSeparateAccount]).
class SignInLinkRequired extends SignInResult {
  const SignInLinkRequired(this.offer);
  final AccountLinkOffer offer;
}

class SignInLockout extends SignInResult {
  const SignInLockout({required this.session});
  final LockedOut session;
}

/// Result of [SignInUseCase.goOnline] — a device-only account's OTP verify
/// while asking the server to keep its offline id.
sealed class GoOnlineResult {
  const GoOnlineResult();
}

/// Server kept the device's id: nothing to re-key.
class GoOnlineAdopted extends GoOnlineResult {
  const GoOnlineAdopted();
}

/// New server account under a different id (collision): re-key locally.
class GoOnlineNewId extends GoOnlineResult {
  const GoOnlineNewId(this.userId);
  final String userId;
}

/// The email already had an account; the user must choose merge or discard.
class GoOnlineExistingAccount extends GoOnlineResult {
  const GoOnlineExistingAccount(this.userId);
  final String userId;
}

class GoOnlineLockout extends GoOnlineResult {
  const GoOnlineLockout(this.session);
  final LockedOut session;
}

/// Handles sign-in for all providers (email OTP, Google, Apple).
///
/// Differences from [SignUpUseCase]:
/// - Dispatches [UserSignedIn] (not [UserSignedUp]).
/// - Handles 423 AccountLocked → [LockoutTriggered] event + [SignInLockout] result.
///
/// PHI constraint: never log email or userId; use correlation IDs only.
class SignInUseCase {
  const SignInUseCase({
    required BalsmAuthAdapter adapter,
    required SecureStorageWrapper storage,
    required EventBus eventBus,
  })  : _adapter = adapter,
        _storage = storage,
        _bus = eventBus;

  final BalsmAuthAdapter _adapter;
  final SecureStorageWrapper _storage;
  final EventBus _bus;

  // ── Email OTP flow ────────────────────────────────────────────────────────

  /// The code that follows a failed email+password attempt.
  ///
  /// One entry serves everyone, so this address may or may not have an
  /// account and the caller must not find out: the server sends a code either
  /// way and answers identically. Verifying it signs the owner in or creates
  /// the account, and reports which only afterwards — by which point the
  /// mailbox is proven.
  Future<AppResult<void>> requestContinueOtp(String email, String countryCode) async {
    try {
      await _adapter.requestOtp(email, countryCode, purpose: OtpPurpose.continueFlow);
      return AppResult.success(null);
    } on AuthException catch (e) {
      return AppResult.failure(NetworkFailure(e.message));
    } on Object catch (_) {
      return AppResult.failure(const NetworkFailure());
    }
  }

  /// The code that proves it is them before their account is deleted. Its
  /// email says a deletion was asked for, and its link opens the deletion
  /// screen. An unknown email returns success with no email sent.
  /// Refused while the device holds a device-only account, as [verifyEmailOtp].
  Future<AppResult<void>> requestDeletionOtp(String email, String countryCode) async {
    try {
      if (await _holdsDeviceOnlyAccount()) return AppResult.failure(const ConflictFailure('Device-only account'));
      await _adapter.requestOtp(email, countryCode, purpose: OtpPurpose.deleteAccount);
      return AppResult.success(null);
    } on AuthException catch (e) {
      return AppResult.failure(NetworkFailure(e.message));
    } on Object catch (_) {
      return AppResult.failure(const NetworkFailure());
    }
  }

  /// Step 1 of forgot-password: request a reset code for an existing user.
  /// Email-OTP login was removed, so this is reset-only; the code is submitted
  /// to `resetPassword`. An unknown email returns success with no email sent.
  Future<AppResult<void>> requestEmailOtp(String email, String countryCode) async {
    try {
      await _adapter.requestOtp(email, countryCode, purpose: OtpPurpose.reset);
      return AppResult.success(null);
    } on AuthException catch (e) {
      return AppResult.failure(NetworkFailure(e.message));
    } on Object catch (_) {
      return AppResult.failure(const NetworkFailure());
    }
  }

  /// Step 2: Verify OTP. On 423 returns [AppResult.failure] with a lockout-specific
  /// [NetworkFailure] and fires [LockoutTriggered] on the event bus.
  ///
  /// Refused, like [verifyMagicLink], while the device holds a device-only
  /// account: signing in over it would leave its data under nobody.
  Future<AppResult<SignInResult>> verifyEmailOtp({
    required String email,
    required String code,
  }) async {
    try {
      if (await _holdsDeviceOnlyAccount()) return AppResult.failure(const ConflictFailure('Device-only account'));
      final deviceId = await _ensureDeviceId();
      final deviceLabel = _deviceLabel();

      final tokens = await _adapter.verifyOtp(email, code, deviceId, deviceLabel);

      await _persistTokens(
        accessToken: tokens.accessToken,
        refreshToken: tokens.refreshToken,
        userId: tokens.userId,
      );

      _bus.publish(
        UserSignedIn(
          userId: UserId.value(tokens.userId),
          email: email,
          provider: 'email',
        ),
      );

      return AppResult.success(SignInSuccess(isNewUser: tokens.isNewUser));
    } on AuthException catch (e) {
      if (e.code == 'account_locked') {
        return _handleLockout(e, email);
      }
      return AppResult.failure(NetworkFailure(e.message));
    } on Object catch (_) {
      return AppResult.failure(const NetworkFailure());
    }
  }

  /// Device-only account going online. Persists the session like
  /// [verifyEmailOtp] but leaves publishing [UserSignedIn] to the caller,
  /// which may first need to re-key local data to the returned id.
  Future<AppResult<GoOnlineResult>> goOnline({
    required String email,
    required String code,
    required String clientAccountId,
  }) async {
    try {
      final deviceId = await _ensureDeviceId();
      final r = await _adapter.verifyOtpClaim(email, code, deviceId, _deviceLabel(), clientAccountId);
      // The mode stays deviceOnly here: the caller flips it once local data
      // is re-keyed or merged.
      await _persistTokens(
        accessToken: r.tokens.accessToken,
        refreshToken: r.tokens.refreshToken,
        userId: r.tokens.userId,
        markOnline: false,
      );
      if (!r.tokens.isNewUser) return AppResult.success(GoOnlineExistingAccount(r.tokens.userId));
      if (r.adoptedClientId) return AppResult.success(const GoOnlineAdopted());
      return AppResult.success(GoOnlineNewId(r.tokens.userId));
    } on AuthException catch (e) {
      if (e.code == 'account_locked') {
        final locked = _handleLockout(e, email);
        if (locked.isSuccess && locked.value is SignInLockout) {
          return AppResult.success(GoOnlineLockout((locked.value as SignInLockout).session));
        }
      }
      return AppResult.failure(NetworkFailure(e.message));
    } on Object catch (_) {
      return AppResult.failure(const NetworkFailure());
    }
  }

  /// Magic-link sign-in: redeem the single-use token from the `balsm://auth/link`
  /// deep link for a session. Same persistence + [UserSignedIn] as OTP verify;
  /// the email is unknown here (the token alone identifies the account).
  ///
  /// Refused, with the link left unspent, while the device holds a device-only
  /// account: only [goOnline] moves that account's data to a server account.
  Future<AppResult<SignInResult>> verifyMagicLink({required String token}) async {
    try {
      if (await _holdsDeviceOnlyAccount()) return AppResult.failure(const ConflictFailure('Device-only account'));
      final deviceId = await _ensureDeviceId();
      final deviceLabel = _deviceLabel();

      final tokens = await _adapter.verifyLink(token, deviceId, deviceLabel);

      await _persistTokens(
        accessToken: tokens.accessToken,
        refreshToken: tokens.refreshToken,
        userId: tokens.userId,
      );

      _bus.publish(
        UserSignedIn(
          userId: UserId.value(tokens.userId),
          email: '',
          provider: 'email_link',
        ),
      );

      return AppResult.success(SignInSuccess(isNewUser: tokens.isNewUser));
    } on AuthException catch (e) {
      // 401 is the link itself: used (its code or an earlier tap redeemed the
      // challenge), replaced by a newer code, or expired. Kept apart so the
      // screen can say so instead of "sign in again" (#117).
      if (e.code == 'unauthorized') return AppResult.failure(UnauthorizedFailure(e.message));
      return AppResult.failure(NetworkFailure(e.message));
    } on Object catch (_) {
      return AppResult.failure(const NetworkFailure());
    }
  }

  // ── Email + password ──────────────────────────────────────────────────────

  /// Sign in with email + password. A `401` surfaces as a generic failure (no
  /// account-enumeration); `423` fires [LockoutTriggered] + [SignInLockout].
  Future<AppResult<SignInResult>> passwordSignIn({
    required String email,
    required String password,
  }) async {
    try {
      final deviceId = await _ensureDeviceId();
      final deviceLabel = _deviceLabel();

      final tokens = await _adapter.passwordSignIn(email, password, deviceId, deviceLabel);

      await _persistTokens(
        accessToken: tokens.accessToken,
        refreshToken: tokens.refreshToken,
        userId: tokens.userId,
      );

      _bus.publish(
        UserSignedIn(
          userId: UserId.value(tokens.userId),
          email: email,
          provider: 'email',
        ),
      );

      return AppResult.success(SignInSuccess(isNewUser: tokens.isNewUser));
    } on AuthException catch (e) {
      if (e.code == 'account_locked') return _handleLockout(e, email);
      return AppResult.failure(NetworkFailure(e.message));
    } on Object catch (_) {
      return AppResult.failure(const NetworkFailure());
    }
  }

  /// Reset a forgotten password. Send the code first via [requestEmailOtp]
  /// (forgot-password reuses the OTP-request endpoint).
  Future<AppResult<void>> resetPassword({
    required String email,
    required String code,
    required String newPassword,
  }) async {
    try {
      await _adapter.resetPassword(email, code, newPassword);
      return AppResult.success(null);
    } on AuthException catch (e) {
      return AppResult.failure(NetworkFailure(e.message));
    } on Object catch (_) {
      return AppResult.failure(const NetworkFailure());
    }
  }

  /// Set the account password once a session exists — e.g. right after OTP
  /// verify on the password sign-up path. Authenticated request (the bearer is
  /// attached by the auth interceptor).
  Future<AppResult<void>> setPassword({required String password}) async {
    try {
      await _adapter.setPassword(password, deviceId: await _ensureDeviceId());
      return AppResult.success(null);
    } on AuthException catch (e) {
      return AppResult.failure(NetworkFailure(e.message));
    } on Object catch (_) {
      return AppResult.failure(const NetworkFailure());
    }
  }

  // ── Google ────────────────────────────────────────────────────────────────

  Future<AppResult<SignInResult>> signInWithGoogle({
    required String idToken,
    required String email,
    required String countryCode,
  }) async {
    try {
      final deviceId = await _ensureDeviceId();
      final deviceLabel = _deviceLabel();

      final tokens = await _adapter.signInWithGoogle(idToken, deviceId, deviceLabel, countryCode);

      await _persistTokens(
        accessToken: tokens.accessToken,
        refreshToken: tokens.refreshToken,
        userId: tokens.userId,
      );

      _bus.publish(
        UserSignedIn(
          userId: UserId.value(tokens.userId),
          email: email,
          provider: 'google',
          linkOutcome: tokens.linkedExisting ? SignInLinkOutcome.autoLinked : null,
        ),
      );

      return AppResult.success(SignInSuccess(isNewUser: tokens.isNewUser, linkedExisting: tokens.linkedExisting));
    } on AuthException catch (e) {
      if (e.linkOffer case final offer?) return AppResult.success(SignInLinkRequired(offer));
      if (e.code == 'account_locked') return _handleLockout(e, email);
      return AppResult.failure(_socialFailure(e));
    } on Object catch (_) {
      return AppResult.failure(const NetworkFailure());
    }
  }

  // ── Apple ─────────────────────────────────────────────────────────────────

  Future<AppResult<SignInResult>> signInWithApple({
    required String idToken,
    required String authCode,
    required String nonce,
    required String email,
    required String countryCode,
    String? givenName,
    String? familyName,
  }) async {
    try {
      final deviceId = await _ensureDeviceId();
      final deviceLabel = _deviceLabel();

      // Apple hands the name over on the first authorization only; the server
      // keeps it when this sign-in creates the account.
      final tokens = await _adapter.signInWithApple(
        idToken,
        authCode,
        nonce,
        deviceId,
        deviceLabel,
        countryCode,
        givenName: givenName,
        familyName: familyName,
      );

      await _persistTokens(
        accessToken: tokens.accessToken,
        refreshToken: tokens.refreshToken,
        userId: tokens.userId,
      );

      _bus.publish(
        UserSignedIn(
          userId: UserId.value(tokens.userId),
          email: email,
          provider: 'apple',
          linkOutcome: tokens.linkedExisting ? SignInLinkOutcome.autoLinked : null,
        ),
      );

      return AppResult.success(SignInSuccess(isNewUser: tokens.isNewUser, linkedExisting: tokens.linkedExisting));
    } on AuthException catch (e) {
      if (e.linkOffer case final offer?) return AppResult.success(SignInLinkRequired(offer));
      if (e.code == 'account_locked') return _handleLockout(e, email);
      return AppResult.failure(_socialFailure(e));
    } on Object catch (_) {
      return AppResult.failure(const NetworkFailure());
    }
  }

  // ── Existing account found: link or separate ──────────────────────────────

  /// Emails the code that proves the person owns the account [offer] found.
  /// [email] is the address they typed for a Hide My Email offer; the answer
  /// is [LinkCodeSent] whether or not an account uses it.
  Future<AccountLinkOutcome> sendLinkCode(AccountLinkOffer offer, {String? email}) async {
    try {
      return LinkCodeSent(await _adapter.sendSocialLinkCode(offer.ticket, email: offer.hiddenEmail ? email : null));
    } on AuthException catch (e) {
      return _linkOutcome(e);
    } on Object catch (_) {
      return const LinkNetworkError();
    }
  }

  /// Redeems the emailed [code]: links the provider and signs in to the
  /// existing account, stored like any sign-in. [email] is the account's
  /// address, for the sign-in event only.
  Future<AccountLinkOutcome> verifyLinkCode(AccountLinkOffer offer, {required String code, String? email}) =>
      _linkSession(
        offer,
        // A correct code replaces the account's other account of this provider.
        outcome: offer.providerAlreadyLinked ? SignInLinkOutcome.replaced : SignInLinkOutcome.linkedByCode,
        email: email,
        call: (deviceId) => _adapter.verifySocialLink(offer.ticket, code, deviceId, _deviceLabel()),
      );

  /// Creates a new, empty account that signs in with the provider only; the
  /// existing account is not touched.
  Future<AccountLinkOutcome> createSeparateAccount(AccountLinkOffer offer) => _linkSession(
        offer,
        outcome: SignInLinkOutcome.separate,
        call: (deviceId) => _adapter.createSeparateSocialAccount(offer.ticket, deviceId, _deviceLabel()),
      );

  Future<AccountLinkOutcome> _linkSession(
    AccountLinkOffer offer, {
    required Future<AuthTokens> Function(String deviceId) call,
    required SignInLinkOutcome outcome,
    String? email,
  }) async {
    try {
      final tokens = await call(await _ensureDeviceId());
      await _persistTokens(accessToken: tokens.accessToken, refreshToken: tokens.refreshToken, userId: tokens.userId);
      _bus.publish(
        UserSignedIn(
          userId: UserId.value(tokens.userId),
          email: email ?? '',
          provider: offer.provider.name,
          linkOutcome: outcome,
        ),
      );
      return LinkSignedIn(isNewUser: tokens.isNewUser);
    } on AuthException catch (e) {
      return _linkOutcome(e);
    } on Object catch (_) {
      return const LinkNetworkError();
    }
  }

  /// A link call's refusal, by kind. The adapter already folded every 423 into
  /// `account_locked` with its Retry-After.
  static AccountLinkOutcome _linkOutcome(AuthException e) => switch (e.code) {
        'account_locked' || 'AccountLocked' => LinkLocked(Duration(seconds: e.retryAfterSeconds ?? 15 * 60)),
        'RateLimitExceeded' || 'rate_limited' => LinkRateLimited(Duration(seconds: e.retryAfterSeconds ?? 30)),
        'InvalidCode' => LinkWrongCode(e.attemptsLeft),
        'LinkExpired' || 'gone' => const LinkExpired(),
        'ProviderAlreadyLinked' => const LinkConflict(identityInUse: false),
        'IdentityInUse' => const LinkConflict(identityInUse: true),
        'InvalidEmail' => const LinkInvalidEmail(),
        _ when e.statusCode == 401 => LinkWrongCode(e.attemptsLeft),
        _ when e.statusCode == 404 => const LinkUnavailable(),
        _ when e.statusCode == 410 => const LinkExpired(),
        _ => const LinkNetworkError(),
      };

  // ── Helpers ───────────────────────────────────────────────────────────────

  /// The Apple/Google exchange's refusals, by kind, so the screen can say
  /// "unavailable" (any 404: not offered, e.g. switched off for new accounts;
  /// 403 CountryDenied) or "failed" (the token or nonce did not check out).
  /// Same mapping as the account's sign-in methods ([authFailureOf]).
  AppFailure _socialFailure(AuthException e) => authFailureOf(e);

  AppResult<SignInResult> _handleLockout(AuthException e, String email) {
    // Parse seconds from message: "...in X seconds."
    final secondsMatch = RegExp(r'in (\d+) seconds').firstMatch(e.message);
    final seconds = int.tryParse(secondsMatch?.group(1) ?? '') ?? 60;
    final until = DateTime.now().toUtc().add(Duration(seconds: seconds));

    // Use a hashed/opaque identifier — do not expose raw email.
    final opaqueId = email.hashCode.toRadixString(16);

    _bus.publish(LockoutTriggered(identifier: opaqueId, lockedUntil: until));

    return AppResult.success(
      SignInLockout(session: LockedOut(until: until, identifier: opaqueId)),
    );
  }

  /// The id this device signs in and out with (created on first use). Sent
  /// with POST /auth/password so the server keeps this device signed in.
  Future<String> deviceId() => _ensureDeviceId();

  Future<String> _ensureDeviceId() async {
    final existing = await _storage.readToken(_kDeviceId);
    if (existing != null && existing.isNotEmpty) return existing;
    final id = UuidV7.generate().toString();
    await _storage.writeToken(_kDeviceId, id);
    return id;
  }

  Future<bool> _holdsDeviceOnlyAccount() async =>
      AccountMode.fromWire(await _storage.readToken(kAccountModeKey)) == AccountMode.deviceOnly;

  String _deviceLabel() => 'Balsm Flutter App';

  /// Stores the session. Every ordinary sign-in also writes
  /// `balsm.account_mode = online`: a session with server tokens is an online
  /// account, whatever a previous device-only account left behind — a stale
  /// `deviceOnly` would make the interceptor refuse every request and boot
  /// this account to the offline Unlock screen. Only [goOnline] passes
  /// [markOnline] false (its caller flips the mode after moving local data).
  Future<void> _persistTokens({
    required String accessToken,
    required String refreshToken,
    required String userId,
    bool markOnline = true,
  }) async {
    await Future.wait([
      _storage.writeToken(_kAccessToken, accessToken),
      _storage.writeToken(_kRefreshToken, refreshToken),
      _storage.writeToken(_kUserId, userId),
      if (markOnline) _storage.writeToken(kAccountModeKey, AccountMode.online.wire),
    ]);
  }
}
