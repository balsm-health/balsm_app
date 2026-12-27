import 'dart:convert';
import 'dart:typed_data';

import 'package:core/core.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

/// Drive's REST surface: [files] is what the search finds.
class _Drive {
  _Drive({this.files = const []});
  final List<Map<String, String>> files;
  final requests = <http.Request>[];

  http.Client get client => MockClient((request) async {
        requests.add(request);
        http.Response json(Object body) =>
            http.Response(jsonEncode(body), 200, headers: {'content-type': 'application/json'});
        if (request.url.queryParameters['alt'] == 'media') {
          return http.Response.bytes([1, 2, 3], 200, headers: {'content-type': 'application/octet-stream'});
        }
        return json(request.method == 'GET' ? {'files': files} : <String, dynamic>{});
      });

  DriveBackupAdapter get adapter => DriveBackupAdapter(clientFactory: () async => client);
}

void main() {
  final blob = Uint8List.fromList([9, 8, 7]);

  test('the first upload creates the file in the private app folder', () async {
    final drive = _Drive();
    await drive.adapter.upload(blob, 'k.aes');
    expect(drive.requests.first.url.queryParameters['q'], "name = 'k.aes' and 'appDataFolder' in parents");
    expect(drive.requests.first.url.queryParameters['spaces'], 'appDataFolder');
    expect(drive.requests.last.method, 'POST');
    expect(drive.requests.last.body, contains('"parents":["appDataFolder"]'));
  });

  test('a later upload replaces the same file', () async {
    final drive = _Drive(
      files: [
        {'id': 'f1'},
      ],
    );
    await drive.adapter.upload(blob, 'k.aes');
    expect(drive.requests.last.method, 'PATCH');
    expect(drive.requests.last.url.path, endsWith('/files/f1'));
  });

  test('download returns the bytes, or null when there is no file', () async {
    expect(await _Drive().adapter.download('k.aes'), isNull);
    expect(await _Drive().adapter.hasBackup('k.aes'), isFalse);
    final drive = _Drive(
      files: [
        {'id': 'f1'},
      ],
    );
    expect(await drive.adapter.download('k.aes'), [1, 2, 3]);
    expect(await drive.adapter.hasBackup('k.aes'), isTrue);
  });

  test('without a Drive session uploads say so and there is no backup', () async {
    final adapter = DriveBackupAdapter(clientFactory: () async => null);
    expect(await adapter.hasBackup('k.aes'), isFalse);
    await expectLater(
      adapter.upload(blob, 'k.aes'),
      throwsA(
        isA<BackupUnavailableException>()
            .having((e) => '$e', 'text', 'BackupUnavailableException: No Google Drive session'),
      ),
    );
  });

  test('a decrypt failure names itself', () {
    expect('${const BackupDecryptException('why')}', 'BackupDecryptException: why');
  });

  test('iCloud is not implemented yet: it reports no backup and refuses the rest', () async {
    final icloud = ICloudBackupAdapter();
    expect(await icloud.hasBackup('k'), isFalse);
    await expectLater(icloud.upload(blob, 'k'), throwsUnimplementedError);
    await expectLater(icloud.download('k'), throwsUnimplementedError);
  });
}
