import 'dart:io';
import 'dart:typed_data';

import 'package:core/own_sync.dart';
import 'package:flutter/foundation.dart' show listEquals;
import 'package:flutter_test/flutter_test.dart';
import 'package:patrol/patrol.dart';

import '../cloud_backup/cloud_backup_kit.dart' show icloudSignedIn;

/// What sync relies on from its iCloud store, against real iCloud: the iOS
/// plugin cannot be proven anywhere else. The same promises are kept with
/// pretend clouds in packages/core/test/own_sync/store/sync_store_contract.dart.
///
/// Gated: runs only with `--dart-define=PATROL_ICLOUD=true`, on a simulator
/// signed in to a TEST Apple Account (never a personal one). Only invented
/// bytes are stored, in copies with names of their own, deleted at the end.
void main() {
  final store = CloudKitSyncStore();
  final small = Uint8List.fromList([1, 2, 3, 255]);
  final large = Uint8List.fromList(List.generate(2 * 1024 * 1024, (i) => i % 251));
  late String set;
  late String other;
  late Directory folder;

  Future<SyncObjectInfo> put({String? to, String tag = 'tag', Uint8List? bytes}) async =>
      store.putNew(to ?? set, name: await store.newName(), tag: tag, bytes: bytes ?? small);
  Future<SyncObjectInfo> putFile(Uint8List bytes, {String? name}) async {
    final file = File('${folder.path}/file')..writeAsBytesSync(bytes);
    return store.putFile(set, name: name ?? await store.newName(), tag: 'file', file: file);
  }

  Iterable<String> names(SyncChanges changes) => changes.present.map((o) => o.name);
  Future<void> clear(String copy) async => Future.wait(
        names(await store.changes(copy, null)).map((name) => store.delete(copy, name)),
      );

  void check(String description, Future<void> Function() body) => patrolTest(
        'iCloud sync: $description',
        skip: !icloudSignedIn,
        (_) async {
          set = await store.newName();
          other = await store.newName();
          folder = await Directory.systemTemp.createTemp('own_sync');
          addTearDown(() => folder.delete(recursive: true));
          addTearDown(() => Future.wait([clear(set), clear(other)]));
          await body();
        },
      );

  check('an object can be read back', () async {
    final x = await put();
    expect(await store.get(set, x.name), small);
  });

  check('a large object can be read back', () async {
    final x = await put(bytes: large);
    expect(await store.get(set, x.name), large);
  });

  check('an object that is not there reads as null', () async {
    await put();
    expect(await store.get(set, await store.newName()), isNull);
  });

  check('a deleted object reads as null', () async {
    final x = await put();
    await store.delete(set, x.name);
    expect(await store.get(set, x.name), isNull);
  });

  check('deleting what is not there is no error', () async {
    await put();
    await expectLater(store.delete(set, await store.newName()), completes);
  });

  check('storing the same object again is no error, and answers the first time', () async {
    final x = await put();
    final again = await store.putNew(set, name: x.name, tag: 'tag', bytes: small);
    expect(again.createdAt, x.createdAt);
  });

  check('no cursor lists everything, large ones too', () async {
    final x = await put();
    final y = await put(bytes: large);
    expect(names(await store.changes(set, null)), unorderedEquals([x.name, y.name]));
  });

  check('an object is listed with its tag', () async {
    await put(tag: 'its-tag');
    expect((await store.changes(set, null)).present.single.tag, 'its-tag');
  });

  check('an object is listed with the time it was stored', () async {
    final x = await put();
    expect((await store.changes(set, null)).present.single.createdAt, x.createdAt);
  });

  check('a cursor lists what was added since', () async {
    await put();
    final before = (await store.changes(set, null)).cursor;
    final y = await put();
    expect(names(await store.changes(set, before)), [y.name]);
  });

  check('a cursor lists what was deleted since', () async {
    final x = await put();
    final before = (await store.changes(set, null)).cursor;
    await store.delete(set, x.name);
    expect((await store.changes(set, before)).removed, contains(x.name));
  });

  check("another copy's objects are not listed", () async {
    await put(to: other);
    expect(names(await store.changes(set, null)), isEmpty);
  });

  check('replacing leaves only the new object', () async {
    final x = await put();
    final y = await put();
    final z = await store.replace(
      set,
      name: await store.newName(),
      tag: 'tag',
      bytes: small,
      removing: [x.name, y.name],
    );
    expect(names(await store.changes(set, null)), [z.name]);
  });

  check('replacing what is gone already still stores the new object', () async {
    await put(to: other);
    final z = await store.replace(
      set,
      name: await store.newName(),
      tag: 'tag',
      bytes: small,
      removing: [await store.newName()],
    );
    expect(await store.get(set, z.name), small);
  });

  check('the first object of a copy is found with its content', () async {
    await put(tag: SyncSetHeader.tag);
    expect((await store.headers()).singleWhere((h) => h.setId == set).bytes, small);
  });

  check("the cloud's clock agrees with the time an object was stored", () async {
    final x = await put();
    expect((await store.serverTime()).difference(x.createdAt).abs(), lessThan(const Duration(minutes: 1)));
  });

  check('a file can be read back', () async {
    final x = await putFile(large);
    final into = File('${folder.path}/back');
    await store.getFile(set, x.name, into: into);
    expect(into.readAsBytesSync(), large);
  });

  check('a file that is not there is said not to be', () async {
    await put();
    expect(await store.getFile(set, await store.newName(), into: File('${folder.path}/back')), isFalse);
  });

  check('a file is listed with the time it was stored', () async {
    final x = await putFile(large);
    expect((await store.changes(set, null)).present.single.createdAt, x.createdAt);
  });

  check('a file that is there is known to be', () async {
    final x = await putFile(large);
    expect(await store.has(set, x.name), isTrue);
  });

  check('a deleted file is known to be gone', () async {
    final x = await putFile(large);
    await store.delete(set, x.name);
    expect(await store.has(set, x.name), isFalse);
  });

  check('sending the same file again is no error, and answers the first time', () async {
    final name = await store.newName();
    final x = await putFile(large, name: name);
    expect((await putFile(large, name: name)).createdAt, x.createdAt);
  });

  check('a file of 30 MB goes there and back', () async {
    final big = Uint8List.fromList(List.generate(30 * 1024 * 1024, (i) => i % 253));
    final x = await putFile(big);
    final into = File('${folder.path}/back');
    await store.getFile(set, x.name, into: into);
    expect(listEquals(into.readAsBytesSync(), big), isTrue);
  });

  check('it says which account it is in, the same for a new store', () async {
    expect(await store.accountId(), await CloudKitSyncStore().accountId());
  });
}
