import 'dart:io' show SocketException;

import 'package:core/core.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const channel = MethodChannel('balsm/cloudkit');
  final calls = <MethodCall>[];
  Object? Function(MethodCall call) reply = (_) => null;

  setUp(() {
    calls.clear();
    reply = (_) => null;
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(channel, (call) async {
      calls.add(call);
      return reply(call);
    });
  });

  tearDown(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(channel, null);
  });

  final store = CloudKitBackupStore();

  test('put sends path and bytes', () async {
    await store.put('backup/a/manifest', Uint8List.fromList([1, 2]));

    expect(calls.single.method, 'put');
    expect(calls.single.arguments, {
      'path': 'backup/a/manifest',
      'bytes': Uint8List.fromList([1, 2]),
    });
  });

  test('get sends path and returns the bytes', () async {
    reply = (_) => Uint8List.fromList([9, 8]);

    expect(await store.get('p'), Uint8List.fromList([9, 8]));
    expect(calls.single.method, 'get');
    expect(calls.single.arguments, {'path': 'p'});
  });

  test('get is null when the channel returns null', () async {
    expect(await store.get('missing'), isNull);
  });

  test('list sends prefix and returns a set of paths', () async {
    reply = (_) => ['backup/a/db/1', 'backup/a/db/2', 'backup/a/db/1'];

    expect(await store.list('backup/a/'), {'backup/a/db/1', 'backup/a/db/2'});
    expect(calls.single.method, 'list');
    expect(calls.single.arguments, {'prefix': 'backup/a/'});
  });

  test('list is empty on a null reply', () async {
    expect(await store.list('x'), isEmpty);
  });

  test('delete sends path', () async {
    await store.delete('p');

    expect(calls.single.method, 'delete');
    expect(calls.single.arguments, {'path': 'p'});
  });

  test('deletePrefix sends prefix', () async {
    await store.deletePrefix('backup/a/');

    expect(calls.single.method, 'deletePrefix');
    expect(calls.single.arguments, {'prefix': 'backup/a/'});
  });

  test('accountStatus returns the native status', () async {
    reply = (_) => 'restricted';

    expect(await store.accountStatus(), 'restricted');
    expect(calls.single.method, 'accountStatus');
  });

  test('quota maps to BackupStoreQuotaException', () async {
    reply = (_) => throw PlatformException(code: 'quota');

    await expectLater(store.put('p', Uint8List(0)), throwsA(isA<BackupStoreQuotaException>()));
  });

  test('noAccount maps to BackupUnavailableException on every method', () async {
    reply = (_) => throw PlatformException(code: 'noAccount', message: 'no iCloud');

    await expectLater(store.get('p'), throwsA(isA<BackupUnavailableException>()));
    await expectLater(store.list('p'), throwsA(isA<BackupUnavailableException>()));
    await expectLater(store.deletePrefix('p'), throwsA(isA<BackupUnavailableException>()));
  });

  test('network maps to SocketException: no connection, to be retried on reconnect', () async {
    reply = (_) => throw PlatformException(code: 'network', message: 'offline');

    await expectLater(store.get('p'), throwsA(isA<SocketException>()));
  });

  test('other platform errors propagate', () async {
    reply = (_) => throw PlatformException(code: 'cloudkit', message: 'boom');

    await expectLater(store.delete('p'), throwsA(isA<PlatformException>()));
  });
}
