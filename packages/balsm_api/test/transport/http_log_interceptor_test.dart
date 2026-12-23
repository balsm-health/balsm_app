import 'package:balsm_api/balsm_api.dart';
import 'package:dio/dio.dart';
import 'package:test/test.dart';

import '../helpers/fake_http_adapter.dart';

typedef _Line = ({String text, String name, int level, Object? error});

/// Dio with only the log interceptor, collecting what it would print.
(Dio, List<_Line>) _logged(FakeHttpAdapter adapter, {bool redact = false}) {
  final lines = <_Line>[];
  final dio = fakeDio(adapter)
    ..interceptors.add(
      HttpLogInterceptor(
        redact: redact,
        log: (message, {name = '', level = 0, error}) =>
            lines.add((text: message, name: name, level: level, error: error)),
      ),
    );
  return (dio, lines);
}

/// Encodable by neither `jsonEncode` nor the pretty printer.
class _Opaque {
  @override
  String toString() => 'opaque-value';
}

void main() {
  test('request line carries method, URL, headers, body and a runnable curl', () async {
    final (dio, lines) = _logged(FakeHttpAdapter((_) => jsonResponse('{"data": {"ok": true}}')));

    await dio.post<dynamic>('/x', data: {'note': "it's"});

    final request = lines.first;
    expect(request.name, 'balsm.http');
    expect(request.level, 700);
    expect(request.text, startsWith('→ POST https://api.test/x'));
    expect(request.text, contains('\n    Accept: application/json'));
    expect(request.text, contains('body: {\n    "note": "it\'s"'));
    expect(request.text, contains("curl -X POST 'https://api.test/x'"));
    expect(request.text, contains(r"""-d '{"note":"it'\''s"}'"""));

    final response = lines.last;
    expect(response.level, 800);
    expect(response.text, matches(RegExp(r'^← 200 POST https://api\.test/x \(\d+ms\)')));
    expect(response.text, contains('content-type: application/json'));
    expect(response.text, contains('"ok": true'));
  });

  test('redact hides credentials in headers, body and curl but sends them on the wire', () async {
    final adapter = FakeHttpAdapter((_) => jsonResponse('{"data": {"refresh_token": "server-secret"}}'));
    final (dio, lines) = _logged(adapter, redact: true);

    await dio.post<dynamic>(
      '/x',
      data: {'password': 'pw-secret'},
      options: Options(headers: {'Authorization': 'Bearer bearer-secret', 'Cookie': 'cookie-secret'}),
    );

    final printed = lines.map((l) => l.text).join('\n');
    expect(printed, isNot(contains('secret')));
    expect(printed, contains('Authorization: Bearer ${HttpLogInterceptor.redacted}'));
    expect(printed, contains('Cookie: ${HttpLogInterceptor.redacted}'));
    expect(adapter.requests.single.headers['Authorization'], 'Bearer bearer-secret');
    expect(adapter.requests.single.data, {'password': 'pw-secret'});
  });

  test('a failed response is logged with status, headers and body', () async {
    final (dio, lines) = _logged(FakeHttpAdapter((_) => jsonResponse('{"error": {"code": "Nope"}}', status: 401)));

    await expectLater(dio.get<dynamic>('/x'), throwsA(isA<DioException>()));

    final failure = lines.last;
    expect(failure.level, 1000);
    expect(failure.error, isNotNull);
    expect(failure.text, startsWith('✗ 401 GET https://api.test/x'));
    expect(failure.text, contains('"code": "Nope"'));
  });

  test('a failure with no response is labelled by its type and has no body', () async {
    final (dio, lines) =
        _logged(FakeHttpAdapter((o) => throw DioException.connectionError(requestOptions: o, reason: 'x')));

    await expectLater(dio.get<dynamic>('/x'), throwsA(isA<DioException>()));

    expect(lines.last.text, startsWith('✗ connectionError GET'));
    expect(lines.last.text, isNot(contains('body:')));
  });

  test('string bodies print as given and empty ones are left out', () {
    final lines = <String>[];
    HttpLogInterceptor(log: (message, {name = '', level = 0, error}) => lines.add(message))
      ..onRequest(RequestOptions(path: '/x', data: 'plain'), RequestInterceptorHandler())
      ..onRequest(RequestOptions(path: '/x', data: ''), RequestInterceptorHandler());

    expect(lines.first, contains('body: plain'));
    expect(lines.first, contains("-d 'plain'"));
    expect(lines.last, isNot(contains('body:')));
    expect(lines.last, isNot(contains('-d ')));
  });

  test('a body that cannot be JSON encoded still logs', () {
    final lines = <String>[];
    HttpLogInterceptor(log: (message, {name = '', level = 0, error}) => lines.add(message)).onRequest(
      RequestOptions(path: '/x', data: {'v': _Opaque()}),
      RequestInterceptorHandler(),
    );

    expect(lines.single, contains('body: {v: opaque-value}'));
    expect(lines.single, contains("-d '{v: opaque-value}'"));
  });

  test('no elapsed time when the request was never stamped', () {
    final lines = <String>[];
    HttpLogInterceptor(log: (message, {name = '', level = 0, error}) => lines.add(message)).onResponse(
      Response<dynamic>(requestOptions: RequestOptions(path: '/x', baseUrl: 'https://api.test'), statusCode: 204),
      ResponseInterceptorHandler(),
    );

    expect(lines.single, '← 204 GET https://api.test/x');
  });
}
