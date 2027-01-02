import 'package:core/src/own_sync/crypto/sync_set_header.dart';
import 'package:core/src/own_sync/engine/sync_run_result.dart';
import 'package:core/src/own_sync/status/scope_status.dart';
import 'package:flutter_test/flutter_test.dart';

import 'sim/sim_phones.dart';

/// The synced copy is deleted only on proof: a listing that leaves its first
/// object out proves nothing.
void main() {
  late SimPair pair;
  late SimPhone b;
  String setId() => pair.world.copies[pair.drive]!.setId;
  Set<String> objects() => pair.drive.objectsOf(setId()).keys.toSet();
  String header() => pair.drive.infosOf(setId()).firstWhere((i) => i.tag == SyncSetHeader.tag).name;
  Future<SyncRunResult> sync() => b.sync(pair.drive);

  setUp(() async {
    pair = await SimPair.create();
    b = pair.b;
    await pair.a.addProvider('x', name: 'Findable Clinic');
    await pair.a.addAllergy('y');
    await pair.settle();
    pair.world.pass(const Duration(hours: 1));
    pair.drive.expiredBefore = 1 << 30;
  });
  tearDown(() => pair.world.close());

  group('a full listing leaves out the first object, which is still there', () {
    setUp(() => pair.drive.unlisted.add(header()));

    test('nothing is deleted from the cloud', () async {
      final before = objects();
      await sync();
      expect(objects(), before);
    });

    test('nothing is deleted from the cloud at later runs', () async {
      final before = objects();
      await sync();
      pair.world.pass(const Duration(hours: 1));
      await sync();
      expect(objects(), before);
    });

    test('the copy is in use as before', () async {
      expect((await sync()).state, OwnSyncState.synced);
    });
  });

  group('the first object is in no listing and cannot be read', () {
    setUp(() {
      pair.drive.unreadable.add(header());
      pair.drive.unlisted.add(header());
    });

    test('nothing is deleted at the first run', () async {
      final before = objects();
      await sync();
      expect(objects(), before);
    });

    test('the copy is not said to be gone at the first run', () async {
      expect((await sync()).state, OwnSyncState.notSyncedYet);
    });

    test('a run straight after the first proves no more', () async {
      final before = objects();
      await sync();
      await sync();
      expect(objects(), before);
    });

    test('found again in between, the wait starts afresh', () async {
      await sync();
      pair.drive.unreadable.clear();
      await sync();
      pair.drive.unreadable.add(header());
      pair.world.pass(const Duration(hours: 1));
      final before = objects();
      await sync();
      expect(objects(), before);
    });

    test('still not there much later: the copy is gone', () async {
      await sync();
      pair.world.pass(const Duration(hours: 1));
      expect((await sync()).state, OwnSyncState.copyGone);
    });

    test('and it stays gone', () async {
      await sync();
      pair.world.pass(const Duration(hours: 1));
      await sync();
      expect((await sync()).state, OwnSyncState.copyGone);
    });
  });

  group('the first object was deleted', () {
    test('and a listing names it: the copy is gone at once', () async {
      pair.drive.expiredBefore = 0;
      await pair.drive.delete(setId(), header());
      expect((await sync()).state, OwnSyncState.copyGone);
    });

    test('and what this phone had read goes too', () async {
      pair.drive.expiredBefore = 0;
      await pair.drive.delete(setId(), header());
      await sync();
      expect(objects(), isEmpty);
    });

    test('while the cursor expired: gone at a later run', () async {
      await pair.drive.delete(setId(), header());
      await sync();
      pair.world.pass(const Duration(hours: 1));
      expect((await sync()).state, OwnSyncState.copyGone);
    });
  });

  test('a phone restored from a backup asks for the first object before it says gone', () async {
    final backup = await b.backup();
    await b.restore(backup);
    pair.drive.unlisted.add(header());
    expect((await sync()).state, OwnSyncState.synced);
  });

  test('a header that was replaced does not make the copy look gone', () async {
    pair.drive.expiredBefore = 0;
    final bytes = pair.drive.objectsOf(setId())[header()]!;
    await pair.drive.putNew(setId(), name: 'new', tag: SyncSetHeader.tag, bytes: bytes);
    await sync();
    await pair.drive.delete(setId(), header());
    expect((await sync()).state, OwnSyncState.synced);
  });

  test('a full listing that leaves out other objects does not have them written twice', () async {
    final (info, _) = await pair.world.objectWith(pair.drive, 'care_provider/x');
    pair.drive.unlisted.add(info.name);
    final before = objects();
    await sync();
    expect(objects(), before);
  });
}
