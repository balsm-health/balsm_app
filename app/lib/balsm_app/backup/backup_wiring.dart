/// Builds the cloud backup's engines from the app's pieces: platform stores,
/// key vault, database file, vault, device identity and the accounts on this
/// phone. Shared by bootstrap and the background backup task.
library;

import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:auth/auth.dart' show OfflineAccountService;
import 'package:core/core.dart';
import 'package:device_info_plus/device_info_plus.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path_provider/path_provider.dart';

import '../auth/go_online_controller.dart' show GoOnlineController;
import '../flags.dart';
import '../prefs.dart';

/// The backup settings for the next run. Disabled whenever
/// [AppFlags.cloudBackup] is off (and on web), so no run happens; nothing is
/// deleted either. Off, too, while the backup is of another account than the
/// one signed in ([backupIsOthers]).
Future<BackupSettings> loadBackupSettings({
  required FeatureFlags flags,
  required PatientAppPrefs prefs,
  required SecureStorageWrapper keychain,
}) async {
  final isTheirs = await backupIsOthers(keychain);
  return BackupSettings(
    enabled: cloudBackupAllowed(flags) && !isTheirs && await prefs.backupEnabled(),
    target: await prefs.backupTarget(),
    second: isTheirs ? null : await prefs.backupSecond(),
    cellular: await prefs.backupCellular(),
    frequency: await prefs.backupFrequency(),
  );
}

/// The account signed in on this phone, whose data a backup would hold; null
/// when nobody is. While a device-only account is going online, that is the
/// id its data is still under, though the session is the server's already.
Future<String?> currentBackupAccount(SecureStorageWrapper keychain) async {
  final deviceOnly = AccountMode.fromWire(await keychain.readToken(kAccountModeKey)) == AccountMode.deviceOnly;
  // One left from a try to go online that was given up says nothing about
  // the account signed in since.
  final pinned = deviceOnly ? await keychain.readToken(GoOnlineController.kLocalId) : null;
  final id = pinned == null || pinned.isEmpty ? await keychain.readToken(OfflineAccountService.kUserId) : pinned;
  return id == null || id.isEmpty ? null : id;
}

/// Whether this phone's backup is of another account than the one signed in.
Future<bool> backupIsOthers(SecureStorageWrapper keychain) async =>
    BackupOwner(keychain).isOthers(await currentBackupAccount(keychain));

const _disk = MethodChannel('balsm/disk');

/// Reported when the platform cannot say how much space is free.
const int _unknownFreeBytes = 1 << 62;

/// Free bytes on the volume holding the app's documents (`balsm/disk`, see
/// AppDelegate.swift and DiskSpacePlugin.kt).
///
/// Unknown free space (e.g. the Android background task's engine, which has
/// no app channels) does not block a run: a full disk then fails the
/// snapshot write with a file-system error, before anything is uploaded.
Future<int> diskFreeBytes() async {
  try {
    return await _disk.invokeMethod<int>('freeBytes') ?? _unknownFreeBytes;
  } on MissingPluginException {
    return _unknownFreeBytes;
  } on PlatformException {
    return _unknownFreeBytes;
  }
}

/// iOS stops an app seconds after it is left; this asks for the extra time it
/// grants (about half a minute) so a backup under way can finish. Returns how
/// to give it back. Elsewhere, or when refused, it does nothing: an unfinished
/// run stays owed and the background task completes it.
Future<void Function()> backupExtraTime() async {
  if (defaultTargetPlatform != TargetPlatform.iOS) return () {};
  try {
    final id = await _disk.invokeMethod<int>('beginExtraTime');
    return () => unawaited(_disk.invokeMethod<void>('endExtraTime', id).catchError((Object _) {}));
  } on Object {
    return () {};
  }
}

/// This installation as written into the backup header.
Future<DeviceIdentity> loadDeviceIdentity(PatientAppPrefs prefs) async => DeviceIdentity(
      installId: await prefs.backupInstallId(),
      model: await _deviceModel(),
      platform: defaultTargetPlatform == TargetPlatform.iOS ? 'ios' : 'android',
      appVersion: await installedAppVersion() ?? 'unknown',
    );

