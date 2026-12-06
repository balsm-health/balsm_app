/// Builds the cloud backup's engines from the app's pieces: platform stores,
/// key vault, database file, vault, device identity and the accounts on this
/// phone. Shared by bootstrap and the background backup task.
library;

import 'dart:convert';
import 'dart:io';

import 'package:auth/auth.dart' show OfflineAccountService;
import 'package:core/core.dart';
import 'package:device_info_plus/device_info_plus.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:path_provider/path_provider.dart';

import '../flags.dart';
import '../prefs.dart';

/// The backup settings for the next run. Disabled whenever
/// [AppFlags.cloudBackup] is off (and on web), so no run happens; nothing is
/// deleted either.
Future<BackupSettings> loadBackupSettings({required FeatureFlags flags, required PatientAppPrefs prefs}) async =>
    BackupSettings(
      enabled: !kIsWeb && flags.isOn(AppFlags.cloudBackup) && await prefs.backupEnabled(),
      target: await prefs.backupTarget(),
      cellular: await prefs.backupCellular(),
    );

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
/// the list holds that account or nothing. A server account's email is not
/// kept on the phone, so only device-only accounts carry one. The display
/// name comes from `displayName` when it answers, else the last name it
/// gave (kept in the keychain so the background task, which has no account
/// repository, still writes it).
class AppBackupAccountsReader implements BackupAccountsReader {
  AppBackupAccountsReader(
      {required SecureStorageWrapper keychain, Future<String?> Function(String userId)? displayName})
      : _keychain = keychain,
        _displayName = displayName;

  static const _kLastName = 'balsm.backup.display_name';

  final SecureStorageWrapper _keychain;
  final Future<String?> Function(String userId)? _displayName;

  @override
  Future<List<ManifestAccount>> accounts() async {
    final id = await _keychain.readToken(OfflineAccountService.kUserId);
    if (id == null || id.isEmpty) return const [];
    final deviceOnly = AccountMode.fromWire(await _keychain.readToken(kAccountModeKey)) == AccountMode.deviceOnly;
    final email = deviceOnly ? await _keychain.readToken(OfflineAccountService.kEmail) : null;
    return [
      ManifestAccount(
        id: id,
        type: deviceOnly ? 'device_only' : 'server',
        displayName: await _name(id) ?? email ?? '',
        email: email,
        provider: deviceOnly ? 'device' : null,
      ),
    ];
  }

  Future<String?> _name(String id) async {
    final fresh = await _freshName(id);
    if (fresh != null) {
      await _keychain.writeToken(_kLastName, jsonEncode({'id': id, 'name': fresh}));
      return fresh;
    }
    final raw = await _keychain.readToken(_kLastName);
    if (raw == null) return null;
    try {
      final json = jsonDecode(raw) as Map<String, dynamic>;
      return json['id'] == id ? json['name'] as String? : null;
    } on Object {
      return null;
    }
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
  const BackupLocations({required this.dbFile, required this.tempDir, required this.restoreWorkDir});

  final File dbFile;

  /// The encrypted DB snapshot is written here before upload.
  final Directory tempDir;

  /// Restore downloads, kept until a restore completes (so it can resume).
  final Directory restoreWorkDir;

  static Future<BackupLocations> resolve() async {
    final docs = await getApplicationDocumentsDirectory();
    final temp = await getTemporaryDirectory();
    final support = await getApplicationSupportDirectory();
    return BackupLocations(
      dbFile: File('${docs.path}/$kDbFileName'),
      tempDir: Directory('${temp.path}/backup'),
      restoreWorkDir: Directory('${support.path}/restore_work'),
    );
  }
}

BackupStore backupStoreFor(BackupTarget target) => switch (target) {
      BackupTarget.icloud => CloudKitBackupStore(),
      BackupTarget.drive => DriveBackupStore(clientFactory: driveAppDataClient),
    };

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
      onProgress: onProgress,
    );

RestoreEngine buildRestoreEngine(
  BackupTarget target, {
  required AppDatabase db,
  required UserFileStore vault,
  required SecureStorageWrapper keychain,
  required BackupLocations locations,
}) =>
    RestoreEngine(
      store: backupStoreFor(target),
      keyVault: backupKeyVault(keychain),
      local: keychain,
      vault: vault,
      db: DbSnapshotter(db, dbFile: locations.dbFile, tempDir: locations.tempDir),
      workDir: locations.restoreWorkDir,
      dbFile: locations.dbFile,
      closeDb: db.close,
      appSchemaVersion: db.schemaVersion,
      freeBytes: diskFreeBytes,
    );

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
