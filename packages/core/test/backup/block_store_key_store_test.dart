import 'package:core/core.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const channel = MethodChannel('balsm/blockstore');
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

  final store = BlockStoreKeyStore();

  test('isAvailable mirrors isE2EEncryptionAvailable', () async {
    reply = (_) => true;
    expect(await store.isAvailable(), isTrue);
    reply = (_) => false;
    expect(await store.isAvailable(), isFalse);
    expect(calls.map((c) => c.method), everyElement('isE2EEncryptionAvailable'));
  });

  test('isAvailable is false on a null reply', () async {
    reply = (_) => null;
    expect(await store.isAvailable(), isFalse);
  });

  test('isAvailable is false when the probe throws PlatformException', () async {
    reply = (_) => throw PlatformException(code: 'blockstore', message: 'no GMS');
    expect(await store.isAvailable(), isFalse);
  });

  test('isAvailable is false when the plugin is missing', () async {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(channel, null);
    expect(await store.isAvailable(), isFalse);
  });

  test('put sends key, bytes and backupId', () async {
    await store.put(VaultedKey('backup-1', Uint8List.fromList([1, 2, 3])));

    expect(calls.single.method, 'store');
    expect(calls.single.arguments, {
      'key': 'balsm.backup.bmk',
      'bytes': Uint8List.fromList([1, 2, 3]),
      'backupId': 'backup-1',
    });
  });

  test('get maps the reply to a VaultedKey', () async {
    reply = (_) => {
          'bytes': Uint8List.fromList([9, 8]),
          'backupId': 'backup-2',
        };

    final key = await store.get();

    expect(key!.backupId, 'backup-2');
    expect(key.master, Uint8List.fromList([9, 8]));
  });

  test('get returns null on a null reply', () async {
    expect(await store.get(), isNull);
  });

  test('delete invokes delete', () async {
    await store.delete();
    expect(calls.single.method, 'delete');
  });

  test('platform errors propagate', () async {
    reply = (_) => throw PlatformException(code: 'blockstore', message: 'boom');
    await expectLater(store.get(), throwsA(isA<PlatformException>()));
  });
}
