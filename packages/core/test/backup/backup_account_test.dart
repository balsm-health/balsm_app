import 'dart:convert';
import 'dart:io';

import 'package:core/core.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';

import 'fakes/synced_key_store.dart';
import 'fakes/watched_backup_store.dart';

/// Core host tests have no SQLCipher: the snapshot names the owners put in it.
class _Snapshotter implements DbSnapshotter {
  _Snapshotter(this.dir, this.owners);

  final Directory dir;
  final Set<String> Function() owners;

  @override
  Future<File> export(Uint8List snapshotKey, {Set<String> excludeOwners = const {}}) =>
      File('${dir.path}/snap.db').writeAsString((owners().difference(excludeOwners).toList()..sort()).join(','));

  @override
  Future<bool> canOpen(Uint8List snapshotBytes, Uint8List snapshotKey) async => true;

  @override
  Future<int> sourceBytes() async => 100;

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _SignedIn implements BackupAccountsReader {
  _SignedIn(this.id);

  final String? Function() id;

  @override
  Future<List<ManifestAccount>> accounts() async =>
      [id()].nonNulls.map((i) => ManifestAccount(id: i, type: 'server', displayName: i)).toList();
}

/// Two people, 'ann' and 'ben', use one device, with real engines and files.
void main() {
  late Directory root;
  late Directory temp;
  late EncryptedFileStore vault;
  late Map<BackupTarget, WatchedBackupStore> stores;
  late FakeSecureStorage local;
  late SyncedKeyStore synced;
  late BackupKeyVault keyVault;
  late SyncStatusNotifier status;
  late SyncStatusNotifier second;
  late BackupSettings settings;
  late Set<String> owners;
  late bool isDatabaseClosed;
  late String? signedIn;
  late int claims;
  late BackupService service;

  const on = BackupSettings(enabled: true, target: BackupTarget.icloud);
  const off = BackupSettings(enabled: false, target: BackupTarget.icloud);

  Future<Set<String>> localOwners() async =>
      isDatabaseClosed ? throw const FileSystemException('closed') : Set.of(owners);

  BackupEngine engine(BackupTarget target, {String install = 'this', FakeSecureStorage? keychain}) => BackupEngine(
        store: stores[target]!,
        keyVault: keychain == null ? keyVault : BackupKeyVault(local: keychain, cloud: synced),
        db: _Snapshotter(temp, () => owners),
        vault: vault,
        accounts: _SignedIn(() => signedIn),
        device: DeviceIdentity(installId: install, model: install, platform: 'ios', appVersion: '1.0.0'),
        local: keychain ?? local,
        freeBytes: () async => 1 << 30,
        schemaVersion: 1,
        lockFile: File('${temp.path}/$install.lock'),
      );

  WatchedBackupStore icloud() => stores[BackupTarget.icloud]!;
  WatchedBackupStore drive() => stores[BackupTarget.drive]!;
  Future<String> currentId() async => (await keyVault.read())!.backupId;
  Future<BackupManifest> manifest(String id) async => ManifestCodec.decode(
        icloud().objects[BackupPaths.manifest(id)]!,
        await BackupKeys(synced.entries[id]!.master).manifestKey(),
      );
  Future<Iterable<String>> filesOf(String id) async => (await manifest(id)).generations.first.files.keys;
  Future<String> rowsOf(String id) async => utf8.decode(
        icloud().objects[BackupPaths.db(id, (await manifest(id)).generations.first.generation)]!,
      );
  Set<String> idsIn(WatchedBackupStore store) => store.objects.keys.map((p) => p.split('/')[1]).toSet();

  Future<void> comesToTheDevice(String who) async {
    signedIn = who;
    owners.add(who);
    await vault.save('$who.pdf', Uint8List.fromList('file of $who'.codeUnits), scope: UserId.value(who));
  }

  BackupService build() => BackupService(
        bus: EventBus(),
        engineFor: engine,
        status: status,
        secondStatus: second,
        analytics: const NoopAnalyticsLogger(),
        settings: () async => settings,
        onWifi: () async => true,
        local: local,
        localOwners: localOwners,
        hasCloudCopy: () async => await keyVault.read() != null,
        keySyncs: () async => true,
        currentAccount: () async => signedIn,
        onClaimed: () async => claims++,
      );

  /// The deletion goes on in the background.
  Future<void> delete(String who) async {
    await service.onAccountDeleted(who);
    await service.flush(manual: true);
  }

  setUp(() async {
    debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
    root = await Directory.systemTemp.createTemp('two_root');
    temp = await Directory.systemTemp.createTemp('two_tmp');
    vault = EncryptedFileStore(
      root: root,
      activeUser: () => null,
      keyFor: (u) async => List<int>.generate(32, (i) => (i + u.value.codeUnitAt(0)) & 0xff),
    );
    stores = {BackupTarget.icloud: WatchedBackupStore(), BackupTarget.drive: WatchedBackupStore()};
    local = FakeSecureStorage();
    synced = SyncedKeyStore();
    keyVault = BackupKeyVault(local: local, cloud: synced);
    status = SyncStatusNotifier();
    second = SyncStatusNotifier();
    settings = on;
    owners = {};
    isDatabaseClosed = false;
    claims = 0;
    service = build();
    await comesToTheDevice('ann');
    await service.flush(manual: true);
  });

  tearDown(() async {
    service.dispose();
    debugDefaultTargetPlatformOverride = null;
    await root.delete(recursive: true);
    await temp.delete(recursive: true);
  });

  test('the first run makes the backup the signed-in account’s', () async {
    expect(await BackupOwner(local).read(), 'ann');
  });

  test('a kept copy with backup off becomes the signed-in account’s at launch', () async {
    await local.deleteToken(BackupOwner.storageKey);
    settings = off;
    await service.hydrateStatus();
    expect(await BackupOwner(local).read(), 'ann');
  });

  group('someone else signs in', () {
    late String annsId;
    late Map<String, Uint8List> before;

    setUp(() async {
      annsId = await currentId();
      before = Map.of(icloud().objects);
      await comesToTheDevice('ben');
    });

    test('a run changes nothing in the cloud', () async {
      await service.flush(manual: true);
      expect(icloud().objects, before);
    });

    test('the backup key stays', () async {
      await service.flush(manual: true);
      expect(await currentId(), annsId);
    });

    test('no backup date is shown', () async {
      await service.hydrateStatus();
      expect((status.current.state, status.current.lastSyncedAt), (SyncState.idle, null));
    });

    test('a run that ends after they signed in shows them no date', () async {
      signedIn = 'ann';
      icloud().after((s) => s.op == 'put' && s.path.endsWith('/manifest'), () async => signedIn = 'ben');
      await service.flush(manual: true);
      expect(status.current.lastSyncedAt, isNull);
    });

    test('the password is not theirs to change', () async {
      await expectLater(service.setPassword('invented-1234'), throwsStateError);
    });

    test('nor the recovery key to make', () async => expectLater(service.makeRecoveryKey(), throwsStateError));

    test('nor the recovery key to remove', () async => expectLater(service.revokeRecoveryKey(), throwsStateError));

    test('nor the backup to delete', () async {
      await service.deleteBackup().onError<StateError>((_, __) {});
      expect(icloud().objects, before);
    });

    test('nor to move', () async {
      await service.switchTarget(BackupTarget.drive, deleteOld: true);
      expect([icloud().objects, drive().objects], [before, isEmpty]);
    });

    test('its history is not listed', () async => expect(await service.history(), isEmpty));

    test('it is not checked', () async => expect(await service.checkHealth(), isNull));

    test('it is not paused', () async {
      await service.pauseAutomatic();
      signedIn = 'ann';
      expect(await service.isPaused(), isFalse);
    });

    test('with nobody signed in it goes on', () async {
      signedIn = null;
      await service.flush();
      expect((await manifest(annsId)).generations.first.generation, 2);
    });

    group('and the owner comes back', () {
      setUp(() async {
        await service.flush(manual: true);
        signedIn = 'ann';
        await service.flush(manual: true);
      });

      test('the backup goes on', () async {
        expect((await manifest(annsId)).generations.first.generation, 2);
      });

      test('with none of the other person’s files', () async => expect(await filesOf(annsId), ['ann/ann.pdf']));

      test('with none of the other person’s rows', () async => expect(await rowsOf(annsId), 'ann'));

      test('with its date', () async {
        status.current = const SyncStatus();
        await service.hydrateStatus();
        expect(status.current.lastSyncedAt, isNotNull);
      });
    });

    group('and turns backup on', () {
      late String bensId;

      setUp(() async {
        await service.claim();
        await service.flush(manual: true);
        bensId = await currentId();
      });

      test('it is another backup', () => expect(bensId, isNot(annsId)));

      test('with another key', () => expect(synced.entries[bensId]!.master, isNot(synced.entries[annsId]!.master)));

      test('with their files only', () async => expect(await filesOf(bensId), ['ben/ben.pdf']));

      test('with their rows only', () async => expect(await rowsOf(bensId), 'ben'));

      test('naming them only', () async => expect((await manifest(bensId)).accounts.map((a) => a.id), ['ben']));

      test('the first one stays as it was', () {
        expect({...icloud().objects}..removeWhere((p, _) => p.contains(bensId)), before);
      });

      test('the first one’s synced key stays', () => expect(synced.entries.keys, contains(annsId)));

      test('the app forgets the old choices once', () => expect(claims, 1));

      test('deleting it leaves the first one', () async {
        await service.deleteBackup();
        expect(icloud().objects, before);
      });

      test('deleting their account leaves the first one', () async {
        await delete('ben');
        expect(icloud().objects, before);
      });

      test('deleting the first person’s account deletes theirs only', () async {
        await delete('ann');
        expect(idsIn(icloud()), {bensId});
      });

      test('deleting the first person’s account keeps this backup’s history', () async {
        await delete('ann');
        await service.flush(manual: true);
        expect((await manifest(bensId)).generations.length, greaterThan(1));
      });
    });

    test('the copy in the owner’s second cloud has none of their files', () async {
      signedIn = 'ann';
      settings = const BackupSettings(enabled: true, target: BackupTarget.icloud, second: BackupTarget.drive);
      await service.flush(manual: true);
      final m = ManifestCodec.decode(
        drive().objects[BackupPaths.manifest(annsId)]!,
        await BackupKeys(synced.entries[annsId]!.master).manifestKey(),
      );
      expect((await m).generations.first.files.keys, ['ann/ann.pdf']);
    });

    test('a run cannot tell whose rows are here: nothing is written', () async {
      signedIn = 'ann';
      isDatabaseClosed = true;
      await service.flush(manual: true);
      expect(icloud().objects, before);
    });

    test('deleting the owner’s account deletes the whole backup', () async {
      signedIn = 'ann';
      await delete('ann');
      expect(icloud().objects, isEmpty);
    });

    test('deleting the owner’s account is finished while the other is signed in', () async {
      signedIn = 'ben';
      await delete('ann');
      expect(icloud().objects, isEmpty);
    });

    test('once the owner’s account is gone nothing is written for nobody', () async {
      signedIn = 'ann';
      await delete('ann');
      owners.remove('ann');
      signedIn = null;
      await service.flush(manual: true);
      expect(icloud().objects, isEmpty);
    });

    test('deleting their account leaves the owner’s backup', () async {
      await delete('ben');
      expect(icloud().objects, before);
    });

    test('nor does it with backup off', () async {
      settings = off;
      await delete('ben');
      expect(icloud().objects, before);
    });

    test('a deleted account that turns backup on is not backed up', () async {
      await delete('ben');
      await service.claim();
      await service.flush(manual: true);
      expect(idsIn(icloud()), {annsId});
    });
  });

  group('claiming', () {
    test('one’s own backup changes nothing', () async {
      final id = await currentId();
      await service.claim();
      expect((await currentId(), claims), (id, 0));
    });

    test('starts without the pause of the other one', () async {
      await service.pauseAutomatic();
      await comesToTheDevice('ben');
      await service.claim();
      expect(await service.isPaused(), isFalse);
    });

    test('starts without the last success of the other one', () async {
      await comesToTheDevice('ben');
      await service.claim();
      expect(await local.readToken(BackupService.lastSuccessStorageKey), isNull);
    });
  });

  group('the account gets a new id', () {
    setUp(() async {
      await service.accountMoved(from: 'ann', to: 'ann-online');
      owners = {'ann-online'};
      signedIn = 'ann-online';
    });

    test('the backup goes with it', () async => expect(await BackupOwner(local).read(), 'ann-online'));

    test('so do its copies', () async {
      settings = const BackupSettings(enabled: true, target: BackupTarget.drive);
      await service.flush(manual: true);
      await service.deleteBackup();
      expect((icloud().objects.length, drive().objects.length), (0, 0));
    });

    test('another account’s new id does not', () async {
      await service.accountMoved(from: 'ben', to: 'ben-online');
      expect(await BackupOwner(local).read(), 'ann-online');
    });
  });

  test('a run during which the account gets its new id writes no backup without it', () async {
    final id = await currentId();
    await vault.save('more.pdf', Uint8List.fromList('more'.codeUnits), scope: const UserId.value('ann'));
    icloud().after(
      (s) => s.op == 'put' && s.path.contains('/files/'),
      () async => owners = {'ann-online'},
    );
    await service.flush(manual: true);
    expect((await manifest(id)).generations.first.generation, 1);
  });

  test('a restored backup is the restored account’s', () async {
    await service.onRestored(BackupTarget.icloud, 'restored', account: 'cat');
    expect(await BackupOwner(local).read(), 'cat');
  });

  test('a restored backup of another account comes without the last date', () async {
    await service.onRestored(BackupTarget.icloud, 'restored', account: 'cat');
    expect(await local.readToken(BackupService.lastSuccessStorageKey), isNull);
  });

  test('a copy recorded before accounts were is still deleted', () async {
    settings = const BackupSettings(enabled: true, target: BackupTarget.drive);
    await local.writeToken(
      'balsm.backup.copies',
      jsonEncode([
        {'target': 'icloud', 'id': await currentId()},
      ]),
    );
    await service.deleteBackup();
    expect(icloud().objects, isEmpty);
  });

  group('another device backs up to it now', () {
    late Map<String, Uint8List> theirs;

    setUp(() async {
      final keychain = FakeSecureStorage();
      await BackupKeyVault(local: keychain).write(synced.entries[await currentId()]!);
      await engine(BackupTarget.icloud, install: 'other', keychain: keychain)
          .run(passwordRequired: false, takeOver: true);
      theirs = Map.of(icloud().objects);
    });

    test('deleting the backup here leaves it', () async {
      await service.deleteBackup().onError<BackupLeftToOtherDeviceException>((_, __) {});
      expect(icloud().objects, theirs);
    });

    test('and says so', () async {
      await expectLater(service.deleteBackup(), throwsA(isA<BackupLeftToOtherDeviceException>()));
    });

    test('deleting the account deletes it', () async {
      await delete('ann');
      expect(icloud().objects, isEmpty);
    });

    test('moving to another cloud leaves it', () async {
      await service.switchTarget(BackupTarget.drive, deleteOld: true);
      expect(icloud().objects, theirs);
    });

    test('moving to another cloud does not say it was deleted', () async {
      expect((await service.switchTarget(BackupTarget.drive, deleteOld: true)).oldDeleted, isFalse);
    });
  });
}
