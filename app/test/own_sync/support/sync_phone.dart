import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:app/balsm_app/flags.dart';
import 'package:app/balsm_app/own_sync/own_sync.dart';
import 'package:app/balsm_app/own_sync/own_sync_controller.dart';
import 'package:app/balsm_app/own_sync/own_sync_owed.dart';
import 'package:app/balsm_app/own_sync/own_sync_ports.dart';
import 'package:app/balsm_app/storage_target.dart';
import 'package:core/core.dart';
import 'package:core/own_sync.dart';
import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/flag_overrides.dart';

const StorageTarget drive = StorageTarget.gdrive;
const StorageTarget icloud = StorageTarget.icloud;

class MemoryKV implements KeyValueDataSource {
  final Map<String, Object?> _values = {};

  @override
  Future<void> clear() async => _values.clear();

  @override
  Future<T?> get<T>(String key) async => _values[key] as T?;
  @override
  Future<bool> exists(String key) async => _values.containsKey(key);
  @override
  Future<void> put<T>(String key, T value) async => _values[key] = value;
  @override
  Future<void> delete(String key) async => _values.remove(key);
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class MemoryKeyStore implements CloudKeyStore {
  final Map<String, VaultedKey> _entries = {};

  @override
  Future<bool> isAvailable() async => true;
  @override
  Future<void> put(VaultedKey key) async => _entries[key.backupId] = key;
  @override
  Future<VaultedKey?> get(String backupId) async => _entries[backupId];
  @override
  Future<void> delete(String backupId) async => _entries.remove(backupId);
}

/// A pretend phone with its own database and secure storage, syncing through
/// a pretend cloud it may share with others. Invented data only.
class SyncPhone {
  SyncPhone._(this.name, this.cloud, this.db, this.folder, this.flags, {required this.user, this.icloud, this.synced});

  /// The phone called [name], signed in as [user] with its own self profile
  /// (`self-<name>`).
  static Future<SyncPhone> create(
    MemorySyncStore cloud, {
    MemorySyncStore? icloud,
    CloudKeyStore? synced,
    String name = 'a',
    String user = 'user',
  }) async {
    final db = await _newDatabase(name, user);
    final phone = SyncPhone._(
      name,
      cloud,
      db,
      await Directory.systemTemp.createTemp('own_sync_$name'),
      flagsWith({AppFlags.cloudBackup: true, AppFlags.ownCloudSync: true}),
      user: UserId.value(user),
      icloud: icloud,
      synced: synced,
    );
    addTearDown(phone.dispose);
    await phone.refresh();
    return phone;
  }

  static Future<AppDatabase> _newDatabase(String name, String user) async {
    final db = AppDatabase(NativeDatabase.memory());
    await db.customStatement(
      "INSERT INTO health_profile (id, user_id, is_self, updated_at) VALUES ('self-$name', '$user', 1, '1')",
    );
    return db;
  }

  final String name;
  final MemorySyncStore cloud;

  /// On an iPhone: the patient's iCloud, beside [cloud], their Google Drive.
  final MemorySyncStore? icloud;

  /// Another account of the same provider, when the phone changed to it.
  MemorySyncStore? signedInTo;
  AppDatabase db;
  final Directory folder;
  final FeatureFlags flags;
  UserId? user;

  final FakeSecureStorage tokens = FakeSecureStorage();

  /// iCloud Keychain or Block Store, which another phone may share.
  final CloudKeyStore? synced;
  final MemoryKV kv = MemoryKV();
  late final EncryptedFileStore files = EncryptedFileStore(
    root: Directory('${folder.path}/vault'),
    activeUser: () => user,
    keyFor: (_) async => List.filled(32, name.codeUnitAt(0)),
  );
  bool isOnWifi = true;
  bool isRestoring = false;
  bool allowsAccess = true;

  late final OwnSyncPorts ports = OwnSyncPorts(
    openStore: (at) => (
      store: at == StorageTarget.icloud ? icloud! : signedInTo ?? cloud,
      close: () async {},
    ),
    connect: (_, {otherAccount = false}) async => allowsAccess,
    vault: SyncKeyVault(local: tokens, synced: synced),
    files: files,
    fileTemp: Directory('${folder.path}/temp'),
    tokens: tokens,
    prefs: OwnSyncPrefs(kv),
    lock: lock,
    isRestoring: () async => isRestoring,
    mayUseNetwork: () async => isOnWifi,
    now: () => cloud.now(),
  );

  ProviderContainer? _container;
  ProviderContainer get container => _container ??= ProviderContainer(
        retry: noProviderRetry,
        overrides: [
          appDatabaseProvider.overrideWithValue(db),
          currentUserIdProvider.overrideWith((_) => user),
          featureFlagsProvider.overrideWithValue(flags),
          ownSyncPortsProvider.overrideWithValue(ports),
        ],
      )..listen(ownSyncProvider, (_, __) {});

