import 'package:core/src/own_sync/engine/sync_accounts.dart';
import 'package:core/src/own_sync/model/sync_kind.dart';
import 'package:core/src/own_sync/status/scope_status.dart';
import 'package:core/src/own_sync/store/sync_store.dart';
import 'package:flutter_test/flutter_test.dart';

import 'sim/sim_phones.dart';

/// "Start again": a new copy takes the place of the one in use, or nothing
/// changes at all.
void main() {
  late SimWorld world;
  late SimPhone a;
  late String former;
  setUp(() async {
    world = SimWorld();
    a = await world.phone('a');
    await a.addProvider('x');
    await a.start(world.drive, kinds: [SyncKind.care]);
    await a.sync(world.drive);
    former = world.copies[world.drive]!.setId;
  });
  tearDown(() => world.close());

  Future<void> startAgain({Future<void> Function()? keep}) async {
    final made = await a.engine.startNew(
      cloud: 'drive',
      store: world.drive,
      ownerTag: 'owner',
      replaces: true,
      keep: (_, __) async => keep?.call(),
      choices: (policy, edits) => edits.all(policy, SyncKind.care, isOn: true),
    );
    world.copies[world.drive] = (setId: made.setId, keys: made.keys);
  }

  Future<String?> inUse() async => (await a.engine.copies())['drive']?.setId;

  test('the new copy is in use', () async {
    await startAgain();
    expect(await inUse(), isNot(former));
  });

  test('with its choices', () async {
    await startAgain();
    expect((await a.engine.policyOf('drive'))!.isOn(self, SyncKind.care), isTrue);
  });

  test('everything is sent to it', () async {
    await startAgain();
    await a.sync(world.drive);
    expect(await world.readable(world.drive), contains('care_provider/x'));
  });

  test('and it is synced then', () async {
    await startAgain();
    expect((await a.sync(world.drive)).state, OwnSyncState.synced);
  });

  test('without the cloud the former one stays in use', () async {
    world.drive.onCall = failing('put');
    await startAgain().catchError((Object _) {});
    expect(await inUse(), former);
  });

  test('when the keys cannot be kept the former one stays in use', () async {
    await startAgain(keep: () => throw const SyncStoreFailedException()).catchError((Object _) {});
    expect(await inUse(), former);
  });

  test('says which copies this phone uses, whoever is signed in', () async {
    expect(await syncedCopiesInUse(a.db), {former});
  });

  test('changing the first object of a copy that is no longer in use does nothing', () async {
    await a.engine.stopHere('drive');
    await expectLater(
      a.engine.updateHeader(cloud: 'drive', store: world.drive, change: (h) => h),
      completes,
    );
  });
}
