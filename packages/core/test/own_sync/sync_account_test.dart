import 'package:core/src/own_sync/engine/delete_synced_copy.dart';
import 'package:core/src/own_sync/engine/sync_run_result.dart';
import 'package:core/src/own_sync/status/scope_status.dart';
import 'package:core/src/own_sync/store/memory_sync_store.dart';
import 'package:core/src/own_sync/store/sync_store.dart';
import 'package:flutter_test/flutter_test.dart';

import 'sim/sim_phones.dart';

/// A phone can change to another Google or Apple account at any time. The
/// synced copy is not there: nothing may be sent, deleted or concluded.
void main() {
  late SimWorld world;
  late SimPhone a;
  late MemorySyncStore other;
  String setId() => world.copies[world.drive]!.setId;
  Set<String> objects() => world.drive.objectsOf(setId()).keys.toSet();
  Future<SyncRunResult> syncElsewhere() =>
      a.engine.run(cloud: 'drive', store: other, keys: world.copies[world.drive]!.keys);

  setUp(() async {
    world = SimWorld();
    a = await world.phone('a');
    other = MemorySyncStore(now: () => world.now, account: 'other');
    await a.start(world.drive);
    await a.sync(world.drive);
    await a.addProvider('x');
  });
  tearDown(() => world.close());

  group('a run in another account', () {
    test('says so', () async {
      expect((await syncElsewhere()).state, OwnSyncState.otherAccount);
    });

    test('says so of every kind', () async {
      expect((await syncElsewhere()).scopes.map((s) => s.state).toSet(), {OwnSyncState.otherAccount});
    });

    test('sends nothing there', () async {
      await syncElsewhere();
      expect(other.objectsOf(setId()), isEmpty);
    });

    test('never proves that the copy is gone', () async {
      await syncElsewhere();
      world.pass(const Duration(hours: 2));
      expect((await syncElsewhere()).state, OwnSyncState.otherAccount);
    });

    test('is made up for in the right one', () async {
      await syncElsewhere();
      await a.sync(world.drive);
      expect(await world.readable(world.drive), contains('care_provider/x'));
    });
  });

  group('deleting the copy', () {
    test('is refused in another account', () async {
      await expectLater(
        a.engine.deleteCopy(cloud: 'drive', store: other),
        throwsA(isA<SyncOtherAccountException>()),
      );
    });

    test('is still to do after that', () async {
      await a.engine.deleteCopy(cloud: 'drive', store: other).catchError((Object _) {});
      expect(await a.engine.copies(), hasLength(1));
    });

    test('is done when the right account has none left', () async {
      await deleteSyncedCopy(world.drive, setId(), account: 'account');
      await expectLater(deleteSyncedCopy(world.drive, setId(), account: 'account'), completes);
    });

    test('is not taken for done when nobody knows which account it was', () async {
      await expectLater(
        deleteSyncedCopy(other, setId(), account: null),
        throwsA(isA<SyncOtherAccountException>()),
      );
    });

    test('works without knowing the account where the copy is found', () async {
      await deleteSyncedCopy(world.drive, setId(), account: null);
      expect(objects(), isEmpty);
    });
  });

  group('a copy from before the account was kept', () {
    setUp(() => a.db.customStatement('UPDATE own_sync_cloud SET account = NULL'));
    Future<List<Object?>> account() => a.values('SELECT account FROM own_sync_cloud');

    test('takes the account it is found in', () async {
      await a.sync(world.drive);
      expect(await account(), ['account']);
    });

    test('goes on syncing there', () async {
      expect((await a.sync(world.drive)).state, OwnSyncState.synced);
    });

    test('is not taken to be in one where it is not', () async {
      await syncElsewhere();
      expect(await account(), [null]);
    });

    test('is not said to be in another account: it may have been deleted', () async {
      expect((await syncElsewhere()).state, OwnSyncState.notFoundHere);
    });

    test('sends nothing to that one', () async {
      await syncElsewhere();
      expect(other.objectsOf(setId()), isEmpty);
    });
  });

  test('a joined copy keeps the account it was found in', () async {
    final b = await world.phone('b');
    await b.join(world.drive);
    expect(await b.values('SELECT account FROM own_sync_cloud'), ['account']);
  });
}
