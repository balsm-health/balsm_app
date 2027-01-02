import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:core/core.dart';
import 'package:flutter_test/flutter_test.dart';

import 'fakes/in_memory_backup_store.dart';
import 'fakes/synced_key_store.dart';

class _MemKeychain extends SecureStorageWrapper {
  final Map<String, String> data = {};
  @override
  Future<String?> readToken(String key) async => data[key];
  @override
  Future<void> writeToken(String key, String value) async => data[key] = value;
  @override
  Future<void> deleteToken(String key) async => data.remove(key);
}

/// Core host tests have no SQLCipher: export writes a small temp file.
class _FakeSnapshotter implements DbSnapshotter {
  _FakeSnapshotter(this.dir);

  final Directory dir;
  int bytes = 100;
  int exports = 0;
  Set<String> excluded = const {};

  @override
  Future<File> export(Uint8List snapshotKey, {Set<String> excludeOwners = const {}}) async {
    exports++;
    excluded = excludeOwners;
    final f = File('${dir.path}/snap.db');
    await f.writeAsBytes(List<int>.generate(64, (i) => (i + exports) & 0xff));
    return f;
  }

  @override
  Future<int> sourceBytes() async => bytes;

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

void main() {
  late Directory root;
  late Directory temp;
  late EncryptedFileStore vault;
  late InMemoryBackupStore store;
  late _MemKeychain local;
  late BackupKeyVault keyVault;
  late _FakeSnapshotter db;
  late _Accounts accounts;
  late int free;
  late List<(int, int)> progress;

  Future<List<int>> keyFor(UserId u) async => List<int>.generate(32, (i) => (i + u.value.length) & 0xff);
  Uint8List bytesOf(String s) => Uint8List.fromList(s.codeUnits);
  const u1 = UserId.value('u1');
  const u2 = UserId.value('u2');

  BackupEngine engine({
    String installId = 'install-a',
    DateTime? at,
    _MemKeychain? localStore,
    BackupKeyVault? kv,
    BackupStore? backupStore,
    Duration lockWait = const Duration(minutes: 2),
  }) =>
      BackupEngine(
        store: backupStore ?? store,
        lockWait: lockWait,
        keyVault: kv ?? keyVault,
        db: db,
        vault: vault,
        accounts: accounts,
        device: DeviceIdentity(installId: installId, model: 'Pixel 9', platform: 'android', appVersion: '1.2.3'),
        local: localStore ?? local,
        freeBytes: () async => free,
        schemaVersion: 7,
        lockFile: File('${temp.path}/run.lock'),
        onProgress: (d, t) => progress.add((d, t)),
        now: at == null ? null : () => at,
      );

  Future<String> backupId() async => (await keyVault.read())!.backupId;
  Future<BackupKeys> keys() async => BackupKeys((await keyVault.read())!.master);
  Future<BackupManifest> manifest() async =>
      ManifestCodec.decode(store.objects[BackupPaths.manifest(await backupId())]!, await (await keys()).manifestKey());
  Set<String> under(String prefix) => store.objects.keys.where((k) => k.startsWith(prefix)).toSet();

  /// Every object the current manifest references exists in the store.
  Future<void> expectReferencedObjectsExist() async {
    final id = await backupId();
    final m = await manifest();
    final needed = {
      ...m.generations.map((g) => BackupPaths.db(id, g.generation)),
      ...m.generations.expand((g) => g.files.values).map((f) => BackupPaths.file(id, f.objectName)),
    };
    expect(needed.where((p) => !store.objects.containsKey(p)), isEmpty);
  }

  WrappedKey localWrapped(_MemKeychain k) {
    final json = jsonDecode(k.data['balsm.backup.wrapped_key']!) as Map<String, dynamic>;
    return WrappedKey.fromJson(json['wrappedKey'] as Map<String, dynamic>);
  }

  setUp(() async {
    root = await Directory.systemTemp.createTemp('backup_engine_root');
    temp = await Directory.systemTemp.createTemp('backup_engine_tmp');
    vault = EncryptedFileStore(root: root, activeUser: () => u1, keyFor: keyFor);
    store = InMemoryBackupStore();
    local = _MemKeychain();
    keyVault = BackupKeyVault(local: local);
    db = _FakeSnapshotter(temp);
    accounts = _Accounts();
    free = 1 << 30;
    progress = [];
    await vault.save('a.pdf', bytesOf('alpha'), scope: u1);
    await vault.save('b.pdf', bytesOf('bravo'), scope: u1);
    await vault.save('c.pdf', bytesOf('charlie'), scope: u2);
  });

  tearDown(() async {
    await root.delete(recursive: true);
    await temp.delete(recursive: true);
  });

  test('storedBytes is null before a backup, then the newest generation: db plus its files', () async {
    final e = engine();
    expect(await e.storedBytes(), isNull);
    await e.run(passwordRequired: false);
    final g = (await manifest()).generations.first;
    expect(await e.storedBytes(), g.dbBytes + 'alpha'.length + 'bravo'.length + 'charlie'.length);
  });

  test('storedBytes is null, never thrown, when the manifest cannot be read', () async {
    final e = engine();
    await e.run(passwordRequired: false);
    store.objects[BackupPaths.manifest(await backupId())] = Uint8List.fromList([1, 2, 3]);
    expect(await e.storedBytes(), isNull);
  });

  test('first run uploads files, one db, then a manifest that decodes with the BMK', () async {
    final at = DateTime.utc(2026, 12, 6, 10);
    final result = await engine(at: at).run(passwordRequired: false);

    expect(result, isA<BackupCompleted>());
    final done = result as BackupCompleted;
    expect(done.at, at);
    expect(done.filesUploaded, 3);
    final id = await backupId();
    expect(under('backup/$id/files/'), hasLength(3));
    expect(under('backup/$id/db/'), {BackupPaths.db(id, 1)});
    final m = await manifest();
    expect(m.header.deviceInstallId, 'install-a');
    expect(m.header.deviceModel, 'Pixel 9');
    expect(m.header.createdAt, at);
    expect(m.generations, hasLength(1));
    expect(m.generations.first.generation, 1);
    expect(m.generations.first.schemaVersion, 7);
    expect(m.generations.first.files.keys, unorderedEquals(['u1/a.pdf', 'u1/b.pdf', 'u2/c.pdf']));
    expect(m.accounts.map((a) => a.id), ['u1', 'u2']);
    expect(done.totalBytes, m.generations.first.dbBytes + 'alpha'.length + 'bravo'.length + 'charlie'.length);
    expect(m.header.sizeBytes, done.totalBytes, reason: 'the restore list shows it before the key is known');
    expect(id, matches(RegExp(r'^[0-9a-f]{8}-[0-9a-f]{4}-4[0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$')));
    expect(temp.listSync(), isEmpty, reason: 'snapshot temp file removed');
  });

  test('unchanged second run uploads no files and keeps 2 generations; third drops gen 1', () async {
    final e = engine();
    await e.run(passwordRequired: false);
    final second = await e.run(passwordRequired: false) as BackupCompleted;
    final id = await backupId();

    expect(second.filesUploaded, 0);
    expect((await manifest()).generations.map((g) => g.generation), [2, 1]);
    expect(under('backup/$id/db/'), {BackupPaths.db(id, 1), BackupPaths.db(id, 2)});
    await expectReferencedObjectsExist();

    await e.run(passwordRequired: false);
    expect((await manifest()).generations.map((g) => g.generation), [3, 2]);
    expect(under('backup/$id/db/'), {BackupPaths.db(id, 2), BackupPaths.db(id, 3)});
    expect(under('backup/$id/files/'), hasLength(3));
    await expectReferencedObjectsExist();
  });

  test('killed mid-backup: throws, manifest untouched, old manifest refs all exist', () async {
    final e = engine();
    await e.run(passwordRequired: false);
    final id = await backupId();
    final before = Uint8List.fromList(store.objects[BackupPaths.manifest(id)]!);
    await vault.save('d.pdf', bytesOf('delta'), scope: u1);

    store.failNextPutAt('backup/$id/db/', StateError('killed'));
    await expectLater(e.run(passwordRequired: false), throwsStateError);

    expect(store.objects[BackupPaths.manifest(id)], before);
    final old = await manifest();
    final existing = store.objects.keys.toSet();
    expect(old.generations.map((g) => BackupPaths.db(id, g.generation)).every(existing.contains), isTrue);
    expect(
      old.generations
          .expand((g) => g.files.values)
          .map((f) => BackupPaths.file(id, f.objectName))
          .every(existing.contains),
      isTrue,
    );
    expect(temp.listSync(), isEmpty);
  });

  test('quota on put rethrows and leaves the manifest unchanged', () async {
    final e = engine();
    await e.run(passwordRequired: false);
    final id = await backupId();
    final before = Uint8List.fromList(store.objects[BackupPaths.manifest(id)]!);
    await vault.save('d.pdf', bytesOf('delta'), scope: u1);

    store.failNextPutAt('backup/$id/files/', const BackupStoreQuotaException());
    await expectLater(e.run(passwordRequired: false), throwsA(isA<BackupStoreQuotaException>()));
    expect(store.objects[BackupPaths.manifest(id)], before);
  });

  test('another install owns the backup unless taking over', () async {
    final at = DateTime.utc(2026, 12, 2);
    await engine(installId: 'install-b', at: at).run(passwordRequired: false);
    final id = await backupId();
    final before = Uint8List.fromList(store.objects[BackupPaths.manifest(id)]!);

    final owned = await engine().run(passwordRequired: false);
    expect(owned, isA<BackupOwnedElsewhere>());
    expect((owned as BackupOwnedElsewhere).deviceModel, 'Pixel 9');
    expect(owned.lastAt, at);
    expect(store.objects[BackupPaths.manifest(id)], before);

    expect(await engine().run(passwordRequired: false, takeOver: true), isA<BackupCompleted>());
    expect(ManifestCodec.readHeader(store.objects[BackupPaths.manifest(id)]!).deviceInstallId, 'install-a');
  });

  test('pending_takeover for this backup lets the run proceed and is then cleared', () async {
    await engine(installId: 'install-b').run(passwordRequired: false);
    local.data['balsm.backup.pending_takeover'] = await backupId();

    expect(await engine().run(passwordRequired: false), isA<BackupCompleted>());
    expect(local.data.containsKey('balsm.backup.pending_takeover'), isFalse);
    expect((await manifest()).header.deviceInstallId, 'install-a');
  });

  test('purge keeps one generation, drops the account and its files', () async {
    final e = engine();
    await e.run(passwordRequired: false);
    await e.run(passwordRequired: false);
    final id = await backupId();
    final u2Objects =
        (await manifest()).generations.first.files.values.where((f) => f.owner == 'u2').map((f) => f.objectName);

    await vault.deleteOwnerFiles(owner: 'u2');
    accounts.list = accounts.list.where((a) => a.id != 'u2').toList();
    await e.run(passwordRequired: false, purgeAccounts: {'u2'});

    final m = await manifest();
    expect(m.generations, hasLength(1));
    expect(m.accounts.map((a) => a.id), ['u1']);
    expect(m.generations.first.files.keys, unorderedEquals(['u1/a.pdf', 'u1/b.pdf']));
    expect(u2Objects.map((o) => BackupPaths.file(id, o)).any(store.objects.containsKey), isFalse);
    expect(under('backup/$id/db/'), {BackupPaths.db(id, 3)});
    await expectReferencedObjectsExist();
  });

  test("every run tags the header with the included accounts' owner hashes", () async {
    await engine().run(passwordRequired: false);
    expect((await manifest()).header.ownerTags, [await backupOwnerTag('u1'), await backupOwnerTag('u2')]);
  });

  test('purge excludes the account even when the reader still lists it', () async {
    await engine().run(passwordRequired: false, purgeAccounts: {'u2'});
    final m = await manifest();
    expect(m.accounts.map((a) => a.id), ['u1']);
    expect(m.header.ownerTags, [await backupOwnerTag('u1')], reason: 'a pending-deletion owner is never tagged');
    expect(m.generations.first.files.keys, isNot(contains('u2/c.pdf')));
  });

  group('deleteCopy', () {
    test('a completed run names its backup', () async {
      final r = await engine().run(passwordRequired: false) as BackupCompleted;
      expect(r.backupId, await backupId());
      expect(await engine().backupId(), r.backupId);
    });

    test("deletes only that backup's objects, and its synced key when asked", () async {
      final synced = SyncedKeyStore();
      final kv = BackupKeyVault(local: local, cloud: synced);
      final e = engine(kv: kv);
      await e.run(passwordRequired: false);
      final old = (await kv.read())!;
      await e.startSeparateBackup();
      await e.run(passwordRequired: false);
      final current = (await kv.read())!;

      await e.deleteCopy(old.backupId, forgetKey: true);

      expect(store.objects.keys.where((k) => k.startsWith(BackupPaths.root(old.backupId))), isEmpty);
      expect(store.objects.containsKey(BackupPaths.manifest(current.backupId)), isTrue);
      expect(synced.entries.keys, [current.backupId]);
      expect((await kv.read())!.backupId, current.backupId);
    });

    test('keeps the key when asked to (the same backup carries on elsewhere)', () async {
      final synced = SyncedKeyStore();
      final kv = BackupKeyVault(local: local, cloud: synced);
      final e = engine(kv: kv);
      await e.run(passwordRequired: false);
      final id = (await kv.read())!.backupId;

      await e.deleteCopy(id, forgetKey: false);

      expect(store.objects.keys.where((k) => k.startsWith(BackupPaths.root(id))), isEmpty);
      expect((await kv.read())!.backupId, id);
      expect(synced.entries.keys, [id]);
    });

    test('a copy another phone has since taken over is left alone', () async {
      await engine().run(passwordRequired: false);
      final id = await backupId();
      final other = _MemKeychain()..data[BackupEngine.pendingTakeoverStorageKey] = id;
      final otherVault = BackupKeyVault(local: other);
      await otherVault.write((await keyVault.read())!);
      await engine(installId: 'install-b', localStore: other, kv: otherVault).run(passwordRequired: false);

      await engine().deleteCopy(id, forgetKey: true);

      expect(store.objects.containsKey(BackupPaths.manifest(id)), isTrue);
    });
  });

  test('no account readable (e.g. mid-restore) keeps the previous manifest accounts, minus purged ones', () async {
    final e = engine();
    await e.run(passwordRequired: false);
    accounts.list = const [];

    await e.run(passwordRequired: false);
    expect((await manifest()).accounts.map((a) => a.id), ['u1', 'u2']);

    await e.run(passwordRequired: false, purgeAccounts: {'u2'});
    expect((await manifest()).accounts.map((a) => a.id), ['u1']);
  });

  test("each operation releases the store's connection when it ends", () async {
    final e = engine();
    await e.run(passwordRequired: false);
    expect(store.closes, 1);
    await e.setPassword('pw12345678');
    expect(store.closes, 2);
    await e.storedBytes();
    expect(store.closes, 3);
    await e.deleteAll();
    expect(store.closes, 4);
  });

  test("purge leaves the account's rows out of the database snapshot", () async {
    await engine().run(passwordRequired: false);
    expect(db.excluded, isEmpty);
    await engine().run(passwordRequired: false, purgeAccounts: {'u2'});
    expect(db.excluded, {'u2'});
  });

  test('legacy balsm-backup objects are deleted after success', () async {
    store.objects['balsm-backup-u1.aes'] = bytesOf('old');
    await engine().run(passwordRequired: false);
    expect(store.objects.containsKey('balsm-backup-u1.aes'), isFalse);
  });

  test('setPassword before first run is carried into the header and unwraps to the BMK', () async {
    final e = engine();
    await e.setPassword('pw12345678');
    expect(local.data['balsm.backup.wrapped_key'], isNotNull);
    expect(store.objects, isEmpty);

    await e.run(passwordRequired: true);
    final id = await backupId();
    final wk = ManifestCodec.readHeader(store.objects[BackupPaths.manifest(id)]!).wrappedKey!;
    expect(await unwrapMaster(wk, 'pw12345678'), (await keyVault.read())!.master);
  });

  test('setPassword after a backup rewrites only the manifest; null removes it', () async {
    final e = engine();
    await e.run(passwordRequired: false);
    final id = await backupId();
    final others = Map.of(store.objects)..remove(BackupPaths.manifest(id));

    await e.setPassword('pw12345678');
    final wk = ManifestCodec.readHeader(store.objects[BackupPaths.manifest(id)]!).wrappedKey!;
    expect(await unwrapMaster(wk, 'pw12345678'), (await keyVault.read())!.master);
    expect((await manifest()).generations, hasLength(1), reason: 're-encoded manifest decodes');
    expect((await manifest()).header.sizeBytes, isNotNull, reason: 'the size is kept');
    expect(
      (await manifest()).header.ownerTags,
      [await backupOwnerTag('u1'), await backupOwnerTag('u2')],
      reason: 'the owner tags are kept (and added to a header that had none)',
    );
    expect(Map.of(store.objects)..remove(BackupPaths.manifest(id)), others);

    await e.setPassword(null);
    expect(ManifestCodec.readHeader(store.objects[BackupPaths.manifest(id)]!).wrappedKey, isNull);
    expect(local.data.containsKey('balsm.backup.wrapped_key'), isFalse);
    expect((await manifest()).generations, hasLength(1));
  });

  group('removePassword checks the current one first', () {
    test('a wrong password changes nothing', () async {
      final e = engine();
      await e.run(passwordRequired: false);
      await e.setPassword('pw12345678');
      final id = await backupId();
      final before = Map.of(store.objects);

      await expectLater(e.removePassword('not-the-password'), throwsA(isA<BackupDecryptException>()));
      expect(store.objects, before);
      expect(local.data['balsm.backup.wrapped_key'], isNotNull);
      expect(ManifestCodec.readHeader(store.objects[BackupPaths.manifest(id)]!).wrappedKey, isNotNull);
    });

    test('the right password removes it from the phone and the manifest', () async {
      final e = engine();
      await e.run(passwordRequired: false);
      await e.setPassword('pw12345678');
      final id = await backupId();

      await e.removePassword('pw12345678');
      expect(local.data.containsKey('balsm.backup.wrapped_key'), isFalse);
      expect(ManifestCodec.readHeader(store.objects[BackupPaths.manifest(id)]!).wrappedKey, isNull);
      expect((await manifest()).generations, hasLength(1));
    });

    test('with no password set there is nothing to remove', () async {
      final e = engine();
      await e.run(passwordRequired: false);
      await e.removePassword('anything-at-all');
      expect(local.data.containsKey('balsm.backup.wrapped_key'), isFalse);
    });
  });

  group('checkPassword', () {
    late BackupEngine e;
    setUp(() async {
      e = engine();
      await e.run(passwordRequired: false);
      await e.setPassword('pw12345678');
    });

    test('is true for the password', () async => expect(await e.checkPassword('pw12345678'), isTrue));

    test('is false for another one', () async => expect(await e.checkPassword('not-the-password'), isFalse));

    test('is true when the backup has none', () async {
      await e.removePassword('pw12345678');
      expect(await e.checkPassword('anything-at-all'), isTrue);
    });
  });

  test('setPassword that was not written changes nothing, now or later', () async {
    final e = engine();
    await e.setPassword('old-password1');
    await e.run(passwordRequired: true);
    final id = await backupId();

    store.failNextPutAt(BackupPaths.manifest(id), const BackupUnavailableException('offline'));
    await expectLater(e.setPassword('new-password1'), throwsA(isA<BackupUnavailableException>()));

    await e.run(passwordRequired: true);
    final wk = ManifestCodec.readHeader(store.objects[BackupPaths.manifest(id)]!).wrappedKey!;
    expect(await unwrapMaster(wk, 'old-password1'), (await keyVault.read())!.master);
  });

  test('a run in the second cloud leaves the takeover to the main one', () async {
    await local.writeToken(BackupEngine.pendingTakeoverStorageKey, 'b1');
    await engine().run(passwordRequired: false, isSecond: true);
    expect(await local.readToken(BackupEngine.pendingTakeoverStorageKey), 'b1');
  });

  test('a run of the main copy notes its recovery key, for a second copy without one', () async {
    final e = engine();
    await e.run(passwordRequired: false);
    await e.setRecoveryKey();
    await e.markRecoveryKeySaved();
    await local.deleteToken(BackupEngine.recoveryKeyStorageKey);
    await e.run(passwordRequired: false);
    store.objects.clear();
    await e.run(passwordRequired: false, isSecond: true);
    final id = await backupId();
    expect(ManifestCodec.readHeader(store.objects[BackupPaths.manifest(id)]!).recoveryKey, isNotNull);
  });

  test('a removed password is not carried on from the copy it changed after', () async {
    final e = engine();
    await e.setPassword('pw12345678');
    await e.run(passwordRequired: true);
    await local.deleteToken(BackupEngine.wrappedKeyStorageKey);
    await e.run(passwordRequired: false, isSecond: true, keysChanged: true);
    final id = await backupId();
    expect(ManifestCodec.readHeader(store.objects[BackupPaths.manifest(id)]!).wrappedKey, isNull);
  });

  test('older copies stay before a restore although an account is being erased', () async {
    final e = engine();
    await e.run(passwordRequired: false);
    await e.run(passwordRequired: false, purgeAccounts: {'gone'}, beforeRestore: true);
    expect((await e.history()).length, 2);
  });

  test('and the erasure is not said to be done then', () async {
    final e = engine();
    await e.run(passwordRequired: false);
    final r = await e.run(passwordRequired: false, purgeAccounts: {'gone'}, beforeRestore: true);
    expect((r as BackupCompleted).collected, isFalse);
  });

  test('setPassword(null) then run writes no wrapped key', () async {
    final e = engine();
    await e.setPassword('pw12345678');
    await e.run(passwordRequired: true);
    await e.setPassword(null);
    await e.run(passwordRequired: false);
    final id = await backupId();
    expect(ManifestCodec.readHeader(store.objects[BackupPaths.manifest(id)]!).wrappedKey, isNull);
  });

  test("takeover adopts the owner's current key instead of a stale local one", () async {
    // B owned the backup with P1, then A took over and changed it to P2.
    final localB = _MemKeychain();
    final kvB = BackupKeyVault(local: localB);
    final b = engine(installId: 'install-b', localStore: localB, kv: kvB);
    await b.setPassword('password-p1');
    await b.run(passwordRequired: true);
    await keyVault.write((await kvB.read())!);
    final a = engine();
    await a.run(passwordRequired: true, takeOver: true);
    await a.setPassword('password-p2');

    expect(await b.run(passwordRequired: true, takeOver: true), isA<BackupCompleted>());
    final id = await backupId();
    final master = (await keyVault.read())!.master;
    final wk = ManifestCodec.readHeader(store.objects[BackupPaths.manifest(id)]!).wrappedKey!;
    expect(await unwrapMaster(wk, 'password-p2'), master);
    expect(await unwrapMaster(localWrapped(localB), 'password-p2'), master, reason: 'adopted locally');
  });

  test('a local key bound to another backup is ignored and deleted', () async {
    final e = engine();
    await e.setPassword('pw12345678');
    await keyVault.write(VaultedKey('other-backup', BackupKeys.generate().master));

    expect(await e.run(passwordRequired: true), isA<BackupNeedsPassword>());
    expect(local.data.containsKey('balsm.backup.wrapped_key'), isFalse);
    await e.run(passwordRequired: false);
    expect(ManifestCodec.readHeader(store.objects[BackupPaths.manifest('other-backup')]!).wrappedKey, isNull);
  });

  test('setPassword on a backup owned by another install throws and changes nothing', () async {
    await engine(installId: 'install-b').run(passwordRequired: false);
    final id = await backupId();
    final before = Uint8List.fromList(store.objects[BackupPaths.manifest(id)]!);

    await expectLater(engine().setPassword('pw12345678'), throwsStateError);
    expect(store.objects[BackupPaths.manifest(id)], before);
    expect(local.data.containsKey('balsm.backup.wrapped_key'), isFalse);
  });

  test('password required with no wrapped key anywhere → BackupNeedsPassword, nothing uploaded', () async {
    expect(await engine().run(passwordRequired: true), isA<BackupNeedsPassword>());
    expect(store.objects, isEmpty);
  });

  test('free space below DB size → BackupInsufficientSpace, nothing uploaded', () async {
    db.bytes = 5000;
    free = 4999;
    final result = await engine().run(passwordRequired: false);
    expect(result, isA<BackupInsufficientSpace>());
    expect((result as BackupInsufficientSpace).neededBytes, 5000);
    expect(store.objects, isEmpty);
    expect(db.exports, 0);
  });

  test('onProgress reports each of 3 files', () async {
    await engine().run(passwordRequired: false);
    expect(progress, [(1, 3), (2, 3), (3, 3)]);
  });

  test('a second run while one is in flight throws', () async {
    final e = engine();
    final first = e.run(passwordRequired: false);
    await expectLater(e.run(passwordRequired: false), throwsStateError);
    expect(await first, isA<BackupCompleted>());
  });

  test('GC failure after the manifest write does not fail the run', () async {
    final failing = _FailingDeleteStore();
    store = failing;
    final e = engine();
    await e.run(passwordRequired: false);
    await e.run(passwordRequired: false);
    expect((await e.run(passwordRequired: false) as BackupCompleted).collected, isTrue);
    failing.failDeletes = true;
    final r = await e.run(passwordRequired: false);
    expect(r, isA<BackupCompleted>());
    expect((r as BackupCompleted).collected, isFalse, reason: 'a purge is not confirmed yet');
    expect((await manifest()).generations.map((g) => g.generation), [4, 3]);
  });

  // CloudKit's query index lags about a second behind a write (measured on a
  // real account), so a prefix delete right after a run misses its objects.
  test('deleteAll right after a run also removes objects the store does not list yet', () async {
    final e = engine();
    await e.run(passwordRequired: false);
    store.unlisted.addAll(store.objects.keys);

    await e.deleteAll();

    expect(store.objects, isEmpty);
  });

  test('deleteCopy right after a run also removes objects the store does not list yet', () async {
    final e = engine();
    await e.run(passwordRequired: false);
    final id = (await e.backupId())!;
    store.unlisted.addAll(store.objects.keys);

    await e.deleteCopy(id, forgetKey: true);

    expect(store.objects, isEmpty);
  });

  test('deleteAll removes the backup, legacy objects and local key material', () async {
    final e = engine();
    await e.setPassword('pw12345678');
    await e.run(passwordRequired: true);
    store.objects['balsm-backup-u1.aes'] = bytesOf('old');
    store.objects['backup/other/manifest'] = bytesOf('someone else');

    await e.deleteAll();
    expect(store.objects.keys, ['backup/other/manifest']);
    expect(await keyVault.read(), isNull);
    expect(local.data.containsKey('balsm.backup.wrapped_key'), isFalse);
  });

  test('deleteStoredBackup removes the stored backup but keeps local key material', () async {
    final e = engine();
    await e.setPassword('pw12345678');
    await e.run(passwordRequired: true);
    final kept = await keyVault.read();
    store.objects['balsm-backup-u1.aes'] = bytesOf('old');
    store.objects['backup/other/manifest'] = bytesOf('someone else');

    await e.deleteStoredBackup();
    expect(store.objects.keys, ['backup/other/manifest']);
    expect((await keyVault.read())!.backupId, kept!.backupId);
    expect(local.data.containsKey('balsm.backup.wrapped_key'), isTrue);
  });

  test('startSeparateBackup switches to a new key and id, leaving the old backup', () async {
    final e = engine(installId: 'install-b');
    await e.setPassword('pw12345678');
    await e.run(passwordRequired: true);
    final oldId = await backupId();
    final oldMaster = (await keyVault.read())!.master;

    final mine = engine();
    expect(await mine.run(passwordRequired: false), isA<BackupOwnedElsewhere>());
    await mine.startSeparateBackup();
    final newId = await backupId();
    expect(newId, isNot(oldId));
    expect((await keyVault.read())!.master, isNot(oldMaster));
    expect(local.data.containsKey('balsm.backup.wrapped_key'), isFalse, reason: 'wrapped the old key');

    expect(await mine.run(passwordRequired: false), isA<BackupCompleted>());
    expect(store.objects.containsKey(BackupPaths.manifest(oldId)), isTrue);
    expect(store.objects.containsKey(BackupPaths.manifest(newId)), isTrue);
  });

  group('two phones on one synced keychain', () {
    late SyncedKeyStore synced;
    late _MemKeychain localA;
    late _MemKeychain localB;
    late BackupKeyVault vaultA;
    late BackupKeyVault vaultB;

    setUp(() {
      synced = SyncedKeyStore();
      localA = _MemKeychain();
      localB = _MemKeychain();
      vaultA = BackupKeyVault(local: localA, cloud: synced);
      vaultB = BackupKeyVault(local: localB, cloud: synced);
    });

    BackupEngine phone(String install, _MemKeychain l, BackupKeyVault kv) =>
        engine(installId: install, localStore: l, kv: kv);

    test("a second phone starts its own backup and key; the first phone's key stays", () async {
      await phone('install-a', localA, vaultA).run(passwordRequired: false);
      await phone('install-b', localB, vaultB).run(passwordRequired: false);
      final a = (await vaultA.read())!;
      final b = (await vaultB.read())!;

      expect(b.backupId, isNot(a.backupId));
      expect(synced.entries.keys, unorderedEquals([a.backupId, b.backupId]));
      expect(synced.entries[a.backupId]!.master, a.master);
    });

    test("startSeparateBackup writes a new entry and never touches the other phone's", () async {
      await phone('install-a', localA, vaultA).run(passwordRequired: false);
      final a = (await vaultA.read())!;
      // Phone B restored A's backup (same key), then backs up on its own.
      await vaultB.write(a);
      final b = phone('install-b', localB, vaultB);
      expect(await b.run(passwordRequired: false), isA<BackupOwnedElsewhere>());

      await b.startSeparateBackup();

      final mine = (await vaultB.read())!;
      expect(mine.backupId, isNot(a.backupId));
      expect(synced.entries[a.backupId]!.master, a.master);
      expect(synced.entries[mine.backupId]!.master, mine.master);
    });

    test("deleteAll on one phone leaves the other phone's key", () async {
      await phone('install-a', localA, vaultA).run(passwordRequired: false);
      await phone('install-b', localB, vaultB).run(passwordRequired: false);
      final a = (await vaultA.read())!;
      final b = (await vaultB.read())!;

      await phone('install-b', localB, vaultB).deleteAll();

      expect(synced.entries.keys, [a.backupId]);
      expect(await vaultB.read(), isNull);
      expect((await vaultA.read())!.backupId, a.backupId);
      expect(store.objects.keys.any((k) => k.startsWith(BackupPaths.root(b.backupId))), isFalse);
      expect(store.objects.containsKey(BackupPaths.manifest(a.backupId)), isTrue);
    });
  });

  group('cross-isolate run lock', () {
    File lockFile() => File('${temp.path}/run.lock');

    test('a second engine gets BackupBusy while another holds the lock; after release a run proceeds', () async {
      final gated = _GatedStore(store);
      final first = engine(backupStore: gated).run(passwordRequired: false);
      await gated.reached.future;
      expect(lockFile().existsSync(), isTrue);

      expect(await engine().run(passwordRequired: false), isA<BackupBusy>());

      gated.gate.complete();
      expect(await first, isA<BackupCompleted>());
      expect(lockFile().existsSync(), isFalse);
      expect(await engine().run(passwordRequired: false), isA<BackupCompleted>());
    });

    test('a run whose lock was taken over mid-run writes no manifest and returns BackupBusy', () async {
      await engine().run(passwordRequired: false);
      final id = await backupId();
      final manifestBefore = store.objects[BackupPaths.manifest(id)];
      await vault.save('new.pdf', bytesOf('fresh'), scope: u1);

      final gated = _GatedStore(store);
      final suspended = engine(backupStore: gated).run(passwordRequired: false);
      await gated.reached.future;
      // The app is suspended past the stale age; the background task takes over.
      lockFile().setLastModifiedSync(DateTime.now().subtract(const Duration(minutes: 10)));
      final other = BackupRunLock(lockFile());
      expect(await other.tryAcquire(), isTrue);

      gated.gate.complete();
      expect(await suspended, isA<BackupBusy>());
      expect(store.objects[BackupPaths.manifest(id)], manifestBefore);
      expect(await other.stillHeld(), isTrue, reason: 'the resumed run left the new lock alone');
      await other.release();
    });

    Future<BackupRunLock> takeOver() async {
      lockFile().setLastModifiedSync(DateTime.now().subtract(const Duration(minutes: 10)));
      final other = BackupRunLock(lockFile());
      expect(await other.tryAcquire(), isTrue);
      return other;
    }

    test('garbage collection stops at the first delete after the lock is lost', () async {
      await engine().run(passwordRequired: false);
      await vault.save('more.pdf', bytesOf('more'), scope: u1);
      await engine().run(passwordRequired: false);
      await vault.save('again.pdf', bytesOf('again'), scope: u1);
      store.objects['balsm-backup-a.aes'] = bytesOf('legacy');
      store.objects['balsm-backup-b.aes'] = bytesOf('legacy');
      BackupRunLock? other;
      final hooked = _HookStore(store, onDelete: () async => other ??= await takeOver());

      expect(await engine(backupStore: hooked).run(passwordRequired: false), isA<BackupCompleted>());
      expect(hooked.deletes, 1, reason: 'one delete was in flight when the lock went; no more after it');
      expect(store.objects.keys.where((k) => k.startsWith('balsm-backup-')), isNotEmpty);
      expect(await other!.stillHeld(), isTrue);
      await other!.release();
    });

    test('setPassword does not rewrite the manifest once the lock is lost', () async {
      await engine().run(passwordRequired: false);
      final id = await backupId();
      final before = store.objects[BackupPaths.manifest(id)];
      BackupRunLock? other;
      final hooked = _HookStore(store, onGet: () async => other ??= await takeOver());

      await expectLater(engine(backupStore: hooked).setPassword('pw12345678'), throwsA(isA<BackupBusyException>()));
      expect(store.objects[BackupPaths.manifest(id)], before);
      await other!.release();
    });

    test('a paused phone backs up nothing: no export, no upload', () async {
      local.data[BackupEngine.pausedStorageKey] = '1';
      expect(await engine().run(passwordRequired: false), isA<BackupPaused>());
      expect(db.exports, 0);
      expect(store.objects, isEmpty);
      expect(lockFile().existsSync(), isFalse);
    });

    test('a run that was already going when the phone was paused writes no manifest', () async {
      await engine().run(passwordRequired: false);
      final id = await backupId();
      final manifestBefore = store.objects[BackupPaths.manifest(id)];
      await vault.save('late.pdf', bytesOf('late'), scope: u1);

      final gated = _GatedStore(store);
      final going = engine(backupStore: gated).run(passwordRequired: false);
      await gated.reached.future;
      // Removal starts: the app pauses backup while this run (e.g. the
      // background task's) is past its first check.
      local.data[BackupEngine.pausedStorageKey] = '1';
      gated.gate.complete();

      expect(await going, isA<BackupPaused>());
      expect(store.objects[BackupPaths.manifest(id)], manifestBefore);
      expect(lockFile().existsSync(), isFalse);
    });

    test('waitUntilIdle waits for a run holding the lock in another isolate', () async {
      final other = BackupRunLock(lockFile());
      expect(await other.tryAcquire(), isTrue);
      var idle = false;
      final waiting = engine().waitUntilIdle().then((_) => idle = true);
      await Future<void>.delayed(const Duration(milliseconds: 600));
      expect(idle, isFalse, reason: 'the other run still holds the lock');

      await other.release();
      await waiting;
      expect(idle, isTrue);
      expect(lockFile().existsSync(), isFalse);
    });

    test('waitUntilIdle gives up with BackupBusyException when the lock stays held', () async {
      final other = BackupRunLock(lockFile());
      expect(await other.tryAcquire(), isTrue);
      await expectLater(engine(lockWait: Duration.zero).waitUntilIdle(), throwsA(isA<BackupBusyException>()));
      await other.release();
    });

    test('the lock is released when a run fails', () async {
      store.failNextPutAt('backup/', const BackupUnavailableException('offline'));
      await expectLater(engine().run(passwordRequired: false), throwsA(isA<BackupUnavailableException>()));
      expect(lockFile().existsSync(), isFalse);
      expect(await engine().run(passwordRequired: false), isA<BackupCompleted>());
    });

    test('other operations wait for the lock, then give up with BackupBusyException', () async {
      final gated = _GatedStore(store);
      final first = engine(backupStore: gated).run(passwordRequired: false);
      await gated.reached.future;

      await expectLater(
        engine(lockWait: const Duration(milliseconds: 300)).deleteStoredBackup(),
        throwsA(isA<BackupBusyException>()),
      );
      final waiting = engine().setPassword('pw12345678');
      gated.gate.complete();
      await first;
      await waiting;
      expect(local.data.containsKey('balsm.backup.wrapped_key'), isTrue);
    });

    test('a stale lock left by a killed holder is taken over', () async {
      lockFile()
        ..createSync(recursive: true)
        ..setLastModifiedSync(DateTime.now().subtract(const Duration(minutes: 10)));
      expect(await engine().run(passwordRequired: false), isA<BackupCompleted>());
      expect(lockFile().existsSync(), isFalse);
    });
  });
}

/// Delegates to [_inner], calling a hook before each `get` / `delete`.
class _HookStore extends InMemoryBackupStore {
  _HookStore(this._inner, {this.onGet, this.onDelete});

