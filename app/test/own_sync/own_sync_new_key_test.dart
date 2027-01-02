import 'package:app/balsm_app/own_sync/own_sync_controller.dart';
import 'package:core/own_sync.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support/sync_phone.dart';

/// "Start again with a new key": one of the devices may be in other hands, and
/// still signed in to the patient's Apple or Google account. The new key is
/// not put where that account would give it to all of them. Invented data only.
void main() {
  late MemorySyncStore cloud;
  late MemoryKeyStore synced;
  late SyncPhone a;
  late String former;

  setUp(() async {
    cloud = MemorySyncStore(now: () => DateTime.utc(2026, 5, 3, 9));
    synced = MemoryKeyStore();
    a = await SyncPhone.create(cloud, synced: synced);
    await a.addProvider('from-a');
    await a.turnOn();
    former = a.sync.clouds[drive]!.setId;
  });

  String copyOf(SyncPhone phone) => phone.sync.clouds[drive]!.setId;
  Future<Object?> sharedKey() => synced.get(copyOf(a));
  Future<void> startAgain({bool keepsKeyHere = true}) =>
      a.controller.startAgain(drive, password: 'invented-password', keepsKeyHere: keepsKeyHere);

  test('at first the key is where the other devices find it', () async => expect(await sharedKey(), isNotNull));

  group('with a key that stays here', () {
    setUp(startAgain);

    test('there is a new copy', () => expect(copyOf(a), isNot(former)));
    test('it syncs', () => expect(a.sync.cloudState(drive), OwnSyncState.synced));
    test('the new key is not shared', () async => expect(await sharedKey(), isNull));
    test('nor is the former one any more', () async => expect(await synced.get(former), isNull));

    test('nor after the password was changed and Balsm opened again', () async {
      await a.controller.passwordChanged('another-invented-password');
      await a.reopen();
      await a.controller.syncNow();
      expect(await sharedKey(), isNull);
    });

    test('nor once the key was lost here and the password opened the copy', () async {
      await a.loseKey(copyOf(a));
      final copy = await a.controller.copyInUse(drive);
      await a.controller.unlock(drive, await copy!.header!.openWithPassword('invented-password'));
      expect([a.sync.cloudState(drive), await sharedKey()], [OwnSyncState.synced, null]);
    });

    test('nor after starting again once more, for whatever reason', () async {
      await startAgain(keepsKeyHere: false);
      expect(await sharedKey(), isNull);
    });

    group('another device', () {
      late SyncPhone b;
      setUp(() async => b = await SyncPhone.create(cloud, synced: synced, name: 'b'));

      Future<OwnSyncFound> find() => b.controller.find(drive, isDeviceOnly: false);

      test('is asked for the password or a code', () async {
        expect(await b.controller.keysOf((await find()).copy!), isNull);
      });

      test('gets the data with the password', () async {
        await b.joinWith();
        expect(await b.providers(), ['from-a']);
      });

      test('gets the data with a code', () async {
        final code = await a.controller.offerJoin(drive);
        final copy = (await find()).copy!;
        await b.controller.join(drive, copy, await b.controller.openWithCode(drive, copy.setId, code));
        expect(await b.providers(), ['from-a']);
      });

      test('does not share the key either once it joined', () async {
        await b.joinWith();
        expect(await sharedKey(), isNull);
      });

      test('nor when it lost the key and got it again', () async {
        await b.joinWith();
        await b.ports.vault.delete(copyOf(b), owner: null, everywhere: true);
        await b.loseKey(copyOf(b));
        final copy = await b.controller.copyInUse(drive);
        await b.controller.unlock(drive, await copy!.header!.openWithPassword('invented-password'));
        expect(await sharedKey(), isNull);
      });
    });
  });

  test('a device that used the former copy joins the new one with the password', () async {
    final b = await SyncPhone.create(cloud, synced: synced, name: 'b');
    await b.joinWith();
    await startAgain();
    await b.controller.syncNow();
    await b.controller.stopHere(drive);
    await a.addProvider('later');
    await a.controller.syncNow();
    await b.joinWith();
    expect(await b.providers(), ['from-a', 'later']);
  });

  test('started again because the copy is gone, the key is shared as before', () async {
    cloud.vanish(former);
    await a.controller.syncNow();
    await startAgain(keepsKeyHere: false);
    expect(await sharedKey(), isNotNull);
  });
}