Future<String> _deviceModel() async {
  try {
    final info = DeviceInfoPlugin();
    return switch (defaultTargetPlatform) {
      TargetPlatform.iOS => (await info.iosInfo).modelName,
      TargetPlatform.android => await _androidModel(info),
      _ => 'Unknown device',
    };
  } on Object {
    return 'Unknown device';
  }
}

Future<String> _androidModel(DeviceInfoPlugin info) async {
  final a = await info.androidInfo;
  return a.model.toLowerCase().startsWith(a.manufacturer.toLowerCase()) ? a.model : '${a.manufacturer} ${a.model}';
}

/// The accounts on this phone, for the backup manifest (restore uses them
/// to ask the user to sign back in).
///
/// The app keeps one account per phone (`balsm.user_id` + account mode), so
/// the list holds that account or nothing.
///
/// Email and provider: a device-only account's email is the offline account's
/// (`balsm.offline.email`), provider `device`. A server account's are not
/// stored anywhere else on the phone, so [rememberSignIn] records them from
/// each `UserSignedIn` (bootstrap); an account signed in before that has none
/// until its next sign-in. The display name comes from `displayName` when it
/// answers, else the last name it gave. Both records live in the keychain,
/// keyed to the account id, so the background task (no account repository,
/// no event bus) still writes them.
class AppBackupAccountsReader implements BackupAccountsReader {
  AppBackupAccountsReader({
    required SecureStorageWrapper keychain,
    Future<String?> Function(String userId)? displayName,
  })  : _keychain = keychain,
        _displayName = displayName;

  static const _kLastName = 'balsm.backup.display_name';
  static const _kSignIn = 'balsm.backup.sign_in';

  final SecureStorageWrapper _keychain;
  final Future<String?> Function(String userId)? _displayName;

  /// Records the email and provider an account signed in with.
  static Future<void> rememberSignIn(
    SecureStorageWrapper keychain, {
    required String userId,
    required String email,
    required String provider,
  }) =>
      keychain.writeToken(_kSignIn, jsonEncode({'id': userId, 'email': email, 'provider': provider}));

  @override
  Future<List<ManifestAccount>> accounts() async {
    final id = await currentBackupAccount(_keychain);
    if (id == null) return const [];
    final deviceOnly = AccountMode.fromWire(await _keychain.readToken(kAccountModeKey)) == AccountMode.deviceOnly;
    final signIn = await _record(_kSignIn, id);
    final email =
        deviceOnly ? await _keychain.readToken(OfflineAccountService.kEmail) : _nonEmpty(signIn?['email'] as String?);
    return [
      ManifestAccount(
        id: id,
        type: deviceOnly ? 'device_only' : 'server',
        displayName: await _name(id) ?? email ?? '',
        email: email,
        provider: deviceOnly ? 'device' : _nonEmpty(signIn?['provider'] as String?),
      ),
    ];
  }

  static String? _nonEmpty(String? s) => (s == null || s.isEmpty) ? null : s;

  /// The JSON record under [key] if it belongs to account [id].
  Future<Map<String, dynamic>?> _record(String key, String id) async {
    final raw = await _keychain.readToken(key);
    if (raw == null) return null;
    try {
      final json = jsonDecode(raw) as Map<String, dynamic>;
      return json['id'] == id ? json : null;
    } on Object {
      return null;
    }
  }

  Future<String?> _name(String id) async {
    final fresh = await _freshName(id);
    if (fresh != null) {
      await _keychain.writeToken(_kLastName, jsonEncode({'id': id, 'name': fresh}));
      return fresh;
    }
    return (await _record(_kLastName, id))?['name'] as String?;
  }

  Future<String?> _freshName(String id) async {
    try {
      final name = (await _displayName?.call(id))?.trim();
      return (name == null || name.isEmpty) ? null : name;
    } on Object {
      return null;
    }
  }
}

/// Where the backup reads and writes on this phone.
class BackupLocations {
  const BackupLocations({
    required this.dbFile,
    required this.tempDir,
    required this.restoreWorkDir,
    required this.lockFile,
    required this.syncLockFile,
    required this.syncTempDir,
    required this.vaultRoot,
  });

  final File dbFile;

  /// The encrypted file vault (see `createUserFileStore`, which roots it at
  /// the same place); its files' sizes are read for the Storage breakdown.
  final Directory vaultRoot;

