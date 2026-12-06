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

  http.Client client() => MockClient(_handle);

  Future<http.Response> _handle(http.Request r) async {
    final json = {'content-type': 'application/json'};
    final path = r.url.path;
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
      return http.Response(jsonEncode({if (storageQuota != null) 'storageQuota': storageQuota}), 200, headers: json);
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

Uint8List _b(String s) => Uint8List.fromList(utf8.encode(s));

void main() {
  late _FakeDrive fake;
  late DriveBackupStore store;

  setUp(() {
    fake = _FakeDrive();
    store = DriveBackupStore(clientFactory: () async => fake.client());
  });

  test('put creates, then updates the same name', () async {
    await store.put('backup/a/manifest', _b('one'));
    await store.put('backup/a/manifest', _b('two'));
    expect(fake.creates, 1);
    expect(fake.updates, 1);
    expect(fake.files.values.single.name, 'backup/a/manifest');
    expect(utf8.decode((await store.get('backup/a/manifest'))!), 'two');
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

  test('BackupPaths', () {
    expect(BackupPaths.root('i'), 'backup/i/');
    expect(BackupPaths.manifest('i'), 'backup/i/manifest');
    expect(BackupPaths.db('i', 3), 'backup/i/db/3');
    expect(BackupPaths.file('i', 'o'), 'backup/i/files/o');
  });
}
