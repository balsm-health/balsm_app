import 'package:core/core.dart';
import 'package:core/src/own_sync/model/sync_kind.dart';
import 'package:core/src/own_sync/status/scope_status.dart';
import 'package:core/src/own_sync/track/sync_schema.dart';
import 'package:flutter_test/flutter_test.dart';

import 'sim/sim_phones.dart';

/// What is done on a phone while sync is stopped there counts as done then,
/// once it joins again.
void main() {
  late SimPair pair;
  late SimPhone a;
  late SimPhone b;
  setUp(() async {
    pair = await SimPair.create();
    (a, b) = (pair.a, pair.b);
    await a.addProvider('x', phone: '1');
    await a.addProvider('y');
    await pair.settle();
    await b.engine.stopHere('drive');
  });
  tearDown(() => pair.world.close());

  Future<void> setPhone(SimPhone on, String phone) =>
      on.write("UPDATE care_provider SET phone = ? WHERE id = 'x'", [phone]);
  Future<List<Object?>> phoneOn(SimPhone p) => p.values("SELECT phone FROM care_provider WHERE id = 'x'");
  Future<void> joinAgain() async {
    await b.join(pair.drive);
    await b.sync(pair.drive);
    await pair.settle();
  }

  test('nothing is sent while stopped', () async {
    await b.addProvider('z', name: 'Findable Clinic');
    await b.sync(pair.drive);
    expect(await pair.world.readable(pair.drive), isNot(contains('Findable')));
  });

  for (final (name, phone) in [('this phone', () => b), ('the other phone', () => a)]) {
    test('an edit made while stopped is on $name after joining again', () async {
      await setPhone(b, 'edited');
      await joinAgain();
      expect(await phoneOn(phone()), ['edited']);
    });

    test('an item added while stopped is on $name', () async {
      await b.addProvider('z');
      await joinAgain();
      expect(await phone().values("SELECT id FROM care_provider WHERE id = 'z'"), ['z']);
    });

    test('an item deleted while stopped is gone from $name', () async {
      await b.write("DELETE FROM care_provider WHERE id = 'y'");
      await joinAgain();
      expect(await phone().values('SELECT id FROM care_provider'), ['x']);
    });

    test('a later edit on the other phone wins on $name', () async {
      await setPhone(b, 'earlier');
      await setPhone(a, 'later');
      await joinAgain();
      expect(await phoneOn(phone()), ['later']);
    });

    test('an earlier edit on the other phone loses on $name', () async {
      await setPhone(a, 'earlier');
      await a.sync(pair.drive);
      await setPhone(b, 'later');
      await joinAgain();
      expect(await phoneOn(phone()), ['later']);
    });

    test('what was not touched here does not undo an edit made there, on $name', () async {
      await setPhone(a, 'edited');
      await joinAgain();
      expect(await phoneOn(phone()), ['edited']);
    });
  }

  test('an edit the triggers did not see still counts', () async {
    await withoutSyncTracking(b.db, () => b.db.customStatement("UPDATE care_provider SET phone = 'edited'"));
    await joinAgain();
    expect(await phoneOn(a), ['edited']);
  });

  test('many items gone while stopped are asked about before the other phone loses them', () async {
    await b.join(pair.drive);
    for (final n in Iterable<int>.generate(30)) {
      await a.addProvider('many$n');
    }
    await pair.settle();
    await b.engine.stopHere('drive');
    await b.write('DELETE FROM care_provider');
    await joinAgain();
    expect(await a.values('SELECT COUNT(*) FROM care_provider'), [32]);
  });

  test('joining again ends synced', () async {
    await setPhone(b, 'edited');
    await joinAgain();
    expect((await b.sync(pair.drive)).state, OwnSyncState.synced);
  });

  test('an edit made after the copy was deleted for all phones counts when a new one is started', () async {
    await a.engine.deleteCopy(cloud: 'drive', store: pair.drive);
    await setPhone(a, 'edited');
    await a.start(pair.drive, kinds: [SyncKind.care]);
    await a.sync(pair.drive);
    await joinAgain();
    expect(await phoneOn(b), ['edited']);
  });

  group('an account that stopped', () {
    late SimPhone other;
    setUp(() async => other = await pair.world.accountOn(b, 'other'));

    test('takes over the sync of one that is merged into it', () async {
      await other.start(pair.world.icloud);
      await mergeOwner(b.db, from: other.user, to: b.user);
      expect(await b.values('SELECT user_id FROM own_sync_cloud'), [b.user]);
    });

    test('merged into one that syncs leaves that one syncing', () async {
      await other.start(pair.world.icloud);
      await mergeOwner(b.db, from: b.user, to: other.user);
      expect(await b.values('SELECT user_id FROM own_sync_cloud'), [other.user]);
    });

    test('sends again after a merge once it joins', () async {
      await other.addProvider('merged');
      await mergeOwner(b.db, from: other.user, to: b.user);
      await joinAgain();
      expect(await a.values("SELECT id FROM care_provider WHERE id = 'merged'"), ['merged']);
    });
  });
}
