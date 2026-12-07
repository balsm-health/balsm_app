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

  test("put stores the bytes under the backup's own entry", () async {
    await store.put(VaultedKey('backup-1', Uint8List.fromList([1, 2, 3])));

    expect(calls.single.method, 'store');
    expect(calls.single.arguments, {
      'key': 'balsm.backup.bmk.backup-1',
      'bytes': Uint8List.fromList([1, 2, 3]),
    });
  });

  test("get reads the named backup's entry", () async {
    reply = (_) => Uint8List.fromList([9, 8]);

    final key = await store.get('backup-2');

    expect(calls.single.method, 'retrieve');
    expect(calls.single.arguments, {'key': 'balsm.backup.bmk.backup-2'});
    expect(key!.backupId, 'backup-2');
    expect(key.master, Uint8List.fromList([9, 8]));
  });

  test('get returns null on a null reply', () async {
    expect(await store.get('backup-1'), isNull);
  });

  test("delete removes only the named backup's entry", () async {
    await store.delete('backup-3');
    expect(calls.single.method, 'delete');
    expect(calls.single.arguments, {'key': 'balsm.backup.bmk.backup-3'});
  });

  test('a malformed backup id never reaches the platform', () async {
    expect(() => store.get('../x'), throwsArgumentError);
    expect(calls, isEmpty);
  });

  test('platform errors propagate', () async {
    reply = (_) => throw PlatformException(code: 'blockstore', message: 'boom');
    await expectLater(store.get('backup-1'), throwsA(isA<PlatformException>()));
  });

  group('hasAnyKey', () {
    test('asks the platform yes or no, naming no entry', () async {
      reply = (_) => true;
      expect(await store.hasAnyKey(), isTrue);
      expect(calls.single.method, 'hasAnyKey');
      expect(calls.single.arguments, isNull);
    });

    test('is false when the platform says no or answers null', () async {
      reply = (_) => false;
      expect(await store.hasAnyKey(), isFalse);
      reply = (_) => null;
      expect(await store.hasAnyKey(), isFalse);
    });

    test('is false when Block Store cannot be read', () async {
      reply = (_) => throw PlatformException(code: 'blockstore', message: 'no GMS');
      expect(await store.hasAnyKey(), isFalse);
    });

    test('is false when the plugin is missing', () async {
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(channel, null);
      expect(await store.hasAnyKey(), isFalse);
    });
  });
}
