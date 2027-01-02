import 'dart:io';
import 'dart:typed_data';

import 'package:core/src/own_sync/crypto/sync_set_header.dart';
import 'package:core/src/own_sync/store/sync_store.dart';
import 'package:flutter_test/flutter_test.dart';

/// A store under test, and what a test needs to do to its cloud.
abstract interface class SyncStoreHarness {
  SyncStore get store;

  /// The object stays listed, but the cloud cannot give it for now.
  void makeUnreadable(String name);
  void makeReadable(String name);
}

/// What sync relies on from every [SyncStore]. Run it for each one: the
/// pretend cloud, Google Drive and iCloud.
void syncStoreContract(String name, SyncStoreHarness Function() create) {
  group('$name keeps the promises of a SyncStore:', () {
    late SyncStoreHarness cloud;
    late SyncStore store;
    setUp(() {
      cloud = create();
      store = cloud.store;
    });

    final bytes = Uint8List.fromList([1, 2, 3, 255]);
    Future<SyncObjectInfo> put({String set = 's', String tag = 'tag'}) async =>
        store.putNew(set, name: await store.newName(), tag: tag, bytes: bytes);
    Iterable<String> names(SyncChanges changes) => changes.present.map((o) => o.name);
    Future<String> cursor() async => (await store.changes('s', null)).cursor;

    test('no two new names are the same', () async {
      final made = await Future.wait(List.generate(3, (_) => store.newName()));
      expect(made.toSet(), hasLength(3));
    });

    test('an object keeps the name it was given', () async {
      final name = await store.newName();
      expect((await store.putNew('s', name: name, tag: 'tag', bytes: bytes)).name, name);
    });

    test('an object can be read back', () async {
      final x = await put();
      expect(await store.get('s', x.name), bytes);
    });

    test('an object that is not there reads as null', () async {
      expect(await store.get('s', await store.newName()), isNull);
    });

    test('a deleted object reads as null', () async {
      final x = await put();
      await store.delete('s', x.name);
      expect(await store.get('s', x.name), isNull);
    });

    test('deleting what is not there is no error', () async {
      await expectLater(store.delete('s', await store.newName()), completes);
    });

    test('no cursor lists everything', () async {
      final x = await put();
      final y = await put();
      expect(names(await store.changes('s', null)), unorderedEquals([x.name, y.name]));
    });

    test('no cursor says it lists everything', () async {
      expect((await store.changes('s', null)).isFull, isTrue);
    });

    test('a cursor says it does not list everything', () async {
      await put();
      expect((await store.changes('s', await cursor())).isFull, isFalse);
    });

    test('an object is listed with its tag', () async {
      await put(tag: 'its-tag');
      expect((await store.changes('s', null)).present.single.tag, 'its-tag');
    });

    test('an object is listed with the time it was stored', () async {
      final stored = await put();
      expect((await store.changes('s', null)).present.single.createdAt, stored.createdAt);
    });

    test('a cursor lists what was added since', () async {
      await put();
      final before = await cursor();
      final y = await put();
      expect(names(await store.changes('s', before)), [y.name]);
    });

    test('a cursor lists what was deleted since', () async {
      final x = await put();
      final before = await cursor();
      await store.delete('s', x.name);
      expect((await store.changes('s', before)).removed, [x.name]);
    });

    test('a cursor does not list as added what is gone again', () async {
      final before = await cursor();
      final x = await put();
      await store.delete('s', x.name);
      expect(names(await store.changes('s', before)), isEmpty);
    });

    test('the cursor that comes back starts after what was listed', () async {
      final before = await cursor();
      await put();
      final after = (await store.changes('s', before)).cursor;
      expect(names(await store.changes('s', after)), isEmpty);
    });

    test("another copy's objects are not in a full listing", () async {
      await put(set: 'other');
      expect(names(await store.changes('s', null)), isEmpty);
    });

    test("another copy's objects are not in a list of changes", () async {
      final before = await cursor();
      await put(set: 'other');
      expect(names(await store.changes('s', before)), isEmpty);
    });

    test('the first object of every copy is found', () async {
      await put(tag: SyncSetHeader.tag);
      await put(set: 'other', tag: SyncSetHeader.tag);
      expect((await store.headers()).map((h) => h.setId), unorderedEquals(['s', 'other']));
    });

    test('only first objects are found', () async {
      await put();
      expect(await store.headers(), isEmpty);
    });

    test('a first object is found with its content', () async {
      await put(tag: SyncSetHeader.tag);
      expect((await store.headers()).single.bytes, bytes);
    });

    test("the cloud's clock says when an object was stored", () async {
      final stored = await put();
      expect((await store.serverTime()).difference(stored.createdAt).abs(), lessThan(const Duration(minutes: 1)));
    });

    test('it says which account it is in, the same each time', () async {
      expect(await store.accountId(), allOf(isNotEmpty, await store.accountId()));
    });

    group('a file', () {
      late Directory folder;
      setUp(() async => folder = await Directory.systemTemp.createTemp('sync_store'));
      tearDown(() => folder.delete(recursive: true));

      File local([String name = 'here']) => File('${folder.path}/$name');
      final content = Uint8List.fromList(List.generate(900 * 1024, (i) => i % 251));
      Future<SyncObjectInfo> putFile({List<int>? holding, String? name}) async => store.putFile(
            's',
            name: name ?? await store.newName(),
            tag: 'tag',
            file: local()..writeAsBytesSync(holding ?? content),
          );

      test('can be read back', () async {
        final x = await putFile();
        await store.getFile('s', x.name, into: local('back'));
        expect(local('back').readAsBytesSync(), content);
      });

      test('that is small can be read back', () async {
        final x = await putFile(holding: bytes);
        await store.getFile('s', x.name, into: local('back'));
        expect(local('back').readAsBytesSync(), bytes);
      });

      test('that arrived says so', () async {
        final x = await putFile();
        expect(await store.getFile('s', x.name, into: local('back')), isTrue);
      });

      test('is listed like every object', () async {
        final x = await putFile();
        expect(names(await store.changes('s', null)), [x.name]);
      });

      test('sent again under the same name is there once', () async {
        final name = await store.newName();
        await putFile(name: name);
        await putFile(name: name);
        expect(names(await store.changes('s', null)), [name]);
      });

      test('of which the beginning is here is whole in the end', () async {
        final x = await putFile();
        local('back').writeAsBytesSync(content.sublist(0, 1000));
        await store.getFile('s', x.name, into: local('back'));
        expect(local('back').readAsBytesSync(), content);
      });

      test('that is all here already stays as it is', () async {
        final x = await putFile();
        local('back').writeAsBytesSync(content);
        await store.getFile('s', x.name, into: local('back'));
        expect(local('back').readAsBytesSync(), content);
      });

      test('that is not there is said not to be', () async {
        expect(await store.getFile('s', await store.newName(), into: local('back')), isFalse);
      });

      test('that cannot be given just now is said not to be there', () async {
        final x = await putFile();
        cloud.makeUnreadable(x.name);
        expect(await store.getFile('s', x.name, into: local('back')), isFalse);
      });

      test('is deleted like every object', () async {
        final x = await putFile();
        await store.delete('s', x.name);
        expect(await store.getFile('s', x.name, into: local('back')), isFalse);
      });

      test('can be stopped before it is sent', () async {
        local().writeAsBytesSync(content);
        final sending = store.putFile(
          's',
          name: await store.newName(),
          tag: 'tag',
          file: local(),
          onAlive: () async => throw const SyncOfflineException(),
        );
        await expectLater(sending, throwsA(isA<SyncOfflineException>()));
      });
    });

    test('an object that is there is said to be', () async {
      final x = await put();
      expect(await store.has('s', x.name), isTrue);
    });

    test('an object that is not there is said not to be', () async {
      expect(await store.has('s', await store.newName()), isFalse);
    });

    group('an object that is listed but cannot be read for a while', () {
      late String x;
      late String before;
      setUp(() async {
        x = (await put()).name;
        before = await cursor();
        cloud.makeUnreadable(x);
      });

      test('reads as null, not as damaged', () async {
        expect(await store.get('s', x), isNull);
      });

      test('is not said to be removed', () async {
        await store.get('s', x);
        expect((await store.changes('s', before)).removed, isEmpty);
      });

      test('is still in a full listing', () async {
        await store.get('s', x);
        expect(names(await store.changes('s', null)), [x]);
      });

      test('can be read afterwards, by the same name', () async {
        await store.get('s', x);
        cloud.makeReadable(x);
        expect(await store.get('s', x), bytes);
      });

      test('is said to be removed when it is', () async {
        await store.get('s', x);
        await store.delete('s', x);
        expect((await store.changes('s', before)).removed, [x]);
      });
    });
  });
}
