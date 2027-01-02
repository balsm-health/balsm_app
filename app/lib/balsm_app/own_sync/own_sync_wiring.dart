import 'package:core/core.dart';
import 'package:core/own_sync.dart';
import 'package:flutter/foundation.dart';

import '../backup/backup_wiring.dart';
import '../prefs.dart';
import '../storage_target.dart';
import 'own_sync.dart';
import 'own_sync_ports.dart';

/// [OwnSyncPorts] over the patient's real clouds and this phone's storage.
/// Shared by start-up and the background task.
OwnSyncPorts buildOwnSyncPorts({
  required PatientAppPrefs prefs,
  required KeyValueDataSource kv,
  required SecureStorageWrapper keychain,
  required UserFileStore files,
  required BackupLocations locations,
  Future<void> Function()? onSyncedChanged,
}) =>
    OwnSyncPorts(
      openStore: _openStore,
      connect: _connect,
      vault: SyncKeyVault(local: keychain, synced: _syncedKeys()),
      files: files,
      fileTemp: locations.syncTempDir,
      tokens: keychain,
      prefs: OwnSyncPrefs(kv),
      lock: () => BackupRunLock(locations.syncLockFile),
      isRestoring: () => restoreUnsettled(prefs, keychain),
      mayUseNetwork: () async => await onUnmeteredNetwork() || await prefs.backupCellular(),
      extraTime: backupExtraTime,
      onSwitched: onSyncedChanged ?? () async {},
    );

OwnSyncStore _openStore(StorageTarget cloud) {
  if (!ownSyncClouds.contains(cloud)) throw UnsupportedError('no sync to ${cloud.id} here');
  // The platform channel holds no connection.
  if (cloud == StorageTarget.icloud) return (store: CloudKitSyncStore(), close: () async {});
  final store = DriveSyncStore(clientFactory: driveAppDataClient);
  return (store: store, close: store.close);
}

/// Google asks the patient for the same permission as the backup's, for the
/// app's own hidden folder. iCloud asks nothing: the iPhone is signed in to it
/// or not, which is thrown as what it is.
Future<bool> _connect(StorageTarget cloud, {bool otherAccount = false}) async {
  if (!ownSyncClouds.contains(cloud)) return false;
  if (cloud == StorageTarget.icloud) {
    await CloudKitSyncStore().accountId();
    return true;
  }
  try {
    final client = await (otherAccount ? driveAppDataClientOfChosenAccount() : driveAppDataClient(interactive: true));
    client?.close();
    return client != null;
  } on Object {
    return false;
  }
}

/// iCloud Keychain, or Block Store: beside the backup's keys, under names of
/// their own.
CloudKeyStore _syncedKeys() => defaultTargetPlatform == TargetPlatform.iOS
    ? ICloudKeychainKeyStore(prefix: 'balsm.own_sync.synced.')
    : BlockStoreKeyStore(prefix: 'balsm.own_sync.synced.');