  /// The cross-isolate backup lock, shared by the app and the background task
  /// (see `BackupRunLock`).
  final File lockFile;

  /// Held by own-cloud sync, in the app or the background task, while it runs.
  final File syncLockFile;

  /// Files that own-cloud sync is sending or fetching, encrypted for the
  /// cloud: kept from run to run, so that one that broke off goes on.
  final Directory syncTempDir;

  /// The encrypted DB snapshot is written here before upload.
  final Directory tempDir;

  /// Restore downloads, kept until a restore completes (so it can resume).
  final Directory restoreWorkDir;

  static Future<BackupLocations> resolve() async {
    final docs = await getApplicationDocumentsDirectory();
    final temp = await getTemporaryDirectory();
    final support = await getApplicationSupportDirectory();
    final cache = await getApplicationCacheDirectory();
    return BackupLocations(
      dbFile: File('${docs.path}/$kDbFileName'),
      tempDir: Directory('${temp.path}/backup'),
      restoreWorkDir: Directory('${support.path}/restore_work'),
      lockFile: File('${support.path}/backup/run.lock'),
      syncLockFile: File('${support.path}/own_sync/run.lock'),
      syncTempDir: Directory('${cache.path}/own_sync'),
      vaultRoot: Directory('${docs.path}/vault'),
    );
  }
}

/// [interactive]: Google Drive may show the account picker (the restore
/// flow, where the user chose Drive); otherwise it only uses an existing
/// Google session.
BackupStore backupStoreFor(BackupTarget target, {bool interactive = false}) => switch (target) {
      BackupTarget.icloud => CloudKitBackupStore(),
      BackupTarget.drive => DriveBackupStore(
          clientFactory: interactive ? () => driveAppDataClient(interactive: true) : driveAppDataClient,
        ),
    };

/// The app's open [AppDatabase], swappable by a restore.
///
/// A restore closes the database and moves another file into its place
/// ([closeForRestore]); `appDatabaseProvider` reads [current], so
/// invalidating it afterwards hands every provider a connection to the
/// restored file (a [AppDatabase] opens its file lazily, on first use).
class AppDatabaseHandle {
  AppDatabaseHandle(this._db, {Future<AppDatabase> Function()? open}) : _open = open ?? AppDatabase.open;

  AppDatabase _db;
  final Future<AppDatabase> Function() _open;

  AppDatabase get current => _db;

  /// Closes the open connection; [current] is then a fresh, not yet opened
  /// one. The replacement is created only once the old connection is closed,
  /// so two connections to the file never exist at once (drift warns about
  /// that: a query on one could race the close of the other). Nothing reads
  /// [current] meanwhile: a restore holds the backup lock, and
  /// `appDatabaseProvider` is rebuilt only when invalidated afterwards.
  Future<void> closeForRestore() async {
    await _db.close();
    _db = await _open();
  }
}

/// Ids of the accounts that still have rows (any owned table) or vault files
/// on this phone.
Future<Set<String>> localBackupOwners(GeneratedDatabase db, UserFileStore vault) async {
  final rows = await Future.wait(
    (await ownedTables(db)).map((t) => db.customSelect('SELECT DISTINCT user_id AS u FROM "$t"').get()),
  );
  return {
    ...rows.expand((r) => r).map((r) => r.read<String?>('u')).whereType<String>().where((id) => id.isNotEmpty),
    ...(await vault.listAll()).map((f) => f.owner),
  };
}

/// A restore that has replaced the phone's data but is not settled: its
/// account is still to be set up, or its files were cut short. No backup
/// runs meanwhile (it could record no account, or erase the wrong one).
Future<bool> restoreUnsettled(PatientAppPrefs prefs, SecureStorageWrapper keychain) async =>
    await prefs.backupRestoredAccountPending() ||
    await keychain.readToken(RestoreEngine.restoreIncompleteStorageKey) != null;

/// Whether the key vault holds a backup id: a cloud copy this phone made or
/// restored exists (also while backup is off).
Future<bool> hasKeptBackup(SecureStorageWrapper keychain) async {
  try {
    return (await backupKeyVault(keychain).read()) != null;
  } on Object {
    return false;
  }
}

