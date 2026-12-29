import 'package:core/core.dart';
import 'package:core/own_sync.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support/sync_phone.dart';

/// Whose data a key opens: two people may share a phone, or its Apple or
/// Google account. Invented data only.
void main() {
  late MemorySyncStore cloud;
  late MemoryKeyStore synced;
  late SyncPhone a;
  late String setId;

  setUp(() async {
    cloud = MemorySyncStore(now: () => DateTime.utc(2026, 5, 3, 9));
    synced = MemoryKeyStore();
    a = await SyncPhone.create(cloud, synced: synced);
    await a.addProvider('from-a');
    await a.turnOn();
    setId = a.sync.clouds[drive]!.setId;
  });

  Future<SyncKeys?> keyFoundBy(SyncPhone phone) async =>
      phone.controller.keysOf((await phone.controller.find(drive, isDeviceOnly: true)).copy!);

  test('another device-only account on this phone is asked for the password', () async {
    await a.signIn('somebody');
    expect(await keyFoundBy(a), isNull);
  });

  test('a key kept before owners were noted does not open for another account', () async {
    await a.storeAsBefore(setId);
    await a.signIn('somebody');
    expect(await keyFoundBy(a), isNull);
  });

  test('the synced key does not open for another account', () async {
    final other = await SyncPhone.create(cloud, synced: synced, name: 'b', user: 'somebody');
    expect(await keyFoundBy(other), isNull);
  });

  test("the synced key opens the account's own copy on its other phone", () async {
    final other = await SyncPhone.create(cloud, synced: synced, name: 'b');
    expect(await keyFoundBy(other), isNotNull);
  });

  test("a key kept before owners were noted opens the account's own copy", () async {
    await a.storeAsBefore(setId);
    expect(await keyFoundBy(a), isNotNull);
  });

  test('and goes on syncing the copy in use', () async {
    await a.storeAsBefore(setId);
    await a.controller.syncNow();
    expect(a.sync.cloudState(drive), OwnSyncState.synced);
  });

  test('also when nothing notes who used the copy', () async {
    await a.storeAsBefore(setId);
    await a.tokens.deleteToken('balsm.own_sync.owner.$setId');
    await a.controller.syncNow();
    expect(a.sync.cloudState(drive), OwnSyncState.synced);
  });

  test('an account that went online goes on with its key', () async {
    await rekeyOwner(a.db, from: 'user', to: 'server', dropOutbox: true);
    await a.signInAgainAs('server');
    await a.controller.carryOn();
    expect(a.sync.cloudState(drive), OwnSyncState.synced);
  });

  test('and with one kept before owners were noted', () async {
    await a.storeAsBefore(setId);
    await rekeyOwner(a.db, from: 'user', to: 'server', dropOutbox: true);
    await a.signInAgainAs('server');
    await a.controller.carryOn();
    expect(a.sync.cloudState(drive), OwnSyncState.synced);
  });

  group('two accounts that use one copy on one phone', () {
    setUp(() async {
      await a.signIn('somebody');
      final copy = (await a.controller.find(drive, isDeviceOnly: true)).copy!;
      await a.controller.join(drive, copy, await copy.header!.openWithPassword('invented-password'));
    });

    test('one that lost its key does not get the other one', () async {
      await a.signInAgainAs('user');
      await a.loseKey(setId);
      await a.tokens.writeToken('balsm.own_sync.owner.$setId', await backupOwnerTag('somebody'));
      await synced.delete(setId);
      await a.controller.syncNow();
      expect(a.sync.cloudState(drive), OwnSyncState.needsPassword);
    });

    test('one that stops leaves the other its key', () async {
      await a.controller.stopHere(drive);
      await a.signInAgainAs('user');
      expect(await a.keyOf(setId), isNotNull);
    });
  });
}
