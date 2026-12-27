import 'dart:io';

import 'package:core/core.dart';
import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';

class _Failing implements HttpClientAdapter {
  _Failing(this.cause);
  final Object cause;

  @override
  Future<ResponseBody> fetch(RequestOptions options, Stream<List<int>>? stream, Future<void>? cancelFuture) =>
      throw DioException(requestOptions: options, type: DioExceptionType.connectionError, error: cause);

  @override
  void close({bool force = false}) {}
}

void main() {
  Future<String> reason(ServerHealthProbe probe, [String url = 'http://x']) async =>
      (await probe.check(url) as ServerUnreachable).reason;

  test('a URL dio rejects is reported, not thrown', () async {
    expect(await reason(const ServerHealthProbe(), 'not a url'), 'Unexpected error');
  });

  test('socket causes are told apart by their OS code too', () async {
    for (final (code, text) in [
      (8, 'Host not found — check the URL'),
      (61, 'Connection refused — is the server running?'),
      (51, 'Network unreachable'),
    ]) {
      final probe = ServerHealthProbe(adapter: _Failing(SocketException('', osError: OSError('', code))));
      expect(await reason(probe), text, reason: '$code');
    }
    expect(await reason(ServerHealthProbe(adapter: _Failing(StateError('x')))), 'Cannot reach server');
  });
}
