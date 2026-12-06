import 'package:balsm_api/balsm_api.dart';
import 'package:test/test.dart';

import '../helpers/fake_http_adapter.dart';

const _list = '{"data": {"identities": [ '
    '{"provider": "email", "email": "a@b.c", "linked_at": "2026-11-01T10:00:00Z", "can_disconnect": true}, '
    '{"provider": "google", "email": null, "linked_at": "2026-11-30T10:00:00Z", "can_disconnect": false} '
    ']}}';

void main() {
  test('getIdentities GETs /account/identities and parses the list', () async {
    final adapter = FakeHttpAdapter((_) => jsonResponse(_list));
    final res = await DioAuthApi(net: fakeNet(adapter)).getIdentities();

    expect(adapter.requests.single.method, 'GET');
    expect(adapter.requests.single.path, '/account/identities');
    expect(res.identities.map((i) => i.provider), ['email', 'google']);
    expect(res.identities.first.email, 'a@b.c');
    expect(res.identities.first.canDisconnect, isTrue);
    expect(res.identities.last.email, isNull);
    expect(res.identities.last.canDisconnect, isFalse);
    expect(res.identities.last.linkedAt, DateTime.utc(2026, 11, 30, 10));
  });

  test('has_password parses when present and stays null when the server omits it', () {
    final withField = AccountIdentitiesResponse.fromJson({
      'identities': [
        {'provider': 'email', 'email': 'a@b.c', 'can_disconnect': true, 'has_password': false},
        {'provider': 'google', 'can_disconnect': true, 'has_password': false},
      ],
    });
    expect(withField.identities.first.hasPassword, isFalse);
    expect(withField.identities.last.hasPassword, isFalse);

    final set = AccountIdentity.fromJson({'provider': 'email', 'can_disconnect': true, 'has_password': true});
    expect(set.hasPassword, isTrue);

    // An older server: unknown, not "no password".
    final older = AccountIdentity.fromJson({'provider': 'email', 'can_disconnect': true});
    expect(older.hasPassword, isNull);
  });

  test('setPassword POSTs the password and this device id to /auth/password', () async {
    final adapter = FakeHttpAdapter((_) => jsonResponse('{"data": {"password_set": true}}'));
    await DioAuthApi(net: fakeNet(adapter))
        .setPassword(const SetPasswordRequest(password: 'correct-horse', deviceId: 'dev-1'));

    expect(adapter.requests.single.method, 'POST');
    expect(adapter.requests.single.path, '/auth/password');
    expect(adapter.requests.single.data, {'password': 'correct-horse', 'device_id': 'dev-1'});
  });

  test('linkGoogle POSTs only the id_token', () async {
    final adapter = FakeHttpAdapter((_) => jsonResponse(_list));
    final res = await DioAuthApi(net: fakeNet(adapter)).linkGoogle(const LinkGoogleIdentityRequest(idToken: 'gt'));

    expect(adapter.requests.single.method, 'POST');
    expect(adapter.requests.single.path, '/account/identities/google');
    expect(adapter.requests.single.data, {'id_token': 'gt'});
    expect(res.identities, hasLength(2));
  });

  test('linkApple POSTs id_token, authorization_code and the raw nonce', () async {
    final adapter = FakeHttpAdapter((_) => jsonResponse(_list));
    await DioAuthApi(net: fakeNet(adapter))
        .linkApple(const LinkAppleIdentityRequest(idToken: 'at', authorizationCode: 'code', nonce: 'raw'));

    expect(adapter.requests.single.path, '/account/identities/apple');
    expect(adapter.requests.single.data, {'id_token': 'at', 'authorization_code': 'code', 'nonce': 'raw'});
  });

  test('unlinkIdentity DELETEs /account/identities/{provider}', () async {
    final adapter = FakeHttpAdapter((_) => jsonResponse(_list));
    await DioAuthApi(net: fakeNet(adapter)).unlinkIdentity('apple');

    expect(adapter.requests.single.method, 'DELETE');
    expect(adapter.requests.single.path, '/account/identities/apple');
  });

  void linkConflict(String code) {
    test('409 $code surfaces the server code', () {
      final adapter = FakeHttpAdapter((_) => jsonResponse('{"error": {"code": "$code"}}', status: 409));
      expect(
        DioAuthApi(net: fakeNet(adapter)).linkGoogle(const LinkGoogleIdentityRequest(idToken: 't')),
        throwsA(isA<ApiException>().having((e) => e.code, 'code', code).having((e) => e.statusCode, 'status', 409)),
      );
    });
  }

  ['IdentityInUse', 'ProviderAlreadyLinked'].forEach(linkConflict);

  test('409 LastSignInMethod on unlink surfaces the server code', () {
    final adapter = FakeHttpAdapter((_) => jsonResponse('{"error": {"code": "LastSignInMethod"}}', status: 409));
    expect(
      DioAuthApi(net: fakeNet(adapter)).unlinkIdentity('google'),
      throwsA(isA<ApiException>().having((e) => e.code, 'code', 'LastSignInMethod')),
    );
  });

  test('startEmailIdentity POSTs the email and language and reads the code lifetime', () async {
    final adapter = FakeHttpAdapter((_) => jsonResponse('{"data": {"expires_in_seconds": 600}}'));
    final res = await DioAuthApi(net: fakeNet(adapter))
        .startEmailIdentity(const StartEmailIdentityRequest(email: 'a@b.c', language: 'ar'));

    expect(adapter.requests.single.method, 'POST');
    expect(adapter.requests.single.path, '/account/identities/email/start');
    expect(adapter.requests.single.data, {'email': 'a@b.c', 'language': 'ar'});
    expect(res.expiresInSeconds, 600);
  });

  test('completeEmailIdentity POSTs email, code and password and parses the list', () async {
    final adapter = FakeHttpAdapter((_) => jsonResponse(_list));
    final res = await DioAuthApi(net: fakeNet(adapter)).completeEmailIdentity(
      const CompleteEmailIdentityRequest(email: 'a@b.c', code: '123456', password: 'correct horse'),
    );

    expect(adapter.requests.single.path, '/account/identities/email/complete');
    expect(adapter.requests.single.data, {'email': 'a@b.c', 'code': '123456', 'password': 'correct horse'});
    expect(res.identities.map((i) => i.provider), ['email', 'google']);
  });

  void completeFailure((int, String) c) {
    final (status, code) = c;
    test('$status $code on email complete surfaces the server code', () {
      final adapter = FakeHttpAdapter((_) => jsonResponse('{"error": {"code": "$code"}}', status: status));
      expect(
        DioAuthApi(net: fakeNet(adapter)).completeEmailIdentity(
          const CompleteEmailIdentityRequest(email: 'a@b.c', code: '1', password: 'p'),
        ),
        throwsA(isA<ApiException>().having((e) => e.code, 'code', code)),
      );
    });
  }

  [(409, 'EmailInUse'), (422, 'InvalidCode'), (400, 'WeakPassword')].forEach(completeFailure);
}
