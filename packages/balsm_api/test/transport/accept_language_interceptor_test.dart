import 'package:balsm_api/balsm_api.dart';
import 'package:dio/dio.dart' show Options;
import 'package:test/test.dart';

import '../helpers/fake_http_adapter.dart';

void main() {
  test('sends the current language, read per request', () async {
    var lang = 'ar';
    final adapter = FakeHttpAdapter((_) => jsonResponse('{"data": {}}'));
    final dio = fakeDio(adapter)..interceptors.add(AcceptLanguageInterceptor(() => lang));

    await dio.get<dynamic>('/a');
    lang = 'en';
    await dio.get<dynamic>('/b');

    expect(adapter.requests.map((r) => r.headers['Accept-Language']), ['ar', 'en']);
  });

  test('keeps a header the request set itself, and sends none for a blank language', () async {
    final adapter = FakeHttpAdapter((_) => jsonResponse('{"data": {}}'));
    final dio = fakeDio(adapter)..interceptors.add(AcceptLanguageInterceptor(() => ' '));

    await dio.get<dynamic>('/a');
    final own = fakeDio(adapter)..interceptors.add(AcceptLanguageInterceptor(() => 'ar'));
    await own.get<dynamic>('/b', options: Options(headers: {'accept-language': 'fr'}));

    expect(adapter.requests[0].headers.containsKey('Accept-Language'), isFalse);
    // Dio's header map is case-insensitive: one header, the request's own.
    expect(adapter.requests[1].headers['Accept-Language'], 'fr');
  });
}
