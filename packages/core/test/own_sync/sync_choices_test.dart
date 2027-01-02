import 'package:core/src/own_sync/engine/own_sync_engine.dart';
import 'package:core/src/own_sync/model/sync_kind.dart';
import 'package:core/src/own_sync/policy/sync_policy.dart';
import 'package:core/src/own_sync/status/scope_status.dart';
import 'package:flutter_test/flutter_test.dart';

import 'sim/sim_phones.dart';

void main() {
  group('turning a kind off', () {
    late SimPair pair;
    setUp(() async {
      pair = await SimPair.create();
      await pair.a.addProvider('x', name: 'Findable Clinic');
      await pair.a.addAllergy('y');
      await pair.settle();
      await pair.a.choose(pair.drive, (p, e) => e.all(p, SyncKind.care, isOn: false));
    });
    tearDown(() => pair.world.close());

    test('removes it from the cloud', () async {
      await pair.a.sync(pair.drive);
      expect(await pair.world.readable(pair.drive), isNot(contains('Findable Clinic')));
    });

    test('leaves the other kinds there', () async {
      await pair.a.sync(pair.drive);
      expect(await pair.world.readable(pair.drive), contains('Invented Pollen'));
    });

    test('keeps it on both phones', () async {
      await pair.settle();
      expect(
        [
          ...await pair.a.values('SELECT id FROM care_provider'),
          ...await pair.b.values('SELECT id FROM care_provider'),
        ],
        ['x', 'x'],
      );
    });

    test('a phone that was offline does not send it again', () async {
      await pair.b.addProvider('z', name: 'Findable Clinic 2');
      await pair.a.sync(pair.drive);
      await pair.b.sync(pair.drive);
      expect(await pair.world.readable(pair.drive), isNot(contains('Findable')));
    });

    test('what the other phone sent before it knew is removed too', () async {
      await pair.b.addProvider('z', name: 'Findable Clinic 2');
      await pair.b.sync(pair.drive);
      await pair.a.sync(pair.drive);
      expect(await pair.world.readable(pair.drive), isNot(contains('Findable')));
    });

    test('is told to the other phone', () async {
      await pair.a.sync(pair.drive);
      final result = await pair.b.sync(pair.drive);
      expect(
        result.scopes.where((s) => s.state == OwnSyncState.turnedOffElsewhere).map((s) => (s.kind, s.profile)),
        [('care', self)],
      );
    });

    test('says it is waiting to be removed while the cloud cannot be reached', () async {
      pair.drive.onCall = failing('delete');
      final result = await pair.a.sync(pair.drive);
      expect(result.scopes.where((s) => s.kind == 'care').map((s) => s.state), [OwnSyncState.waitingToRemove]);
    });

    test('and on again uses a new place, and both phones have all of it', () async {
      await pair.settle();
      await pair.b.addProvider('w');
      await pair.a.choose(pair.drive, (p, e) => e.all(p, SyncKind.care, isOn: true));
      await pair.settle();
      expect(await pair.a.values('SELECT id FROM care_provider ORDER BY id'), ['w', 'x']);
    });

    test('and on again brings a deletion made in between to the other phone', () async {
      await pair.settle();
      await pair.a.write("DELETE FROM care_provider WHERE id = 'x'");
      await pair.a.choose(pair.drive, (p, e) => e.all(p, SyncKind.care, isOn: true));
      await pair.settle();
      expect(await pair.b.values('SELECT id FROM care_provider'), isEmpty);
    });
  });

  group('different choices on two phones, both offline', () {
    test('the later one is used', () async {
      final pair = await SimPair.create();
      addTearDown(pair.world.close);
      await pair.a.choose(pair.drive, (p, e) => e.all(p, SyncKind.care, isOn: false));
      await pair.b.choose(pair.drive, (p, e) => e.own(p, self, SyncKind.care, isOn: true));
      await pair.settle();
      expect((await pair.a.engine.policyOf('drive'))!.isOn(self, SyncKind.care), isTrue);
    });

    test('both end with the same choices', () async {
      final pair = await SimPair.create();
      addTearDown(pair.world.close);
      await pair.a.choose(pair.drive, (p, e) => e.all(p, SyncKind.labs, isOn: false));
      await pair.b.choose(pair.drive, (p, e) => e.all(p, SyncKind.meds, isOn: false));
      await pair.settle();
      expect(await pair.a.engine.policyOf('drive'), await pair.b.engine.policyOf('drive'));
    });
  });

  test('nothing is sent of a kind that is off', () async {
    final pair = await SimPair.create(kinds: [SyncKind.medical]);
    addTearDown(pair.world.close);
    await pair.a.addProvider('x', name: 'Findable Clinic');
    await pair.settle();
    expect(await pair.world.readable(pair.drive), isNot(contains('Findable')));
  });

  group('family members', () {
    late SimPair pair;
    Future<void> include(String profile) => pair.a.choose(pair.drive, (p, e) => e.member(p, profile, isOn: true));
    setUp(() async => pair = await SimPair.create());
    tearDown(() => pair.world.close());

    test('one not chosen is not sent', () async {
      await pair.a.addMember('kid', name: 'Findable Child');
      await pair.settle();
      expect(await pair.world.readable(pair.drive), isNot(contains('Findable')));
    });

    test('one that is chosen appears on the other phone, not as the account holder', () async {
      await pair.a.addMember('kid');
      await include('kid');
      await pair.settle();
      expect(await pair.b.rows('SELECT display_name, is_self, user_id FROM health_profile WHERE is_self = 0'), [
        {'display_name': 'Invented Child', 'is_self': 0, 'user_id': 'user-b'},
      ]);
    });

    test('their data arrives under them', () async {
      await pair.a.addMember('kid');
      await pair.a.addProvider('x', profile: 'kid');
      await include('kid');
      await pair.settle();
      expect(await pair.b.values('SELECT health_profile_id FROM care_provider'), ['kid']);
    });

    test('their own choice differs from all profiles', () async {
      await pair.a.addMember('kid');
      await pair.a.addProvider('mine');
      await pair.a.addProvider('theirs', profile: 'kid');
      await include('kid');
      await pair.a.choose(pair.drive, (p, e) => e.own(p, 'kid', SyncKind.care, isOn: false));
      await pair.settle();
      expect(await pair.b.values('SELECT id FROM care_provider'), ['mine']);
    });

    test('taking part no longer removes them from the cloud', () async {
      await pair.a.addMember('kid', name: 'Findable Child');
      await include('kid');
      await pair.settle();
      await pair.a.choose(pair.drive, (p, e) => e.member(p, 'kid', isOn: false));
      await pair.settle();
      expect(await pair.world.readable(pair.drive), isNot(contains('Findable')));
    });

    test('closing one closes them on the other phone', () async {
      await pair.a.addMember('kid');
      await include('kid');
      await pair.settle();
      await pair.b.write("UPDATE health_profile SET status = 'closed', closed_on = '2020-06-02' WHERE id = 'kid'");
      await pair.settle();
      expect(await pair.a.values("SELECT status FROM health_profile WHERE id = 'kid'"), ['closed']);
    });

    test('a default family group is the same group on both phones', () async {
      Future<void> group(SimPhone p) => p.write(
            'INSERT INTO member_group (id, user_id, system_key, name, created_at) VALUES (?, ?, ?, ?, ?)',
            ['g-${p.name}', p.user, 'family', 'Family', 1],
          );
      await group(pair.a);
      await group(pair.b);
      await pair.a.addMember('kid', group: 'g-a');
      await include('kid');
      await pair.settle();
      expect(await pair.b.rows("SELECT group_id FROM health_profile WHERE id = 'kid'"), [
        {'group_id': 'g-b'},
      ]);
    });

    test('a group the patient made arrives with them', () async {
      await pair.a.write(
        "INSERT INTO member_group (id, user_id, name, created_at) VALUES ('g', 'user-a', 'Invented Group', 1)",
      );
      await pair.a.addMember('kid', group: 'g');
      await include('kid');
      await pair.settle();
      expect(await pair.b.values('SELECT g.name FROM member_group g JOIN health_profile p ON p.group_id = g.id'), [
        'Invented Group',
      ]);
    });
  });

  group('"Add new profiles automatically"', () {
    late SimPair pair;
    setUp(() async => pair = await SimPair.create());
    tearDown(() => pair.world.close());

    Future<bool> takesPart({required bool isOn, required bool mayAdd}) async {
      await pair.a.choose(pair.drive, (p, e) => e.newProfiles(p, isOn: isOn));
      pair.a.mayAddProfiles = mayAdd;
      await pair.a.addMember('kid');
      await pair.a.sync(pair.drive);
      return (await pair.a.engine.policyOf('drive'))!.takesPart('kid');
    }

    test('on: a new one joins', () async => expect(await takesPart(isOn: true, mayAdd: true), isTrue));
    test('off: it does not', () async => expect(await takesPart(isOn: false, mayAdd: true), isFalse));
    test(
      'on: an adult who has not agreed does not',
      () async => expect(await takesPart(isOn: true, mayAdd: false), isFalse),
    );
  });

  group('joining with family members on both phones', () {
    late SimWorld world;
    late SimPhone a;
    late SimPhone b;
    setUp(() async {
      world = SimWorld();
      a = await world.phone('a');
      b = await world.phone('b');
      await a.addMember('kid-a');
      await a.addProvider('x', profile: 'kid-a');
      await b.addMember('kid-b');
      await b.addProvider('y', profile: 'kid-b');
      await a.start(world.drive);
      await a.choose(world.drive, (p, e) => e.member(p, 'kid-a', isOn: true));
      await a.sync(world.drive);
      await b.join(world.drive);
    });
    tearDown(() => world.close());

    test('asks who each one is', () async {
      expect((await b.sync(world.drive)).unknownProfiles, ['kid-a']);
    });

    test('is not called synced until answered', () async {
      expect((await b.sync(world.drive)).state, OwnSyncState.notSyncedYet);
    });

    test('adds nobody before the answer', () async {
      await b.sync(world.drive);
      expect(await b.values('SELECT id FROM health_profile WHERE is_self = 0'), ['kid-b']);
    });

    test('"same person" puts both phones\' data under the one that was there', () async {
      await b.sync(world.drive);
      await b.engine.linkProfile('kid-a', 'kid-b');
      await b.sync(world.drive);
      expect(await b.rows('SELECT id, health_profile_id FROM care_provider ORDER BY id'), [
        {'id': 'x', 'health_profile_id': 'kid-b'},
        {'id': 'y', 'health_profile_id': 'kid-b'},
      ]);
    });

    test('"same person" sends this phone\'s data under the shared one', () async {
      await b.sync(world.drive);
      await b.engine.linkProfile('kid-a', 'kid-b');
      await b.sync(world.drive);
      await a.sync(world.drive);
      expect(await a.values('SELECT health_profile_id FROM care_provider ORDER BY id'), ['kid-a', 'kid-a']);
    });

    test('"someone else" adds them', () async {
      await b.sync(world.drive);
      await b.engine.addProfile('kid-a');
      await b.sync(world.drive);
      expect(await b.values('SELECT id FROM health_profile WHERE is_self = 0 ORDER BY id'), ['kid-a', 'kid-b']);
    });

    test('is synced once answered', () async {
      await b.sync(world.drive);
      await b.engine.addProfile('kid-a');
      expect((await b.sync(world.drive)).state, OwnSyncState.synced);
    });

    test('one that already syncs elsewhere cannot be taken for another', () async {
      await b.start(world.icloud);
      await b.choose(world.icloud, (p, e) => e.member(p, 'kid-b', isOn: true));
      await expectLater(b.engine.linkProfile('kid-a', 'kid-b'), throwsA(isA<OwnSyncProfileInUseException>()));
    });
  });

  group('ending', () {
    late SimPair pair;
    setUp(() async {
      pair = await SimPair.create();
      await pair.a.addProvider('x');
      await pair.settle();
    });
    tearDown(() => pair.world.close());

    test('"stop on this phone" leaves the copy for the other', () async {
      await pair.a.engine.stopHere('drive');
      expect((await pair.b.sync(pair.drive)).state, OwnSyncState.synced);
    });

    test('"stop on this phone" keeps the data here', () async {
      await pair.a.engine.stopHere('drive');
      expect(await pair.a.values('SELECT id FROM care_provider'), ['x']);
    });

    test('what changes once stopped is recorded on this phone, for joining again', () async {
      await pair.a.engine.stopHere('drive');
      await pair.a.addProvider('y');
      expect(await pair.a.values('SELECT item_id FROM own_sync_dirty'), ['y']);
    });

    test('"delete the copy" leaves nothing in the cloud', () async {
      await pair.a.engine.deleteCopy(cloud: 'drive', store: pair.drive);
      expect(pair.drive.objectsOf(pair.world.copies[pair.drive]!.setId), isEmpty);
    });

    test('"delete the copy" works with the flag off', () async {
      pair.a.flag = false;
      await pair.a.engine.deleteCopy(cloud: 'drive', store: pair.drive);
      expect(pair.drive.objectsOf(pair.world.copies[pair.drive]!.setId), isEmpty);
    });

    test('the other phone then says the copy is gone', () async {
      await pair.a.engine.deleteCopy(cloud: 'drive', store: pair.drive);
      expect((await pair.b.sync(pair.drive)).state, OwnSyncState.copyGone);
    });

    group('while the other phone is in the middle of a run', () {
      Set<String> left() => pair.drive.objectsOf(pair.world.copies[pair.drive]!.setId).keys.toSet();
      Future<void> delete() => pair.a.engine.deleteCopy(cloud: 'drive', store: pair.drive);

      test('"delete the copy" takes what it writes while the objects are deleted', () async {
        await pair.b.addProvider('y');
        pair.drive.onCall = onceBefore('delete', () => pair.b.sync(pair.drive));
        await delete();
        expect(left(), isEmpty);
      });

      test('what it writes after "delete the copy" goes with its next run', () async {
        await pair.b.addProvider('y');
        pair.drive.onCall = onceBefore('put', delete);
        await pair.b.sync(pair.drive);
        await pair.b.sync(pair.drive);
        expect(left(), isEmpty);
      });

      test('it then says the copy is gone', () async {
        await pair.b.addProvider('y');
        pair.drive.onCall = onceBefore('put', delete);
        await pair.b.sync(pair.drive);
        expect((await pair.b.sync(pair.drive)).state, OwnSyncState.copyGone);
      });

      test('it keeps its own data', () async {
        await pair.b.addProvider('y');
        pair.drive.onCall = onceBefore('put', delete);
        await pair.b.sync(pair.drive);
        await pair.b.sync(pair.drive);
        expect((await pair.b.values('SELECT id FROM care_provider')).toSet(), {'x', 'y'});
      });

      test('an object it never read is left alone', () async {
        await pair.a.addProvider('unread');
        final before = left();
        await pair.a.sync(pair.drive);
        final unread = left().difference(before);
        pair.drive.unreadable.addAll(unread);
        await pair.b.sync(pair.drive);
        final header = pair.drive.infosOf(pair.world.copies[pair.drive]!.setId).firstWhere((i) => i.tag == 'header');
        await pair.drive.delete(pair.world.copies[pair.drive]!.setId, header.name);
        await pair.b.sync(pair.drive);
        expect(left(), unread);
      });
    });

    test('and never makes it again', () async {
      await pair.a.engine.deleteCopy(cloud: 'drive', store: pair.drive);
      await pair.b.addProvider('y');
      await pair.b.sync(pair.drive);
      expect(pair.drive.objectsOf(pair.world.copies[pair.drive]!.setId), isEmpty);
    });
  });

  group('two accounts that sync on one phone', () {
    late SimWorld world;
    late SimPhone first;
    late SimPhone second;
    setUp(() async {
      world = SimWorld();
      first = await world.phone('first');
      second = await world.accountOn(first, 'second');
      await first.start(world.drive);
      await second.start(world.icloud);
      await first.sync(world.drive);
      await second.sync(world.icloud);
      await second.addProvider('x', name: 'Findable Clinic');
      await first.sync(world.drive);
      await second.sync(world.icloud);
    });
    tearDown(() => world.close());

    test("one's run does not lose the other's change", () async {
      expect(await world.readable(world.icloud), contains('Findable'));
    });

    test("one's data never goes to the other's cloud", () async {
      expect(await world.readable(world.drive), isNot(contains('Findable')));
    });
  });

  test('an account that was merged sends nothing until the patient carries on', () async {
    final pair = await SimPair.create();
    addTearDown(pair.world.close);
    await pair.a.write("UPDATE own_sync_account SET paused = 'account'");
    await pair.a.addProvider('x', name: 'Findable Clinic');
    await pair.a.sync(pair.drive);
    expect(await pair.world.readable(pair.drive), isNot(contains('Findable')));
  });

  test('and carries on after', () async {
    final pair = await SimPair.create();
    addTearDown(pair.world.close);
    await pair.a.write("UPDATE own_sync_account SET paused = 'account'");
    await pair.a.addProvider('x');
    await pair.a.engine.resume();
    await pair.settle();
    expect(await pair.b.values('SELECT id FROM care_provider'), ['x']);
  });

  test('a new list is empty: nothing syncs until something is chosen', () {
    expect(SyncPolicy.empty(baseScope: 'b').scopes, isEmpty);
  });
}
