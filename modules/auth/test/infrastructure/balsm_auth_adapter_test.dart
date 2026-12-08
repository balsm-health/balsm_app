import 'package:auth/auth.dart' show LinkProvider;
import 'package:auth/src/infrastructure/api/auth_exception.dart';
import 'package:auth/src/infrastructure/api/balsm_auth_adapter.dart';
import 'package:balsm_api/balsm_api.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';

class _MockAuthApi extends Mock implements AuthApi {}

class _FakeGoogleRequest extends Fake implements GoogleSignInRequest {}

class _FakeCodeRequest extends Fake implements SocialLinkCodeRequest {}

class _FakeVerifyRequest extends Fake implements SocialLinkVerifyRequest {}

/// The adapter turns transport errors into display-safe messages. A body code
/// it knows picks the message; a server failure name it does not know falls
/// back to the HTTP status, never to "unexpected error".
void main() {
  setUpAll(() {
    registerFallbackValue(_FakeGoogleRequest());
    registerFallbackValue(_FakeCodeRequest());
    registerFallbackValue(_FakeVerifyRequest());
  });

  late _MockAuthApi api;
  late BalsmAuthAdapter adapter;

  setUp(() {
    api = _MockAuthApi();
    adapter = BalsmAuthAdapter(api: api);
  });

  Future<AuthException> failWith(ApiException e) async {
    when(() => api.signInWithGoogle(any(), cancelToken: any(named: 'cancelToken'))).thenThrow(e);
    try {
      await adapter.signInWithGoogle('t', 'd', 'l', 'EG');
    } on AuthException catch (caught) {
      return caught;
    }
    fail('expected an AuthException');
  }

  test('429 RateLimitExceeded says rate limited and keeps the server code', () async {
    final e = await failWith(const ApiException(code: 'RateLimitExceeded', statusCode: 429));

    expect(e.code, 'RateLimitExceeded');
    expect(e.message, 'Too many requests. Please wait before trying again.');
  });

  test('an unknown body code falls back to the status-derived message', () async {
    final e = await failWith(const ApiException(code: 'CountryDenied', statusCode: 403));

    expect(e.code, 'CountryDenied', reason: 'callers still branch on the server code');
    expect(e.message, 'Access denied.');
  });

  test('a status-derived code keeps its own message', () async {
    final e = await failWith(const ApiException(code: 'not_found', statusCode: 404));

    expect(e.message, 'The requested resource was not found.');
  });

  group('existing account found', () {
    test('409 AccountLinkRequired carries the offer, mapped to the domain', () async {
      final e = await failWith(
        const ApiException(
          code: 'AccountLinkRequired',
          statusCode: 409,
          details: {
            'code': 'AccountLinkRequired',
            'link': {
              'ticket': 'tk',
              'reason': 'hidden_email',
              'provider': 'apple',
              'email': null,
              'account_since': '2024-11',
              'sign_in_methods': ['email'],
              'has_password': true,
              'expires_in_seconds': 600,
            },
          },
        ),
      );
      final offer = e.linkOffer;
      expect(offer, isNotNull);
      expect(offer?.ticket, 'tk');
      expect(offer?.provider, LinkProvider.apple);
      expect(offer?.hiddenEmail, isTrue);
      expect(offer?.accountSince, DateTime.utc(2024, 11));
      expect(offer?.signInMethods, ['email']);
      expect(offer?.hasPassword, isTrue);
      expect(offer?.expiresIn, const Duration(minutes: 10));
    });

    test('a plain 409 carries no offer', () async {
      final e = await failWith(const ApiException(code: 'IdentityInUse', statusCode: 409));
      expect(e.linkOffer, isNull);
    });

    test('code: sends the ticket, the typed email and the app language', () async {
      adapter = BalsmAuthAdapter(api: api, language: () => 'ar');
      when(() => api.sendSocialLinkCode(any(), cancelToken: any(named: 'cancelToken')))
          .thenAnswer((_) async => const SocialLinkCodeResponse(expiresInSeconds: 600));

      final expires = await adapter.sendSocialLinkCode('tk', email: 'jane.doe@example.test');

      final sent = verify(() => api.sendSocialLinkCode(captureAny(), cancelToken: any(named: 'cancelToken')))
          .captured
          .single as SocialLinkCodeRequest;
      expect(sent.toJson(), {'ticket': 'tk', 'email': 'jane.doe@example.test', 'language': 'ar'});
      expect(expires, const Duration(minutes: 10));
    });

    test('423 keeps Retry-After; 429 keeps Retry-After; 401 keeps attempts_left', () async {
      Future<AuthException> verifyFails(ApiException e) async {
        when(() => api.verifySocialLink(any(), cancelToken: any(named: 'cancelToken'))).thenThrow(e);
        try {
          await adapter.verifySocialLink('tk', '000000', 'd', 'l');
        } on AuthException catch (caught) {
          return caught;
        }
        fail('expected an AuthException');
      }

      final locked =
          await verifyFails(const ApiException(code: 'AccountLocked', statusCode: 423, retryAfterSeconds: 900));
      expect(locked.code, 'account_locked');
      expect(locked.retryAfterSeconds, 900);

      final limited =
          await verifyFails(const ApiException(code: 'RateLimitExceeded', statusCode: 429, retryAfterSeconds: 25));
      expect(limited.retryAfterSeconds, 25);

      final wrong = await verifyFails(
        const ApiException(code: 'InvalidCode', statusCode: 401, details: {'code': 'InvalidCode', 'attempts_left': 1}),
      );
      expect(wrong.code, 'InvalidCode');
      expect(wrong.attemptsLeft, 1);
    });
  });
}
