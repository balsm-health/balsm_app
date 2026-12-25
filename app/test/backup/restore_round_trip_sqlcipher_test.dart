import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:core/core.dart';
import 'package:core/src/db/db_key.dart';
import 'package:drift/drift.dart' show driftRuntimeOptions;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqlite3/sqlite3.dart' as sqlite;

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
  Future<List<ManifestAccount>> accounts() async => const [
        ManifestAccount(id: 'u1', type: 'server', displayName: 'One'),
        ManifestAccount(id: 'u2', type: 'device_only', displayName: 'Two'),
      ];
}

AppDatabase _openKeyed(File file, String keyHex) => AppDatabase(
      NativeDatabase(
        file,
        setup: (raw) {
          raw.execute("PRAGMA key = \"x'$keyHex'\"");
          if (raw.select('PRAGMA cipher_version').isEmpty) throw StateError('SQLCipher not loaded');
        },
      ),
    );

/// End to end with real SQLCipher (linked in `app/` by package:sqlite3's
/// build hook): back up a keyed database and two owners' vault files, then
/// restore them onto a "new phone".
void main() {
  const u1 = UserId.value('u1');
  const u2 = UserId.value('u2');
  late Directory dir;
  // Two phones, two database files: the second instance is intended.
  driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;

  setUp(() => dir = Directory.systemTemp.createTempSync('restore_round_trip'));
  tearDown(() => dir.deleteSync(recursive: true));

  test('backup then restore onto a fresh phone keeps rows and files, empties sync state', () async {
    // Old phone.
    final oldDir = Directory('${dir.path}/old')..createSync();
    final oldDbFile = File('${oldDir.path}/$kDbFileName');
    final oldKeychain = _MemKeychain();
    final oldDb = _openKeyed(oldDbFile, generateDbKeyHex());
    addTearDown(oldDb.close);
    await oldDb.customStatement('CREATE TABLE notes (id INTEGER PRIMARY KEY, v TEXT)');
    await oldDb.customStatement("INSERT INTO notes (v) VALUES ('n1'), ('n2')");
    await oldDb.customStatement(
      "INSERT INTO sync_outbox (entity, entity_id, op, payload, created_at) VALUES ('care_provider', 'p1', 'upsert', '{}', 1)",
    );
    await oldDb.customStatement("INSERT INTO sync_cursor (entity, scope, value) VALUES ('care_provider', 'u1', 'c1')");
    final oldVault = EncryptedFileStore.withKeychainKey(
      root: Directory('${oldDir.path}/$kVaultDirName'),
      activeUser: () => u1,
      keychain: oldKeychain,
    );
    await oldVault.save('a.pdf', Uint8List.fromList(utf8.encode('alpha')), scope: u1);
    await oldVault.save('c.pdf', Uint8List.fromList(utf8.encode('charlie')), scope: u2);

    final store = _MemStore();
    final result = await BackupEngine(
      store: store,
      keyVault: BackupKeyVault(local: oldKeychain),
      db: DbSnapshotter(oldDb, dbFile: oldDbFile, tempDir: Directory('${oldDir.path}/tmp')),
      vault: oldVault,
      accounts: _Accounts(),
      device: const DeviceIdentity(installId: 'old', model: 'Pixel 7', platform: 'android', appVersion: '1.0'),
      local: oldKeychain,
      freeBytes: () async => 1 << 30,
      schemaVersion: oldDb.schemaVersion,
      lockFile: File('${oldDir.path}/run.lock'),
    ).run(passwordRequired: false);
    expect(result, isA<BackupCompleted>());

    // New phone: its own (empty) keyed database is open; the master key
    // arrives through the synced keychain.
    final newDir = Directory('${dir.path}/new')..createSync();
    final newDbFile = File('${newDir.path}/$kDbFileName');
    final newKeychain = _MemKeychain()..data[kDbKeyStorageKey] = generateDbKeyHex();
    final newDb = _openKeyed(newDbFile, newKeychain.data[kDbKeyStorageKey]!);
    await newDb.customSelect('SELECT 1').get();
    final newKeyVault = BackupKeyVault(local: newKeychain);
    await newKeyVault.write((await BackupKeyVault(local: oldKeychain).read())!);
    final newVault = EncryptedFileStore.withKeychainKey(
      root: Directory('${newDir.path}/$kVaultDirName'),
      activeUser: () => null,
      keychain: newKeychain,
    );

    final engine = RestoreEngine(
      store: store,
      keyVault: newKeyVault,
      local: newKeychain,
      vault: newVault,
      db: DbSnapshotter(newDb, dbFile: newDbFile, tempDir: Directory('${newDir.path}/tmp')),
      workDir: Directory('${newDir.path}/restore'),
      dbFile: newDbFile,
      closeDb: newDb.close,
      appSchemaVersion: newDb.schemaVersion,
      freeBytes: () async => 1 << 30,
      lockFile: File('${newDir.path}/run.lock'),
    );
    final candidate = (await engine.discover()).single;
    final keys = (await engine.resolveKey(candidate) as KeyResolved).keys;
    final events = await engine.restore(candidate, keys).toList();
    expect(events.last, isA<RestoreDone>());

    final raw = sqlite.sqlite3.open(newDbFile.path)
      ..execute("PRAGMA key = \"x'${newKeychain.data[kDbKeyStorageKey]}'\"");
    addTearDown(raw.close);
    List<Object?> column(String sql) => raw.select(sql).map((r) => r.values.first).toList();
    expect(column('SELECT v FROM notes ORDER BY id'), ['n1', 'n2']);
    expect(column('SELECT count(*) FROM sync_outbox'), [0]);
    expect(column('SELECT count(*) FROM sync_cursor'), [0]);

    Future<String> read(String name, UserId owner) async =>
        utf8.decode((await newVault.read('$name.enc', scope: owner))!);
    expect(await read('a.pdf', u1), 'alpha');
    expect(await read('c.pdf', u2), 'charlie');
    expect(newKeychain.data[BackupEngine.pendingTakeoverStorageKey], candidate.backupId);
  });
}
