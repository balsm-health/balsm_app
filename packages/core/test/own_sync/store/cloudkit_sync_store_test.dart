import 'dart:io';

import 'package:core/src/own_sync/crypto/sync_set_header.dart';
import 'package:core/src/own_sync/store/cloudkit_sync_store.dart';
import 'package:core/src/own_sync/store/sync_store.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import 'fake_cloudkit.dart';
import 'sync_store_contract.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  syncStoreContract('iCloud', _CloudKitHarness.new);

  group('iCloud', () {
    late FakeCloudKit cloud;
    late FakeCloudKitChannel phone;
    late CloudKitSyncStore store;
    late List<Duration> waits;
    setUp(() {
      cloud = FakeCloudKit();
      phone = cloud.connect();
      waits = [];
      store = CloudKitSyncStore(channel: phone.channel, delay: (d) async => waits.add(d));
    });

    final bytes = Uint8List.fromList([1, 2, 3]);
    Future<SyncObjectInfo> put({String tag = 'tag', Uint8List? content}) async =>
        store.putNew('s', name: await store.newName(), tag: tag, bytes: content ?? bytes);
    Future<SyncObjectInfo> replace(List<String> removing) async =>
        store.replace('s', name: await store.newName(), tag: 'tag', bytes: bytes, removing: removing);
    Iterable<MethodCall> called(String method) => cloud.calls.where((c) => c.method == method);
    Future<List<String>> names() async => (await store.changes('s', null)).present.map((o) => o.name).toList();

    test('a record is named after its copy and itself, and nothing else', () async {
      final x = await put();
      expect(cloud.records.keys, ['s/${x.name}']);
    });

    test('what is small is kept in the record', () async {
      await put();
      expect(cloud.records.values.single.isAsset, isFalse);
    });

    test('700 KB is still kept in the record', () async {
      await put(content: Uint8List(700 * 1024));
      expect(cloud.records.values.single.isAsset, isFalse);
    });

    test('what is larger goes up as a file', () async {
      await put(content: Uint8List(700 * 1024 + 1));
      expect(cloud.records.values.single.isAsset, isTrue);
    });

    test('a record iCloud finds too large goes up as a file', () async {
      await put();
      cloud.failures.add(FakeCloudKit.error('limit'));
      await put();
      expect(cloud.records.values.last.isAsset, isTrue);
    });

    group('a file', () {
      late File file;
      setUp(() async {
        final folder = await Directory.systemTemp.createTemp('icloud_files');
        addTearDown(() => folder.delete(recursive: true));
        file = File('${folder.path}/f')..writeAsBytesSync(Uint8List(800 * 1024));
      });

      Future<SyncObjectInfo> send() async => store.putFile('s', name: await store.newName(), tag: 'tag', file: file);

      test('is read by iCloud itself, not passed through the app', () async {
        await send();
        expect((called('put').last.arguments as Map<Object?, Object?>)['path'], file.path);
      });

      test('goes up as a file', () async {
        await send();
        expect(cloud.records.values.single.isAsset, isTrue);
      });

      test('that is small is kept in the record', () async {
        file.writeAsBytesSync([1, 2, 3]);
        await send();
        expect(cloud.records.values.single.isAsset, isFalse);
      });

      test('that iCloud has no room for says so', () async {
        await store.accountId();
        cloud.failures.addAll([null, FakeCloudKit.error('quota')]);
        await expectLater(send(), throwsA(isA<SyncStoreFullException>()));
      });

      test('whose record is gone is said not to be there', () async {
        final x = await send();
        cloud.deleteInSettings();
        expect(await store.getFile('s', x.name, into: file), isFalse);
      });
    });

    group('the zone', () {
      test('is made with the first object', () async {
        await put();
        expect(called('createZone'), hasLength(1));
      });

      test('is not made by looking', () async {
        await store.changes('s', null);
        await store.headers();
        expect(called('createZone'), isEmpty);
      });

      test('is not made by asking for the time', () async {
        await store.serverTime();
        expect(called('createZone').map((c) => (c.arguments as Map<Object?, Object?>)['isClock']), [true]);
      });

      test('that iCloud goes on missing is a failure, not a loop', () async {
        await store.accountId();
        cloud.failures.addAll([FakeCloudKit.error('zoneMissing'), null, FakeCloudKit.error('zoneMissing')]);
        await expectLater(put(), throwsA(isA<SyncStoreFailedException>()));
      });
    });

    group('deleted in the settings of the iPhone', () {
      late String cursor;
      late SyncObjectInfo header;
      setUp(() async {
        header = await put(tag: SyncSetHeader.tag);
        cursor = (await store.changes('s', null)).cursor;
        cloud.deleteInSettings();
      });

      test('an old cursor asks for a full look', () async {
        await expectLater(store.changes('s', cursor), throwsA(isA<SyncCursorExpiredException>()));
      });

      test('the full look finds nothing', () async {
        expect(await names(), isEmpty);
      });

      test('each look after it is a full one', () async {
        final cursor = (await store.changes('s', null)).cursor;
        expect((await store.changes('s', cursor)).isFull, isTrue);
      });

      test('its first object is not there', () async {
        expect(await store.get('s', header.name), isNull);
      });

      test('deleting it is no error', () async {
        await expectLater(store.delete('s', header.name), completes);
      });

      test('nothing is written into it again', () async {
        await expectLater(put(), throwsA(isA<SyncStoreFailedException>()));
      });

      test('a new copy can be started', () async {
        final again = await put(tag: SyncSetHeader.tag);
        expect(await names(), [again.name]);
      });
    });

    group('a cursor', () {
      test('that is too old asks for a full look', () async {
        final cursor = (await put().then((_) => store.changes('s', null))).cursor;
        cloud.expiredBefore = 99;
        await expectLater(store.changes('s', cursor), throwsA(isA<SyncCursorExpiredException>()));
      });

      test('from before the first object lists it', () async {
        final cursor = (await store.changes('s', null)).cursor;
        final x = await put();
        expect((await store.changes('s', cursor)).present.single.name, x.name);
      });
    });

    group('replacing', () {
      test('adds the new and removes the old', () async {
        final x = await put();
        final y = await replace([x.name]);
        expect(await names(), [y.name]);
      });

      test('is one request', () async {
        final x = await put();
        cloud.calls.clear();
        await replace([x.name]);
        expect(cloud.calls.map((c) => c.method), ['put']);
      });

      test('that is refused as a whole goes one after the other', () async {
        final x = await put();
        cloud.failures.add(FakeCloudKit.error('cloudkit'));
        final y = await replace([x.name]);
        expect(await names(), [y.name]);
      });

      test('that arrived, with its answer lost, is not done twice', () async {
        final x = await put();
        cloud.lostAnswers.add(FakeCloudKit.error('busy'));
        final y = await replace([x.name]);
        expect(await names(), [y.name]);
      });

      test('without a connection removes nothing', () async {
        final x = await put();
        cloud.failures.add(FakeCloudKit.error('network'));
        await expectLater(replace([x.name]), throwsA(isA<SyncOfflineException>()));
        expect(await names(), [x.name]);
      });

      test('more than iCloud takes at once goes in halves', () async {
        final old = [await put(), await put(), await put(), await put(), await put()];
        cloud.limit = 2;
        final y = await replace(old.map((o) => o.name).toList());
        expect(await names(), [y.name]);
      });
    });

    test('an upload whose answer was lost is not stored twice', () async {
      await put();
      cloud.lostAnswers.add(FakeCloudKit.error('busy'));
      await put();
      expect(await names(), hasLength(2));
    });

    test('an upload whose answer was lost has the time it was stored', () async {
      await put();
      cloud.lostAnswers.add(FakeCloudKit.error('busy'));
      final x = await put();
      expect(x.createdAt, cloud.records['s/${x.name}']!.at);
    });

    group('when iCloud is busy', () {
      setUp(() => store.accountId());

      test('it tries again', () async {
        cloud.failures.add(FakeCloudKit.error('busy'));
        await expectLater(store.changes('s', null), completes);
      });

      test('it waits as long as iCloud asks', () async {
        cloud.failures.add(FakeCloudKit.error('busy', 12.5));
        await store.changes('s', null);
        expect(waits.single, greaterThanOrEqualTo(const Duration(milliseconds: 12500)));
      });

      test('a long wait is left to the next run', () async {
        cloud.failures.add(FakeCloudKit.error('busy', 300));
        await expectLater(store.changes('s', null), throwsA(isA<SyncStoreFailedException>()));
      });

      test('it gives up after five tries', () async {
        cloud.failures.addAll(List.generate(5, (_) => FakeCloudKit.error('busy')));
        await expectLater(store.changes('s', null), throwsA(isA<SyncStoreFailedException>()));
      });
    });

    for (final (code, what, says) in [
      ('quota', 'full', isA<SyncStoreFullException>()),
      ('noAccount', 'signed out', isA<SyncSignedOutException>()),
      ('network', 'offline', isA<SyncOfflineException>()),
      ('silent', 'not answering', isA<SyncNotAnsweringException>()),
      ('cloudkit', 'any other error', isA<SyncStoreFailedException>()),
      ('accountChanged', 'another account', isA<SyncStoreFailedException>()),
    ]) {
      group('$what:', () {
        late String x;
        setUp(() async {
          x = (await put()).name;
          cloud.failures.add(FakeCloudKit.error(code));
        });

        test('listing says so, and not that nothing is there', () async {
          await expectLater(store.changes('s', null), throwsA(says));
        });

        test('reading says so, and not that it is gone', () async {
          await expectLater(store.get('s', x), throwsA(says));
        });

        test('looking for copies says so, and not that there are none', () async {
          await expectLater(store.headers(), throwsA(says));
        });

        test('deleting says so', () async {
          await expectLater(store.delete('s', x), throwsA(says));
        });

        test('writing says so', () async {
          await expectLater(put(), throwsA(says));
        });

        test('the time says so', () async {
          await expectLater(store.serverTime(), throwsA(says));
        });
      });
    }

    group('when iOS waits for a password and nothing is ever answered,', () {
      /// What the store says once every limit has passed.
      Future<Object?> outcomeOf(WidgetTester tester, Future<Object?> Function() call) async {
        final outcome = call().then<Object?>((_) => 'answered', onError: (Object e) => e);
        await tester.pump(const Duration(minutes: 30));
        return outcome;
      }

      for (final (method, call) in <(String, Future<Object?> Function())>[
        ('account', () => store.accountId()),
        ('changes', () => store.changes('s', null)),
        ('get', () => store.get('s', 'x')),
        ('put', put),
        ('put', () => replace(['x'])),
        ('delete', () => store.delete('s', 'x')),
        ('time', () => store.serverTime()),
        ('createZone', put),
      ]) {
        testWidgets('"$method" ends, and says so', (tester) async {
          cloud.silent.add(method);
          expect(await outcomeOf(tester, call), isA<SyncNotAnsweringException>());
        });
      }

      testWidgets('asking whose account it is takes under a minute', (tester) async {
        cloud.silent.add('account');
        final outcome = store.accountId().then<Object?>((id) => id, onError: (Object e) => e);
        await tester.pump(const Duration(minutes: 1));
        expect(await outcome, isA<SyncNotAnsweringException>());
      });

      testWidgets('it is not asked again and again', (tester) async {
        cloud.silent.add('time');
        await outcomeOf(tester, store.serverTime);
        expect(called('time'), hasLength(1));
      });

      testWidgets('an upload that did arrive is there once, by its name', (tester) async {
        await put();
        final name = await store.newName();
        cloud.silent.add('put');
        await outcomeOf(tester, () => store.putNew('s', name: name, tag: 'tag', bytes: bytes));
        cloud.silent.clear();
        await store.putNew('s', name: name, tag: 'tag', bytes: bytes);
        expect((await names()).where((n) => n == name), hasLength(1));
      });
    });

    group('the plugin is told', () {
      Map<Object?, Object?> argumentsOf(String method) => called(method).last.arguments as Map<Object?, Object?>;

      for (final method in ['changes', 'get', 'put', 'delete', 'time']) {
        test('how long "$method" may go without a sign of life', () async {
          final x = await put();
          await store.changes('s', null);
          await store.get('s', x.name);
          await store.serverTime();
          await store.delete('s', x.name);
          expect(argumentsOf(method)['quiet'], inInclusiveRange(30, 180));
        });
      }

      test('to give a large file as long as a slow network needs', () async {
        await put(content: Uint8List(8 * 1024 * 1024));
        expect(argumentsOf('put')['atMost'], greaterThan(15 * 60));
      });

      test('to wait for what goes up without a sign of life', () async {
        await put(content: Uint8List(700 * 1024));
        expect(argumentsOf('put')['quiet'], greaterThan(120));
      });
    });

    test('signed out, it cannot say which account it is', () async {
      cloud.failures.add(FakeCloudKit.error('noAccount'));
      await expectLater(store.accountId(), throwsA(isA<SyncSignedOutException>()));
    });

    test('after a change of account it writes nothing', () async {
      await put();
      phone.changeAccount('_other');
      await expectLater(put(), throwsA(isA<SyncStoreFailedException>()));
    });

    test('after a change of account a new store says which one it is', () async {
      phone.changeAccount('_other');
      expect(await CloudKitSyncStore(channel: phone.channel).accountId(), '_other');
    });

    test('where there is no plugin it fails, and says nothing of the data', () async {
      const channel = MethodChannel('nobody');
      await expectLater(
        CloudKitSyncStore(channel: channel).changes('s', null),
        throwsA(isA<SyncStoreFailedException>()),
      );
    });
  });
}

class _CloudKitHarness implements SyncStoreHarness {
  final FakeCloudKit cloud = FakeCloudKit();

  @override
  late final CloudKitSyncStore store = CloudKitSyncStore(channel: cloud.connect().channel, delay: (_) async {});

  @override
  void makeUnreadable(String name) => cloud.unreadable.add(_recordOf(name));

  @override
  void makeReadable(String name) => cloud.unreadable.remove(_recordOf(name));

  String _recordOf(String name) => cloud.records.keys.firstWhere((k) => k.endsWith('/$name'));
}
