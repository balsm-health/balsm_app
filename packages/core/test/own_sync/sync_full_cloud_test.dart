import 'package:core/src/own_sync/engine/sync_run_result.dart';
import 'package:core/src/own_sync/model/sync_kind.dart';
import 'package:core/src/own_sync/status/scope_status.dart';
import 'package:core/src/own_sync/store/sync_store.dart';
import 'package:flutter_test/flutter_test.dart';

import 'sim/sim_phones.dart';

/// iCloud is full. It cannot even store the record that tells its time, but
/// what is in it can still be read, and removed.
void main() {
  late SimPair pair;
  late SimPhone a;
  late SimPhone b;
  Future<void> between({Duration clockB = Duration.zero}) async {
    pair = await SimPair.create(clockB: clockB);
    (a, b) = (pair.a, pair.b);
    addTearDown(pair.world.close);
  }

  setUp(between);

  void fillUp() => pair.drive.onCall =
      (call, {required done}) => const {'put', 'time'}.contains(call) ? throw const SyncStoreFullException() : null;

  /// Full until something is deleted.
  void fillUpUntilDeleted() => pair.drive.onCall = (call, {required done}) {
        if (call == 'delete' && done) pair.drive.onCall = null;
        return const {'put', 'time'}.contains(call) ? throw const SyncStoreFullException() : null;
      };

  test('what another phone sent is received', () async {
    await a.addProvider('x');
    await a.sync(pair.drive);
    fillUp();
    await b.sync(pair.drive);
    expect(await b.values('SELECT id FROM care_provider'), ['x']);
  });

  group('with something to send', () {
    late SyncRunResult result;
    setUp(() async {
      await a.addProvider('x');
      fillUp();
      result = await a.sync(pair.drive);
    });

    test('it says that the cloud is full', () => expect(result.state, OwnSyncState.cloudFull));

    test('of the kind that waits', () {
      expect(result.scopes.where((s) => s.kind == SyncKind.care.name).map((s) => s.state), [OwnSyncState.cloudFull]);
    });

    test('and not of the others', () {
      expect(
        result.scopes.where((s) => s.kind == SyncKind.medical.name).map((s) => s.state),
        [OwnSyncState.synced],
      );
    });

    test('everything was read', () => expect(result.hasRead, isTrue));

    test('it is sent once there is room', () async {
      pair.drive.onCall = null;
      await pair.settle();
      expect(await b.values('SELECT id FROM care_provider'), ['x']);
    });
  });

  test('with nothing to send, all is synced', () async {
    fillUp();
    expect((await a.sync(pair.drive)).state, OwnSyncState.synced);
  });

  test('a run that could not read does not say that it did', () async {
    await a.addProvider('x');
    await a.sync(pair.drive);
    pair.drive.onCall = (call, {required done}) => switch (call) {
          'time' => throw const SyncStoreFullException(),
          'get' => throw const SyncOfflineException(),
          _ => null,
        };
    expect((await b.sync(pair.drive)).hasRead, isFalse);
  });

  test('nor does one that found something it cannot read just now', () async {
    await a.addProvider('x');
    await a.sync(pair.drive);
    pair.drive.unreadable.addAll(pair.drive.objectsOf(pair.world.copies[pair.drive]!.setId).keys);
    fillUp();
    expect((await b.sync(pair.drive)).hasRead, isFalse);
  });

  group('turning a kind off', () {
    setUp(() async {
      await a.addProvider('x');
      await pair.settle();
      await a.choose(pair.drive, (p, e) => e.all(p, SyncKind.care, isOn: false));
    });

    test('frees its space', () async {
      fillUp();
      await a.sync(pair.drive);
      expect(await pair.world.readable(pair.drive), isNot(contains('care_provider/x')));
    });

    test('and the choice is sent with the space it made', () async {
      fillUpUntilDeleted();
      await a.sync(pair.drive);
      await b.sync(pair.drive);
      expect((await b.engine.policyOf('drive'))!.isOn(self, SyncKind.care), isFalse);
    });

    test('and what waited is sent in the same run', () async {
      await a.addAllergy('y');
      fillUpUntilDeleted();
      await a.sync(pair.drive);
      await b.sync(pair.drive);
      expect(await b.values('SELECT id FROM allergy'), ['y']);
    });
  });

  test('what changes meanwhile has the time of the cloud as last known', () async {
    await between(clockB: const Duration(hours: 1));
    await a.addProvider('x', phone: '1');
    await pair.settle();
    // B, an hour ahead, changes it first, and A last.
    await b.write("UPDATE care_provider SET phone = 'b'");
    pair.world.pass(const Duration(minutes: 10));
    await a.write("UPDATE care_provider SET phone = 'a'");
    await a.sync(pair.drive);
    fillUp();
    await b.sync(pair.drive);
    expect(await b.values('SELECT phone FROM care_provider'), ['a']);
  });

  test('without the time of the cloud, a first object that is not to be found is not called gone', () async {
    pair.drive.vanish(pair.world.copies[pair.drive]!.setId);
    pair.drive.expiredBefore = 999;
    fillUp();
    await b.sync(pair.drive);
    pair.world.pass(const Duration(hours: 1));
    expect((await b.sync(pair.drive)).state, isNot(OwnSyncState.copyGone));
  });
}
