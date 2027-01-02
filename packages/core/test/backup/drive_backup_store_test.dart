import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:core/core.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

/// Minimal Drive v3 appDataFolder fake: files.list (paged), multipart create,
/// media update, media get, delete.
class _FakeDrive {
  final Map<String, ({String name, String content})> files = {};
  final List<String> queries = [];
  int pageSize = 1000;
  int creates = 0;
  int updates = 0;
  http.Response? failUpload;
  Map<String, Object?>? storageQuota;
  int _next = 0;

  /// Responses the next DELETE calls get instead of succeeding, in order.
  final List<http.Response> deleteFailures = [];
  Duration deleteDelay = Duration.zero;
  int deletesInFlight = 0;
  int maxDeletesInFlight = 0;
  int deleteCalls = 0;
  final List<_CountingClient> clients = [];

  http.Client client() {
    final c = _CountingClient(MockClient(_handle));
    clients.add(c);
    return c;
  }

  Future<http.Response> _handle(http.Request r) async {
    final json = {'content-type': 'application/json'};
    final path = r.url.path;
    if (r.method == 'DELETE') {
      deleteCalls++;
      deletesInFlight++;
      maxDeletesInFlight = deletesInFlight > maxDeletesInFlight ? deletesInFlight : maxDeletesInFlight;
      try {
        await Future<void>.delayed(deleteDelay);
        if (deleteFailures.isNotEmpty) return deleteFailures.removeAt(0);
      } finally {
        deletesInFlight--;
      }
    }
    if (path.contains('/upload/')) {
      if (failUpload != null) return failUpload!;
      final body = r.body;
      final raw = body.split('\r\n\r\n').last.split('\r\n--').first;
      final content = body.contains('base64') ? utf8.decode(base64.decode(raw)) : raw;
      if (r.method == 'POST') {
        creates++;
        final name = RegExp(r'"name"\s*:\s*"([^"]*)"').firstMatch(body)!.group(1)!;
        final id = 'id${_next++}';
        files[id] = (name: name, content: content);
        return http.Response(jsonEncode({'id': id}), 200, headers: json);
      }
      updates++;
      final id = path.split('/').last;
      files[id] = (name: files[id]!.name, content: content);
      return http.Response(jsonEncode({'id': id}), 200, headers: json);
    }
    if (r.method == 'DELETE') {
      files.remove(path.split('/').last);
      return http.Response('', 204);
    }
    if (path.endsWith('/about')) {
      final about = {
        if (storageQuota != null) 'storageQuota': storageQuota,
        if (r.url.queryParameters['fields'] == 'user(emailAddress)') 'user': {'emailAddress': 'someone@example.com'},
      };
      return http.Response(jsonEncode(about), 200, headers: json);
    }
    if (path.endsWith('/files')) {
      final q = r.url.queryParameters['q']!;
      queries.add(q);
      final exact = RegExp(r"name = '((?:[^'\\]|\\.)*)'").firstMatch(q)?.group(1);
      String unesc(String s) => s.replaceAll(r"\'", "'").replaceAll(r'\\', r'\');
      final hits = files.entries.where((e) => exact == null || e.value.name == unesc(exact)).toList();
      final start = int.parse(r.url.queryParameters['pageToken'] ?? '0');
      final page = hits.skip(start).take(pageSize);
      final more = start + pageSize < hits.length;
      return http.Response(
        jsonEncode({
          'files': page.map((e) => {'id': e.key, 'name': e.value.name}).toList(),
          if (more) 'nextPageToken': '${start + pageSize}',
        }),
        200,
        headers: json,
      );
    }
    // files.get?alt=media
    final f = files[path.split('/').last];
    return f == null
        ? http.Response('{}', 404)
        : http.Response(f.content, 200, headers: {'content-type': 'application/octet-stream'});
  }
}

class _CountingClient extends http.BaseClient {
  _CountingClient(this._inner);
  final http.Client _inner;
  int closes = 0;

  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) => _inner.send(request);

  @override
  void close() => closes++;
}

