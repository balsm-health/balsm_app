import 'dart:async';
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

  // A file may take hours, as long as it moves.
  const transfer = {'quiet': 120, 'atMost': 43200};
  const short = {'quiet': 60, 'atMost': 600};

  test('put sends path and bytes', () async {
    await store.put('backup/a/manifest', Uint8List.fromList([1, 2]));

    expect(calls.single.method, 'put');
    expect(calls.single.arguments, {
      'path': 'backup/a/manifest',
      'bytes': Uint8List.fromList([1, 2]),
      ...transfer,
    });
  });

  test('get sends path and returns the bytes', () async {
    reply = (_) => Uint8List.fromList([9, 8]);

    expect(await store.get('p'), Uint8List.fromList([9, 8]));
    expect(calls.single.method, 'get');
    expect(calls.single.arguments, {'path': 'p', ...transfer});
  });

  test('get is null when the channel returns null', () async {
    expect(await store.get('missing'), isNull);
  });

  test('list sends prefix and returns a set of paths', () async {
    reply = (_) => ['backup/a/db/1', 'backup/a/db/2', 'backup/a/db/1'];

    expect(await store.list('backup/a/'), {'backup/a/db/1', 'backup/a/db/2'});
    expect(calls.single.method, 'list');
    expect(calls.single.arguments, {'prefix': 'backup/a/', ...short});
  });

  test('list is empty on a null reply', () async {
    expect(await store.list('x'), isEmpty);
  });

  test('delete sends path', () async {
    await store.delete('p');

    expect(calls.single.method, 'delete');
    expect(calls.single.arguments, {'path': 'p', ...short});
  });

  test('deletePrefix sends prefix', () async {
    await store.deletePrefix('backup/a/');

    expect(calls.single.method, 'deletePrefix');
    expect(calls.single.arguments, {'prefix': 'backup/a/', ...short});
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

  group('iCloud that gives no answer', () {
    final calls = <String, Future<Object?> Function()>{
      'list': () => store.list('backup/'),
      'get': () async => await store.get('p') ?? 'no backup',
      'put': () async {
        await store.put('p', Uint8List(0));
        return 'stored';
      },
      'account': store.accountStatus,
    };
    for (final MapEntry(key: what, value: call) in calls.entries) {
      test('$what: said by the plugin', () async {
        reply = (_) => throw PlatformException(code: 'silent');
        await expectLater(call(), throwsA(isA<BackupNotAnsweringException>()));
      });

      testWidgets('$what: not even the plugin says so', (tester) async {
        reply = (_) => Completer<Object?>().future;
        final outcome = expectLater(call(), throwsA(isA<BackupNotAnsweringException>()));
        await tester.pump(const Duration(hours: 13));
        await outcome;
      });
    }

    testWidgets('a file that takes an hour is not cut off', (tester) async {
      reply = (_) => Future.delayed(const Duration(hours: 1), () => Uint8List(3));
      final outcome = expectLater(store.get('p'), completion(Uint8List(3)));
      await tester.pump(const Duration(minutes: 61));
      await outcome;
    });
  });

  group('iCloud is busy', () {
    final pauses = <Duration>[];
    final patient = CloudKitBackupStore(pause: (d) async => pauses.add(d));
    PlatformException busy(num? seconds) => PlatformException(code: 'busy', details: seconds);

    /// [refusals] first, then an answer.
    void refuse(List<PlatformException> refusals) {
      final left = [...refusals];
      reply = (_) => left.isEmpty ? null : throw left.removeAt(0);
    }

    setUp(pauses.clear);

    test('waits as long as it says, then asks again', () async {
      refuse([busy(2.5)]);
      await patient.put('p', Uint8List(1));
      expect(pauses, [const Duration(milliseconds: 2500)]);
    });

    test('sends the same call again', () async {
      refuse([busy(1)]);
      await patient.put('p', Uint8List(1));
      expect(calls.map((c) => c.method), ['put', 'put']);
    });

    test('waits a little when it does not say how long', () async {
      refuse([busy(null)]);
      await patient.delete('p');
      expect(pauses, [const Duration(seconds: 5)]);
    });

    test('gives up after three more tries', () async {
      reply = (_) => throw busy(1);
      await expectLater(patient.delete('p'), throwsA(isA<PlatformException>()));
      expect(calls, hasLength(4));
    });

    test('a long wait is left to the next run', () async {
      reply = (_) => throw busy(300);
      await expectLater(patient.delete('p'), throwsA(isA<PlatformException>()));
      expect(pauses, isEmpty);
    });
  });
}
