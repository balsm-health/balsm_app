import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:core/core.dart';
import 'package:flutter_test/flutter_test.dart';

import 'fakes/in_memory_backup_store.dart';

/// Backup history, the recovery key and the weekly health check, on the
/// engine (`backup_engine_test.dart` covers the rest).
class _MemKeychain extends SecureStorageWrapper {
  final Map<String, String> data = {};
  @override
  Future<String?> readToken(String key) async => data[key];
  @override
  Future<void> writeToken(String key, String value) async => data[key] = value;
  @override
  Future<void> deleteToken(String key) async => data.remove(key);
}

/// Core host tests have no SQLCipher: a snapshot "opens" unless it was made
/// unreadable.
class _FakeSnapshotter implements DbSnapshotter {
  _FakeSnapshotter(this.dir);

  final Directory dir;
  int exports = 0;
  bool opens = true;

  @override
  Future<File> export(Uint8List snapshotKey, {Set<String> excludeOwners = const {}}) async {
    exports++;
    final f = File('${dir.path}/snap.db');
    await f.writeAsBytes(List<int>.generate(64, (i) => (i + exports) & 0xff));
    return f;
  }

  @override
  Future<bool> canOpen(Uint8List snapshotBytes, Uint8List snapshotKey) async => opens;

  @override
  Future<int> sourceBytes() async => 100;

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

ManifestGeneration _gen(int n, DateTime? at, {bool beforeRestore = false}) => ManifestGeneration(
      generation: n,
      dbObject: '$n',
      dbBytes: 10,
      schemaVersion: 1,
      files: const {},
      createdAt: at,
      beforeRestore: beforeRestore,
    );

void main() {
  late Directory root;
  late Directory temp;
  late EncryptedFileStore vault;
  late InMemoryBackupStore store;
  late _MemKeychain local;
  late BackupKeyVault keyVault;
  late _FakeSnapshotter db;

  const u1 = UserId.value('u1');
  const u2 = UserId.value('u2');
  Future<List<int>> keyFor(UserId u) async => List<int>.generate(32, (i) => (i + u.value.length) & 0xff);
  Uint8List bytesOf(String s) => Uint8List.fromList(s.codeUnits);

  BackupEngine engine({DateTime? at, String installId = 'install-a', _MemKeychain? keychain}) => BackupEngine(
        store: store,
        keyVault: keychain == null ? keyVault : BackupKeyVault(local: keychain),
        db: db,
        vault: vault,
        accounts: _Accounts(),
        device: DeviceIdentity(installId: installId, model: 'Pixel 9', platform: 'android', appVersion: '1.2.3'),
        local: keychain ?? local,
        freeBytes: () async => 1 << 30,
        schemaVersion: 1,
        lockFile: File('${temp.path}/run.lock'),
        now: at == null ? null : () => at,
      );

  Future<String> backupId() async => (await keyVault.read())!.backupId;

  /// Makes a key and confirms it was saved: only then does it open the backup.
  Future<NewRecoveryKey> saved(BackupEngine e) async {
    final made = await e.setRecoveryKey();
    await e.markRecoveryKeySaved();
    return made;
  }

  Future<BackupKeys> keys() async => BackupKeys((await keyVault.read())!.master);
  Future<BackupManifest> manifest() async =>
      ManifestCodec.decode(store.objects[BackupPaths.manifest(await backupId())]!, await (await keys()).manifestKey());
  Set<String> under(String prefix) => store.objects.keys.where((k) => k.startsWith(prefix)).toSet();

  setUp(() async {
    root = await Directory.systemTemp.createTemp('history_root');
    temp = await Directory.systemTemp.createTemp('history_tmp');
    vault = EncryptedFileStore(root: root, activeUser: () => u1, keyFor: keyFor);
    store = InMemoryBackupStore();
    local = _MemKeychain();
    keyVault = BackupKeyVault(local: local);
    db = _FakeSnapshotter(temp);
    await vault.save('a.pdf', bytesOf('alpha'), scope: u1);
    await vault.save('c.pdf', bytesOf('charlie'), scope: u2);
  });

  tearDown(() async {
    await root.delete(recursive: true);
    await temp.delete(recursive: true);
  });

  group('retainGenerations', () {
    final now = DateTime(2026, 12, 8, 21);

    test('daily runs for 10 weeks end with a copy a day for 7 days and one a week for 4 weeks', () {
      // Applied run by run, as the engine does: each run keeps what the last
      // one kept, minus what aged out.
      var kept = <ManifestGeneration>[];
      final start = DateTime(2026, 9, 1, 23);
      for (var d = 0; d < 70; d++) {
        final at = start.add(Duration(days: d));
        kept = retainGenerations([_gen(d + 1, at), ...kept], at);
      }
      final last = start.add(const Duration(days: 69));
      final ages = kept.map((g) => last.difference(g.createdAt!).inDays).toList();
      expect(ages.take(7), [0, 1, 2, 3, 4, 5, 6]);
      final weekly = ages.skip(7).toList();
      expect(weekly, hasLength(4));
      // The newest that aged out of the daily copies, then one per calendar
      // week before it, each the week's Saturday copy (its newest), the
      // oldest inside the window.
      expect(weekly.first, 7);
      expect([weekly[2] - weekly[1], weekly[3] - weekly[2]], [7, 7]);
      expect(kept.skip(8).every((g) => g.createdAt!.weekday == DateTime.saturday), isTrue);
      expect(weekly.last, lessThan(kHistoryWindowDays));
    });

    test('nothing older than 35 days is kept, except as one of the two newest', () {
      final kept = retainGenerations(
        [
          _gen(3, now.subtract(const Duration(days: 40))),
          _gen(2, now.subtract(const Duration(days: 50))),
          _gen(1, now.subtract(const Duration(days: 60))),
        ],
        now,
      );
      expect(kept.map((g) => g.generation), [3, 2]);
    });

    test('an old two-generation manifest (no dates) keeps both, then ages out', () {
      final legacy = [_gen(2, null), _gen(1, null)];
      expect(retainGenerations(legacy, now).map((g) => g.generation), [2, 1]);
      final next = retainGenerations([_gen(3, now), ...legacy], now);
      expect(next.map((g) => g.generation), [3, 2]);
    });

    test('a copy saved before a restore stays its whole window, even beside a later one that day', () {
      final kept = retainGenerations(
        [
          _gen(4, now),
          _gen(3, now.subtract(const Duration(hours: 1))),
          _gen(2, now.subtract(const Duration(hours: 2)), beforeRestore: true),
          _gen(1, now.subtract(const Duration(hours: 3))),
        ],
        now,
      );
      expect(kept.map((g) => g.generation), [4, 3, 2]);
      final later = retainGenerations(
        [_gen(5, now.add(const Duration(days: 20))), _gen(2, now, beforeRestore: true)],
        now.add(const Duration(days: 20)),
      );
      expect(later.map((g) => g.generation), [5, 2]);
      expect(
        retainGenerations(
          [
            _gen(9, now.add(const Duration(days: 40))),
            _gen(8, now.add(const Duration(days: 39))),
            _gen(2, now, beforeRestore: true),
          ],
          now.add(const Duration(days: 40)),
        ).map((g) => g.generation),
        [9, 8],
      );
    });

    test('a date in the future (clock moved back) counts as today', () {
      final kept = retainGenerations(
        [_gen(3, now.add(const Duration(days: 3))), _gen(2, now.subtract(const Duration(days: 1))), _gen(1, now)],
        now,
      );
      expect(kept.map((g) => g.generation), [3, 2]);
    });
  });

  group('history', () {
    test('runs on 12 days keep a copy a day for 7 days, and the files they need', () async {
      final start = DateTime(2026, 11, 20, 23);
      for (var d = 0; d < 12; d++) {
        if (d == 5) await vault.save('d$d.pdf', bytesOf('day $d'), scope: u1);
        await engine(at: start.add(Duration(days: d))).run(passwordRequired: false);
      }
      final m = await manifest();
      final id = await backupId();
      // The last 7 days, then the newest of each older calendar week.
      expect(m.generations.take(7).map((g) => g.generation), [12, 11, 10, 9, 8, 7, 6]);
      expect(m.generations.skip(7).every((g) => g.generation < 6), isTrue);
      expect(under('backup/$id/db/'), m.generations.map((g) => BackupPaths.db(id, g.generation)).toSet());
      // The file added on day 5 is referenced by the newer copies; the older
      // copies' files are all still there.
      final needed = m.generations.expand((g) => g.files.values).map((f) => BackupPaths.file(id, f.objectName));
      expect(needed.every(store.objects.containsKey), isTrue);
      expect(m.generations.first.createdAt, start.add(const Duration(days: 11)).toUtc());
      expect(m.generations.first.deviceModel, 'Pixel 9');
    });

    test('a deleted file stays in the cloud while a kept copy still needs it', () async {
      final day = DateTime(2026, 12, 1, 22);
      await engine(at: day).run(passwordRequired: false);
      final id = await backupId();
      final alpha = (await manifest()).generations.first.files['u1/a.pdf']!.objectName;
      await vault.delete((await vault.listAll()).firstWhere((f) => f.fileName == 'a.pdf').path, scope: u1);
      await engine(at: day.add(const Duration(days: 1))).run(passwordRequired: false);
      await engine(at: day.add(const Duration(days: 2))).run(passwordRequired: false);
      expect(store.objects.containsKey(BackupPaths.file(id, alpha)), isTrue);
      // Past the window, nothing needs it any more.
      await engine(at: day.add(const Duration(days: 40))).run(passwordRequired: false);
      await engine(at: day.add(const Duration(days: 41))).run(passwordRequired: false);
      expect(store.objects.containsKey(BackupPaths.file(id, alpha)), isFalse);
    });

    test('owed erasure keeps no history at all', () async {
      final day = DateTime(2026, 12, 1, 22);
      for (var d = 0; d < 4; d++) {
        await engine(at: day.add(Duration(days: d))).run(passwordRequired: false);
      }
      await vault.deleteOwnerFiles(owner: 'u2');
      await engine(at: day.add(const Duration(days: 4))).run(passwordRequired: false, purgeAccounts: {'u2'});
      final id = await backupId();
      expect((await manifest()).generations.map((g) => g.generation), [5]);
      expect(under('backup/$id/db/'), {BackupPaths.db(id, 5)});
    });

    test('once the erasure is confirmed, history is kept again', () async {
      final day = DateTime(2026, 12, 1, 22);
      await engine(at: day).run(passwordRequired: false, purgeAccounts: {'u2'});
      await engine(at: day.add(const Duration(days: 1))).run(passwordRequired: false, purgeAccounts: {'u2'});
      expect((await manifest()).generations.map((g) => g.generation), [2]);
      await engine(at: day.add(const Duration(days: 2))).run(
        passwordRequired: false,
        purgeAccounts: {'u2'},
        keepHistory: true,
      );
      expect((await manifest()).generations.map((g) => g.generation), [3, 2]);
    });

    test('history() lists every kept copy, newest first, with size and phone', () async {
      final day = DateTime(2026, 12, 1, 22);
      await engine(at: day).run(passwordRequired: false);
      await engine(at: day.add(const Duration(days: 1))).run(passwordRequired: false, beforeRestore: true);
      final versions = await engine().history();
      expect(versions.map((v) => v.generation), [2, 1]);
      expect(versions.first.latest, isTrue);
      expect(versions.first.beforeRestore, isTrue);
      expect(versions.last.latest, isFalse);
      expect(versions.last.createdAt, day.toUtc());
      expect(versions.first.sizeBytes, greaterThan(64));
      expect(versions.first.deviceModel, 'Pixel 9');
    });

    test('the copy about to be restored is never dropped by the run that saves the phone first', () async {
      final day = DateTime(2026, 12, 1, 9);
      await engine(at: day).run(passwordRequired: false);
      await engine(at: day.add(const Duration(hours: 1))).run(passwordRequired: false);
      await engine(at: day.add(const Duration(hours: 2))).run(passwordRequired: false);
      // History lists 3 and 2 (the two newest); 2 is picked to restore.
      expect((await engine().history()).map((v) => v.generation), [3, 2]);
      await engine(at: day.add(const Duration(hours: 3))).run(
        passwordRequired: false,
        beforeRestore: true,
        keepGeneration: 2,
      );
      final m = await manifest();
      expect(m.generations.map((g) => g.generation), [4, 3, 2]);
      expect(store.objects.containsKey(BackupPaths.db(await backupId(), 2)), isTrue);
    });

    test('history() is empty before the first backup', () async {
      expect(await engine().history(), isEmpty);
    });

    test('a manifest written before history (two undated generations) still decodes and lists', () async {
      await engine().run(passwordRequired: false);
      final m = await manifest();
      final legacyGen = ManifestGeneration(
        generation: 7,
        dbObject: m.generations.first.dbObject,
        dbBytes: 1,
        schemaVersion: 1,
        files: m.generations.first.files,
      );
      final bytes = await ManifestCodec.encode(
        BackupManifest(header: m.header, accounts: m.accounts, generations: [legacyGen]),
        await (await keys()).manifestKey(),
      );
      // The JSON an older app wrote has none of the new keys.
      final body = jsonEncode(legacyGen.toJson());
      expect(body.contains('createdAt'), isFalse);
      store.objects[BackupPaths.manifest(await backupId())] = bytes;
      final versions = await engine().history();
      expect(versions.single.createdAt, m.header.createdAt);
      expect(versions.single.beforeRestore, isFalse);
    });
  });

  group('recovery key', () {
    test('a new key opens the backup; the plain key is never stored', () async {
      final e = engine();
      await e.run(passwordRequired: false);
      final made = await saved(e);
      final slot = (await manifest()).header.recoveryKey!;
      expect(await unwrapMaster(slot, made.key.value), (await keyVault.read())!.master);
      expect(local.data.values.any((v) => v.contains(made.key.value)), isFalse);
      expect(store.objects.values.any((b) => utf8.decode(b, allowMalformed: true).contains(made.key.value)), isFalse);
      expect((await e.recoveryKeyStatus()).set, isTrue);
      expect((await e.recoveryKeyStatus()).savedAt, isNotNull);
    });

    test('a wrong key does not open it', () async {
      final e = engine();
      await e.run(passwordRequired: false);
      await saved(e);
      final slot = (await manifest()).header.recoveryKey!;
      final other = RecoveryKey.generate();
      await expectLater(unwrapMaster(slot, other.value), throwsA(isA<BackupDecryptException>()));
    });

    test('making a new key replaces the old one, which stops working', () async {
      final e = engine();
      await e.run(passwordRequired: false);
      final first = await saved(e);
      final second = await saved(e);
      final slot = (await manifest()).header.recoveryKey!;
      await expectLater(unwrapMaster(slot, first.key.value), throwsA(isA<BackupDecryptException>()));
      expect(await unwrapMaster(slot, second.key.value), (await keyVault.read())!.master);
    });

    test('revoked: the slot goes and later runs do not bring it back', () async {
      final e = engine();
      await e.run(passwordRequired: false);
      await saved(e);
      await e.revokeRecoveryKey();
      expect((await manifest()).header.recoveryKey, isNull);
      await e.run(passwordRequired: false);
      expect((await manifest()).header.recoveryKey, isNull);
      expect((await e.recoveryKeyStatus()).set, isFalse);
    });

    test('a key made but never confirmed saved does not replace the saved one', () async {
      final e = engine();
      await e.run(passwordRequired: false);
      final first = await saved(e);
      final unseen = await e.setRecoveryKey();
      await e.run(passwordRequired: false);
      final slot = (await manifest()).header.recoveryKey!;
      expect(await unwrapMaster(slot, first.key.value), isNotNull);
      await expectLater(unwrapMaster(slot, unseen.key.value), throwsA(isA<BackupDecryptException>()));
      // A key made but not saved, with none before: no slot at all.
      local.data.remove(BackupEngine.recoveryKeyStorageKey);
      await e.revokeRecoveryKey();
      await e.setRecoveryKey();
      await e.run(passwordRequired: false);
      expect((await manifest()).header.recoveryKey, isNull);
    });

    test('a revoke whose manifest rewrite failed is finished by the next run', () async {
      final e = engine();
      await e.run(passwordRequired: false);
      await saved(e);
      store.failNextPutAt('backup/', const BackupUnavailableException('offline'));
      await e.revokeRecoveryKey();
      expect((await manifest()).header.recoveryKey, isNotNull);
      await e.run(passwordRequired: false);
      expect((await manifest()).header.recoveryKey, isNull);
    });

    test('saved before the first backup (or while offline): the next run puts it in', () async {
      final e = engine();
      final made = await saved(e);
      await e.run(passwordRequired: false);
      expect(await unwrapMaster((await manifest()).header.recoveryKey!, made.key.value), isNotNull);
    });

    test('a password change keeps the recovery key', () async {
      final e = engine();
      await e.run(passwordRequired: false);
      final made = await saved(e);
      await e.setPassword('correct horse');
      final h = (await manifest()).header;
      expect(h.wrappedKey, isNotNull);
      expect(await unwrapMaster(h.recoveryKey!, made.key.value), (await keyVault.read())!.master);
    });

    test('saved: the date is recorded on this phone', () async {
      final at = DateTime.utc(2026, 12, 3, 9);
      final e = engine(at: at);
      await e.run(passwordRequired: false);
      await e.setRecoveryKey();
      expect((await e.markRecoveryKeySaved())?.at, at);
      expect((await e.recoveryKeyStatus()).savedAt, at);
      expect(await e.markRecoveryKeySaved(), isNull, reason: 'nothing waiting any more');
    });

    test('only the owner changes it', () async {
      await engine().run(passwordRequired: false);
      final other = _MemKeychain()..data.addAll(local.data);
      await expectLater(engine(installId: 'install-b', keychain: other).setRecoveryKey(), throwsStateError);
    });

    test("a takeover keeps the previous owner's key in the header", () async {
      final a = engine();
      await a.run(passwordRequired: false);
      final made = await saved(a);
      final other = _MemKeychain()
        ..data['balsm.backup.bmk'] = local.data['balsm.backup.bmk']!
        ..data['balsm.backup.id'] = local.data['balsm.backup.id']!;
      await engine(installId: 'install-b', keychain: other).run(passwordRequired: false, takeOver: true);
      expect(await unwrapMaster((await manifest()).header.recoveryKey!, made.key.value), isNotNull);
    });

    test('this phone forgets its record once another phone owns the backup', () async {
      final a = engine();
      await a.run(passwordRequired: false);
      await saved(a);
      final other = _MemKeychain()
        ..data['balsm.backup.bmk'] = local.data['balsm.backup.bmk']!
        ..data['balsm.backup.id'] = local.data['balsm.backup.id']!;
      await engine(installId: 'install-b', keychain: other).run(passwordRequired: false, takeOver: true);
      expect(await a.run(passwordRequired: false), isA<BackupOwnedElsewhere>());
      expect(local.data.containsKey(BackupEngine.recoveryKeyStorageKey), isFalse);
    });

    test('deleteAll and startSeparateBackup drop the record', () async {
      final e = engine();
      await e.run(passwordRequired: false);
      await saved(e);
      await e.startSeparateBackup();
      expect(local.data.containsKey(BackupEngine.recoveryKeyStorageKey), isFalse);
      await saved(e);
      await e.deleteAll();
      expect(local.data.containsKey(BackupEngine.recoveryKeyStorageKey), isFalse);
    });
  });

  group('RecoveryKey', () {
    test('24 characters in six groups of four, from the unambiguous alphabet', () {
      final k = RecoveryKey.generate();
      expect(k.value, matches(RegExp(r'^[0-9A-HJKMNP-TV-Z]{24}$')));
      expect(k.grouped, matches(RegExp(r'^([0-9A-Z]{4}-){5}[0-9A-Z]{4}$')));
      expect(k.toString(), isNot(contains(k.value)));
    });

    test('keys differ (120 random bits each)', () {
      final keys = List.generate(200, (_) => RecoveryKey.generate().value).toSet();
      expect(keys, hasLength(200));
    });

    test('typed with dashes, spaces, lower case or look-alike letters, it is the same key', () {
      final k = RecoveryKey.generate();
      final typed = k.groups.join(' ').toLowerCase().replaceAll('0', 'o').replaceAll('1', 'l');
      expect(RecoveryKey.tryParse(typed)?.value, k.value);
      expect(RecoveryKey.tryParse(k.grouped)?.value, k.value);
    });

    test('too short, too long or with other characters is not a key', () {
      expect(RecoveryKey.tryParse('K7QM-4XD2-9HRT-P6VA-3LNE'), isNull);
      expect(RecoveryKey.tryParse('K7QM-4XD2-9HRT-P6VA-3LNE-W8BCX'), isNull);
      expect(RecoveryKey.tryParse('K7QM-4XD2-9HRT-P6VA-3LNE-W8B!'), isNull);
      expect(RecoveryKey.tryParse('K7QM-4XD2-9HRT-P6VA-3LNE-W8BU'), isNull);
    });
  });

  group('verify', () {
    test('restorable when the manifest, the newest snapshot and every file are there', () async {
      await engine().run(passwordRequired: false);
      expect(await engine().verify(), BackupHealth.restorable);
    });

    test('a problem when a file object is missing', () async {
      await engine().run(passwordRequired: false);
      final id = await backupId();
      store.objects.remove(under('backup/$id/files/').first);
      expect(await engine().verify(), BackupHealth.problem);
    });

    test('a problem when the snapshot does not open, or is gone', () async {
      await engine().run(passwordRequired: false);
      db.opens = false;
      expect(await engine().verify(), BackupHealth.problem);
      db.opens = true;
      final id = await backupId();
      store.objects.removeWhere((k, _) => k.startsWith('backup/$id/db/'));
      expect(await engine().verify(), BackupHealth.problem);
    });

    test('a problem when the manifest does not decrypt', () async {
      await engine().run(passwordRequired: false);
      final path = BackupPaths.manifest(await backupId());
      final bytes = store.objects[path]!;
      bytes[bytes.length - 1] ^= 0xff;
      expect(await engine().verify(), BackupHealth.problem);
    });

    test('null with no backup; a store failure throws (the check was not made)', () async {
      expect(await engine().verify(), isNull);
      await engine().run(passwordRequired: false);
      final failing = _FailingGets()..objects.addAll(store.objects);
      store = failing;
      await expectLater(engine().verify(), throwsA(isA<BackupUnavailableException>()));
    });
  });
}

class _FailingGets extends InMemoryBackupStore {
  @override
  Future<Uint8List?> get(String path) async => throw const BackupUnavailableException('offline');
}