http.Response _apiError(int status, String reason) => http.Response(
      jsonEncode({
        'error': {
          'code': status,
          'message': reason,
          'errors': [
            {'reason': reason, 'message': reason},
          ],
        },
      }),
      status,
      headers: {'content-type': 'application/json'},
    );

Uint8List _b(String s) => Uint8List.fromList(utf8.encode(s));

void main() {
  late _FakeDrive fake;
  late DriveBackupStore store;

  final waits = <Duration>[];

  setUp(() {
    fake = _FakeDrive();
    waits.clear();
    store = DriveBackupStore(
      clientFactory: () async => fake.client(),
      delay: (d) async => waits.add(d),
    );
  });

  group('one client per store', () {
    test('every call shares one client until close, which closes it once', () async {
      await store.put('backup/a/manifest', _b('x'));
      await store.get('backup/a/manifest');
      await store.list('backup/');
      expect(fake.clients, hasLength(1));

      await store.close();
      await store.close();
      expect(fake.clients.single.closes, 1);
    });

    test('a call after close opens a new client', () async {
      await store.list('backup/');
      await store.close();
      await store.list('backup/');
      expect(fake.clients, hasLength(2));
      expect(fake.clients.last.closes, 0);
    });

    test('close waits for calls in flight before closing their client', () async {
      await Future.wait(['backup/a/1', 'backup/a/2'].map((p) => store.put(p, _b('x'))));
      fake.deleteDelay = const Duration(milliseconds: 20);
      final deleting = store.deletePrefix('backup/a/');
      await Future<void>.delayed(const Duration(milliseconds: 5));
      await store.close();
      expect(fake.clients.single.closes, 0);
      await deleting;
      expect(fake.clients.single.closes, 1);
      expect(await store.list('backup/'), isEmpty);
    });
  });

  group('deletes on the erasure path', () {
    test('deletePrefix runs at most 8 deletes at once and deletes everything', () async {
      await Future.wait(List.generate(30, (i) => store.put('backup/a/files/$i', _b('x'))));
      fake.deleteDelay = const Duration(milliseconds: 2);
      await store.deletePrefix('backup/a/');
      expect(fake.maxDeletesInFlight, inInclusiveRange(2, 8));
      expect(fake.files, isEmpty);
    });

    test('a 429 or a 403 rate limit is retried with growing backoff', () async {
      await store.put('backup/a/1', _b('x'));
      fake.deleteFailures.addAll([
        http.Response('{}', 429),
        _apiError(403, 'userRateLimitExceeded'),
        _apiError(403, 'rateLimitExceeded'),
      ]);
      await store.deletePrefix('backup/a/');
      expect(fake.files, isEmpty);
      expect(waits, hasLength(3));
      expect(waits[1], greaterThan(waits[0]));
      expect(waits[2], greaterThan(waits[1]));
    });

    test('single deletes retry rate limits too', () async {
      await store.put('backup/a/1', _b('x'));
      fake.deleteFailures.add(http.Response('{}', 429));
      await store.delete('backup/a/1');
      expect(fake.files, isEmpty);
      expect(waits, hasLength(1));
    });

    test('rate limiting that never clears gives up', () async {
      await store.put('backup/a/1', _b('x'));
      fake.deleteFailures.addAll(List.generate(20, (_) => http.Response('{}', 429)));
      await expectLater(store.deletePrefix('backup/a/'), throwsA(anything));
      expect(fake.files, hasLength(1));
    });

    test('other errors are not retried', () async {
      await store.put('backup/a/1', _b('x'));
      fake.deleteFailures.add(_apiError(403, 'insufficientPermissions'));
      await expectLater(store.deletePrefix('backup/a/'), throwsA(anything));
      expect(waits, isEmpty);
      expect(fake.deleteCalls, 1);
    });

    test('an object already gone (404) counts as deleted', () async {
      await store.put('backup/a/1', _b('x'));
      fake.deleteFailures.add(http.Response('{}', 404));
      await store.deletePrefix('backup/a/');
      expect(waits, isEmpty);
    });
  });

  test('put creates, then updates the same name', () async {
    await store.put('backup/a/manifest', _b('one'));
    await store.put('backup/a/manifest', _b('two'));
    expect(fake.creates, 1);
    expect(fake.updates, 1);
    expect(fake.files.values.single.name, 'backup/a/manifest');
    expect(utf8.decode((await store.get('backup/a/manifest'))!), 'two');
  });

  test('the account is the one Drive names', () async {
    expect(await store.accountEmail(), 'someone@example.com');
  });

  test('quota maps the Drive usage and limit', () async {
    fake.storageQuota = {'usage': '1500', 'limit': '16106127360'};
    final q = (await store.quota())!;
    expect(q.usedBytes, 1500);
    expect(q.limitBytes, 16106127360);
  });

  test('quota without a limit is unlimited', () async {
    fake.storageQuota = {'usage': '42'};
    final q = (await store.quota())!;
    expect(q.usedBytes, 42);
    expect(q.limitBytes, isNull);
  });

  test('quota is null when Drive reports none', () async {
    expect(await store.quota(), isNull);
  });

  test('get returns null for a missing path', () async {
    expect(await store.get('backup/a/nope'), isNull);
  });

  test('list pages and filters startsWith client-side', () async {
    fake.pageSize = 2;
    await Future.wait(
      ['backup/a/db/1', 'backup/a/db/2', 'backup/a/files/x', 'other/backup/a/db/9', 'backup/b/db/1']
          .map((p) => store.put(p, _b('x'))),
    );
    expect(await store.list('backup/a/'), {'backup/a/db/1', 'backup/a/db/2', 'backup/a/files/x'});
    expect(fake.queries.any((q) => q.contains('name contains')), isFalse);
    expect(fake.queries.last, contains("'appDataFolder' in parents"));
  });

  test('single quotes in paths are escaped in queries', () async {
    await store.put("backup/it's/manifest", _b('x'));
    expect(await store.list("backup/it's/"), {"backup/it's/manifest"});
    expect(fake.queries.any((q) => q.contains(r"it\'s")), isTrue);
  });

  test('delete removes one path; deletePrefix removes all under prefix', () async {
    await Future.wait(['backup/a/db/1', 'backup/a/db/2', 'backup/b/db/1'].map((p) => store.put(p, _b('x'))));
    await store.delete('backup/a/db/1');
    expect(await store.list('backup/'), {'backup/a/db/2', 'backup/b/db/1'});
    await store.deletePrefix('backup/a/');
    expect(await store.list('backup/'), {'backup/b/db/1'});
  });

  test('403 storageQuotaExceeded maps to BackupStoreQuotaException', () async {
    fake.failUpload = http.Response(
      jsonEncode({
        'error': {
          'code': 403,
          'message': 'quota',
          'errors': [
            {'reason': 'storageQuotaExceeded', 'message': 'quota'},
          ],
        },
      }),
      403,
      headers: {'content-type': 'application/json'},
    );
    await expectLater(store.put('backup/a/db/1', _b('x')), throwsA(isA<BackupStoreQuotaException>()));
  });

  test('other API errors propagate', () async {
    fake.failUpload = http.Response(
      jsonEncode({
        'error': {
          'code': 403,
          'message': 'rate',
          'errors': [
            {'reason': 'userRateLimitExceeded', 'message': 'rate'},
          ],
        },
      }),
      403,
      headers: {'content-type': 'application/json'},
    );
    await expectLater(store.put('backup/a/db/1', _b('x')), throwsA(isNot(isA<BackupStoreQuotaException>())));
  });

  test('null client throws BackupUnavailableException', () async {
    final s = DriveBackupStore(clientFactory: () async => null);
    await expectLater(s.get('x'), throwsA(isA<BackupUnavailableException>()));
    await expectLater(s.put('x', _b('y')), throwsA(isA<BackupUnavailableException>()));
    await expectLater(s.list('x'), throwsA(isA<BackupUnavailableException>()));
  });

  group('resolveDriveAppDataToken', () {
    Future<String?> run({required bool interactive, String? silent, List<String>? calls}) => resolveDriveAppDataToken(
          interactive: interactive,
          silent: () async {
            calls?.add('silent');
            return silent;
          },
          signIn: () async => calls?.add('signIn'),
          authorize: () async {
            calls?.add('authorize');
            return 'tok';
          },
        );

    test('silent token wins, no UI', () async {
      final calls = <String>[];
      expect(await run(interactive: true, silent: 's', calls: calls), 's');
      expect(calls, ['silent']);
    });

    test('non-interactive without authorization returns null, no UI', () async {
      final calls = <String>[];
      expect(await run(interactive: false, calls: calls), isNull);
      expect(calls, ['silent']);
    });

    test('interactive signs in before authorizing', () async {
      final calls = <String>[];
      expect(await run(interactive: true, calls: calls), 'tok');
      expect(calls, ['silent', 'signIn', 'authorize']);
    });
  });

  group('IdleTimeoutClient: a stalled Drive request ends instead of hanging the backup', () {
    const idle = Duration(milliseconds: 200);

    test('no response within the idle time throws TimeoutException', () async {
      final never = Completer<http.StreamedResponse>();
      final client = IdleTimeoutClient(_FnClient((_) => never.future), idle: idle);
      await expectLater(client.get(Uri.parse('https://example.com/x')), throwsA(isA<TimeoutException>()));
    });

    test('a stalled store call surfaces as TimeoutException', () async {
      final never = Completer<http.StreamedResponse>();
      final store = DriveBackupStore(
        clientFactory: () async => IdleTimeoutClient(_FnClient((_) => never.future), idle: idle),
      );
      await expectLater(store.put('backup/a/manifest', _b('x')), throwsA(isA<TimeoutException>()));
    });

    test('a response body that stops arriving throws TimeoutException', () async {
      final body = StreamController<List<int>>();
      final client = IdleTimeoutClient(
        _FnClient((_) async => http.StreamedResponse(body.stream, 200)),
        idle: idle,
      );
      final response = await client.send(http.Request('GET', Uri.parse('https://example.com/x')));
      body.add([1, 2]);
      await expectLater(response.stream.toBytes(), throwsA(isA<TimeoutException>()));
      await body.close();
    });

    test('a slow but moving upload is not cut off', () async {
      final client = IdleTimeoutClient(
        _FnClient((r) async {
          // Reads the body in chunks spaced under the idle time, longer in total.
          final bytes = await r.finalize().toBytes();
          return http.StreamedResponse(Stream.value(bytes), 200);
        }),
        idle: idle,
      );
      final request = http.StreamedRequest('POST', Uri.parse('https://example.com/u'));
      final sent = client.send(request);
      for (var i = 0; i < 4; i++) {
        await Future<void>.delayed(const Duration(milliseconds: 120));
        request.sink.add([i]);
      }
      await request.sink.close();
      final response = await sent;
      expect(await response.stream.toBytes(), [0, 1, 2, 3]);
    });

    test('a normal request passes through with its headers and body', () async {
      final client = IdleTimeoutClient(
        _FnClient((r) async {
          expect(r.headers['x-a'], '1');
          expect(await r.finalize().bytesToString(), 'hi');
          return http.StreamedResponse(Stream.value(utf8.encode('ok')), 201);
        }),
        idle: idle,
      );
      final response = await client.post(Uri.parse('https://example.com/p'), headers: {'x-a': '1'}, body: 'hi');
      expect(response.statusCode, 201);
      expect(response.body, 'ok');
    });
  });

  test('BackupPaths', () {
    expect(BackupPaths.root('i'), 'backup/i/');
    expect(BackupPaths.manifest('i'), 'backup/i/manifest');
    expect(BackupPaths.db('i', 3), 'backup/i/db/3');
    expect(BackupPaths.file('i', 'o'), 'backup/i/files/o');
  });
}

/// Answers every request with [_handler] (which may never complete).
class _FnClient extends http.BaseClient {
  _FnClient(this._handler);
  final Future<http.StreamedResponse> Function(http.BaseRequest request) _handler;

  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) => _handler(request);
}
