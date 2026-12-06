import 'dart:convert';
import 'dart:typed_data';

import '../../secure_storage/secure_storage_wrapper.dart';

/// A backup master key together with the id of the backup it belongs to.
class VaultedKey {
  const VaultedKey(this.backupId, this.master);

  final String backupId;
  final Uint8List master;
}

/// Platform-synced custody of the master key (iCloud Keychain on iOS,
/// Block Store on Android), so a restored device can recover it silently.
abstract interface class CloudKeyStore {
  Future<bool> isAvailable();
  Future<void> put(VaultedKey key);
  Future<VaultedKey?> get();
  Future<void> delete();
}

/// Holds the backup master key on-device and, when possible, in a
/// platform-synced [CloudKeyStore]. Key material is never logged.
class BackupKeyVault {
  BackupKeyVault({required SecureStorageWrapper local, CloudKeyStore? cloud})
      : _local = local,
        _cloud = cloud;

  static const _bmkKey = 'balsm.backup.bmk';
  static const _idKey = 'balsm.backup.id';

  final SecureStorageWrapper _local;
  final CloudKeyStore? _cloud;

  /// Local copy first; otherwise the cloud copy, which is then cached locally.
  Future<VaultedKey?> read() async {
    final local = await _readLocal();
    if (local != null) return local;
    final fromCloud = await _cloud?.get();
    if (fromCloud != null) await _writeLocal(fromCloud);
    return fromCloud;
  }

  /// Always stores locally; mirrors to the cloud only when it is available.
  Future<void> write(VaultedKey key) async {
    await _writeLocal(key);
    final cloud = _cloud;
    if (cloud != null && await cloud.isAvailable()) await cloud.put(key);
  }

  Future<void> delete() async {
    await _local.deleteToken(_bmkKey);
    await _local.deleteToken(_idKey);
    await _cloud?.delete();
  }

  Future<bool> cloudCopyAvailable() async => await _cloud?.isAvailable() ?? false;

  Future<VaultedKey?> _readLocal() async {
    final encoded = await _local.readToken(_bmkKey);
    final id = await _local.readToken(_idKey);
    if (encoded == null || id == null) return null;
    return VaultedKey(id, base64Decode(encoded));
  }

  Future<void> _writeLocal(VaultedKey key) async {
    await _local.writeToken(_bmkKey, base64Encode(key.master));
    await _local.writeToken(_idKey, key.backupId);
  }
}
