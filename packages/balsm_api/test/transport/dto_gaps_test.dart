import 'package:balsm_api/balsm_api.dart';
import 'package:dio/dio.dart';
import 'package:test/test.dart';

import '../helpers/fake_http_adapter.dart';

void main() {
  group('password endpoints', () {
    late FakeHttpAdapter adapter;
    late DioAuthApi api;

    setUp(() {
      adapter = FakeHttpAdapter((_) => jsonResponse('{"data": {}}'));
      api = DioAuthApi(net: fakeNet(adapter));
    });

    test('setPassword posts the password and device id', () async {
      await api.setPassword(const SetPasswordRequest(password: 'fixture-pw', deviceId: 'd1'));

      expect(adapter.requests.single.method, 'POST');
      expect(adapter.requests.single.path, ApiRoutes.auth_password);
      expect(adapter.requests.single.data, {'password': 'fixture-pw', 'device_id': 'd1'});
    });

    test('setPassword omits an unknown device id', () async {
      await api.setPassword(const SetPasswordRequest(password: 'fixture-pw'));

      expect(adapter.requests.single.data, {'password': 'fixture-pw'});
    });

    test('resetPassword posts email, code and new password', () async {
      await api.resetPassword(
        const ResetPasswordRequest(email: 'a@example.test', code: '000000', newPassword: 'fixture-pw'),
      );

      expect(adapter.requests.single.path, ApiRoutes.auth_password_reset);
      expect(adapter.requests.single.data, {'email': 'a@example.test', 'code': '000000', 'new_password': 'fixture-pw'});
    });

    test('passwordSignIn posts credentials with the device', () async {
      adapter = FakeHttpAdapter(
        (_) => jsonResponse(
          '{"data": {"access_token": "at", "refresh_token": "rt", "user_id": "u1", "is_new_user": false}}',
        ),
      );
      api = DioAuthApi(net: fakeNet(adapter));

      final res = await api.passwordSignIn(
        const PasswordSignInRequest(
          email: 'a@example.test',
          password: 'fixture-pw',
          deviceId: 'd1',
          deviceLabel: 'test',
        ),
      );

      expect(res.accessToken, 'at');
      expect(adapter.requests.single.path, ApiRoutes.auth_password_sign_in);
      expect(adapter.requests.single.data, {
        'email': 'a@example.test',
        'password': 'fixture-pw',
        'device_id': 'd1',
        'device_label': 'test',
      });
    });
  });

  group('care directory', () {
    test('pins sends every narrowing parameter and parses rows', () async {
      final adapter =
          FakeHttpAdapter((_) => jsonResponse('{"data": [{"id": "p1", "type": "lab", "lat": 1, "lng": 2}]}'));

      final res = await DioCareDirectoryApi(net: fakeNet(adapter))
          .pins(const CarePinsQuery(lat: 1, lng: 2, radiusKm: 3, type: 'lab', query: ' q ', limit: 4));

      expect(adapter.requests.single.path, ApiRoutes.care_pins);
      expect(
        adapter.requests.single.queryParameters,
        {'lat': 1.0, 'lng': 2.0, 'radius_km': 3.0, 'type': 'lab', 'q': 'q', 'limit': 4},
      );
      final pin = res.single;
      expect((pin.id, pin.type, pin.lat, pin.lng), ('p1', 'lab', 1.0, 2.0));
    });

    test('nearby sends the limit', () {
      expect(const NearbyCareQuery(lat: 1, lng: 2, limit: 5).toQueryParameters()['limit'], 5);
    });

    test('byId fetches one place with the position', () async {
      final adapter = FakeHttpAdapter((_) => jsonResponse('{"data": {"id": "e1", "type": "lab", "lat": 1, "lng": 2}}'));

      final res = await DioCareDirectoryApi(net: fakeNet(adapter)).byId('e1', lat: 3, lng: 4);

      expect(adapter.requests.single.path, ApiRoutes.careEntity('e1'));
      expect(adapter.requests.single.queryParameters, {'lat': 3.0, 'lng': 4.0});
      expect(res!.id, 'e1');
    });

    test('byId reads 404 as no longer listed', () async {
      final adapter = FakeHttpAdapter((_) => jsonResponse('{}', status: 404));

      expect(await DioCareDirectoryApi(net: fakeNet(adapter)).byId('gone'), isNull);
      expect(adapter.requests.single.queryParameters, isEmpty);
    });

    test('byId rethrows other failures', () async {
      final adapter = FakeHttpAdapter((_) => jsonResponse('{}', status: 500));

      await expectLater(
        DioCareDirectoryApi(net: fakeNet(adapter)).byId('e1'),
        throwsA(isA<ApiException>().having((e) => e.statusCode, 'statusCode', 500)),
      );
    });
  });

  test('a deletion awaits confirmation only when the server emailed a link', () {
    expect(DeletionIntakeResponse.fromJson(const {'confirmation': 'email'}).awaitsEmailConfirmation, isTrue);
    expect(DeletionIntakeResponse.fromJson(const {'confirmation': 'none'}).awaitsEmailConfirmation, isFalse);
  });

  test('a cancelled deletion carries the state', () {
    expect(DeletionCancelResponse.fromJson(const {'deletion_state': 'ACTIVE'}).deletionState, 'ACTIVE');
  });

  test('a non-map envelope error is a server_error', () {
    final e = ApiException.fromEnvelopeError('boom', statusCode: 500);

    expect((e.code, e.statusCode, e.fromEnvelope), ('server_error', 500, true));
  });

  test('unwrapNullableEnvelope throws on an envelope error', () {
    final response = Response<dynamic>(
      requestOptions: RequestOptions(path: '/x'),
      data: <String, dynamic>{
        'error': <String, dynamic>{'code': 'Nope'},
      },
    );

    expect(() => unwrapNullableEnvelope(response), throwsA(isA<ApiException>().having((e) => e.code, 'code', 'Nope')));
  });

  test('PhiLeakInterceptor passes responses through untouched', () async {
    final dio = fakeDio(FakeHttpAdapter((_) => jsonResponse('{"data": {"email": "a@example.test"}}')))
      ..interceptors.add(PhiLeakInterceptor());

    final res = await dio.get<dynamic>('/x');

    expect(res.data, {
      'data': {'email': 'a@example.test'},
    });
  });
}
