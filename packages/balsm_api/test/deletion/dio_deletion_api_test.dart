import 'package:balsm_api/balsm_api.dart';
import 'package:dio/dio.dart';
import 'package:test/test.dart';

import '../helpers/fake_http_adapter.dart';

void main() {
  test('requestIntake POSTs and parses grace_until as UTC', () async {
    final adapter = FakeHttpAdapter(
      (_) => jsonResponse(
        '{"data": {"grace_until": "2026-07-30T00:00:00+02:00", "deletion_state": "DELETION_REQUESTED"}}',
      ),
    );
    final api = DioDeletionApi(net: fakeNet(adapter));

    final res = await api.requestIntake();

    expect(adapter.requests.single.path, '/deletion/intake');
    expect(adapter.requests.single.method, 'POST');
    expect(res.graceUntil!.isUtc, isTrue);
    expect(res.deletionState, 'DELETION_REQUESTED');
  });

  test('cancel POSTs and parses deletion_state', () async {
    final adapter = FakeHttpAdapter((_) => jsonResponse('{"data": {"deletion_state": "DELETION_CANCELLED"}}'));
    final res = await DioDeletionApi(net: fakeNet(adapter)).cancel();
    expect(res.deletionState, 'DELETION_CANCELLED');
  });

  test('deleteImmediately POSTs /deletion/immediate and accepts 204', () async {
    final adapter = FakeHttpAdapter((_) => jsonResponse('', status: 204));
    await DioDeletionApi(net: fakeNet(adapter)).deleteImmediately();
    expect(adapter.requests.single.path, '/deletion/immediate');
    expect(adapter.requests.single.method, 'POST');
  });

  test('envelope error surfaces as fromEnvelope ApiException', () {
    final adapter = FakeHttpAdapter((_) => jsonResponse('{"error": {"message": "already pending"}}'));
    expect(
      DioDeletionApi(net: fakeNet(adapter)).requestIntake(),
      throwsA(isA<ApiException>().having((e) => e.serverMessage, 'serverMessage', 'already pending')),
    );
  });

  group('re-authentication', () {
    test('requestIntake without reauth sends no body', () async {
      final adapter = FakeHttpAdapter((_) => jsonResponse('{"data": {"grace_until": null, "confirmation": "email"}}'));
      await DioDeletionApi(net: fakeNet(adapter)).requestIntake();
      expect(adapter.requests.single.data, isNull);
    });

    test('password proof is sent under reauth', () async {
      final adapter = FakeHttpAdapter((_) => jsonResponse('{"data": {"grace_until": null, "confirmation": "email"}}'));
      await DioDeletionApi(net: fakeNet(adapter)).requestIntake(reauth: const PasswordReauth('hunter2'));
      expect(adapter.requests.single.data, {
        'reauth': {'method': 'password', 'password': 'hunter2'},
      });
    });

    test('apple proof carries the id token and the raw nonce', () async {
      final adapter = FakeHttpAdapter((_) => jsonResponse('', status: 204));
      await DioDeletionApi(net: fakeNet(adapter))
          .deleteImmediately(reauth: const AppleReauth(idToken: 'id.tok', nonce: 'raw-nonce'));
      expect(adapter.requests.single.data, {
        'reauth': {'method': 'apple', 'id_token': 'id.tok', 'nonce': 'raw-nonce'},
      });
    });

    test('google proof carries the id token', () {
      expect(const GoogleReauth(idToken: 'g.tok').toJson(), {'method': 'google', 'id_token': 'g.tok'});
    });

    test('a proof never prints its secret', () {
      for (final proof in const <DeletionReauth>[
        PasswordReauth('hunter2'),
        AppleReauth(idToken: 'id.tok', nonce: 'raw-nonce'),
        GoogleReauth(idToken: 'g.tok'),
      ]) {
        expect('$proof', isNot(anyOf(contains('hunter2'), contains('tok'), contains('raw-nonce'))));
      }
    });

    test('403 ReauthFailed surfaces its code', () {
      final adapter = FakeHttpAdapter(
        (_) => jsonResponse('{"error": {"code": "ReauthFailed"}}', status: 403),
      );
      expect(
        DioDeletionApi(net: fakeNet(adapter)).requestIntake(reauth: const PasswordReauth('x')),
        throwsA(isA<ApiException>().having((e) => (e.statusCode, e.code), 'status+code', (403, 'ReauthFailed'))),
      );
    });
  });

  group('status, resend, cancel-pending', () {
    test('status GETs /account/deletion/status and parses the awaiting state', () async {
      final adapter = FakeHttpAdapter(
        (_) => jsonResponse(
          '{"data": {"state": "awaiting_email_confirmation", "email_sent_to": "m***@g***.com", '
          '"expires_at": "2026-12-02T10:00:00Z", "grace_until": null}}',
        ),
      );
      final res = await DioDeletionApi(net: fakeNet(adapter)).status();
      expect(adapter.requests.single.path, '/account/deletion/status');
      expect(adapter.requests.single.method, 'GET');
      expect(res.state, 'awaiting_email_confirmation');
      expect(res.emailSentTo, 'm***@g***.com');
      expect(res.expiresAt, DateTime.utc(2026, 12, 2, 10));
      expect(res.graceUntil, isNull);
    });

    test('status parses scheduled with grace_until as UTC', () async {
      final adapter = FakeHttpAdapter(
        (_) => jsonResponse(
          '{"data": {"state": "scheduled", "email_sent_to": null, "expires_at": null, '
          '"grace_until": "2026-12-31T02:00:00+02:00"}}',
        ),
      );
      final res = await DioDeletionApi(net: fakeNet(adapter)).status();
      expect(res.state, 'scheduled');
      expect(res.graceUntil, DateTime.utc(2026, 12, 31));
      expect(res.graceUntil!.isUtc, isTrue);
    });

    test('resend POSTs /account/deletion/resend', () async {
      final adapter = FakeHttpAdapter((_) => jsonResponse('{"data": {"state": "awaiting_email_confirmation"}}'));
      final res = await DioDeletionApi(net: fakeNet(adapter)).resendConfirmation();
      expect((adapter.requests.single.method, adapter.requests.single.path), ('POST', '/account/deletion/resend'));
      expect(res.state, 'awaiting_email_confirmation');
    });

    test('resend 429 carries Retry-After', () {
      final adapter = FakeHttpAdapter(
        (_) => jsonResponse(
          '{"error": {"code": "TooManyRequests"}}',
          status: 429,
          headers: {
            'retry-after': ['1200'],
          },
        ),
      );
      expect(
        DioDeletionApi(net: fakeNet(adapter)).resendConfirmation(),
        throwsA(isA<ApiException>().having((e) => (e.statusCode, e.retryAfterSeconds), 'status+retry', (429, 1200))),
      );
    });

    test('cancel-pending POSTs /account/deletion/cancel-pending', () async {
      final adapter = FakeHttpAdapter((_) => jsonResponse('{"data": {"state": "none"}}'));
      final res = await DioDeletionApi(net: fakeNet(adapter)).cancelPending();
      expect(adapter.requests.single.path, '/account/deletion/cancel-pending');
      expect(res.state, 'none');
    });
  });

  group('confirm by emailed link (JSON)', () {
    test('POSTs the token in the body, never the query', () async {
      final adapter = FakeHttpAdapter((_) => jsonResponse('{"data": {"grace_until": "2026-12-31T00:00:00Z"}}'));
      final res = await DioDeletionApi(net: fakeNet(adapter)).confirmByLink('tok-123');
      final req = adapter.requests.single;
      expect((req.method, req.path), ('POST', '/deletion/confirm'));
      expect(req.queryParameters, isEmpty);
      expect(req.data, {'token': 'tok-123'});
      expect(req.headers[Headers.contentTypeHeader], contains('application/json'));
      expect(res.graceUntil, DateTime.utc(2026, 12, 31));
    });

    test('an empty 200 body still confirms', () async {
      final adapter = FakeHttpAdapter((_) => jsonResponse(''));
      final res = await DioDeletionApi(net: fakeNet(adapter)).confirmByLink('t');
      expect(res.graceUntil, isNull);
    });

    test('410 is gone', () {
      final adapter = FakeHttpAdapter((_) => jsonResponse('{"error": {"code": "LinkExpired"}}', status: 410));
      expect(
        DioDeletionApi(net: fakeNet(adapter)).confirmByLink('t'),
        throwsA(isA<ApiException>().having((e) => e.statusCode, 'status', 410)),
      );
    });
  });

  group('cancel by emailed link (JSON)', () {
    test('POSTs the token in the body of /deletion/cancel', () async {
      final adapter = FakeHttpAdapter((_) => jsonResponse('{"data": {"state": "none"}}'));
      final res = await DioDeletionApi(net: fakeNet(adapter)).cancelByLink('tok-9');
      final req = adapter.requests.single;
      expect((req.method, req.path), ('POST', '/deletion/cancel'));
      expect(req.data, {'token': 'tok-9'});
      expect(req.queryParameters, isEmpty);
      expect(res.state, 'none');
    });

    test('the signed-in cancel still sends no token', () async {
      final adapter = FakeHttpAdapter((_) => jsonResponse('{"data": {"cancelled": true}}'));
      await DioDeletionApi(net: fakeNet(adapter)).cancel();
      expect(adapter.requests.single.data, isNull);
    });

    test('410 is gone', () {
      final adapter = FakeHttpAdapter((_) => jsonResponse('{"error": {"code": "LinkInvalid"}}', status: 410));
      expect(
        DioDeletionApi(net: fakeNet(adapter)).cancelByLink('t'),
        throwsA(isA<ApiException>().having((e) => e.statusCode, 'status', 410)),
      );
    });
  });
}
