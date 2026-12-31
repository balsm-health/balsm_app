import 'dart:convert';

import 'package:auth/auth.dart';
import 'package:auth/src/application/use_cases/auth_failure.dart';
import 'package:auth/src/i18n/strings.dart';
import 'package:auth/src/infrastructure/api/auth_exception.dart';
import 'package:auth/src/infrastructure/api/balsm_auth_adapter.dart';
import 'package:balsm_api/balsm_api.dart';
import 'package:core/core.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/recording_auth_api.dart';

/// The use cases over the real adapter, with only the HTTP API faked.
const _serverError = ApiException(code: 'server_error', statusCode: 500);
const _locked = ApiException(code: 'account_locked', statusCode: 423, retryAfterSeconds: 90);
const _linkRequired = ApiException(
  code: 'AccountLinkRequired',
  statusCode: 409,
  details: {
    'code': 'AccountLinkRequired',
    'link': {'ticket': 'tk', 'reason': 'verified_email', 'provider': 'google'},
  },
);

void main() {
  late RecordingAuthApi api;
  late FakeSecureStorage storage;
  late List<AppEvent> events;
  late BalsmAuthAdapter adapter;
  late SignInUseCase signIn;
  late SignUpUseCase signUp;
  late SignInMethodsUseCase methods;
  late RecoveryClaimUseCase recovery;

  setUp(() {
    api = RecordingAuthApi();
    storage = FakeSecureStorage();
    final bus = EventBus();
    events = [];
    bus.events.listen(events.add);
    adapter = BalsmAuthAdapter(api: api, language: () => 'ar', timeZone: () async => ' Africa/Cairo ');
    signIn = SignInUseCase(adapter: adapter, storage: storage, eventBus: bus);
    signUp = SignUpUseCase(adapter: adapter, storage: storage, eventBus: bus);
    methods = SignInMethodsUseCase(adapter: adapter, deviceId: signIn.deviceId);
    recovery = RecoveryClaimUseCase(adapter: adapter, storage: storage, eventBus: bus);
  });

  Future<void> flush() => Future<void>.delayed(Duration.zero);

  Map<String, Future<AppResult<Object?>> Function()> operations() => {
        'continue code': () => signIn.requestContinueOtp('e', 'EG'),
        'deletion code': () => signIn.requestDeletionOtp('e', 'EG'),
        'reset code': () => signIn.requestEmailOtp('e', 'EG'),
        'verify code': () => signIn.verifyEmailOtp(email: 'e', code: 'c'),
        'go online': () => signIn.goOnline(email: 'e', code: 'c', clientAccountId: 'local'),
        'magic link': () => signIn.verifyMagicLink(token: 't'),
        'password sign-in': () => signIn.passwordSignIn(email: 'e', password: 'p'),
        'password reset': () => signIn.resetPassword(email: 'e', code: 'c', newPassword: 'p'),
        'set password': () => signIn.setPassword(password: 'p'),
        'google sign-in': () => signIn.signInWithGoogle(idToken: 't', email: 'e', countryCode: 'EG'),
        'apple sign-in': () =>
            signIn.signInWithApple(idToken: 't', authCode: 'a', nonce: 'n', email: 'e', countryCode: 'EG'),
        'sign-up code': () => signUp.requestEmailOtp('e', 'EG'),
        'sign-up verify': () => signUp.verifyEmailOtp(email: 'e', code: 'c', countryCode: 'EG'),
        'google sign-up': () => signUp.signUpWithGoogle(idToken: 't', countryCode: 'EG', email: 'e'),
        'apple sign-up': () =>
            signUp.signUpWithApple(idToken: 't', authCode: 'a', nonce: 'n', countryCode: 'EG', email: 'e'),
        'list methods': methods.list,
        'start email': () => methods.startEmail('e'),
        'set method password': () => methods.setPassword('p'),
        'recovery claim': () => recovery(recoveryToken: 'r', newEmail: 'e', deviceId: 'd', deviceLabel: 'l'),
      };

  group('a sign-in link on a device with a device-only account', () {
    setUp(() async {
      await storage.writeToken('balsm.user_id', 'device-id');
      await storage.writeToken(kAccountModeKey, AccountMode.deviceOnly.wire);
    });

    test('is refused', () async {
      expect((await signIn.verifyMagicLink(token: 't')).error, isA<ConflictFailure>());
    });

    test('leaves the stored account as it was', () async {
      await signIn.verifyMagicLink(token: 't');
      expect(await storage.readToken('balsm.user_id'), 'device-id');
    });

    test('stores no session', () async {
      await signIn.verifyMagicLink(token: 't');
      expect(await storage.readToken('balsm.access_token'), isNull);
    });

    test('never reaches the server', () async {
      await signIn.verifyMagicLink(token: 't');
      expect(api.calls, isEmpty);
    });
  });

  group('an emailed code on a device with a device-only account', () {
    setUp(() async {
      await storage.writeToken('balsm.user_id', 'device-id');
      await storage.writeToken(kAccountModeKey, AccountMode.deviceOnly.wire);
    });

    test('is not asked for to delete another account', () async {
      expect((await signIn.requestDeletionOtp('e', 'EG')).error, isA<ConflictFailure>());
    });

    test('is not sent then', () async {
      await signIn.requestDeletionOtp('e', 'EG');
      expect(api.calls, isEmpty);
    });

    test('is refused', () async {
      expect((await signIn.verifyEmailOtp(email: 'e', code: 'c')).error, isA<ConflictFailure>());
    });

    test('leaves the stored account as it was', () async {
      await signIn.verifyEmailOtp(email: 'e', code: 'c');
      expect(await storage.readToken('balsm.user_id'), 'device-id');
    });
  });

  test('every operation turns a server refusal and a crash into a failure, and stores no session', () async {
    for (final MapEntry(key: name, value: run) in operations().entries) {
      for (final error in <Exception>[_serverError, Exception('boom')]) {
        api.errors.add(error);

        final result = await run();

        expect(result.isFailure, isTrue, reason: '$name / $error');
        expect(await storage.readToken('balsm.access_token'), isNull, reason: name);
      }
    }
    await flush();
    expect(events, isEmpty);
  });

  test('every code request and password call succeeds when the server accepts it', () async {
    for (final run in <Future<AppResult<Object?>> Function()>[
      () => signIn.requestContinueOtp('e', 'EG'),
      () => signIn.requestDeletionOtp('e', 'EG'),
      () => signIn.requestEmailOtp('e', 'EG'),
      () => signIn.resetPassword(email: 'e', code: 'c', newPassword: 'p'),
      () => signIn.setPassword(password: 'p'),
      () => methods.startEmail(' e '),
      () => methods.setPassword('p'),
    ]) {
      expect((await run()).isSuccess, isTrue);
    }
    expect(
      api.requests.whereType<RequestOtpRequest>().map((r) => (r.purpose, r.language)),
      [(OtpPurpose.continueFlow, 'ar'), (OtpPurpose.deleteAccount, 'ar'), (OtpPurpose.reset, 'ar')],
    );
    final id = await signIn.deviceId();
    expect(id, isNotEmpty);
    expect(api.requests.whereType<SetPasswordRequest>().map((r) => r.deviceId), [id, id]);
  });

  test('a sign-up creates the device id once, stores the session and says which provider', () async {
    expect(
      (await signUp.signUpWithApple(idToken: 't', authCode: 'a', nonce: 'n', countryCode: 'EG', email: 'e')).isSuccess,
      isTrue,
    );
    final id = await storage.readToken('balsm.device_id');
    expect((await signUp.signUpWithGoogle(idToken: 't', countryCode: 'EG', email: 'e')).isSuccess, isTrue);
    await flush();

    expect(await storage.readToken('balsm.device_id'), id);
    expect(await storage.readToken('balsm.refresh_token'), 'rt');
    expect(events.whereType<UserSignedUp>().map((e) => e.provider), ['apple', 'google']);
    expect(api.requests.whereType<AppleSignInRequest>().single.timeZone, 'Africa/Cairo');
  });

  test('a password sign-in stores an online session', () async {
    final result = await signIn.passwordSignIn(email: 'e', password: 'p');
    await flush();

    expect(result.value, isA<SignInSuccess>());
    expect(await storage.readToken(kAccountModeKey), AccountMode.online.wire);
    expect(events.single, isA<UserSignedIn>());
  });

  test('a magic link signs in without an email; a spent one is unauthorized', () async {
    expect((await signIn.verifyMagicLink(token: 't')).value, isA<SignInSuccess>());
    await flush();
    expect((events.single as UserSignedIn).provider, 'email_link');

    api.errors.add(const ApiException(code: 'unauthorized', statusCode: 401));
    expect((await signIn.verifyMagicLink(token: 't')).error, isA<UnauthorizedFailure>());
  });

  test('a lock answers with when to try again, on every sign-in path', () async {
    for (final run in <Future<AppResult<SignInResult>> Function()>[
      () => signIn.passwordSignIn(email: 'e', password: 'p'),
      () => signIn.signInWithGoogle(idToken: 't', email: 'e', countryCode: 'EG'),
      () => signIn.signInWithApple(idToken: 't', authCode: 'a', nonce: 'n', email: 'e', countryCode: 'EG'),
    ]) {
      api.errors.add(_locked);

      final lockout = (await run()).value as SignInLockout;

      final wait = lockout.session.until.difference(DateTime.now().toUtc()).inSeconds;
      expect(wait, inInclusiveRange(80, 90));
      expect(lockout.session.identifier, isNot('e'));
    }
    await flush();
    expect(events.whereType<LockoutTriggered>(), hasLength(3));
  });

  test('a device-only account going online learns what happened to its id', () async {
    Future<Object?> goOnline() async => (await signIn.goOnline(email: 'e', code: 'c', clientAccountId: 'local')).value;

    api.tokens = const AuthTokensResponse(accessToken: 'at', refreshToken: 'rt', userId: 'u1');
    expect(
      await goOnline(),
      isA<GoOnlineExistingAccount>().having((r) => r.userId, 'userId', 'u1'),
    );

    api.tokens = const AuthTokensResponse(
      accessToken: 'at',
      refreshToken: 'rt',
      userId: 'u2',
      isNewUser: true,
      adoptedClientId: true,
    );
    expect(await goOnline(), isA<GoOnlineAdopted>());

    api.tokens = const AuthTokensResponse(accessToken: 'at', refreshToken: 'rt', userId: 'u3', isNewUser: true);
    expect(await goOnline(), isA<GoOnlineNewId>().having((r) => r.userId, 'userId', 'u3'));

    api.errors.add(_locked);
    expect(await goOnline(), isA<GoOnlineLockout>());
    expect(await storage.readToken(kAccountModeKey), isNull);
    expect(api.requests.whereType<VerifyOtpRequest>().last.clientAccountId, 'local');
  });

  test('a social sign-in the server linked says so', () async {
    api.tokens = const AuthTokensResponse(accessToken: 'at', refreshToken: 'rt', userId: 'u1', linkedExisting: true);

    await signIn.signInWithGoogle(idToken: 't', email: 'e', countryCode: 'EG');
    final apple = await signIn.signInWithApple(idToken: 't', authCode: 'a', nonce: 'n', email: 'e', countryCode: 'EG');
    await flush();

    expect((apple.value as SignInSuccess).linkedExisting, isTrue);
    expect(
      events.whereType<UserSignedIn>().map((e) => e.linkOutcome),
      [SignInLinkOutcome.autoLinked, SignInLinkOutcome.autoLinked],
    );
  });

  test('a social sign-in that found an account asks; other refusals keep their kind', () async {
    api.errors.addAll([_linkRequired, _linkRequired]);
    final google = await signIn.signInWithGoogle(idToken: 't', email: 'e', countryCode: 'EG');
    final apple = await signIn.signInWithApple(idToken: 't', authCode: 'a', nonce: 'n', email: 'e', countryCode: 'EG');
    expect((google.value as SignInLinkRequired).offer.ticket, 'tk');
    expect((apple.value as SignInLinkRequired).offer.ticket, 'tk');

    api.errors.add(const ApiException(code: 'CountryDenied', statusCode: 403));
    expect((await signIn.signInWithGoogle(idToken: 't', email: 'e', countryCode: 'EG')).error, isA<GeofenceFailure>());
  });

  group('linking to the account found', () {
    AccountLinkOffer offer({bool hidden = false, bool replaces = false}) => AccountLinkOffer(
          ticket: 'tk',
          provider: LinkProvider.apple,
          expiresIn: const Duration(minutes: 10),
          hiddenEmail: hidden,
          providerAlreadyLinked: replaces,
        );

    test('the typed email is sent only for a hidden-email offer', () async {
      final sent = await signIn.sendLinkCode(offer(hidden: true), email: 'typed');
      await signIn.sendLinkCode(offer(), email: 'typed');

      expect((sent as LinkCodeSent).expiresIn, const Duration(seconds: 120));
      expect(api.requests.whereType<SocialLinkCodeRequest>().map((r) => r.email), ['typed', null]);
    });

    test('a code links, or replaces; separate makes a new account', () async {
      expect(await signIn.verifyLinkCode(offer(), code: 'c'), isA<LinkSignedIn>());
      expect(await signIn.verifyLinkCode(offer(replaces: true), code: 'c', email: 'e'), isA<LinkSignedIn>());
      expect(await signIn.createSeparateAccount(offer()), isA<LinkSignedIn>());
      await flush();

      expect(events.whereType<UserSignedIn>().map((e) => e.linkOutcome), [
        SignInLinkOutcome.linkedByCode,
        SignInLinkOutcome.replaced,
        SignInLinkOutcome.separate,
      ]);
      expect(events.whereType<UserSignedIn>().map((e) => e.provider).toSet(), {'apple'});
    });

    test('each refusal keeps its kind, on sending and on verifying', () async {
      final cases = <(ApiException, TypeMatcher<AccountLinkOutcome>)>[
        (_locked, isA<LinkLocked>().having((o) => o.retryAfter, 'wait', const Duration(seconds: 90))),
        (const ApiException(code: 'AccountLocked'), isA<LinkLocked>()),
        (const ApiException(code: 'RateLimitExceeded', statusCode: 429), isA<LinkRateLimited>()),
        (const ApiException(code: 'rate_limited', retryAfterSeconds: 5), isA<LinkRateLimited>()),
        (
          const ApiException(code: 'InvalidCode', statusCode: 401, details: {'attempts_left': 2}),
          isA<LinkWrongCode>().having((o) => o.attemptsLeft, 'left', 2),
        ),
        (const ApiException(code: 'LinkExpired'), isA<LinkExpired>()),
        (const ApiException(code: 'gone'), isA<LinkExpired>()),
        (
          const ApiException(code: 'ProviderAlreadyLinked'),
          isA<LinkConflict>().having((o) => o.identityInUse, 'inUse', isFalse),
        ),
        (
          const ApiException(code: 'IdentityInUse'),
          isA<LinkConflict>().having((o) => o.identityInUse, 'inUse', isTrue),
        ),
        (const ApiException(code: 'InvalidEmail'), isA<LinkInvalidEmail>()),
        (const ApiException(code: 'x', statusCode: 401), isA<LinkWrongCode>()),
        (const ApiException(code: 'x', statusCode: 404), isA<LinkUnavailable>()),
        (const ApiException(code: 'x', statusCode: 410), isA<LinkExpired>()),
        (_serverError, isA<LinkNetworkError>()),
      ];
      for (final (error, matcher) in cases) {
        api.errors.addAll([error, error]);
        expect(await signIn.sendLinkCode(offer()), matcher, reason: error.code);
        expect(await signIn.verifyLinkCode(offer(), code: 'c'), matcher, reason: error.code);
      }
      api.errors.addAll([Exception('boom'), Exception('boom')]);
      expect(await signIn.sendLinkCode(offer()), isA<LinkNetworkError>());
      expect(await signIn.createSeparateAccount(offer()), isA<LinkNetworkError>());
      await flush();
      expect(events, isEmpty);
    });
  });

  test('sign-in methods are listed, connected and removed; unknown providers are skipped', () async {
    api.identities = const [
      AccountIdentity(provider: 'email', canDisconnect: false, hasPassword: true),
      AccountIdentity(provider: 'someday', canDisconnect: true),
    ];

    for (final run in <Future<AppResult<List<SignInMethod>>> Function()>[
      methods.list,
      () => methods.connectGoogle(idToken: 't'),
      () => methods.connectApple(idToken: 't', authorizationCode: 'a', nonce: 'n'),
      () => methods.disconnect(SignInMethodProvider.google),
      () => methods.completeEmail(email: ' e ', code: ' c ', password: 'p'),
    ]) {
      expect((await run()).value.map((m) => m.provider), [SignInMethodProvider.email]);
    }
    expect(api.calls, ['getIdentities', 'linkGoogle', 'linkApple', 'unlinkIdentity', 'completeEmailIdentity']);
  });

  test('the adapter refreshes, signs out and names the time zone only when it is one', () async {
    expect(await adapter.refresh('rt', 'd'), (accessToken: 'at2', refreshToken: 'rt2'));
    await adapter.signOut();
    expect(api.calls, ['refresh', 'signOut']);

    for (final zone in <Future<String?> Function()>[() async => 'not a zone', () async => throw Exception('none')]) {
      await BalsmAuthAdapter(api: api, timeZone: zone).signInWithGoogle('t', 'd', 'l', 'EG');
    }
    expect(api.requests.whereType<GoogleSignInRequest>().map((r) => r.timeZone), [null, null]);
  });

  test('each known server code gets its message, an unknown one the generic one', () async {
    Future<AuthException> refusal(String code) async {
      api.errors.add(ApiException(code: code, statusCode: 418));
      return adapter.signOut().then<AuthException>(
            (_) => throw StateError('expected a refusal'),
            onError: (Object e) => e as AuthException,
          );
    }

    final m = authStrings.current;
    final expected = {
      'invalid_request': m.errorInvalidRequest,
      'unauthorized': m.errorUnauthorized,
      'forbidden': m.errorForbidden,
      'not_found': m.errorNotFound,
      'conflict': m.errorConflict,
      'validation_error': m.errorValidation,
      'account_locked': m.errorLocked,
      'rate_limited': m.errorRateLimited,
      'server_error': m.errorServer,
      'otp_expired': m.errorOtpExpired,
      'otp_invalid': m.errorOtpInvalid,
      'IdentityInUse': m.identity.inUse,
      'ProviderAlreadyLinked': m.identity.alreadyLinked,
      'LastSignInMethod': m.identity.lastMethod,
      'EmailInUse': m.identity.emailInUse,
      'InvalidCode': m.identity.invalidCode,
      'WeakPassword': m.identity.weakPassword,
      'InvalidEmail': m.identity.invalidEmail,
      'something_new': m.errorUnexpected,
    };

    for (final MapEntry(key: code, value: message) in expected.entries) {
      expect((await refusal(code)).message, message, reason: code);
    }
    expect((await refusal('something_new')).toString(), 'AuthException(something_new): ${m.errorUnexpected}');
  });

  test('a 404 under any name reads as not found', () {
    expect(
      authFailureOf(const AuthException(code: 'ProviderOff', message: 'm', statusCode: 404)),
      isA<NotFoundFailure>(),
    );
  });

  test('a recovery token whose access token names no user is refused', () async {
    final payload = base64Url.encode(utf8.encode('[1]'));
    api.errors.clear();
    final claimed = await RecoveryClaimUseCase(
      adapter: BalsmAuthAdapter(api: _ArrayClaims('h.$payload.s')),
      storage: storage,
      eventBus: EventBus(),
    )(recoveryToken: 'r', newEmail: 'e', deviceId: 'd', deviceLabel: 'l');

    expect(claimed.isFailure, isTrue);
    expect(await storage.readToken('balsm.access_token'), isNull);
  });

  test('the age gate still refuses the day before an 18th birthday', () {
    final now = DateTime.now();
    final dob = DateTime(now.year - 18, now.month, now.day + 1);

    expect(AgeGateUseCase().validate(dob).error, isA<AgeGateFailure>());
  });
}

class _ArrayClaims extends RecordingAuthApi {
  _ArrayClaims(this.accessToken);
  final String accessToken;

  @override
  Future<RefreshedTokensResponse> recoveryClaim(RecoveryClaimRequest request, {CancelToken? cancelToken}) async =>
      RefreshedTokensResponse(accessToken: accessToken, refreshToken: 'rt');
}
