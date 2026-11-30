import 'package:auth/auth.dart';
import 'package:auth/src/infrastructure/api/balsm_auth_adapter.dart';
import 'package:balsm_api/balsm_api.dart';
import 'package:core/core.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';

class _MockAuthApi extends Mock implements AuthApi {}

class _FakeGoogle extends Fake implements LinkGoogleIdentityRequest {}

class _FakeApple extends Fake implements LinkAppleIdentityRequest {}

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
}