/// The backup id the key vault holds: a backup this phone made or restored.
/// Null when there is none, it is another account's than the one signed in
/// (or the keychain cannot be read).
final keptBackupIdProvider = Provider<Future<String?> Function()>(
  (ref) => () async {
    try {
      final keychain = ref.read(secureStorageProvider);
      return await backupIsOthers(keychain) ? null : (await backupKeyVault(keychain).read())?.backupId;
    } on Object {
      return null;
    }
  },
);

/// The master key lives on the phone and, where possible, in the platform's
/// synced keychain (iCloud Keychain / Block Store).
BackupKeyVault backupKeyVault(SecureStorageWrapper keychain) => BackupKeyVault(
      local: keychain,
      cloud: defaultTargetPlatform == TargetPlatform.iOS ? ICloudKeychainKeyStore() : BlockStoreKeyStore(),
    );

BackupEngine buildBackupEngine(
  BackupTarget target, {
  required AppDatabase db,
  required UserFileStore vault,
  required SecureStorageWrapper keychain,
  required BackupAccountsReader accounts,
  required DeviceIdentity device,
  required BackupLocations locations,
  void Function(int done, int total)? onProgress,
}) =>
    BackupEngine(
      store: backupStoreFor(target),
      keyVault: backupKeyVault(keychain),
      db: DbSnapshotter(db, dbFile: locations.dbFile, tempDir: locations.tempDir),
      vault: vault,
      accounts: accounts,
      device: device,
      local: keychain,
      freeBytes: diskFreeBytes,
      schemaVersion: db.schemaVersion,
      lockFile: locations.lockFile,
      leftFiles: LeftFiles(db, vault).waiting,
      onProgress: onProgress,
    );

RestoreEngine buildRestoreEngine(
  BackupTarget target, {
  required AppDatabase db,
  required UserFileStore vault,
  required SecureStorageWrapper keychain,
  required BackupLocations locations,
  Future<void> Function()? closeDb,
  AppDatabase Function()? liveDb,
  bool interactive = false,
  String? installId,
}) =>
    RestoreEngine(
      store: backupStoreFor(target, interactive: interactive),
      keyVault: backupKeyVault(keychain),
      local: keychain,
      vault: vault,
      db: DbSnapshotter(db, dbFile: locations.dbFile, tempDir: locations.tempDir),
      workDir: locations.restoreWorkDir,
      dbFile: locations.dbFile,
      closeDb: closeDb ?? db.close,
      appSchemaVersion: db.schemaVersion,
      freeBytes: diskFreeBytes,
      lockFile: locations.lockFile,
      syncLockFile: locations.syncLockFile,
      installId: installId,
      // "Add what's missing" merges into the open database; the backup's
      // snapshot is opened as an AppDatabase so the app's own schema upgrade
      // runs on it first.
      liveDb: liveDb,
      openStaged: openStagedSnapshot,
    );

/// Opens a staged backup snapshot (SQLCipher, keyed with [keyHex]) as the
/// app's database, which runs the app's schema upgrade (`beforeOpen`) on it,
/// so an older backup merges column for column. The caller closes it.
Future<AppDatabase> openStagedSnapshot(File file, String keyHex) async {
  final db = AppDatabase.openKeyed(file.path, keyHex);
  try {
    // Opens it (and runs the upgrade) now, so a bad snapshot fails here.
    await db.customSelect('SELECT 1').get();
  } on Object {
    await db.close();
    rethrow;
  }
  return db;
}

/// Finishes or undoes a restore the app was killed in the middle of. Must
/// run at boot before anything opens the database, whether or not the
/// backup flag is on. Recovery only moves files and keys: the database
/// handle it is given is never opened, and the store and vault are unused.
Future<void> recoverInterruptedRestoreAtBoot(SecureStorageWrapper keychain) async {
  if (kIsWeb) return;
  final locations = await BackupLocations.resolve();
  final unopened = await AppDatabase.open();
  try {
    await buildRestoreEngine(
      PatientAppPrefs.defaultBackupTarget(),
      db: unopened,
      vault: EncryptedFileStore.withKeychainKey(
        root: Directory('${locations.dbFile.parent.path}/$kVaultDirName'),
        activeUser: () => null,
        keychain: keychain,
      ),
      keychain: keychain,
      locations: locations,
    ).recoverInterruptedRestore();
  } finally {
    await unopened.close();
  }
}
