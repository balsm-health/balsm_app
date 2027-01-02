import 'package:core/src/own_sync/engine/sync_run_result.dart';
import 'package:core/src/own_sync/model/sync_kind.dart';
import 'package:core/src/own_sync/status/scope_status.dart';
import 'package:flutter_test/flutter_test.dart';

import 'sim/sim_phones.dart';

/// Someone who synced as a child is an adult now, and was never asked: their
/// data waits. Nothing of theirs is sent, taken in or deleted.
void main() {
  late SimPair pair;
  late SimPhone a;
  late SimPhone b;
  setUp(() async {
    pair = await SimPair.create(kinds: [SyncKind.care]);
    a = pair.a;
    b = pair.b;
    await a.addMember('kid');
    await a.addProvider('of-kid', profile: 'kid', phone: 'before');
    await a.addProvider('mine');
    await a.choose(pair.drive, (p, e) => e.member(p, 'kid', isOn: true));
    await pair.settle();
    a.askFirst.add('kid');
  });
  tearDown(() => pair.world.close());

  Future<void> editTheirs(SimPhone phone, String value) =>
      phone.write("UPDATE care_provider SET phone = ? WHERE id = 'of-kid'", [value]);
  Future<List<Object?>> theirs(SimPhone phone) => phone.values("SELECT phone FROM care_provider WHERE id = 'of-kid'");
  OwnSyncState stateOf(SyncRunResult result, String profile) =>
      result.scopes.firstWhere((s) => s.profile == profile).state;

  test('a run says whom it waits for', () async {
    expect(stateOf(await a.sync(pair.drive), 'kid'), OwnSyncState.needsAgreement);
  });

  test('the others are synced', () async {
    expect(stateOf(await a.sync(pair.drive), self), OwnSyncState.synced);
  });

  test('the time of the last sync counts for the others', () async {
    expect((await a.sync(pair.drive)).syncedAt, isNotNull);
  });

  test('a change of theirs is not sent', () async {
    await editTheirs(a, 'after');
    await pair.settle();
    expect(await theirs(b), ['before']);
  });

  test('a change of the others is', () async {
    await a.write("UPDATE care_provider SET phone = 'after' WHERE id = 'mine'");
    await pair.settle();
    expect(await b.values("SELECT phone FROM care_provider WHERE id = 'mine'"), ['after']);
  });

  test('a change of theirs is not taken in', () async {
    await editTheirs(b, 'after');
    await pair.settle();
    expect(await theirs(a), ['before']);
  });

  test('nothing of theirs is deleted from the cloud', () async {
    await a.sync(pair.drive);
    expect(await pair.world.readable(pair.drive), contains('care_provider/of-kid'));
  });

  test('nothing waits to be sent, so no run is asked for', () async {
    await editTheirs(a, 'after');
    await a.sync(pair.drive);
    expect(await a.engine.hasChanges(), isFalse);
  });

  group('once they agreed', () {
    setUp(() async {
      await editTheirs(a, 'after');
      await a.sync(pair.drive);
      await a.engine.agree('kid');
    });

    test('what waited is sent', () async {
      await pair.settle();
      expect(await theirs(b), ['after']);
    });

    test('the other phone does not ask again', () async {
      b.askFirst.add('kid');
      await pair.settle();
      expect(await b.engine.agreements(), contains('kid'));
    });

    test('and goes on with them', () async {
      b.askFirst.add('kid');
      await pair.settle();
      await editTheirs(b, 'from b');
      await pair.settle();
      expect(await theirs(a), ['from b']);
    });
  });
}
