import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:app/balsm_app/backup/backup_wiring.dart' show openStagedSnapshot;
import 'package:core/core.dart';
import 'package:core/src/db/db_key.dart';
import 'package:drift/drift.dart' show driftRuntimeOptions;
import 'package:flutter_test/flutter_test.dart';

class _MemKeychain extends SecureStorageWrapper {
  final Map<String, String> data = {};
  @override
  Future<String?> readToken(String key) async => data[key];
  @override
  Future<void> writeToken(String key, String value) async => data[key] = value;
  @override
  Future<void> deleteToken(String key) async => data.remove(key);
}

class _MemStore implements BackupStore {
  final Map<String, Uint8List> objects = {};
  @override
  Future<void> put(String path, Uint8List bytes) async => objects[path] = Uint8List.fromList(bytes);
  @override
  Future<Uint8List?> get(String path) async => objects[path];
  @override
  Future<Set<String>> list(String prefix) async => objects.keys.where((k) => k.startsWith(prefix)).toSet();
  @override
  Future<void> delete(String path) async => objects.remove(path);
  @override
  Future<void> deletePrefix(String prefix) async => objects.removeWhere((k, _) => k.startsWith(prefix));
  @override
  Future<void> close() async {}
}

class _Accounts implements BackupAccountsReader {
  @override
  Future<List<ManifestAccount>> accounts() async =>
      const [ManifestAccount(id: 'u1', type: 'device_only', displayName: 'One')];
}

