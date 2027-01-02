import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:core/core.dart';
import 'package:core/src/db/db_key.dart';
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';

import 'fakes/in_memory_backup_store.dart';
import 'fakes/synced_key_store.dart';

class _MemKeychain extends SecureStorageWrapper {
  final Map<String, String> data = {};

  /// Simulates the process dying: every later call fails, so nothing else
  /// (rollback included) gets written.
  bool dead = false;

  void _check() {
    if (dead) throw StateError('process killed');
  }

  @override
  Future<String?> readToken(String key) async {
    _check();
    return data[key];
  }

  @override
  Future<void> writeToken(String key, String value) async {
    _check();
    data[key] = value;
  }

  @override
  Future<void> deleteToken(String key) async {
    _check();
    data.remove(key);
  }
}

/// A keychain whose every read fails (a platform/format error).
class _BrokenKeychain extends _MemKeychain {
  @override
  Future<String?> readToken(String key) async => throw const FormatException('keychain unreadable');
}

/// Records every `get` and can fail the n-th one under a prefix.
class _CountingStore extends InMemoryBackupStore {
  final List<String> gets = [];
  String? failPrefix;
  int failOnNth = 0;
  void Function()? onFail;
  int _seen = 0;

  @override
  Future<Uint8List?> get(String path) {
    gets.add(path);
    final prefix = failPrefix;
    if (prefix != null && path.startsWith(prefix) && ++_seen == failOnNth) {
      failPrefix = null;
      onFail?.call();
      throw const BackupUnavailableException('connection lost');
    }
    return super.get(path);
  }
}

/// Core host tests have no SQLCipher: the "database" is a JSON map of
/// table -> rows, exported to and imported from plain files.
class _FakeSnapshotter implements DbSnapshotter {
  _FakeSnapshotter(this.tempDir, [Map<String, List<String>>? tables]) : tables = tables ?? {};

  final Directory tempDir;
  Map<String, List<String>> tables;
  final List<List<String>> clearTablesCalls = [];
  Object? importError;
  int imports = 0;

  @override
  Future<File> export(Uint8List snapshotKey, {Set<String> excludeOwners = const {}}) async {
    final f = File('${tempDir.path}/snap.db');
    await f.writeAsString(jsonEncode(tables));
    return f;
  }

  @override
  Future<int> sourceBytes() async => 10;

