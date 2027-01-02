import 'dart:io';
import 'dart:typed_data';

import 'package:core/core.dart';
import 'package:flutter_test/flutter_test.dart';

import 'fakes/synced_key_store.dart';
import 'fakes/watched_backup_store.dart';

/// Core host tests have no SQLCipher: a snapshot is a small file that says
/// which device made it.
class _Snapshotter implements DbSnapshotter {
  _Snapshotter(this.dir, this.device);

  final Directory dir;
  final String device;
  int exports = 0;
  Set<String> excluded = const {};

  @override
  Future<File> export(Uint8List snapshotKey, {Set<String> excludeOwners = const {}}) async {
    exports++;
    excluded = excludeOwners;
    return File('${dir.path}/$device.db').writeAsString('$device $exports');
  }

  @override
  Future<bool> canOpen(Uint8List snapshotBytes, Uint8List snapshotKey) async => true;

  @override
  Future<int> sourceBytes() async => 100;

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _Accounts implements BackupAccountsReader {
  List<ManifestAccount> list = const [
    ManifestAccount(id: 'u1', type: 'server', displayName: 'One'),
    ManifestAccount(id: 'u2', type: 'device_only', displayName: 'Two'),
  ];

  @override
  Future<List<ManifestAccount>> accounts() async => list;
}

/// Whose data a run writes, and whose copy a device may touch.
void main() {
  late Directory root;
  late Directory temp;
  late EncryptedFileStore vault;
  late WatchedBackupStore store;
  late FakeSecureStorage local;
  late SyncedKeyStore synced;
  late BackupKeyVault keyVault;
  late _Snapshotter db;
  late BackupEngine engine;

  const u1 = UserId.value('u1');
  const u2 = UserId.value('u2');
  Uint8List bytesOf(String s) => Uint8List.fromList(s.codeUnits);

  BackupEngine device(String name, {required FakeSecureStorage keychain, required _Snapshotter snapshots}) =>
      BackupEngine(
        store: store,
        keyVault: BackupKeyVault(local: keychain, cloud: synced),
        db: snapshots,
        vault: vault,
        accounts: _Accounts(),
        device: DeviceIdentity(installId: name, model: name, platform: 'ios', appVersion: '1.0.0'),
        local: keychain,
        freeBytes: () async => 1 << 30,
        schemaVersion: 1,
        lockFile: File('${temp.path}/$name.lock'),
      );

  Future<String> backupId() async => (await keyVault.read())!.backupId;
  Future<BackupManifest> manifest(String id) async => ManifestCodec.decode(
        store.objects[BackupPaths.manifest(id)]!,
        await BackupKeys(synced.entries[id]!.master).manifestKey(),
      );
  Future<Set<String>> needed(String id) async {
    final m = await manifest(id);
    return {
      ...m.generations.map((g) => BackupPaths.db(id, g.generation)),
      ...m.generations.expand((g) => g.files.values).map((f) => BackupPaths.file(id, f.objectName)),
    };
  }

  /// The other device restored this backup and backs up to it from now on.
  Future<void> otherDeviceTakesOver() async {
    final id = await backupId();
    final keychain = FakeSecureStorage();
    await BackupKeyVault(local: keychain).write(synced.entries[id]!);
    await device('other', keychain: keychain, snapshots: _Snapshotter(temp, 'other'))
        .run(passwordRequired: false, takeOver: true);
  }

  Future<BackupRunResult> runFor(String account, Set<String> others) =>
      engine.run(passwordRequired: false, account: account, otherAccounts: () async => others);

  setUp(() async {
    root = await Directory.systemTemp.createTemp('account_root');
    temp = await Directory.systemTemp.createTemp('account_tmp');
    vault = EncryptedFileStore(
      root: root,
      activeUser: () => u1,
      keyFor: (u) async => List<int>.generate(32, (i) => (i + u.value.length) & 0xff),
    );
    store = WatchedBackupStore();
    local = FakeSecureStorage();
    synced = SyncedKeyStore();
    keyVault = BackupKeyVault(local: local, cloud: synced);
    db = _Snapshotter(temp, 'this');
    engine = device('this', keychain: local, snapshots: db);
    await vault.save('a.pdf', bytesOf('alpha'), scope: u1);
    await vault.save('c.pdf', bytesOf('charlie'), scope: u2);
  });

  tearDown(() async {
    await root.delete(recursive: true);
    await temp.delete(recursive: true);
  });

  group('a backup of one account', () {
    test("has none of another account's files", () async {
      await runFor('u1', {'u2'});
      expect((await manifest(await backupId())).generations.first.files.keys, ['u1/a.pdf']);
    });

    test("has none of another account's rows", () async {
      await runFor('u1', {'u2'});
      expect(db.excluded, {'u2'});
    });

    test('names no other account', () async {
      await runFor('u1', {'u2'});
      expect((await manifest(await backupId())).accounts.map((a) => a.id), ['u1']);
    });

    test('names no other account that has no data yet', () async {
      await runFor('u1', {});
      expect((await manifest(await backupId())).accounts.map((a) => a.id), ['u1']);
    });

    test('keeps its history', () async {
      await runFor('u1', {'u2'});
      await runFor('u1', {'u2'});
      expect((await manifest(await backupId())).generations.map((g) => g.generation), [2, 1]);
    });

    test('leaves out an account that came while the files went up', () async {
      final others = <String>{};
      store.after((s) => s.op == 'put' && s.path.contains('/files/'), () async => others.add('u2'));
      await engine.run(passwordRequired: false, account: 'u1', otherAccounts: () async => others);
      expect(db.excluded, {'u2'});
    });
  });

  group('a backup that another device writes now', () {
    late Map<String, Uint8List> theirs;

    setUp(() async {
      await engine.run(passwordRequired: false);
      await otherDeviceTakesOver();
      theirs = Map.of(store.objects);
    });

    test('is not deleted with the backup of this device', () async {
      await engine.deleteAll();
      expect(store.objects, theirs);
    });

    test('keeps its synced key', () async {
      final id = await backupId();
      await engine.deleteAll();
      expect(synced.entries.keys, [id]);
    });

    test("and this device's own key goes", () async {
      await engine.deleteAll();
      expect(await keyVault.read(), isNull);
    });

    test('is not deleted from one store', () async {
      await engine.deleteStoredBackup();
      expect(store.objects, theirs);
    });

    test('and that is said', () async => expect(await engine.deleteStoredBackup(), isFalse));

    test('is deleted from one store when that was agreed', () async {
      await engine.deleteStoredBackup(evenIfTakenOver: true);
      expect(store.objects, isEmpty);
    });

    test('is deleted when the account itself is', () async {
      await engine.deleteAll(evenIfTakenOver: true);
      expect((store.objects.length, synced.entries.length), (0, 0));
    });

    test('is deleted once this device has restored it', () async {
      await local.writeToken(BackupEngine.pendingTakeoverStorageKey, await backupId());
      await engine.deleteAll();
      expect(store.objects, isEmpty);
    });
  });

  group('another device takes the backup over during a run', () {
    setUp(() async {
      await engine.run(passwordRequired: false);
      await vault.save('b.pdf', bytesOf('bravo'), scope: u1);
    });

    Future<BackupRunResult> runWithTakeoverAfter(bool Function(StoreStep step) when) {
      store.after(when, otherDeviceTakesOver);
      return engine.run(passwordRequired: false);
    }

    bool fileSent(StoreStep s) => s.op == 'put' && s.path.contains('/files/');
    bool snapshotSent(StoreStep s) => s.op == 'put' && s.path.contains('/db/');
    bool manifestSent(StoreStep s) => s.op == 'put' && s.path.endsWith('/manifest');

    void stopsWhenTakenOver(String at, bool Function(StoreStep step) when) {
      test('$at: the run stops', () async {
        expect(await runWithTakeoverAfter(when), isA<BackupOwnedElsewhere>());
      });

      test('$at: the manifest stays the other device’s', () async {
        await runWithTakeoverAfter(when);
        expect((await manifest(await backupId())).header.deviceInstallId, 'other');
      });

      test('$at: its snapshot stays its own', () async {
        await runWithTakeoverAfter(when);
        final id = await backupId();
        final latest = (await manifest(id)).generations.first.generation;
        expect(String.fromCharCodes(store.objects[BackupPaths.db(id, latest)]!), 'other 1');
      });
    }

    stopsWhenTakenOver('while files go up', fileSent);
    stopsWhenTakenOver('after the snapshot', snapshotSent);

    test('after the manifest: nothing the other device needs is cleaned up', () async {
      await runWithTakeoverAfter(manifestSent);
      expect((await needed(await backupId())).difference(store.objects.keys.toSet()), isEmpty);
    });

    test('after the manifest: the clean-up is not said to be done', () async {
      expect((await runWithTakeoverAfter(manifestSent) as BackupCompleted).collected, isFalse);
    });
  });

  group('another device takes the backup over while a key is changed', () {
    late int reads;

    setUp(() async {
      await engine.run(passwordRequired: false);
      reads = 0;
    });

    void takeOverAfterRead(int n) => store.after(
          (s) => s.op == 'get' && s.path.endsWith('/manifest') && ++reads == n,
          otherDeviceTakesOver,
        );

    test('a new password is refused', () async {
      takeOverAfterRead(1);
      await expectLater(engine.setPassword('invented-1234'), throwsStateError);
    });

    test('a refused password leaves the other manifest', () async {
      takeOverAfterRead(1);
      await engine.setPassword('invented-1234').onError<StateError>((_, __) {});
      expect((await manifest(await backupId())).header.deviceInstallId, 'other');
    });

    test('a removed recovery key leaves the other manifest', () async {
      takeOverAfterRead(2);
      await engine.revokeRecoveryKey();
      expect((await manifest(await backupId())).header.deviceInstallId, 'other');
    });
  });

  group('the snapshot a generation wrote', () {
    test('is the one the weekly check opens', () async {
      await engine.run(passwordRequired: false);
      expect(await engine.verify(), BackupHealth.restorable);
    });

    test('another one in its place is a problem', () async {
      await engine.run(passwordRequired: false);
      await engine.run(passwordRequired: false);
      final id = await backupId();
      store.objects[BackupPaths.db(id, 2)] = store.objects[BackupPaths.db(id, 1)]!;
      expect(await engine.verify(), BackupHealth.problem);
    });
  });
}