/// "Add what's missing" end to end with real SQLCipher (linked in `app/`):
/// back up a phone, then merge that backup into another phone that already
/// has part of the same journal. The staged snapshot is opened through the
/// app's own opener (`openStagedSnapshot`, which runs the schema upgrade).
/// Placeholder values only.
void main() {
  const u1 = UserId.value('u1');
  late Directory dir;
  // Several database files at once: intended.
  driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;

  setUp(() => dir = Directory.systemTemp.createTempSync('merge_round_trip'));
  tearDown(() => dir.deleteSync(recursive: true));

  Future<void> seed(
    AppDatabase db, {
    required String self,
    required List<String> meds,
    required List<String> doses,
  }) async {
    await db.customStatement(
      "INSERT INTO health_profile (id, user_id, is_self, updated_at) VALUES (?, 'u1', 1, 't')",
      [self],
    );
    for (final m in meds) {
      await db.customStatement(
        'INSERT INTO medications (id, user_id, health_profile_id, name, schedule_type, schedule_config, start_date) '
        "VALUES (?, 'u1', ?, 'n', 'daily', '{}', 't')",
        [m, self],
      );
    }
    for (final d in doses) {
      await db.customStatement(
        "INSERT INTO dose_events (id, medication_id, scheduled_at, recorded_at, outcome) VALUES (?, 'm1', 't', 't', 'taken')",
        [d],
      );
    }
  }

  test('merges the rows and files the phone lacks into its open database; nothing is replaced', () async {
    // The old phone: profile p-old, medicines m1 + m2, doses d1 + d2, two files.
    final oldDir = Directory('${dir.path}/old')..createSync();
    final oldDbFile = File('${oldDir.path}/$kDbFileName');
    final oldKeychain = _MemKeychain();
    final oldDb = AppDatabase.openKeyed(oldDbFile.path, generateDbKeyHex());
    addTearDown(oldDb.close);
    await seed(oldDb, self: 'p-old', meds: ['m1', 'm2'], doses: ['d1', 'd2']);
    final oldVault = EncryptedFileStore.withKeychainKey(
      root: Directory('${oldDir.path}/$kVaultDirName'),
      activeUser: () => u1,
      keychain: oldKeychain,
    );
    await oldVault.save('a.pdf', Uint8List.fromList(utf8.encode('alpha')), scope: u1);
    await oldVault.save('b.pdf', Uint8List.fromList(utf8.encode('bravo')), scope: u1);

    final store = _MemStore();
    final oldSnapshotter = DbSnapshotter(oldDb, dbFile: oldDbFile, tempDir: Directory('${oldDir.path}/tmp'));
    final backup = BackupEngine(
      store: store,
      keyVault: BackupKeyVault(local: oldKeychain),
      db: oldSnapshotter,
      vault: oldVault,
      accounts: _Accounts(),
      device: const DeviceIdentity(installId: 'old', model: 'Pixel 7', platform: 'android', appVersion: '1.0'),
      local: oldKeychain,
      freeBytes: () async => 1 << 30,
      schemaVersion: oldDb.schemaVersion,
      lockFile: File('${oldDir.path}/run.lock'),
    );
    expect(await backup.run(passwordRequired: false), isA<BackupCompleted>());
    // The weekly check opens the real SQLCipher snapshot.
    expect(await backup.verify(), BackupHealth.restorable);

    // This phone: the same account started fresh (its own self profile),
    // already has m1 + d1 and its own a.pdf.
    final newDir = Directory('${dir.path}/new')..createSync();
    final newDbFile = File('${newDir.path}/$kDbFileName');
    final newKeychain = _MemKeychain()..data[kDbKeyStorageKey] = generateDbKeyHex();
    final live = AppDatabase.openKeyed(newDbFile.path, newKeychain.data[kDbKeyStorageKey]!);
    addTearDown(live.close);
    await seed(live, self: 'p-new', meds: ['m1'], doses: ['d1']);
    final newVault = EncryptedFileStore.withKeychainKey(
      root: Directory('${newDir.path}/$kVaultDirName'),
      activeUser: () => null,
      keychain: newKeychain,
    );
    await newVault.save('a.pdf', Uint8List.fromList(utf8.encode('phone copy')), scope: u1);
    final newKeyVault = BackupKeyVault(local: newKeychain);
    await newKeyVault.write((await BackupKeyVault(local: oldKeychain).read())!);

    final engine = RestoreEngine(
      store: store,
      keyVault: newKeyVault,
      local: newKeychain,
      vault: newVault,
      db: DbSnapshotter(live, dbFile: newDbFile, tempDir: Directory('${newDir.path}/tmp')),
      workDir: Directory('${newDir.path}/restore'),
      dbFile: newDbFile,
      closeDb: () async => fail('a merge never closes the database'),
      appSchemaVersion: live.schemaVersion,
      freeBytes: () async => 1 << 30,
      lockFile: File('${newDir.path}/run.lock'),
      liveDb: () => live,
      openStaged: openStagedSnapshot,
    );
    final candidate = (await engine.discover()).single;
    final keys = (await engine.resolveKey(candidate) as KeyResolved).keys;
    final events = await engine.merge(candidate, keys, into: const MergeOwnAccount('u1')).toList();
    expect(events.last, isA<RestoreDone>());

    Future<List<Object?>> column(String sql) async =>
        (await live.customSelect(sql).get()).map((r) => r.data.values.first).toList();
    expect(await column('SELECT id FROM health_profile'), ['p-new']);
    expect(await column('SELECT id FROM medications ORDER BY id'), ['m1', 'm2']);
    expect(await column('SELECT health_profile_id FROM medications ORDER BY id'), ['p-new', 'p-new']);
    expect(await column('SELECT id FROM dose_events ORDER BY id'), ['d1', 'd2']);

    Future<String> read(String name) async => utf8.decode((await newVault.read('$name.enc', scope: u1))!);
    expect(await read('a.pdf'), 'phone copy');
    expect(await read('b.pdf'), 'bravo');
    // The phone's own database file stayed in place, and nothing is aside.
    expect(newDbFile.existsSync(), isTrue);
    expect(File('${newDbFile.path}.pre-restore').existsSync(), isFalse);
    expect(newKeychain.data.containsKey(BackupEngine.pendingTakeoverStorageKey), isFalse);
    expect(Directory('${newDir.path}/restore').listSync(), isEmpty);
  });

  test('canOpen: a snapshot opens with its key, not with another, and leaves no file behind', () async {
    final dbFile = File('${dir.path}/$kDbFileName');
    final db = AppDatabase.openKeyed(dbFile.path, generateDbKeyHex());
    addTearDown(db.close);
    await db.customSelect('SELECT 1').get();
    final tmp = Directory('${dir.path}/tmp');
    final snapshotter = DbSnapshotter(db, dbFile: dbFile, tempDir: tmp);
    final key = Uint8List.fromList(List<int>.generate(32, (i) => i));
    final snap = await snapshotter.export(key);
    final bytes = await snap.readAsBytes();
    await snap.delete();

    expect(await snapshotter.canOpen(bytes, key), isTrue);
    expect(await snapshotter.canOpen(bytes, Uint8List.fromList(List<int>.generate(32, (i) => 31 - i))), isFalse);
    expect(await snapshotter.canOpen(Uint8List.fromList(utf8.encode('not a database')), key), isFalse);
    expect(File('${tmp.path}/check.db').existsSync(), isFalse);
  });

  test('openStagedSnapshot refuses a wrong key', () async {
    final file = File('${dir.path}/staged.db');
    final db = AppDatabase.openKeyed(file.path, generateDbKeyHex());
    await db.customSelect('SELECT 1').get();
    await db.close();
    await expectLater(openStagedSnapshot(file, generateDbKeyHex()), throwsA(anything));
  });
}