  /// Balsm was killed and is opened again: only what was stored is left.
  Future<void> reopen() async {
    container.dispose();
    _container = null;
    await refresh();
  }

  /// Balsm was deleted and installed again. The iPhone's Keychain outlives
  /// that; the database and the preferences do not.
  Future<void> reinstall() async {
    container.dispose();
    await db.close();
    await kv.clear();
    db = await _newDatabase(name, user!.value);
    _container = null;
    await refresh();
  }

  BackupRunLock lock() => BackupRunLock(File('${folder.path}/run.lock'));

  OwnSync get sync => container.read(ownSyncProvider);
  OwnSyncController get controller => container.read(ownSyncProvider.notifier);
  SyncPolicy get policy => sync.clouds[drive]!.policy!;

  OwnSyncOwed get owed => OwnSyncOwed(ports, db);

  /// The key the account in use stored here itself.
  Future<SyncKeys?> keyOf(String setId) async => ports.vault.read(setId, owner: await backupOwnerTag(user!.value));

  Future<void> loseKey(String setId) async =>
      ports.vault.delete(setId, owner: await backupOwnerTag(user!.value), everywhere: false);

  /// The key as it was stored before its owner was noted with it.
  Future<void> storeAsBefore(String setId) async {
    final keys = await keyOf(setId);
    await loseKey(setId);
    await tokens.writeToken('balsm.own_sync.key.$setId', base64Encode(keys!.master));
  }

  /// Another account is signed in on this phone, with a self profile.
  Future<void> signIn(String other) async {
    await sql(
      "INSERT INTO health_profile (id, user_id, is_self, updated_at) VALUES ('self-$other', '$other', 1, '1')",
    );
    await signInAgainAs(other);
  }

  /// An account that is on this phone already is signed in.
  Future<void> signInAgainAs(String other) async {
    user = UserId.value(other);
    await reopen();
  }

  Future<void> refresh() => controller.refresh();

  Future<void> sql(String statement) => db.customStatement(statement);

  Future<void> addProvider(String id, {String? profile}) => sql(
        'INSERT INTO care_provider (id, health_profile_id, type, name, created_at) '
        "VALUES ('$id', '${profile ?? 'self-$name'}', 'doctor', 'Invented Clinic', 1577836800000)",
      );

  /// A lab test with a file of [bytes] in this phone's vault.
  Future<void> addLab(String id, List<int> bytes) async {
    final path = await files.save('$id.pdf', Uint8List.fromList(bytes));
    await sql(
      'INSERT INTO health_record (id, user_id, health_profile_id, type, title, tags, source, file_type, file_path, '
      "taken_at, created_at) VALUES ('$id', '${user!.value}', 'self-$name', 'lab', 'Invented Test', '[]', 'self', "
      "'PDF', '$path', '2026-05-03', '2026-05-03')",
    );
  }

  /// What the vault here holds for lab test [id].
  Future<Uint8List?> fileOf(String id) async {
    final row = await db.customSelect("SELECT file_path FROM health_record WHERE id = '$id'").getSingle();
    return files.read(row.read<String>('file_path'));
  }

  Future<void> addMember(String id, {required String born}) => sql(
        'INSERT INTO health_profile (id, user_id, is_self, kind, display_name, date_of_birth, updated_at) '
        "VALUES ('$id', '${user!.value}', 0, 'dependent', 'Test Person', '$born', '1')",
      );

  Future<List<String>> providers() async => (await db.customSelect('SELECT id FROM care_provider ORDER BY id').get())
      .map((r) => r.read<String>('id'))
      .toList();

  Future<int> count(String table) async =>
      (await db.customSelect('SELECT COUNT(*) AS n FROM $table').getSingle()).read<int>('n');

  /// Turns sync on, with the care team syncing for everyone.
  Future<void> turnOn({String password = 'invented-password'}) async {
    await controller.turnOn(drive, password: password);
    await controller.choose({drive: true}, [SyncKind.care]);
  }

  /// Joins every copy that has anything in it yet.
  Future<void> joinAll(Iterable<StorageTarget> clouds) => Future.forEach(clouds, (at) async {
        final copies = [(await controller.find(at, isDeviceOnly: false)).copy].nonNulls;
        await Future.forEach(copies, (_) => joinWith('invented-password', at));
      });

  /// Joins the copy in the cloud with its password.
  Future<void> joinWith([String password = 'invented-password', StorageTarget at = drive]) async {
    final found = await controller.find(at, isDeviceOnly: false);
    await controller.join(at, found.copy!, await found.copy!.header!.openWithPassword(password));
  }

  Future<void> dispose() async {
    container.dispose();
    await db.close();
    await folder.delete(recursive: true);
  }
}
