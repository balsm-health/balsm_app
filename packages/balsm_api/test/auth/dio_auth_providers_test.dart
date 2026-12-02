import 'package:balsm_api/balsm_api.dart';
import 'package:test/test.dart';

import '../helpers/fake_http_adapter.dart';

void main() {
  test('getProviders GETs /auth/providers and parses both switches', () async {
    final adapter = FakeHttpAdapter((_) => jsonResponse('{"data": {"apple": true, "google": false}}'));
    final res = await DioAuthApi(net: fakeNet(adapter)).getProviders();

    expect(adapter.requests.single.method, 'GET');
    expect(adapter.requests.single.path, '/auth/providers');
    expect(res.apple, isTrue);
    expect(res.google, isFalse);
  });

  test('a provider the answer leaves out is off', () async {
    final adapter = FakeHttpAdapter((_) => jsonResponse('{"data": {"apple": true}}'));
    final res = await DioAuthApi(net: fakeNet(adapter)).getProviders();

    expect(res.apple, isTrue);
    expect(res.google, isFalse);
  });

  test('an older server without the route surfaces a 404', () {
    final adapter = FakeHttpAdapter((_) => jsonResponse('{"error": {"code": "not_found"}}', status: 404));
    expect(
      DioAuthApi(net: fakeNet(adapter)).getProviders(),
      throwsA(isA<ApiException>().having((e) => e.statusCode, 'status', 404)),
    );
  });
}
