import 'dart:typed_data';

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

    final bytes = Uint8List.fromList([1, 2, 3]);
    Future<SyncObjectInfo> put(String object, {String set = 's'}) =>
        store.putNew(set, name: object, tag: 'tag-$object', bytes: bytes);
    Iterable<String> names(SyncChanges changes) => changes.present.map((o) => o.name);

    test('an object can be read back', () async {
      await put('x');
      expect(await store.get('s', 'x'), bytes);
    });

    test('an object that is not there reads as null', () async {
      expect(await store.get('s', 'x'), isNull);
    });

    test('a deleted object reads as null', () async {
      await put('x');
      await store.delete('s', 'x');
      expect(await store.get('s', 'x'), isNull);
    });

    test('deleting what is not there is no error', () async {
      await expectLater(store.delete('s', 'x'), completes);
    });

    test('no cursor lists everything', () async {
      await put('x');
      await put('y');
      expect(names(await store.changes('s', null)), unorderedEquals(['x', 'y']));
    });

    test('no cursor says it lists everything', () async {
      expect((await store.changes('s', null)).isFull, isTrue);
    });

    test('an object is listed with its tag', () async {
      await put('x');
      expect((await store.changes('s', null)).present.single.tag, 'tag-x');
    });

    test('an object is listed with the time it was stored', () async {
      final stored = await put('x');
      expect((await store.changes('s', null)).present.single.createdAt, stored.createdAt);
    });

    test('a cursor lists what was added since', () async {
      await put('x');
      final cursor = (await store.changes('s', null)).cursor;
      await put('y');
      expect(names(await store.changes('s', cursor)), ['y']);
    });

    test('a cursor lists what was deleted since', () async {
      await put('x');
      final cursor = (await store.changes('s', null)).cursor;
      await store.delete('s', 'x');
      expect((await store.changes('s', cursor)).removed, ['x']);
    });

    test("another copy's objects are never listed", () async {
      await put('x', set: 'other');
      expect(names(await store.changes('s', null)), isEmpty);
    });

    group('an object that is listed but cannot be read for a while', () {
      late String cursor;
      setUp(() async {
        await put('x');
        cursor = (await store.changes('s', null)).cursor;
        cloud.makeUnreadable('x');
      });

      test('reads as null, not as damaged', () async {
        expect(await store.get('s', 'x'), isNull);
      });

      test('is not said to be removed', () async {
        await store.get('s', 'x');
        expect((await store.changes('s', cursor)).removed, isEmpty);
      });

      test('is still in a full listing', () async {
        await store.get('s', 'x');
        expect(names(await store.changes('s', null)), ['x']);
      });

      test('can be read afterwards, by the same name', () async {
        await store.get('s', 'x');
        cloud.makeReadable('x');
        expect(await store.get('s', 'x'), bytes);
      });

      test('is said to be removed when it is', () async {
        await store.get('s', 'x');
        await store.delete('s', 'x');
        expect((await store.changes('s', cursor)).removed, ['x']);
      });
    });
  });
}
