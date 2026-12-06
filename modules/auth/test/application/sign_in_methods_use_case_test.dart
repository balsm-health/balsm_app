import 'package:auth/auth.dart';
import 'package:auth/src/i18n/strings.dart' show authStrings;
import 'package:auth/src/infrastructure/api/balsm_auth_adapter.dart';
import 'package:balsm_api/balsm_api.dart';
import 'package:core/core.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';

class _MockAuthApi extends Mock implements AuthApi {}

class _FakeGoogle extends Fake implements LinkGoogleIdentityRequest {}

class _FakeApple extends Fake implements LinkAppleIdentityRequest {}

class _FakeStart extends Fake implements StartEmailIdentityRequest {}

class _FakeComplete extends Fake implements CompleteEmailIdentityRequest {}

class _FakeSetPassword extends Fake implements SetPasswordRequest {}

const _list = AccountIdentitiesResponse(
  identities: [
    AccountIdentity(provider: 'email', email: 'a@b.c', canDisconnect: true),
    AccountIdentity(provider: 'google', canDisconnect: true),
    AccountIdentity(provider: 'facebook', canDisconnect: true),
  ],
);

void main() {
  setUpAll(() {
    registerFallbackValue(_FakeGoogle());
    registerFallbackValue(_FakeApple());
    registerFallbackValue(_FakeStart());
    registerFallbackValue(_FakeComplete());
    registerFallbackValue(_FakeSetPassword());
  });

  late _MockAuthApi api;
  late SignInMethodsUseCase useCase;

  setUp(() {
    api = _MockAuthApi();
    useCase = SignInMethodsUseCase(adapter: BalsmAuthAdapter(api: api));
  });

  AppFailure failureOf(AppResult<List<SignInMethod>> r) => r.fold((_) => fail('expected failure'), (f) => f);
  List<SignInMethod> valueOf(AppResult<List<SignInMethod>> r) => r.fold((v) => v, (f) => fail('unexpected $f'));

  test('list maps known providers and skips unknown ones', () async {
    when(() => api.getIdentities(cancelToken: any(named: 'cancelToken'))).thenAnswer((_) async => _list);

    final methods = valueOf(await useCase.list());

    expect(methods.map((m) => m.provider), [SignInMethodProvider.email, SignInMethodProvider.google]);
    expect(methods.first.email, 'a@b.c');
  });

  test('connectGoogle sends the id token', () async {
    when(() => api.linkGoogle(any(), cancelToken: any(named: 'cancelToken'))).thenAnswer((_) async => _list);

    valueOf(await useCase.connectGoogle(idToken: 'gt'));

    final req = verify(() => api.linkGoogle(captureAny(), cancelToken: any(named: 'cancelToken'))).captured.single
        as LinkGoogleIdentityRequest;
    expect(req.idToken, 'gt');
  });

  test('connectApple sends token, code and the raw nonce', () async {
    when(() => api.linkApple(any(), cancelToken: any(named: 'cancelToken'))).thenAnswer((_) async => _list);

    valueOf(await useCase.connectApple(idToken: 'at', authorizationCode: 'c', nonce: 'raw'));

    final req = verify(() => api.linkApple(captureAny(), cancelToken: any(named: 'cancelToken'))).captured.single
        as LinkAppleIdentityRequest;
    expect([req.idToken, req.authorizationCode, req.nonce], ['at', 'c', 'raw']);
  });

  test('disconnect sends the wire provider name', () async {
    when(() => api.unlinkIdentity(any(), cancelToken: any(named: 'cancelToken'))).thenAnswer((_) async => _list);

    valueOf(await useCase.disconnect(SignInMethodProvider.apple));

    verify(() => api.unlinkIdentity('apple', cancelToken: any(named: 'cancelToken'))).called(1);
  });

  test('409 IdentityInUse is a ConflictFailure that says another account uses it', () async {
    when(() => api.linkGoogle(any(), cancelToken: any(named: 'cancelToken')))
        .thenThrow(const ApiException(code: 'IdentityInUse', statusCode: 409));

    final f = failureOf(await useCase.connectGoogle(idToken: 't'));

    expect(f, isA<ConflictFailure>());
    expect(f.message, contains('another Balsm account'));
  });

  test('409 ProviderAlreadyLinked is a ConflictFailure', () async {
    when(() => api.linkApple(any(), cancelToken: any(named: 'cancelToken')))
        .thenThrow(const ApiException(code: 'ProviderAlreadyLinked', statusCode: 409));

    final f = failureOf(await useCase.connectApple(idToken: 't', authorizationCode: 'c', nonce: 'n'));

    expect(f, isA<ConflictFailure>());
    expect(f.message, contains('Disconnect it first'));
  });

  test('409 LastSignInMethod is a ConflictFailure', () async {
    when(() => api.unlinkIdentity(any(), cancelToken: any(named: 'cancelToken')))
        .thenThrow(const ApiException(code: 'LastSignInMethod', statusCode: 409));

    final f = failureOf(await useCase.disconnect(SignInMethodProvider.google));

    expect(f, isA<ConflictFailure>());
    expect(f.message, contains('only way to sign in'));
  });

  test('401 is an UnauthorizedFailure, 404 a NotFoundFailure', () async {
    when(() => api.linkGoogle(any(), cancelToken: any(named: 'cancelToken')))
        .thenThrow(const ApiException(code: 'unauthorized', statusCode: 401));
    when(() => api.unlinkIdentity(any(), cancelToken: any(named: 'cancelToken')))
        .thenThrow(const ApiException(code: 'not_found', statusCode: 404));

    expect(failureOf(await useCase.connectGoogle(idToken: 't')), isA<UnauthorizedFailure>());
    expect(failureOf(await useCase.disconnect(SignInMethodProvider.google)), isA<NotFoundFailure>());
  });

  // A 404 means the row is stale (already gone): the section re-reads the list
  // on NotFoundFailure, whatever name the server gave the refusal.
  void notFoundCase(String code) {
    test('404 $code is a NotFoundFailure', () async {
      when(() => api.unlinkIdentity(any(), cancelToken: any(named: 'cancelToken')))
          .thenThrow(ApiException(code: code, statusCode: 404));

      expect(failureOf(await useCase.disconnect(SignInMethodProvider.apple)), isA<NotFoundFailure>());
    });
  }

  ['IdentityNotLinked', 'SomethingNew'].forEach(notFoundCase);

  test('422 InvalidProviderToken is an UnauthorizedFailure', () async {
    when(() => api.linkApple(any(), cancelToken: any(named: 'cancelToken')))
        .thenThrow(const ApiException(code: 'InvalidProviderToken', statusCode: 422));

    expect(
      failureOf(await useCase.connectApple(idToken: 't', authorizationCode: 'c', nonce: 'n')),
      isA<UnauthorizedFailure>(),
    );
  });

  test('an unexpected error is a NetworkFailure', () async {
    when(() => api.getIdentities(cancelToken: any(named: 'cancelToken'))).thenThrow(StateError('boom'));

    expect(failureOf(await useCase.list()), isA<NetworkFailure>());
  });

  test('list carries has_password, null when the server leaves it out', () async {
    when(() => api.getIdentities(cancelToken: any(named: 'cancelToken'))).thenAnswer(
      (_) async => const AccountIdentitiesResponse(
        identities: [
          AccountIdentity(provider: 'email', canDisconnect: true, hasPassword: false),
          AccountIdentity(provider: 'google', canDisconnect: true),
        ],
      ),
    );

    final methods = valueOf(await useCase.list());

    expect(methods.first.hasPassword, isFalse);
    expect(methods.last.hasPassword, isNull);
  });

  group('set password', () {
    test('sends the password with this device id and succeeds', () async {
      when(() => api.setPassword(any(), cancelToken: any(named: 'cancelToken'))).thenAnswer((_) async {});
      useCase = SignInMethodsUseCase(adapter: BalsmAuthAdapter(api: api), deviceId: () async => 'dev-1');

      final r = await useCase.setPassword('correct-horse');

      expect(r.isSuccess, isTrue);
      final req = verify(() => api.setPassword(captureAny(), cancelToken: any(named: 'cancelToken'))).captured.single
          as SetPasswordRequest;
      expect(req.password, 'correct-horse');
      expect(req.toJson(), {'password': 'correct-horse', 'device_id': 'dev-1'});
    });

    test('400 WeakPassword is a ValidationFailure with its own message', () async {
      when(() => api.setPassword(any(), cancelToken: any(named: 'cancelToken')))
          .thenThrow(const ApiException(code: 'WeakPassword', statusCode: 400));

      final f = (await useCase.setPassword('short')).fold((_) => fail('expected failure'), (f) => f);

      expect(f, isA<ValidationFailure>().having((v) => v.code, 'code', 'WeakPassword'));
      expect(f.message, isNotEmpty);
    });

    test('a bare 400 ProblemDetails is WeakPassword; 404 NotFound; 401 Unauthorized', () async {
      when(() => api.setPassword(any(), cancelToken: any(named: 'cancelToken')))
          .thenThrow(const ApiException(code: 'invalid_request', statusCode: 400));
      final weak = (await useCase.setPassword('x')).fold((_) => fail('expected failure'), (f) => f);
      expect(weak, isA<ValidationFailure>().having((v) => v.code, 'code', 'WeakPassword'));
      expect(weak.message, isNotEmpty);

      when(() => api.setPassword(any(), cancelToken: any(named: 'cancelToken')))
          .thenThrow(const ApiException(code: 'not_found', statusCode: 404));
      expect((await useCase.setPassword('x')).fold((_) => null, (f) => f), isA<NotFoundFailure>());

      when(() => api.setPassword(any(), cancelToken: any(named: 'cancelToken')))
          .thenThrow(const ApiException(code: 'unauthorized', statusCode: 401));
      expect((await useCase.setPassword('x')).fold((_) => null, (f) => f), isA<UnauthorizedFailure>());
    });

    test('an unexpected error is a NetworkFailure', () async {
      when(() => api.setPassword(any(), cancelToken: any(named: 'cancelToken'))).thenThrow(StateError('boom'));

      final f = (await useCase.setPassword('correct-horse')).fold((_) => fail('expected failure'), (f) => f);

      expect(f, isA<NetworkFailure>());
    });
  });

  group('add email + password', () {
    test('startEmail sends the trimmed address and the app language', () async {
      useCase = SignInMethodsUseCase(adapter: BalsmAuthAdapter(api: api, language: () => 'ar'));
      when(() => api.startEmailIdentity(any(), cancelToken: any(named: 'cancelToken')))
          .thenAnswer((_) async => const EmailIdentityStartResponse(expiresInSeconds: 600));

      final r = await useCase.startEmail(' a@b.c ');

      expect(r.isSuccess, isTrue);
      final req = verify(() => api.startEmailIdentity(captureAny(), cancelToken: any(named: 'cancelToken')))
          .captured
          .single as StartEmailIdentityRequest;
      expect([req.email, req.language], ['a@b.c', 'ar']);
    });

    test('completeEmail sends email, code and password and returns the methods', () async {
      when(() => api.completeEmailIdentity(any(), cancelToken: any(named: 'cancelToken')))
          .thenAnswer((_) async => _list);

      final methods = valueOf(await useCase.completeEmail(email: 'a@b.c', code: ' 123456 ', password: 'pw-123456'));

      expect(methods.first.provider, SignInMethodProvider.email);
      final req = verify(() => api.completeEmailIdentity(captureAny(), cancelToken: any(named: 'cancelToken')))
          .captured
          .single as CompleteEmailIdentityRequest;
      expect([req.email, req.code, req.password], ['a@b.c', '123456', 'pw-123456']);
    });

    test('409 EmailInUse on start is a ConflictFailure saying another account has it', () async {
      when(() => api.startEmailIdentity(any(), cancelToken: any(named: 'cancelToken')))
          .thenThrow(const ApiException(code: 'EmailInUse', statusCode: 409));

      final f = (await useCase.startEmail('a@b.c')).fold((_) => fail('expected failure'), (f) => f);

      expect(f, isA<ConflictFailure>());
      expect(f.message, contains('another Balsm account'));
    });

    test('422 InvalidCode is an UnauthorizedFailure with the wrong-code message', () async {
      when(() => api.completeEmailIdentity(any(), cancelToken: any(named: 'cancelToken')))
          .thenThrow(const ApiException(code: 'InvalidCode', statusCode: 422));

      final f = failureOf(await useCase.completeEmail(email: 'a@b.c', code: '1', password: 'pw-123456'));

      expect(f, isA<UnauthorizedFailure>());
      expect(f.message, contains('code'));
    });

    void validationCase((int, String) refusal) {
      final (status, code) = refusal;
      test('$status $code is a ValidationFailure with its own message', () async {
        when(() => api.completeEmailIdentity(any(), cancelToken: any(named: 'cancelToken')))
            .thenThrow(ApiException(code: code, statusCode: status));

        final f = failureOf(await useCase.completeEmail(email: 'a@b.c', code: '1', password: 'pw-123456'));

        expect(f, isA<ValidationFailure>());
        expect(f.message, isNot(authStrings.current.errorUnexpected));
        // The sheet tells a refused address (back to the email step) from a
        // refused password by the server's code.
        expect((f as ValidationFailure).code, code);
      });
    }

    [(400, 'WeakPassword'), (400, 'InvalidEmail'), (429, 'RateLimitExceeded')].forEach(validationCase);

    test('423 locked is a ValidationFailure naming the wait', () async {
      when(() => api.completeEmailIdentity(any(), cancelToken: any(named: 'cancelToken')))
          .thenThrow(const ApiException(code: 'AccountLocked', statusCode: 423, retryAfterSeconds: 90));

      final f = failureOf(await useCase.completeEmail(email: 'a@b.c', code: '1', password: 'pw-123456'));

      expect(f, isA<ValidationFailure>());
      expect(f.message, contains('90'));
    });
  });
}