  final InMemoryBackupStore _inner;
  final Future<void> Function()? onGet;
  final Future<void> Function()? onDelete;
  int deletes = 0;

  @override
  Future<void> put(String path, Uint8List bytes) => _inner.put(path, bytes);

  @override
  Future<Uint8List?> get(String path) async {
    await onGet?.call();
    return _inner.get(path);
  }

  @override
  Future<Set<String>> list(String prefix) => _inner.list(prefix);

  @override
  Future<void> delete(String path) async {
    await onDelete?.call();
    deletes++;
    return _inner.delete(path);
  }

  @override
  Future<void> deletePrefix(String prefix) => _inner.deletePrefix(prefix);
}

/// Holds the first `put` open until [gate] completes.
class _GatedStore extends InMemoryBackupStore {
  _GatedStore(this._inner);

  final InMemoryBackupStore _inner;
  final reached = Completer<void>();
  final gate = Completer<void>();

  @override
  Future<void> put(String path, Uint8List bytes) async {
    if (!reached.isCompleted) reached.complete();
    await gate.future;
    return _inner.put(path, bytes);
  }

  @override
  Future<Uint8List?> get(String path) => _inner.get(path);

  @override
  Future<Set<String>> list(String prefix) => _inner.list(prefix);

  @override
  Future<void> delete(String path) => _inner.delete(path);

  @override
  Future<void> deletePrefix(String prefix) => _inner.deletePrefix(prefix);
}

class _FailingDeleteStore extends InMemoryBackupStore {
  bool failDeletes = false;
  @override
  Future<void> delete(String path) async {
    if (failDeletes) throw const BackupUnavailableException('offline');
    return super.delete(path);
  }
}