  @override
  Future<void> importInto({
    required File snapshot,
    required Uint8List snapshotKey,
    required File target,
    required String targetKeyHex,
    List<String> clearTables = const [],
  }) async {
    imports++;
    final error = importError;
    // Injected failures may be any object, by design of the test hook.
    // ignore: only_throw_errors
    if (error != null) throw error;
    if (!isValidDbKeyHex(targetKeyHex)) throw ArgumentError('bad key');
    if (target.existsSync()) throw StateError('import target already exists');
    final Map<String, dynamic> json;
    try {
      json = jsonDecode(await snapshot.readAsString()) as Map<String, dynamic>;
    } on Object {
      throw StateError('snapshot corrupt');
    }
    clearTablesCalls.add(clearTables);
    await target.writeAsString(
      jsonEncode(json.map((k, v) => MapEntry(k, clearTables.contains(k) ? const <String>[] : v))),
    );
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _Accounts implements BackupAccountsReader {
  @override
  Future<List<ManifestAccount>> accounts() async => const [
        ManifestAccount(id: 'u1', type: 'server', displayName: 'One'),
        ManifestAccount(id: 'u2', type: 'device_only', displayName: 'Two'),
      ];
}

void main() {
  const u1 = UserId.value('u1');
  const u2 = UserId.value('u2');
  const oldDbKey = 'old-db-key';
  final oldDbBytes = utf8.encode('the old phone database');
  final sourceTables = {
    'records': ['r1', 'r2'],
    'sync_outbox': ['pending-1'],
    'sync_cursor': ['cursor-1'],
  };

  late Directory sourceRoot;
  late Directory sourceTemp;
  late _MemKeychain sourceLocal;
  late BackupKeyVault sourceKeyVault;
  late EncryptedFileStore sourceVault;
  late _FakeSnapshotter sourceDb;
  late _CountingStore store;

  late Directory phone;
  late _MemKeychain local;
  late BackupKeyVault keyVault;
  late EncryptedFileStore vault;
  late _FakeSnapshotter db;
  late File dbFile;
  late Directory workDir;
  late int free;
  late int closes;
  late File lockFile;

  /// Own-cloud sync's lock; null as when nothing syncs here.
  File? syncLockFile;
  String? stagedKeyAtClose;

  Future<List<int>> keyFor(UserId u) async => List<int>.generate(32, (i) => (i * 7 + u.value.length) & 0xff);
  Uint8List bytesOf(String s) => Uint8List.fromList(utf8.encode(s));

  BackupEngine backupEngine({
    BackupKeyVault? kv,
    _MemKeychain? localStore,
    DateTime? at,
    int schemaVersion = 7,
  }) =>
      BackupEngine(
        store: store,
        keyVault: kv ?? sourceKeyVault,
        db: sourceDb,
        vault: sourceVault,
        accounts: _Accounts(),
        device: const DeviceIdentity(installId: 'old-phone', model: 'Pixel 7', platform: 'android', appVersion: '1.0'),
        local: localStore ?? sourceLocal,
        freeBytes: () async => 1 << 30,
        schemaVersion: schemaVersion,
        lockFile: File('${sourceTemp.path}/run.lock'),
        now: at == null ? null : () => at,
      );

  RestoreEngine restoreEngine({int appSchemaVersion = 7, BackupKeyVault? kv, String? installId}) => RestoreEngine(
        store: store,
        keyVault: kv ?? keyVault,
        local: local,
        vault: vault,
        db: db,
        workDir: workDir,
        dbFile: dbFile,
        closeDb: () async {
          closes++;
          stagedKeyAtClose = local.data[RestoreEngine.stagingDbKeyStorageKey];
        },
        appSchemaVersion: appSchemaVersion,
        freeBytes: () async => free,
        lockFile: lockFile,
        syncLockFile: syncLockFile,
        installId: installId,
      );

  Future<VaultedKey> sourceKey() async => (await sourceKeyVault.read())!;
  Future<BackupKeys> keys() async => BackupKeys((await sourceKey()).master);
  Future<BackupManifest> manifest() async => ManifestCodec.decode(
        store.objects[BackupPaths.manifest((await sourceKey()).backupId)]!,
        await (await keys()).manifestKey(),
      );
  Future<BackupCandidate> candidate() async => (await restoreEngine().discover()).single;

  Future<Map<String, String>> vaultContents(UserFileStore v) async {
    final files = await v.listAll();
    final entries = await Future.wait(
      files.map((f) async {
        final plain = await v.read(f.path, scope: UserId.value(f.owner));
        return MapEntry('${f.owner}/${f.fileName}', utf8.decode(plain!));
      }),
    );
    return Map.fromEntries(entries);
  }

  Map<String, dynamic> restoredTables() => jsonDecode(dbFile.readAsStringSync()) as Map<String, dynamic>;

  void expectNoLeftovers() {
    expect(File('${dbFile.path}.pre-restore').existsSync(), isFalse);
    expect(File('${dbFile.path}-wal.pre-restore').existsSync(), isFalse);
    expect(File('${dbFile.path}.restoring').existsSync(), isFalse);
    expect(local.data.containsKey(RestoreEngine.stagingDbKeyStorageKey), isFalse);
  }

  void expectOldDbIntact() {
    expect(dbFile.readAsBytesSync(), oldDbBytes);
    expect(local.data[kDbKeyStorageKey], oldDbKey);
    expectNoLeftovers();
  }

  setUp(() async {
    sourceRoot = await Directory.systemTemp.createTemp('restore_src_vault');
    sourceTemp = await Directory.systemTemp.createTemp('restore_src_tmp');
    sourceLocal = _MemKeychain();
    sourceKeyVault = BackupKeyVault(local: sourceLocal);
    sourceVault = EncryptedFileStore(root: sourceRoot, activeUser: () => u1, keyFor: keyFor);
    sourceDb = _FakeSnapshotter(sourceTemp, {...sourceTables});
    store = _CountingStore();
    await sourceVault.save('a.pdf', bytesOf('alpha'), scope: u1);
    await sourceVault.save('b.pdf', bytesOf('bravo'), scope: u1);
    await sourceVault.save('c.pdf', bytesOf('charlie'), scope: u2);

    phone = await Directory.systemTemp.createTemp('restore_phone');
    local = _MemKeychain()..data[kDbKeyStorageKey] = oldDbKey;
    keyVault = BackupKeyVault(local: local);
    // A fresh phone: per-owner file keys are minted on first save.
    vault = EncryptedFileStore.withKeychainKey(
      root: Directory('${phone.path}/vault'),
      activeUser: () => null,
      keychain: local,
    );
    db = _FakeSnapshotter(phone);
    dbFile = File('${phone.path}/balsm.db')..writeAsBytesSync(oldDbBytes);
    workDir = Directory('${phone.path}/restore_work');
    lockFile = File('${phone.path}/backup/run.lock');
    syncLockFile = null;
    free = 1 << 30;
    closes = 0;
  });

  tearDown(() async {
    await sourceRoot.delete(recursive: true);
    await sourceTemp.delete(recursive: true);
    await phone.delete(recursive: true);
  });

  test('discover lists every backup newest first', () async {
    await backupEngine(at: DateTime.utc(2026, 11)).run(passwordRequired: false);
    final otherLocal = _MemKeychain();
    final otherVault = BackupKeyVault(local: otherLocal);
    await backupEngine(kv: otherVault, localStore: otherLocal, at: DateTime.utc(2026, 12)).run(passwordRequired: false);

    final found = await restoreEngine().discover();

    expect(found.map((c) => c.backupId), [(await otherVault.read())!.backupId, (await sourceKey()).backupId]);
    expect(found.map((c) => c.header.createdAt), [DateTime.utc(2026, 12), DateTime.utc(2026, 11)]);
  });

  test('discover marks the backup this installation wrote as this phone', () async {
    await backupEngine().run(passwordRequired: false);

    expect((await restoreEngine(installId: 'old-phone').discover()).single.thisDevice, isTrue);
    expect((await restoreEngine(installId: 'new-phone').discover()).single.thisDevice, isFalse);
    expect((await restoreEngine().discover()).single.thisDevice, isFalse, reason: 'unknown install: never claimed');
  });

  group('whose backup, before the key', () {
    test("the header tags the backup's accounts; discover splits yours from others'", () async {
      await backupEngine(at: DateTime.utc(2026, 11)).run(passwordRequired: false);
      final found = await restoreEngine().discover();
      expect(found.single.header.ownerTags, [await backupOwnerTag('u1'), await backupOwnerTag('u2')]);

      final forU1 = await partitionBackupsByOwner(found, 'u1');
      expect(forU1.yours.map((c) => c.backupId), [found.single.backupId]);
      expect(forU1.others, isEmpty);
      expect(found.single.ownershipFor(await backupOwnerTag('u2')), BackupOwnership.yours);

      final forStranger = await partitionBackupsByOwner(found, 'someone-else');
      expect(forStranger.yours, isEmpty);
      expect(forStranger.others.map((c) => c.backupId), [found.single.backupId]);
      expect(found.single.ownershipFor(await backupOwnerTag('someone-else')), BackupOwnership.others);
    });

    test('a legacy backup (no owner tags) is of unknown owner and listed with the others, order kept', () async {
      await backupEngine(at: DateTime.utc(2026, 12)).run(passwordRequired: false);
      // A legacy backup: the same manifest re-encoded without the tags.
      const legacyId = 'legacy-backup';
      final m = await manifest();
      final h = m.header;
      store.objects[BackupPaths.manifest(legacyId)] = await ManifestCodec.encode(
        BackupManifest(
          header: ManifestHeader(
            createdAt: DateTime.utc(2026, 6),
            deviceInstallId: h.deviceInstallId,
            deviceModel: h.deviceModel,
            platform: h.platform,
            appVersion: h.appVersion,
          ),
          accounts: m.accounts,
          generations: m.generations,
        ),
        await (await keys()).manifestKey(),
      );

      final found = await restoreEngine().discover();
      expect(found.map((c) => c.backupId), [(await sourceKey()).backupId, legacyId]);
      expect(found.last.header.ownerTags, isNull);
      expect(found.last.ownershipFor(await backupOwnerTag('u1')), BackupOwnership.unknown);

      final split = await partitionBackupsByOwner(found, 'u1');
      expect(split.yours.map((c) => c.backupId), [(await sourceKey()).backupId]);
      expect(split.others.map((c) => c.backupId), [legacyId]);
    });
  });

  group('a database snapshot that is not the one its copy wrote', () {
    late String id;

    /// Two copies: the older one has record r1, the newer one r2.
    setUp(() async {
      sourceDb.tables = {
        'records': ['r1'],
      };
      await backupEngine().run(passwordRequired: false);
      sourceDb.tables = {
        'records': ['r2'],
      };
      await backupEngine().run(passwordRequired: false);
      id = (await sourceKey()).backupId;
    });

    void putOlderInPlaceOfNewer() =>
        store.objects[BackupPaths.db(id, 2)] = Uint8List.fromList(store.objects[BackupPaths.db(id, 1)]!);

    test('is not restored as that copy', () async {
      putOlderInPlaceOfNewer();
      await expectLater(
        restoreEngine().restore(await candidate(), await keys(), generation: 2).drain<void>(),
        throwsStateError,
      );
    });

    test('kept from an earlier try is fetched again', () async {
      await Directory('${workDir.path}/$id').create(recursive: true);
      await File('${workDir.path}/$id/db_2').writeAsBytes(store.objects[BackupPaths.db(id, 1)]!);
      await restoreEngine().restore(await candidate(), await keys()).drain<void>();
      expect(restoredTables()['records'], ['r2']);
    });

    test('cannot be told for a copy without a hash, which still restores', () async {
      final m = await manifest();
      store.objects[BackupPaths.manifest(id)] = await ManifestCodec.encode(
        BackupManifest(
          header: m.header,
          accounts: m.accounts,
          generations:
              m.generations.map((g) => ManifestGeneration.fromJson({...g.toJson()}..remove('dbHash'))).toList(),
        ),
        await (await keys()).manifestKey(),
      );
      await restoreEngine().restore(await candidate(), await keys()).drain<void>();
      expect(restoredTables()['records'], ['r2']);
    });
  });

  test("discover, preflight and restore each release the store's connection", () async {
    await backupEngine().run(passwordRequired: false);
    final before = store.closes;
    final c = await candidate();
    expect(store.closes, before + 1);
    await restoreEngine().preflight(c, await keys());
    expect(store.closes, before + 2);
    await restoreEngine().restore(c, await keys()).drain<void>();
    expect(store.closes, before + 3);
  });

  group('resolveKey', () {
    test('a keychain copy for this backup resolves without a password', () async {
      await backupEngine().run(passwordRequired: false);
      await keyVault.write(await sourceKey());

      final r = await restoreEngine().resolveKey(await candidate());

      expect(r, isA<KeyResolved>());
      expect((r as KeyResolved).keys.master, (await sourceKey()).master);
    });

    test('no keychain copy but a wrapped key asks for the password', () async {
      await backupEngine().setPassword('correct horse');
      await backupEngine().run(passwordRequired: true);

      expect(await restoreEngine().resolveKey(await candidate()), isA<PasswordNeeded>());
    });

    test('a keychain copy for another backup is ignored', () async {
      await backupEngine().setPassword('correct horse');
      await backupEngine().run(passwordRequired: true);
      await keyVault.write(VaultedKey('another-backup', BackupKeys.generate().master));

      expect(await restoreEngine().resolveKey(await candidate()), isA<PasswordNeeded>());
    });

    test("the synced entry of the candidate's backup resolves; another backup's entry is never used", () async {
      final synced = SyncedKeyStore();
      await backupEngine().setPassword('correct horse');
      await backupEngine().run(passwordRequired: true);
      // Another phone on the same account wrote its own entry.
      await synced.put(VaultedKey('another-backup', BackupKeys.generate().master));
      final freshPhone = BackupKeyVault(local: _MemKeychain(), cloud: synced);

      expect(await restoreEngine(kv: freshPhone).resolveKey(await candidate()), isA<PasswordNeeded>());

      await synced.put(await sourceKey());
      final r = await restoreEngine(kv: freshPhone).resolveKey(await candidate());
      expect((r as KeyResolved).keys.master, (await sourceKey()).master);
    });

    test('an unreadable keychain counts as no keychain copy', () async {
      await backupEngine().setPassword('correct horse');
      await backupEngine().run(passwordRequired: true);
      final broken = BackupKeyVault(local: _BrokenKeychain());

      expect(await restoreEngine(kv: broken).resolveKey(await candidate()), isA<PasswordNeeded>());
    });

    test('a stale password is rejected; the current one resolves', () async {
      await backupEngine().setPassword('old password');
      await backupEngine().run(passwordRequired: true);
      await backupEngine().setPassword('new password');
      final c = await candidate();

      await expectLater(
        restoreEngine().resolveKey(c, password: 'old password'),
        throwsA(isA<RestoreWrongPasswordException>()),
      );
      final r = await restoreEngine().resolveKey(c, password: 'new password');
      expect((r as KeyResolved).keys.master, (await sourceKey()).master);
    });

    test('no keychain copy and no wrapped key is unrecoverable', () async {
      await backupEngine().run(passwordRequired: false);

      expect(await restoreEngine().resolveKey(await candidate()), isA<Unrecoverable>());
    });
  });

  test('a password set right after restore is kept and the first run takes the backup over', () async {
    await backupEngine().setPassword('old phone password');
    await backupEngine().run(passwordRequired: true);
    final id = (await sourceKey()).backupId;
    await restoreEngine().restore(await candidate(), await keys()).drain<void>();

    final newPhone = BackupEngine(
      store: store,
      keyVault: keyVault,
      db: db,
      vault: vault,
      accounts: _Accounts(),
      device: const DeviceIdentity(installId: 'new-phone', model: 'Pixel 9', platform: 'android', appVersion: '1.1'),
      local: local,
      freeBytes: () async => 1 << 30,
      schemaVersion: 7,
      lockFile: lockFile,
    );
    // The consent sheet's required password, before any run.
    await newPhone.setPassword('new phone password');

    final header = ManifestCodec.readHeader(store.objects[BackupPaths.manifest(id)]!);
    expect(header.deviceInstallId, 'new-phone');
    expect(await unwrapMaster(header.wrappedKey!, 'new phone password'), (await sourceKey()).master);
    expect(local.data.containsKey(BackupEngine.pendingTakeoverStorageKey), isFalse);

    expect(await newPhone.run(passwordRequired: true), isA<BackupCompleted>());
    final after = ManifestCodec.readHeader(store.objects[BackupPaths.manifest(id)]!);
    expect(after.deviceInstallId, 'new-phone');
    expect(await unwrapMaster(after.wrappedKey!, 'new phone password'), (await sourceKey()).master);
    // The old phone now sees the backup as another phone's.
    expect(await backupEngine().run(passwordRequired: true), isA<BackupOwnedElsewhere>());
  });

  group('while own-cloud sync is running', () {
    late BackupRunLock sync;
    setUp(() async {
      await backupEngine().run(passwordRequired: false);
      syncLockFile = File('${phone.path}/own_sync/run.lock');
      sync = BackupRunLock(syncLockFile!);
      await sync.tryAcquire();
    });
    tearDown(() => sync.release());

    test('a restore waits for it, then goes ahead', () async {
      final restored = candidate().then((c) async => restoreEngine().restore(c, await keys()).last);
      await Future<void>.delayed(const Duration(milliseconds: 200));
      expect(dbFile.readAsBytesSync(), oldDbBytes);
      await sync.release();
      await expectLater(restored, completion(isA<RestoreDone>()));
    });

    test('sync cannot start during the restore', () async {
      await sync.release();
      var couldStart = true;
      await restoreEngine().restore(await candidate(), await keys()).asyncMap((_) async {
        couldStart = couldStart && await BackupRunLock(syncLockFile!).tryAcquire();
      }).drain<void>();
      expect(couldStart, isFalse);
    });
  });

  test('setPassword still refuses a backup another phone owns when no takeover is pending', () async {
    await backupEngine().run(passwordRequired: false);
    await keyVault.write(await sourceKey());
    final other = BackupEngine(
      store: store,
      keyVault: keyVault,
      db: db,
      vault: vault,
      accounts: _Accounts(),
      device: const DeviceIdentity(installId: 'new-phone', model: 'Pixel 9', platform: 'android', appVersion: '1.1'),
      local: local,
      freeBytes: () async => 1 << 30,
      schemaVersion: 7,
      lockFile: lockFile,
    );
    await expectLater(other.setPassword('whatever pw'), throwsStateError);
  });

  test("full restore replaces the db, restores both owners' files and marks a takeover", () async {
    await backupEngine().run(passwordRequired: false);
    final id = (await sourceKey()).backupId;

    final events = await restoreEngine().restore(await candidate(), await keys()).toList();

    expect(events.last, isA<RestoreDone>());
    expect((events.last as RestoreDone).accounts.map((a) => a.id), ['u1', 'u2']);
    expect(events.whereType<RestoreStep>().map((s) => s.stage).toSet(), {'manifest', 'database', 'files'});
    expect(restoredTables(), {
      'records': ['r1', 'r2'],
      'sync_outbox': <String>[],
      'sync_cursor': <String>[],
    });
    // The last seven say which phone this is to own-cloud sync.
    expect(db.clearTablesCalls.single, [
      'sync_outbox',
      'sync_cursor',
      'own_sync_installation',
      'own_sync_object',
      'own_sync_suspended',
      'own_sync_attempt',
      'own_sync_upload',
      'own_sync_waiting',
      'own_sync_sent',
    ]);
    expect(await vaultContents(vault), {'u1/a.pdf': 'alpha', 'u1/b.pdf': 'bravo', 'u2/c.pdf': 'charlie'});
    expect(local.data['balsm.backup.pending_takeover'], id);
    expect(await restoreEngine().incompleteRestore(), isNull);
    expect(local.data.containsKey(BackupEngine.wrappedKeyStorageKey), isFalse);
    final vaulted = (await keyVault.read())!;
    expect(vaulted.backupId, id);
    expect(vaulted.master, (await sourceKey()).master);
    final newKey = local.data[kDbKeyStorageKey]!;
    expect(isValidDbKeyHex(newKey), isTrue);
    expect(newKey, isNot(oldDbKey));
    expect(stagedKeyAtClose, newKey, reason: 'the new key is staged before the live db is touched');
    expect(closes, 1);
    expectNoLeftovers();
    expect(Directory('${workDir.path}/$id').existsSync(), isFalse);
  });

  test('a backup from a newer app version is refused before any local write', () async {
    await backupEngine(schemaVersion: 8).run(passwordRequired: false);

    await expectLater(
      restoreEngine().restore(await candidate(), await keys()).toList(),
      throwsA(isA<RestoreNewerVersionException>()),
    );

    expectOldDbIntact();
    expect(closes, 0);
    expect(workDir.existsSync(), isFalse);
  });

  test('a corrupt latest db object falls back to the previous generation', () async {
    await backupEngine().run(passwordRequired: false);
    sourceDb.tables = {
      ...sourceTables,
      'records': ['r1', 'r2', 'r3'],
    };
    await sourceVault.save('d.pdf', bytesOf('delta'), scope: u2);
    await backupEngine().run(passwordRequired: false);
    final id = (await sourceKey()).backupId;
    expect((await manifest()).generations.map((g) => g.generation), [2, 1]);
    store.objects[BackupPaths.db(id, 2)] = Uint8List.fromList(utf8.encode('garbage, not a database'));

    final events = await restoreEngine().restore(await candidate(), await keys()).toList();

    expect(events.last, isA<RestoreDone>());
    expect(restoredTables()['records'], ['r1', 'r2']);
    expect(await vaultContents(vault), {'u1/a.pdf': 'alpha', 'u1/b.pdf': 'bravo', 'u2/c.pdf': 'charlie'});
  });

  test('too little free space is refused before any download or local write', () async {
    await backupEngine().run(passwordRequired: false);
    final gen = (await manifest()).generations.first;
    final needed = gen.dbBytes * 2 + 'alpha'.length + 'bravo'.length + 'charlie'.length;
    free = needed - 1;
    final c = await candidate();
    store.gets.clear();

    await expectLater(
      restoreEngine().restore(c, await keys()).toList(),
      throwsA(isA<RestoreInsufficientSpaceException>().having((e) => e.neededBytes, 'neededBytes', needed)),
    );

    expect(store.gets.where((p) => p.contains('/db/') || p.contains('/files/')), isEmpty);
    expectOldDbIntact();
    expect(closes, 0);
    expect(workDir.existsSync(), isFalse);
  });

  test('the first vault file error stops the restore, even for a listener that keeps listening', () async {
    await backupEngine().run(passwordRequired: false);
    final id = (await sourceKey()).backupId;
    final c = await candidate();
    final k = await keys();
    store
      ..gets.clear()
      ..failPrefix = BackupPaths.file(id, '')
      ..failOnNth = 1;

    final events = <RestoreProgress>[];
    final errors = <Object>[];
    final done = Completer<void>();
    restoreEngine().restore(c, k).listen(events.add, onError: errors.add, onDone: done.complete, cancelOnError: false);
    await done.future;

    expect(errors, hasLength(1));
    expect(errors.single, isA<BackupUnavailableException>());
    expect(events.whereType<RestoreDone>(), isEmpty);
    expect(events.whereType<RestoreStep>().where((s) => s.stage == 'files' && s.fraction > 0), isEmpty);
    expect(store.gets.where((p) => p.startsWith(BackupPaths.file(id, ''))), hasLength(1), reason: 'no file after it');
    expect(local.data.containsKey(BackupEngine.pendingTakeoverStorageKey), isFalse);
    expect(await keyVault.read(), isNull);
    expectOldDbIntact();
  });

  group('a restore cut short that put the old database back', () {
    setUp(() async {
      await backupEngine().run(passwordRequired: false);
      final id = (await sourceKey()).backupId;
      final c = await candidate();
      final k = await keys();
      store
        ..failPrefix = BackupPaths.file(id, '')
        ..failOnNth = 2;
      await expectLater(restoreEngine().restore(c, k).toList(), throwsA(isA<BackupUnavailableException>()));
    });

    test('says so', () async => expect(await restoreEngine().hasRolledBack(), isTrue));

    test('no longer says so once it is finished', () async {
      await restoreEngine().restore(await candidate(), await keys()).toList();
      expect(await restoreEngine().hasRolledBack(), isFalse);
    });

    test('has nothing left to finish once settled another way', () async {
      await restoreEngine().forgetIncomplete();
      expect(await restoreEngine().incompleteRestore(), isNull);
    });
  });

  test('an interrupted restore rolls back, then resumes without re-downloading', () async {
    await backupEngine().run(passwordRequired: false);
    final id = (await sourceKey()).backupId;
    final c = await candidate();
    final k = await keys();
    store
      ..gets.clear()
      ..failPrefix = BackupPaths.file(id, '')
      ..failOnNth = 2;

    await expectLater(restoreEngine().restore(c, k).toList(), throwsA(isA<BackupUnavailableException>()));

    expectOldDbIntact();
    expect(local.data.containsKey('balsm.backup.pending_takeover'), isFalse);
    final dbPath = BackupPaths.db(id, 1);
    final firstFile = store.gets.firstWhere((p) => p.startsWith(BackupPaths.file(id, '')));
    store.gets.clear();

    final events = await restoreEngine().restore(c, k).toList();

    expect(events.last, isA<RestoreDone>());
    expect(store.gets, isNot(contains(dbPath)));
    expect(store.gets, isNot(contains(firstFile)));
    expect(restoredTables()['records'], ['r1', 'r2']);
    expect(await vaultContents(vault), {'u1/a.pdf': 'alpha', 'u1/b.pdf': 'bravo', 'u2/c.pdf': 'charlie'});
    expect(local.data['balsm.backup.pending_takeover'], id);
  });

  group('run lock', () {
    test('a backup holding the lock makes restore busy before anything is touched', () async {
      await backupEngine().run(passwordRequired: false);
      final backup = BackupRunLock(lockFile);
      expect(await backup.tryAcquire(), isTrue);
      final c = await candidate();
      store.gets.clear();

      await expectLater(restoreEngine().restore(c, await keys()).toList(), throwsA(isA<BackupBusyException>()));

      expect(store.gets, isEmpty);
      expectOldDbIntact();
      expect(closes, 0);
      await backup.release();
    });

    test('is held for the whole restore and released after it', () async {
      await backupEngine().run(passwordRequired: false);
      final heldDuring = <bool>[];
      await for (final _ in restoreEngine().restore(await candidate(), await keys())) {
        final other = BackupRunLock(lockFile);
        heldDuring.add(!await other.tryAcquire());
        await other.release();
      }

      expect(heldDuring, everyElement(isTrue));
      final after = BackupRunLock(lockFile);
      expect(await after.tryAcquire(), isTrue);
      await after.release();
    });

    test('is released when the restore fails', () async {
      await backupEngine(schemaVersion: 8).run(passwordRequired: false);

      await expectLater(
        restoreEngine().restore(await candidate(), await keys()).toList(),
        throwsA(isA<RestoreNewerVersionException>()),
      );

      final after = BackupRunLock(lockFile);
      expect(await after.tryAcquire(), isTrue);
      await after.release();
    });
  });

  group('preflight', () {
    test('passes for a backup that fits, writing nothing', () async {
      await backupEngine().run(passwordRequired: false);

      final accounts = await restoreEngine().preflight(await candidate(), await keys());

      expect(accounts.map((a) => a.id), ['u1', 'u2'], reason: 'whose backup it is, before anything is replaced');
      expectOldDbIntact();
      expect(closes, 0);
      expect(workDir.existsSync(), isFalse);
    });

    test('refuses a backup from a newer app', () async {
      await backupEngine(schemaVersion: 8).run(passwordRequired: false);

      await expectLater(
        restoreEngine().preflight(await candidate(), await keys()),
        throwsA(isA<RestoreNewerVersionException>()),
      );
    });

    test('refuses when the phone is too full', () async {
      await backupEngine().run(passwordRequired: false);
      free = 0;

      await expectLater(
        restoreEngine().preflight(await candidate(), await keys()),
        throwsA(isA<RestoreInsufficientSpaceException>()),
      );
    });
  });

  test('a leftover pre-restore copy blocks restore and is left alone', () async {
    await backupEngine().run(passwordRequired: false);
    final aside = File('${dbFile.path}.pre-restore')..writeAsStringSync('maybe the only copy');

    await expectLater(
      restoreEngine().restore(await candidate(), await keys()).toList(),
      throwsA(isA<RestoreInterruptedException>()),
    );

    expect(aside.readAsStringSync(), 'maybe the only copy');
    expect(dbFile.readAsBytesSync(), oldDbBytes);
    expect(closes, 0);
  });

  test('a staged database key blocks restore until boot recovery runs', () async {
    await backupEngine().run(passwordRequired: false);
    local.data[RestoreEngine.stagingDbKeyStorageKey] = 'staged-db-key';

    await expectLater(
      restoreEngine().restore(await candidate(), await keys()).toList(),
      throwsA(isA<RestoreInterruptedException>()),
    );

    expect(local.data[RestoreEngine.stagingDbKeyStorageKey], 'staged-db-key');
    expect(local.data[kDbKeyStorageKey], oldDbKey);
    expect(dbFile.readAsBytesSync(), oldDbBytes);
    expect(closes, 0);
  });

  group('recoverInterruptedRestore after a kill', () {
    const newDbKey = 'new-db-key';
    const newDb = 'the restored database';
    File aside() => File('${dbFile.path}.pre-restore');
    File staging() => File('${dbFile.path}.restoring');

    /// Builds the on-disk and keychain state the swap reaches at each step.
    void killedAfter(int step) {
      // 1: new db imported into .restoring and its key staged.
      staging().writeAsStringSync(newDb);
      local.data[RestoreEngine.stagingDbKeyStorageKey] = newDbKey;
      // 2: live db (and its -wal) moved aside.
      if (step >= 2) {
        dbFile.renameSync(aside().path);
        File('${dbFile.path}-wal.pre-restore').writeAsStringSync('old wal');
      }
      // 3: restored db renamed into place.
      if (step >= 3) staging().renameSync(dbFile.path);
      // 4: staged key copied into the database key.
      if (step >= 4) local.data[kDbKeyStorageKey] = newDbKey;
    }

    void expectNewDb() {
      expect(dbFile.readAsStringSync(), newDb);
      expect(local.data[kDbKeyStorageKey], newDbKey);
      expectNoLeftovers();
    }

    test('after the key is staged: old db and old key', () async {
      killedAfter(1);
      await restoreEngine().recoverInterruptedRestore();
      expectOldDbIntact();
    });

    test('after the live db is moved aside: old db, its -wal and old key are back', () async {
      killedAfter(2);
      await restoreEngine().recoverInterruptedRestore();
      expectOldDbIntact();
      expect(File('${dbFile.path}-wal').readAsStringSync(), 'old wal');
    });

    test('after the restored db is in place: new db and new key', () async {
      killedAfter(3);
      await restoreEngine().recoverInterruptedRestore();
      expectNewDb();
    });

    test('after the key is copied: new db and new key', () async {
      killedAfter(4);
      await restoreEngine().recoverInterruptedRestore();
      expectNewDb();
    });

    test('mid-rollback, old key written back but restored db still in place: new db and new key', () async {
      killedAfter(3);
      local.data[kDbKeyStorageKey] = oldDbKey;
      await restoreEngine().recoverInterruptedRestore();
      expectNewDb();
    });

    test('mid-rollback, restored db deleted: old db and old key', () async {
      killedAfter(3);
      dbFile.deleteSync();
      await restoreEngine().recoverInterruptedRestore();
      expectOldDbIntact();
    });

    test('nothing interrupted: changes nothing', () async {
      await restoreEngine().recoverInterruptedRestore();
      expectOldDbIntact();
    });

    test('a pre-restore copy without a staged key next to a live db is kept', () async {
      aside().writeAsStringSync('maybe the only copy');
      await restoreEngine().recoverInterruptedRestore();
      expect(aside().readAsStringSync(), 'maybe the only copy');
      expect(dbFile.readAsBytesSync(), oldDbBytes);
      expect(local.data[kDbKeyStorageKey], oldDbKey);
    });

    test('mid-rollback, staged key dropped: old db and old key', () async {
      killedAfter(3);
      dbFile.deleteSync();
      local.data.remove(RestoreEngine.stagingDbKeyStorageKey);
      await restoreEngine().recoverInterruptedRestore();
      expectOldDbIntact();
    });

    test('cleanup killed after the side asides went, before the main one: new db and new key', () async {
      killedAfter(4);
      File('${dbFile.path}-wal.pre-restore').deleteSync();
      await restoreEngine().recoverInterruptedRestore();
      expectNewDb();
    });

    test('a lone -wal aside next to the restored db is never moved in', () async {
      killedAfter(4);
      aside().deleteSync();
      await restoreEngine().recoverInterruptedRestore();
      expectNewDb();
      expect(File('${dbFile.path}-wal').existsSync(), isFalse);
    });

    test('a lone side aside next to a live db is not moved in', () async {
      File('${dbFile.path}-wal.pre-restore').writeAsStringSync('old wal');
      await restoreEngine().recoverInterruptedRestore();
      expect(File('${dbFile.path}-wal').existsSync(), isFalse);
      expectOldDbIntact();
    });

    test('an empty db created before recovery never costs the moved-aside one', () async {
      killedAfter(2);
      dbFile.writeAsBytesSync(const []);
      await restoreEngine().recoverInterruptedRestore();
      expect(aside().readAsBytesSync(), oldDbBytes);
      expect(local.data[kDbKeyStorageKey], oldDbKey);
      expect(local.data.containsKey(RestoreEngine.stagingDbKeyStorageKey), isFalse);
    });

    test('a completed restore needs no recovery', () async {
      await backupEngine().run(passwordRequired: false);
      await restoreEngine().restore(await candidate(), await keys()).toList();
      final key = local.data[kDbKeyStorageKey];
      final bytes = dbFile.readAsBytesSync();

      await restoreEngine().recoverInterruptedRestore();

      expect(local.data[kDbKeyStorageKey], key);
      expect(dbFile.readAsBytesSync(), bytes);
      expectNoLeftovers();
    });
  });

  test('a local I/O error while importing propagates instead of falling back', () async {
    await backupEngine().run(passwordRequired: false);
    await backupEngine().run(passwordRequired: false);
    db.importError = const FileSystemException('No space left on device');

    await expectLater(
      restoreEngine().restore(await candidate(), await keys()).toList(),
      throwsA(isA<FileSystemException>()),
    );

    expect(db.imports, 1);
    expectOldDbIntact();
    expect(closes, 0);
  });

  test('killed while files restore: boot recovery keeps the new db, flags it, and restore finishes it', () async {
    await backupEngine().run(passwordRequired: false);
    final id = (await sourceKey()).backupId;
    final c = await candidate();
    final k = await keys();
    store
      ..failPrefix = BackupPaths.file(id, '')
      ..failOnNth = 2
      ..onFail = () => local.dead = true;

    await expectLater(restoreEngine().restore(c, k).toList(), throwsA(anything));
    local.dead = false;
    expect(await restoreEngine().incompleteRestore(), id);

    await restoreEngine().recoverInterruptedRestore();

    expect(restoredTables()['records'], ['r1', 'r2']);
    expect(local.data[kDbKeyStorageKey], isNot(oldDbKey));
    expectNoLeftovers();
    expect(await restoreEngine().incompleteRestore(), id);
    expect(Directory('${workDir.path}/$id').existsSync(), isTrue, reason: 'download cache kept to finish');
    store.gets.clear();

    final events = await restoreEngine().restore(c, k).toList();

    expect(events.last, isA<RestoreDone>());
    expect(store.gets, isNot(contains(BackupPaths.db(id, 1))));
    expect(restoredTables()['records'], ['r1', 'r2']);
    expect(await vaultContents(vault), {'u1/a.pdf': 'alpha', 'u1/b.pdf': 'bravo', 'u2/c.pdf': 'charlie'});
    expect(local.data['balsm.backup.pending_takeover'], id);
    expect(await restoreEngine().incompleteRestore(), isNull);
    expectNoLeftovers();
  });

  group('recovery key', () {
    test('opens a backup whose key did not sync; a wrong one does not', () async {
      final made = await backupEngine().setRecoveryKey();
      await backupEngine().markRecoveryKeySaved();
      await backupEngine().run(passwordRequired: false);
      final c = await candidate();
      final e = restoreEngine();

      final asked = await e.resolveKey(c);
      expect(asked, isA<PasswordNeeded>());
      expect((asked as PasswordNeeded).recoveryKey, isTrue);
      expect(asked.password, isFalse);

      await expectLater(
        e.resolveKey(c, recoveryKey: RecoveryKey.generate()),
        throwsA(isA<RestoreWrongRecoveryKeyException>()),
      );
      final typed = RecoveryKey.tryParse(made.key.groups.join(' ').toLowerCase())!;
      final resolved = await e.resolveKey(c, recoveryKey: typed);
      expect((resolved as KeyResolved).keys.master, (await sourceKey()).master);
      expect(await e.preflight(c, resolved.keys), isNotEmpty);
    });

    test('a revoked key no longer opens it, and nothing then can', () async {
      final made = await backupEngine().setRecoveryKey();
      await backupEngine().markRecoveryKeySaved();
      await backupEngine().run(passwordRequired: false);
      await backupEngine().revokeRecoveryKey();
      final c = await candidate();
      expect(await restoreEngine().resolveKey(c), isA<Unrecoverable>());
      expect(await restoreEngine().resolveKey(c, recoveryKey: made.key), isA<Unrecoverable>());
    });

    test('a backup with a password and a recovery key asks for either', () async {
      await backupEngine().setPassword('correct horse');
      await backupEngine().setRecoveryKey();
      await backupEngine().markRecoveryKeySaved();
      await backupEngine().run(passwordRequired: true);
      final asked = await restoreEngine().resolveKey(await candidate()) as PasswordNeeded;
      expect(asked.password, isTrue);
      expect(asked.recoveryKey, isTrue);
    });
  });

  test("a restore drops this phone's stale recovery-key record for that backup", () async {
    await backupEngine().run(passwordRequired: false);
    final id = (await sourceKey()).backupId;
    local.data[BackupEngine.recoveryKeyStorageKey] = jsonEncode({'backupId': id, 'revoked': true});
    await restoreEngine().restore(await candidate(), await keys()).toList();
    expect(local.data.containsKey(BackupEngine.recoveryKeyStorageKey), isFalse);
  });

  group('restoring an older copy', () {
    Future<void> twoDays() async {
      await backupEngine(at: DateTime(2026, 12, 1, 22)).run(passwordRequired: false);
      sourceDb.tables = {
        'records': ['r1', 'r2', 'r3'],
      };
      await backupEngine(at: DateTime(2026, 12, 2, 22)).run(passwordRequired: false);
    }

    test('restores the copy asked for, not the newest', () async {
      await twoDays();
      final events = await restoreEngine().restore(await candidate(), await keys(), generation: 1).toList();
      expect(events.last, isA<RestoreDone>());
      expect(restoredTables()['records'], ['r1', 'r2']);
      expect(local.data.containsKey(RestoreEngine.restoreGenerationStorageKey), isFalse);
      expectNoLeftovers();
    });

    test('a copy that does not open is not swapped for another one', () async {
      await twoDays();
      final id = (await sourceKey()).backupId;
      store.objects[BackupPaths.db(id, 1)] = Uint8List.fromList(utf8.encode('not a snapshot'));
      await expectLater(
        restoreEngine().restore(await candidate(), await keys(), generation: 1).toList(),
        throwsStateError,
      );
      expectOldDbIntact();
    });

    test('finishing a cut-short restore whose copy is gone since: the newest copy', () async {
      await twoDays();
      final c = await candidate();
      local.data[RestoreEngine.restoreIncompleteStorageKey] = c.backupId;
      local.data[RestoreEngine.restoreGenerationStorageKey] = '99';
      await restoreEngine().restore(c, await keys()).toList();
      expect(restoredTables()['records'], ['r1', 'r2', 'r3']);
    });

    test('a copy history no longer has is reported, nothing written', () async {
      await twoDays();
      await expectLater(
        restoreEngine().preflight(await candidate(), await keys(), generation: 99),
        throwsA(isA<RestoreVersionGoneException>()),
      );
      await expectLater(
        restoreEngine().restore(await candidate(), await keys(), generation: 99).toList(),
        throwsA(isA<RestoreVersionGoneException>()),
      );
      expectOldDbIntact();
    });

    test('finishing one cut short restores the same older copy', () async {
      await twoDays();
      final c = await candidate();
      final k = await keys();
      final id = c.backupId;
      // Cut short while files restore.
      store
        ..failPrefix = BackupPaths.file(id, '')
        ..failOnNth = 1
        ..onFail = () => local.dead = true;
      await expectLater(restoreEngine().restore(c, k, generation: 1).toList(), throwsA(anything));
      local.dead = false;
      expect(local.data[RestoreEngine.restoreIncompleteStorageKey], id);
      expect(local.data[RestoreEngine.restoreGenerationStorageKey], '1');
      await restoreEngine().recoverInterruptedRestore();

      // Finished later without naming the copy.
      await restoreEngine().restore(c, k).toList();
      expect(restoredTables()['records'], ['r1', 'r2']);
      expect(local.data.containsKey(RestoreEngine.restoreGenerationStorageKey), isFalse);
    });
  });

  group("add what's missing (merge)", () {
    late AppDatabase live;
    late AppDatabase staged;
    late List<String> openedKeys;

    RestoreEngine mergeEngine() => RestoreEngine(
          store: store,
          keyVault: keyVault,
          local: local,
          vault: vault,
          db: db,
          workDir: workDir,
          dbFile: dbFile,
          closeDb: () async => closes++,
          appSchemaVersion: 7,
          freeBytes: () async => free,
          lockFile: lockFile,
          liveDb: () => live,
          openStaged: (file, keyHex) async {
            expect(file.existsSync(), isTrue, reason: 'the snapshot is staged before it is opened');
            openedKeys.add(keyHex);
            return staged;
          },
        );

    Future<void> seed(AppDatabase db, List<String> meds) async {
      await db.customStatement(
        "INSERT INTO health_profile (id, user_id, is_self, updated_at) VALUES ('p1', 'u1', 1, 't')",
      );
      for (final m in meds) {
        await db.customStatement(
          'INSERT INTO medications (id, user_id, health_profile_id, name, schedule_type, schedule_config, start_date) '
          "VALUES (?, 'u1', 'p1', 'n', 'daily', '{}', 't')",
          [m],
        );
      }
    }

    setUp(() async {
      live = AppDatabase(NativeDatabase.memory());
      staged = AppDatabase(NativeDatabase.memory());
      openedKeys = [];
      await seed(live, ['m1']);
      await seed(staged, ['m1', 'm2']);
      await backupEngine().run(passwordRequired: false);
    });

    tearDown(() async {
      await live.close();
    });

    test("adds the rows and the account's files the phone lacks; the database file is never swapped", () async {
      // The phone already has its own a.pdf: it is kept as it is.
      await vault.save('a.pdf', bytesOf('phone copy'), scope: u1);

      final events =
          await mergeEngine().merge(await candidate(), await keys(), into: const MergeOwnAccount('u1')).toList();

      expect(events.last, isA<RestoreDone>());
      expect(
        (await live.customSelect('SELECT id FROM medications ORDER BY id').get()).map((r) => r.data['id']),
        ['m1', 'm2'],
      );
      expect(await vaultContents(vault), {'u1/a.pdf': 'phone copy', 'u1/b.pdf': 'bravo'});
      expect(closes, 0);
      expectOldDbIntact();
      expect(openedKeys.single, matches(RegExp(r'^[0-9a-f]{64}$')));
      expect(local.data.containsKey(RestoreEngine.restoreIncompleteStorageKey), isFalse);
      expect(local.data.containsKey(BackupEngine.pendingTakeoverStorageKey), isFalse);
      expect(Directory('${workDir.path}/${(await sourceKey()).backupId}.merge').existsSync(), isFalse);
    });

    test("someone else's backup: their files go to the phone's account", () async {
      await mergeEngine()
          .merge(
            await candidate(),
            await keys(),
            into: const MergeAsSeparateProfile(from: 'u2', to: 'me', displayName: 'Name'),
          )
          .toList();
      expect(await vaultContents(vault), {'me/c.pdf': 'charlie'});
    });

    test('waits for nothing and writes nothing while a backup holds the lock', () async {
      final held = BackupRunLock(lockFile);
      expect(await held.tryAcquire(), isTrue);
      await expectLater(
        mergeEngine().merge(await candidate(), await keys(), into: const MergeOwnAccount('u1')).toList(),
        throwsA(isA<BackupBusyException>()),
      );
      await held.release();
      expect(await live.customSelect('SELECT id FROM medications').get(), hasLength(1));
      expect(await vault.listAll(), isEmpty);
    });

    test('a replace cut short blocks it (boot recovery first)', () async {
      File('${dbFile.path}.pre-restore').writeAsBytesSync(oldDbBytes);
      await expectLater(
        mergeEngine().merge(await candidate(), await keys(), into: const MergeOwnAccount('u1')).toList(),
        throwsA(isA<RestoreInterruptedException>()),
      );
      File('${dbFile.path}.pre-restore').deleteSync();
    });

    test('not set up: throws before anything is read', () async {
      await expectLater(
        restoreEngine().merge(await candidate(), await keys(), into: const MergeOwnAccount('u1')).toList(),
        throwsUnsupportedError,
      );
    });
  });
}
