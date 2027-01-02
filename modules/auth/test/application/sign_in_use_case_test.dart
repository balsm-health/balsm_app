import 'package:auth/auth.dart';
import 'package:auth/src/infrastructure/api/auth_exception.dart';
import 'package:auth/src/infrastructure/api/balsm_auth_adapter.dart';
import 'package:balsm_api/balsm_api.dart' show OtpPurpose;
import 'package:core/core.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';

class _MockAdapter extends Mock implements BalsmAuthAdapter {}

class _MockStorage extends Mock implements SecureStorageWrapper {}

const _label = 'Balsm Flutter App';
const _at = 'balsm.access_token';
const _rt = 'balsm.refresh_token';
const _uid = 'balsm.user_id';
const _did = 'balsm.device_id';

void main() {
  // mocktail needs a concrete value before `any(named: 'purpose')` can stand
  // in for an enum argument.
  setUpAll(() => registerFallbackValue(OtpPurpose.reset));

  late _MockAdapter adapter;
  late _MockStorage storage;
  late EventBus bus;
  late List<AppEvent> events;
  late SignInUseCase usecase;

  setUp(() {
    adapter = _MockAdapter();
    storage = _MockStorage();
    bus = EventBus();
    events = [];
    bus.events.listen(events.add);
    usecase = SignInUseCase(adapter: adapter, storage: storage, eventBus: bus);

    // Device id already provisioned — avoids the UuidV7 write path.
    when(() => storage.readToken(_did)).thenAnswer((_) async => 'dev-1');
    when(() => storage.readToken(kAccountModeKey)).thenAnswer((_) async => null);
    when(() => storage.writeToken(any(), any())).thenAnswer((_) async {});
  });

  Future<void> flush() => Future<void>.delayed(Duration.zero);

  group('requestContinueOtp', () {
    test('asks for the merged-entry purpose, not reset', () async {
      // The code that follows a failed email+password attempt. The address may
      // or may not have an account; the server sends either way and says
      // nothing about which, which is the only reason the merged screen is
      // safe. Reset is a different purpose with a different rule.
      when(() => adapter.requestOtp('a@b.com', 'EG', purpose: OtpPurpose.continueFlow)).thenAnswer((_) async {});

      final r = await usecase.requestContinueOtp('a@b.com', 'EG');

      expect(r.isSuccess, isTrue);
      verify(() => adapter.requestOtp('a@b.com', 'EG', purpose: OtpPurpose.continueFlow)).called(1);
    });

    test('a transport failure is reported, not swallowed', () async {
      when(() => adapter.requestOtp('a@b.com', 'EG', purpose: OtpPurpose.continueFlow))
          .thenThrow(const AuthException(code: 'network', message: 'no route'));

      final r = await usecase.requestContinueOtp('a@b.com', 'EG');

      expect(r.isFailure, isTrue);
    });
  });

  group('verifyEmailOtp', () {
    test('success persists tokens and publishes UserSignedIn(email)', () async {
      when(() => adapter.verifyOtp('a@b.com', '123456', 'dev-1', _label)).thenAnswer(
        (_) async => (accessToken: 'AT', refreshToken: 'RT', userId: 'U1', isNewUser: false, linkedExisting: false),
      );

      final r = await usecase.verifyEmailOtp(email: 'a@b.com', code: '123456');
      await flush();

      expect(r.isSuccess, isTrue);
      expect(r.value, isA<SignInSuccess>());
      verify(() => storage.writeToken(_at, 'AT')).called(1);
      verify(() => storage.writeToken(_rt, 'RT')).called(1);
      verify(() => storage.writeToken(_uid, 'U1')).called(1);
      final signedIn = events.whereType<UserSignedIn>().single;
      expect(signedIn.provider, 'email');
    });

    test('423 account_locked returns SignInLockout + fires LockoutTriggered', () async {
      when(() => adapter.verifyOtp(any(), any(), any(), any())).thenThrow(
        const AuthException(
          code: 'account_locked',
          message: 'Account temporarily locked. Try again in 90 seconds.',
        ),
      );

      final r = await usecase.verifyEmailOtp(email: 'a@b.com', code: '000000');
      await flush();

      expect(r.isSuccess, isTrue);
      final res = r.value;
      expect(res, isA<SignInLockout>());
      final until = (res as SignInLockout).session.until;
      final now = DateTime.now().toUtc();
      expect(until.isAfter(now.add(const Duration(seconds: 80))), isTrue);
      expect(until.isBefore(now.add(const Duration(seconds: 100))), isTrue);
      expect(events.whereType<LockoutTriggered>().length, 1);
      // No session persisted on lockout.
      verifyNever(() => storage.writeToken(_at, any()));
    });

    test('other AuthException maps to NetworkFailure', () async {
      when(() => adapter.verifyOtp(any(), any(), any(), any())).thenThrow(
        const AuthException(code: 'otp_invalid', message: 'Incorrect code.'),
      );

      final r = await usecase.verifyEmailOtp(email: 'a@b.com', code: 'xxxxxx');

      expect(r.isFailure, isTrue);
      expect(r.error, isA<NetworkFailure>());
    });

    test('unexpected error maps to NetworkFailure', () async {
      when(() => adapter.verifyOtp(any(), any(), any(), any())).thenThrow(Exception('boom'));

      final r = await usecase.verifyEmailOtp(email: 'a@b.com', code: 'xxxxxx');

      expect(r.isFailure, isTrue);
      expect(r.error, isA<NetworkFailure>());
    });
  });

  group('verifyMagicLink', () {
    test('a refused link is told apart from a network failure (#117)', () async {
      when(() => adapter.verifyLink(any(), any(), any()))
          .thenThrow(const AuthException(code: 'unauthorized', message: 'Authentication required.'));

      final r = await usecase.verifyMagicLink(token: 'spent');

      r.fold((_) => fail('a refused link must not sign in'), (f) => expect(f, isA<UnauthorizedFailure>()));
    });

    test('other failures stay network failures', () async {
      when(() => adapter.verifyLink(any(), any(), any()))
          .thenThrow(const AuthException(code: 'server_error', message: 'A server error occurred.'));

      final r = await usecase.verifyMagicLink(token: 'tok');

      r.fold((_) => fail('a failed redeem must not sign in'), (f) => expect(f, isA<NetworkFailure>()));
    });
  });

  group('account mode', () {
    // A device-only account left on this phone must never make a server
    // session look device-only: every request would be refused locally and
    // the next boot would land on the offline Unlock screen.
    test('every ordinary sign-in marks the account online', () async {
      const tokens = (accessToken: 'AT', refreshToken: 'RT', userId: 'U1', isNewUser: false, linkedExisting: false);
      when(() => adapter.verifyOtp(any(), any(), any(), any())).thenAnswer((_) async => tokens);
      when(() => adapter.passwordSignIn(any(), any(), any(), any())).thenAnswer((_) async => tokens);
      when(() => adapter.verifyLink(any(), any(), any())).thenAnswer((_) async => tokens);
      when(() => adapter.signInWithGoogle(any(), any(), any(), any())).thenAnswer((_) async => tokens);
      when(() => adapter.signInWithApple(any(), any(), any(), any(), any(), any())).thenAnswer((_) async => tokens);

      await usecase.verifyEmailOtp(email: 'a@b.com', code: '123456');
      await usecase.passwordSignIn(email: 'a@b.com', password: 'pw-12345678');
      await usecase.verifyMagicLink(token: 'tok');
      await usecase.signInWithGoogle(idToken: 'id', email: 'a@b.com', countryCode: 'EG');
      await usecase.signInWithApple(idToken: 'id', authCode: 'c', nonce: 'n', email: 'a@b.com', countryCode: 'EG');

      verify(() => storage.writeToken(kAccountModeKey, AccountMode.online.wire)).called(5);
    });
  });

  group('requestEmailOtp', () {
    test('success forwards email + country with reset purpose', () async {
      when(() => adapter.requestOtp('a@b.com', 'EG', purpose: OtpPurpose.reset)).thenAnswer((_) async {});

      final r = await usecase.requestEmailOtp('a@b.com', 'EG');

      expect(r.isSuccess, isTrue);
      verify(() => adapter.requestOtp('a@b.com', 'EG', purpose: OtpPurpose.reset)).called(1);
    });

    test('AuthException maps to NetworkFailure', () async {
      when(() => adapter.requestOtp('a@b.com', 'EG', purpose: OtpPurpose.reset)).thenThrow(
        const AuthException(code: 'rate_limited', message: 'Too many.'),
      );

      final r = await usecase.requestEmailOtp('a@b.com', 'EG');

      expect(r.isFailure, isTrue);
      expect(r.error, isA<NetworkFailure>());
    });
  });

  group('signInWithGoogle', () {
    test('success persists tokens and publishes UserSignedIn(google)', () async {
      when(() => adapter.signInWithGoogle('idtok', 'dev-1', _label, 'EG')).thenAnswer(
        (_) async => (accessToken: 'AT', refreshToken: 'RT', userId: 'U9', isNewUser: false, linkedExisting: false),
      );

      final r = await usecase.signInWithGoogle(idToken: 'idtok', email: 'g@b.com', countryCode: 'EG');
      await flush();

      expect(r.value, isA<SignInSuccess>());
      verify(() => storage.writeToken(_uid, 'U9')).called(1);
      expect(events.whereType<UserSignedIn>().single.provider, 'google');
    });

    test('forwards the account country to the adapter', () async {
      when(() => adapter.signInWithGoogle(any(), any(), any(), any())).thenAnswer(
        (_) async => (accessToken: 'AT', refreshToken: 'RT', userId: 'U9', isNewUser: true, linkedExisting: false),
      );

      await usecase.signInWithGoogle(idToken: 'idtok', email: 'g@b.com', countryCode: 'SA');
      await flush();

      verify(() => adapter.signInWithGoogle('idtok', 'dev-1', _label, 'SA')).called(1);
    });

    // The exchange's refusals reach the screen as distinct failure types, so it
    // can say "unavailable" or "failed" instead of a generic server message.
    for (final (code, type) in [
      ('not_found', NotFoundFailure),
      ('unauthorized', UnauthorizedFailure),
      ('CountryDenied', GeofenceFailure),
      // Named refusals map as they do for Connected accounts.
      ('InvalidProviderToken', UnauthorizedFailure),
      ('RateLimitExceeded', ValidationFailure),
      ('IdentityInUse', ConflictFailure),
    ]) {
      test('$code from the exchange is reported as $type', () async {
        when(() => adapter.signInWithGoogle(any(), any(), any(), any()))
            .thenThrow(AuthException(code: code, message: 'm'));

        final r = await usecase.signInWithGoogle(idToken: 'idtok', email: '', countryCode: 'EG');

        expect(r.error.runtimeType, type);
        expect(r.error.message, 'm');
      });
    }

    test('any 404 from the exchange is reported as NotFoundFailure', () async {
      when(() => adapter.signInWithGoogle(any(), any(), any(), any()))
          .thenThrow(const AuthException(code: 'SocialSignInDisabled', message: 'm', statusCode: 404));

      final r = await usecase.signInWithGoogle(idToken: 'idtok', email: '', countryCode: 'EG');

      expect(r.error, isA<NotFoundFailure>());
    });
  });

  group('signInWithApple', () {
    test('success persists tokens and publishes UserSignedIn(apple)', () async {
      when(() => adapter.signInWithApple('idtok', 'authcode', 'raw-n', 'dev-1', _label, 'EG')).thenAnswer(
        (_) async => (accessToken: 'AT', refreshToken: 'RT', userId: 'U7', isNewUser: true, linkedExisting: false),
      );

      final r = await usecase.signInWithApple(
        idToken: 'idtok',
        authCode: 'authcode',
        nonce: 'raw-n',
        email: 'a@privaterelay.appleid.com',
        countryCode: 'EG',
      );
      await flush();

      expect(r.value, isA<SignInSuccess>());
      expect((r.value as SignInSuccess).isNewUser, isTrue);
      verify(() => storage.writeToken(_uid, 'U7')).called(1);
      expect(events.whereType<UserSignedIn>().single.provider, 'apple');
    });

    test('passes the name Apple gave on the first authorization', () async {
      when(
        () => adapter.signInWithApple(
          'idtok',
          'authcode',
          'raw-n',
          'dev-1',
          _label,
          'EG',
          givenName: 'Layla',
          familyName: 'Hassan',
        ),
      ).thenAnswer(
        (_) async => (accessToken: 'AT', refreshToken: 'RT', userId: 'U7', isNewUser: true, linkedExisting: false),
      );

      final r = await usecase.signInWithApple(
        idToken: 'idtok',
        authCode: 'authcode',
        nonce: 'raw-n',
        email: '',
        countryCode: 'EG',
        givenName: 'Layla',
        familyName: 'Hassan',
      );
      await flush();

      expect(r.value, isA<SignInSuccess>());
    });

    test('forwards the account country to the adapter', () async {
      when(() => adapter.signInWithApple(any(), any(), any(), any(), any(), any())).thenAnswer(
        (_) async => (accessToken: 'AT', refreshToken: 'RT', userId: 'U7', isNewUser: false, linkedExisting: false),
      );

      await usecase.signInWithApple(
        idToken: 'idtok',
        authCode: 'authcode',
        nonce: 'raw-n',
        email: '',
        countryCode: 'SA',
      );
      await flush();

      verify(() => adapter.signInWithApple('idtok', 'authcode', 'raw-n', 'dev-1', _label, 'SA')).called(1);
    });

    for (final (code, type) in [
      ('not_found', NotFoundFailure),
      ('unauthorized', UnauthorizedFailure),
      ('CountryDenied', GeofenceFailure),
      ('InvalidProviderToken', UnauthorizedFailure),
    ]) {
      test('$code from the exchange is reported as $type', () async {
        when(() => adapter.signInWithApple(any(), any(), any(), any(), any(), any()))
            .thenThrow(AuthException(code: code, message: 'm'));

        final r = await usecase.signInWithApple(
          idToken: 'idtok',
          authCode: 'authcode',
          nonce: 'raw-n',
          email: '',
          countryCode: 'EG',
        );

        expect(r.error.runtimeType, type);
      });
    }
  });

  group('setPassword', () {
    test('success forwards the password with this device id', () async {
      when(() => adapter.setPassword('secret123', deviceId: 'dev-1')).thenAnswer((_) async {});

      final r = await usecase.setPassword(password: 'secret123');

      expect(r.isSuccess, isTrue);
      verify(() => adapter.setPassword('secret123', deviceId: 'dev-1')).called(1);
    });

    test('AuthException maps to NetworkFailure', () async {
      when(() => adapter.setPassword(any(), deviceId: any(named: 'deviceId'))).thenThrow(
        const AuthException(code: 'unauthorized', message: 'x'),
      );

      final r = await usecase.setPassword(password: 'secret123');

      expect(r.isFailure, isTrue);
      expect(r.error, isA<NetworkFailure>());
    });
  });

  group('goOnline', () {
    ({AuthTokens tokens, bool adoptedClientId}) claim({
      required String userId,
      required bool isNew,
      required bool adopted,
    }) =>
        (
          tokens: (accessToken: 'at', refreshToken: 'rt', userId: userId, isNewUser: isNew, linkedExisting: false),
          adoptedClientId: adopted,
        );

    setUp(() {
      when(() => storage.readToken(_did)).thenAnswer((_) async => 'device-1');
      when(() => storage.writeToken(any(), any())).thenAnswer((_) async {});
    });

    test('adopted → GoOnlineAdopted, tokens persisted, no UserSignedIn yet', () async {
      when(() => adapter.verifyOtpClaim('a@b.co', '123456', 'device-1', any(), 'off-1'))
          .thenAnswer((_) async => claim(userId: 'off-1', isNew: true, adopted: true));

      final r = await usecase.goOnline(email: 'a@b.co', code: '123456', clientAccountId: 'off-1');

      expect(r.value, isA<GoOnlineAdopted>());
      verify(() => storage.writeToken(_at, 'at')).called(1);
      verify(() => storage.writeToken(_rt, 'rt')).called(1);
      verify(() => storage.writeToken(_uid, 'off-1')).called(1);
      expect(events.whereType<UserSignedIn>(), isEmpty);
      // The caller flips the mode only after local data is moved.
      verifyNever(() => storage.writeToken(kAccountModeKey, any()));
    });

    test('new account under a different id → GoOnlineNewId', () async {
      when(() => adapter.verifyOtpClaim(any(), any(), any(), any(), any()))
          .thenAnswer((_) async => claim(userId: 'srv-9', isNew: true, adopted: false));
      final r = await usecase.goOnline(email: 'a@b.co', code: '123456', clientAccountId: 'off-1');
      expect((r.value as GoOnlineNewId).userId, 'srv-9');
    });

    test('existing account → GoOnlineExistingAccount', () async {
      when(() => adapter.verifyOtpClaim(any(), any(), any(), any(), any()))
          .thenAnswer((_) async => claim(userId: 'srv-1', isNew: false, adopted: false));
      final r = await usecase.goOnline(email: 'a@b.co', code: '123456', clientAccountId: 'off-1');
      expect((r.value as GoOnlineExistingAccount).userId, 'srv-1');
    });
  });

  group('existing account found', () {
    const offer = AccountLinkOffer(
      ticket: 'tk',
      provider: LinkProvider.google,
      expiresIn: Duration(minutes: 10),
      email: 'jane.doe@example.test',
    );
    const hidden = AccountLinkOffer(
      ticket: 'tk-h',
      provider: LinkProvider.apple,
      expiresIn: Duration(minutes: 10),
      hiddenEmail: true,
    );
    const tokens = (accessToken: 'AT', refreshToken: 'RT', userId: 'U5', isNewUser: false, linkedExisting: false);

    test('a 409 with an offer is SignInLinkRequired, stores nothing and says nothing', () async {
      when(() => adapter.signInWithGoogle(any(), any(), any(), any())).thenThrow(
        const AuthException(code: 'AccountLinkRequired', message: 'm', statusCode: 409, linkOffer: offer),
      );

      final r = await usecase.signInWithGoogle(idToken: 'id', email: 'jane.doe@example.test', countryCode: 'EG');
      await flush();

      expect((r.value as SignInLinkRequired).offer.ticket, 'tk');
      verifyNever(() => storage.writeToken(_at, any()));
      expect(events, isEmpty);
    });

    test('Apple too', () async {
      when(
        () => adapter.signInWithApple(
          any(),
          any(),
          any(),
          any(),
          any(),
          any(),
          givenName: any(named: 'givenName'),
          familyName: any(named: 'familyName'),
        ),
      ).thenThrow(const AuthException(code: 'AccountLinkRequired', message: 'm', linkOffer: hidden));

      final r = await usecase.signInWithApple(idToken: 'i', authCode: 'c', nonce: 'n', email: '', countryCode: 'EG');

      expect((r.value as SignInLinkRequired).offer.hiddenEmail, isTrue);
    });

    test('linked_existing reaches SignInSuccess', () async {
      when(() => adapter.signInWithGoogle(any(), any(), any(), any())).thenAnswer(
        (_) async => (accessToken: 'AT', refreshToken: 'RT', userId: 'U9', isNewUser: false, linkedExisting: true),
      );

      final r = await usecase.signInWithGoogle(idToken: 'id', email: 'g@b.com', countryCode: 'EG');

      expect((r.value as SignInSuccess).linkedExisting, isTrue);
    });

    test('Apple: linked_existing reaches SignInSuccess, and its absence does not', () async {
      when(() => adapter.signInWithApple(any(), any(), any(), any(), any(), any())).thenAnswer(
        (_) async => (accessToken: 'AT', refreshToken: 'RT', userId: 'U9', isNewUser: false, linkedExisting: true),
      );
      final linked =
          await usecase.signInWithApple(idToken: 'i', authCode: 'c', nonce: 'n', email: '', countryCode: 'EG');
      expect((linked.value as SignInSuccess).linkedExisting, isTrue);

      when(() => adapter.signInWithApple(any(), any(), any(), any(), any(), any())).thenAnswer(
        (_) async => (accessToken: 'AT', refreshToken: 'RT', userId: 'U9', isNewUser: false, linkedExisting: false),
      );
      final plain =
          await usecase.signInWithApple(idToken: 'i', authCode: 'c', nonce: 'n', email: '', countryCode: 'EG');
      expect((plain.value as SignInSuccess).linkedExisting, isFalse);
    });

    test('sendLinkCode sends the typed email only for a hidden-email offer', () async {
      when(() => adapter.sendSocialLinkCode(any(), email: any(named: 'email')))
          .thenAnswer((_) async => const Duration(minutes: 10));

      expect(await usecase.sendLinkCode(offer, email: 'other@example.test'), isA<LinkCodeSent>());
      expect(await usecase.sendLinkCode(hidden, email: 'jane.doe@example.test'), isA<LinkCodeSent>());

      verify(() => adapter.sendSocialLinkCode('tk')).called(1);
      verify(() => adapter.sendSocialLinkCode('tk-h', email: 'jane.doe@example.test')).called(1);
    });

    test('verifyLinkCode stores the session and publishes UserSignedIn(google)', () async {
      when(() => adapter.verifySocialLink('tk', '123456', 'dev-1', _label)).thenAnswer((_) async => tokens);

      final r = await usecase.verifyLinkCode(offer, code: '123456', email: 'jane.doe@example.test');
      await flush();

      expect(r, isA<LinkSignedIn>().having((o) => o.isNewUser, 'isNewUser', isFalse));
      verify(() => storage.writeToken(_at, 'AT')).called(1);
      verify(() => storage.writeToken(_uid, 'U5')).called(1);
      expect(events.whereType<UserSignedIn>().single.provider, 'google');
    });

    test('createSeparateAccount reports a new user', () async {
      when(() => adapter.createSeparateSocialAccount('tk-h', 'dev-1', _label)).thenAnswer(
        (_) async => (accessToken: 'AT', refreshToken: 'RT', userId: 'U6', isNewUser: true, linkedExisting: false),
      );

      final r = await usecase.createSeparateAccount(hidden);
      await flush();

      expect(r, isA<LinkSignedIn>().having((o) => o.isNewUser, 'isNewUser', isTrue));
      expect(events.whereType<UserSignedIn>().single.provider, 'apple');
    });

    group('refusals map to typed outcomes', () {
      Future<AccountLinkOutcome> verifyFails(AuthException e) {
        when(() => adapter.verifySocialLink(any(), any(), any(), any())).thenThrow(e);
        return usecase.verifyLinkCode(offer, code: '000000');
      }

      test('401 InvalidCode → LinkWrongCode(attempts left)', () async {
        final o = await verifyFails(
          const AuthException(code: 'InvalidCode', message: 'm', statusCode: 401, attemptsLeft: 2),
        );
        expect(o, isA<LinkWrongCode>().having((w) => w.attemptsLeft, 'attemptsLeft', 2));
        verifyNever(() => storage.writeToken(_at, any()));
      });

      test('423 → LinkLocked(Retry-After)', () async {
        final o = await verifyFails(
          const AuthException(code: 'account_locked', message: 'm', statusCode: 423, retryAfterSeconds: 840),
        );
        expect(o, isA<LinkLocked>().having((l) => l.retryAfter, 'retryAfter', const Duration(seconds: 840)));
      });

      test('410 → LinkExpired', () async {
        expect(
          await verifyFails(const AuthException(code: 'LinkExpired', message: 'm', statusCode: 410)),
          isA<LinkExpired>(),
        );
      });

      test('409 ProviderAlreadyLinked / IdentityInUse → LinkConflict', () async {
        expect(
          await verifyFails(const AuthException(code: 'ProviderAlreadyLinked', message: 'm', statusCode: 409)),
          isA<LinkConflict>().having((c) => c.identityInUse, 'identityInUse', isFalse),
        );
        expect(
          await verifyFails(const AuthException(code: 'IdentityInUse', message: 'm', statusCode: 409)),
          isA<LinkConflict>().having((c) => c.identityInUse, 'identityInUse', isTrue),
        );
      });

      test('429 → LinkRateLimited(Retry-After); 400 → LinkInvalidEmail; 404 → LinkUnavailable', () async {
        when(() => adapter.sendSocialLinkCode(any(), email: any(named: 'email'))).thenThrow(
          const AuthException(code: 'RateLimitExceeded', message: 'm', statusCode: 429, retryAfterSeconds: 20),
        );
        expect(
          await usecase.sendLinkCode(offer),
          isA<LinkRateLimited>().having((l) => l.retryAfter, 'retryAfter', const Duration(seconds: 20)),
        );

        when(() => adapter.sendSocialLinkCode(any(), email: any(named: 'email')))
            .thenThrow(const AuthException(code: 'InvalidEmail', message: 'm', statusCode: 400));
        expect(await usecase.sendLinkCode(hidden, email: 'x'), isA<LinkInvalidEmail>());

        when(() => adapter.createSeparateSocialAccount(any(), any(), any()))
            .thenThrow(const AuthException(code: 'not_found', message: 'm', statusCode: 404));
        expect(await usecase.createSeparateAccount(offer), isA<LinkUnavailable>());
      });

      test('anything else, or no answer → LinkNetworkError', () async {
        when(() => adapter.sendSocialLinkCode(any(), email: any(named: 'email'))).thenThrow(Exception('offline'));
        expect(await usecase.sendLinkCode(offer), isA<LinkNetworkError>());
        expect(
          await verifyFails(const AuthException(code: 'server_error', message: 'm', statusCode: 500)),
          isA<LinkNetworkError>(),
        );
      });
    });
  });

  group('analytics: link_outcome on user_signed_in', () {
    const offer = AccountLinkOffer(ticket: 'tk', provider: LinkProvider.google, expiresIn: Duration(minutes: 10));
    const replacing = AccountLinkOffer(
      ticket: 'tk',
      provider: LinkProvider.google,
      expiresIn: Duration(minutes: 10),
      providerAlreadyLinked: true,
    );
    ({String accessToken, String refreshToken, String userId, bool isNewUser, bool linkedExisting}) tokens({
      bool linked = false,
      bool isNew = false,
    }) =>
        (accessToken: 'AT', refreshToken: 'RT', userId: 'U1', isNewUser: isNew, linkedExisting: linked);

    Future<Map<String, dynamic>> signedInProps() async {
      await flush();
      return events.whereType<UserSignedIn>().single.toJson();
    }

    test('a plain Google sign-in has none', () async {
      when(() => adapter.signInWithGoogle(any(), any(), any(), any())).thenAnswer((_) async => tokens());
      await usecase.signInWithGoogle(idToken: 'i', email: 'jane.doe@example.test', countryCode: 'EG');
      expect(await signedInProps(), {'provider': 'google'});
    });

    test('auto_linked: Gmail linked by the server', () async {
      when(() => adapter.signInWithGoogle(any(), any(), any(), any())).thenAnswer((_) async => tokens(linked: true));
      await usecase.signInWithGoogle(idToken: 'i', email: 'jane.doe@example.test', countryCode: 'EG');
      expect(await signedInProps(), {'provider': 'google', 'link_outcome': 'auto_linked'});
    });

    test('a plain Apple sign-in has none', () async {
      when(() => adapter.signInWithApple(any(), any(), any(), any(), any(), any())).thenAnswer((_) async => tokens());
      await usecase.signInWithApple(idToken: 'i', authCode: 'c', nonce: 'n', email: '', countryCode: 'EG');
      expect(await signedInProps(), {'provider': 'apple'});
    });

    test('auto_linked: a verified address linked by the server at Apple sign-in', () async {
      when(() => adapter.signInWithApple(any(), any(), any(), any(), any(), any()))
          .thenAnswer((_) async => tokens(linked: true));
      await usecase.signInWithApple(idToken: 'i', authCode: 'c', nonce: 'n', email: '', countryCode: 'EG');
      expect(await signedInProps(), {'provider': 'apple', 'link_outcome': 'auto_linked'});
      expect(events.whereType<UserSignedIn>().single.linkOutcome, SignInLinkOutcome.autoLinked);
    });

    test('linked_by_code', () async {
      when(() => adapter.verifySocialLink(any(), any(), any(), any())).thenAnswer((_) async => tokens());
      await usecase.verifyLinkCode(offer, code: '123456', email: 'jane.doe@example.test');
      expect(await signedInProps(), {'provider': 'google', 'link_outcome': 'linked_by_code'});
    });

    test('replaced: the account had a different Google', () async {
      when(() => adapter.verifySocialLink(any(), any(), any(), any())).thenAnswer((_) async => tokens());
      await usecase.verifyLinkCode(replacing, code: '123456');
      expect(await signedInProps(), {'provider': 'google', 'link_outcome': 'replaced'});
    });

    test('separate', () async {
      when(() => adapter.createSeparateSocialAccount(any(), any(), any())).thenAnswer((_) async => tokens(isNew: true));
      await usecase.createSeparateAccount(offer);
      expect(await signedInProps(), {'provider': 'google', 'link_outcome': 'separate'});
    });

    test('the key is allowlisted and its values survive the scrub; no email or id does', () {
      expect(kTelemetryAllowlist, contains('link_outcome'));
      final scrubbed = scrubTelemetry({
        'link_outcome': SignInLinkOutcome.replaced.wire,
        'email': 'jane.doe@example.test',
        'user_id': 'U1',
      });
      expect(scrubbed['link_outcome'], 'replaced');
      expect(scrubbed['email'], isNot('jane.doe@example.test'));
      expect(scrubbed['user_id'], isNot('U1'));
      expect(SignInLinkOutcome.values.map((o) => o.wire), ['auto_linked', 'linked_by_code', 'replaced', 'separate']);
    });
  });
}
