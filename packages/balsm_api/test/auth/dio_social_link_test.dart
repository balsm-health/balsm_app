import 'package:balsm_api/balsm_api.dart';
import 'package:test/test.dart';

import '../helpers/fake_http_adapter.dart';

/// Link Apple/Google to an existing account at sign-in. Fixture emails are
/// synthetic (`example.test`).
void main() {
  const linkBody = '''
{"error": {"code": "AccountLinkRequired", "link": {
  "ticket": "tk_1", "reason": "email_match", "provider": "google",
  "email": "jane.doe@example.test", "account_since": "2025-03",
  "sign_in_methods": ["email", "apple"], "has_password": true,
  "provider_already_linked": true, "linked_provider_email": "ja•••8@example.test",
  "expires_in_seconds": 600
}}}''';

  const google = GoogleSignInRequest(idToken: 't', deviceId: 'd', deviceLabel: 'l', countryCode: 'EG');

  group('409 AccountLinkRequired', () {
    test('carries the link challenge in details, parsed in full', () async {
      final api = DioAuthApi(net: fakeNet(FakeHttpAdapter((_) => jsonResponse(linkBody, status: 409))));
      ApiException? caught;
      try {
        await api.signInWithGoogle(google);
      } on ApiException catch (e) {
        caught = e;
      }
      expect(caught?.code, 'AccountLinkRequired');
      expect(caught?.statusCode, 409);
      final link = AccountLinkChallenge.tryFromError(caught?.details);
      expect(link, isNotNull);
      expect(link?.ticket, 'tk_1');
      expect(link?.reason, AccountLinkReason.emailMatch);
      expect(link?.provider, 'google');
      expect(link?.email, 'jane.doe@example.test');
      expect(link?.accountSince, DateTime.utc(2025, 3));
      expect(link?.signInMethods, ['email', 'apple']);
      expect(link?.hasPassword, isTrue);
      expect(link?.providerAlreadyLinked, isTrue);
      expect(link?.linkedProviderEmail, 'ja•••8@example.test');
      expect(link?.expiresInSeconds, 600);
      // The email never reaches the exception's text.
      expect(caught.toString(), isNot(contains('example.test')));
    });

    test('hidden_email: no email, no account_since', () {
      final link = AccountLinkChallenge.tryFromError({
        'code': 'AccountLinkRequired',
        'link': {'ticket': 'tk_2', 'reason': 'hidden_email', 'provider': 'apple', 'email': null, 'account_since': null},
      });
      expect(link?.reason, AccountLinkReason.hiddenEmail);
      expect(link?.provider, 'apple');
      expect(link?.email, isNull);
      expect(link?.accountSince, isNull);
      expect(link?.signInMethods, isEmpty);
      expect(link?.expiresInSeconds, 600);
    });

    test('other codes, a missing ticket or a malformed month read as no challenge / no date', () {
      expect(AccountLinkChallenge.tryFromError(null), isNull);
      expect(AccountLinkChallenge.tryFromError({'code': 'IdentityInUse'}), isNull);
      expect(AccountLinkChallenge.tryFromError({'code': 'AccountLinkRequired', 'link': <String, dynamic>{}}), isNull);
      final link = AccountLinkChallenge.fromJson({'ticket': 't', 'account_since': '2025-13'});
      expect(link.accountSince, isNull);
    });
  });

  test('linked_existing is read from a 200, default false', () async {
    final yes = await DioAuthApi(
      net: fakeNet(
        FakeHttpAdapter(
          (_) => jsonResponse(
            '{"data": {"access_token": "at", "refresh_token": "rt", "user_id": "u", "linked_existing": true}}',
          ),
        ),
      ),
    ).signInWithGoogle(google);
    expect(yes.linkedExisting, isTrue);
    expect(yes.isNewUser, isFalse);
    final no = await DioAuthApi(
      net: fakeNet(
        FakeHttpAdapter((_) => jsonResponse('{"data": {"access_token": "at", "refresh_token": "rt", "user_id": "u"}}')),
      ),
    ).signInWithGoogle(google);
    expect(no.linkedExisting, isFalse);
  });

  group('link endpoints', () {
    test('code posts the ticket, the email only when given, and the language', () async {
      final adapter = FakeHttpAdapter((_) => jsonResponse('{"data": {"expires_in_seconds": 540}}'));
      final api = DioAuthApi(net: fakeNet(adapter));
      final res = await api.sendSocialLinkCode(const SocialLinkCodeRequest(ticket: 'tk', language: 'ar'));
      await api.sendSocialLinkCode(
        const SocialLinkCodeRequest(ticket: 'tk', email: 'jane.doe@example.test', language: 'en'),
      );
      expect(adapter.requests.first.path, '/auth/social/link/code');
      expect(adapter.requests.first.data, {'ticket': 'tk', 'language': 'ar'});
      expect(adapter.requests.last.data, {'ticket': 'tk', 'email': 'jane.doe@example.test', 'language': 'en'});
      expect(res.expiresInSeconds, 540);
    });

    test('verify posts snake_case and parses the session', () async {
      final adapter = FakeHttpAdapter(
        (_) => jsonResponse(
          '{"data": {"access_token": "at", "refresh_token": "rt", "user_id": "u1", "is_new_user": false}}',
        ),
      );
      final res = await DioAuthApi(net: fakeNet(adapter)).verifySocialLink(
        const SocialLinkVerifyRequest(ticket: 'tk', code: '123456', deviceId: 'd1', deviceLabel: 'L'),
      );
      expect(adapter.requests.single.path, '/auth/social/link/verify');
      expect(
        adapter.requests.single.data,
        {'ticket': 'tk', 'code': '123456', 'device_id': 'd1', 'device_label': 'L'},
      );
      expect(res.userId, 'u1');
      expect(res.isNewUser, isFalse);
    });

    test('separate posts the ticket and parses a new-user session', () async {
      final adapter = FakeHttpAdapter(
        (_) => jsonResponse(
          '{"data": {"access_token": "at", "refresh_token": "rt", "user_id": "u2", "is_new_user": true}}',
        ),
      );
      final res = await DioAuthApi(net: fakeNet(adapter)).createSeparateSocialAccount(
        const SocialLinkSeparateRequest(ticket: 'tk', deviceId: 'd1', deviceLabel: 'L'),
      );
      expect(adapter.requests.single.path, '/auth/social/link/separate');
      expect(adapter.requests.single.data, {'ticket': 'tk', 'device_id': 'd1', 'device_label': 'L'});
      expect(res.isNewUser, isTrue);
    });

    test('401 InvalidCode carries attempts_left', () {
      final api = DioAuthApi(
        net: fakeNet(
          FakeHttpAdapter((_) => jsonResponse('{"error": {"code": "InvalidCode", "attempts_left": 2}}', status: 401)),
        ),
      );
      expect(
        api.verifySocialLink(const SocialLinkVerifyRequest(ticket: 't', code: '1', deviceId: 'd', deviceLabel: 'l')),
        throwsA(
          isA<ApiException>()
              .having((e) => e.code, 'code', 'InvalidCode')
              .having((e) => e.attemptsLeft, 'attemptsLeft', 2),
        ),
      );
    });

    test('429 carries Retry-After', () {
      final api = DioAuthApi(
        net: fakeNet(
          FakeHttpAdapter(
            (_) => jsonResponse(
              '{"error": {"code": "RateLimitExceeded"}}',
              status: 429,
              headers: {
                'Retry-After': ['25'],
              },
            ),
          ),
        ),
      );
      expect(
        api.sendSocialLinkCode(const SocialLinkCodeRequest(ticket: 't')),
        throwsA(
          isA<ApiException>()
              .having((e) => e.code, 'code', 'RateLimitExceeded')
              .having((e) => e.retryAfterSeconds, 'retryAfterSeconds', 25)
              .having((e) => e.attemptsLeft, 'attemptsLeft', isNull),
        ),
      );
    });
  });

  group('time_zone', () {
    const cairo = GoogleSignInRequest(
      idToken: 't',
      deviceId: 'd',
      deviceLabel: 'l',
      countryCode: 'EG',
      timeZone: 'Africa/Cairo',
    );

    test('sent on Google, Apple and verify when known, omitted when not', () {
      expect(
        cairo.toJson()['time_zone'],
        'Africa/Cairo',
      );
      expect(google.toJson().containsKey('time_zone'), isFalse);
      const apple = AppleSignInRequest(
        idToken: 't',
        authorizationCode: 'c',
        nonce: 'n',
        deviceId: 'd',
        deviceLabel: 'l',
        countryCode: 'EG',
        timeZone: 'Asia/Riyadh',
      );
      expect(apple.toJson()['time_zone'], 'Asia/Riyadh');
      expect(
        const SocialLinkVerifyRequest(ticket: 't', code: '1', deviceId: 'd', deviceLabel: 'l', timeZone: 'Asia/Dubai')
            .toJson()['time_zone'],
        'Asia/Dubai',
      );
      expect(
        const SocialLinkVerifyRequest(ticket: 't', code: '1', deviceId: 'd', deviceLabel: 'l')
            .toJson()
            .containsKey('time_zone'),
        isFalse,
      );
    });

    test('reaches the wire on POST /auth/google', () async {
      final adapter = FakeHttpAdapter(
        (_) => jsonResponse('{"data": {"access_token": "at", "refresh_token": "rt", "user_id": "u"}}'),
      );
      await DioAuthApi(net: fakeNet(adapter)).signInWithGoogle(
        cairo,
      );
      expect((adapter.requests.single.data as Map<String, dynamic>)['time_zone'], 'Africa/Cairo');
    });
  });
}
