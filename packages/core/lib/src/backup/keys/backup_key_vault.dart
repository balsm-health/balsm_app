import 'dart:convert';
import 'dart:typed_data';

import '../../secure_storage/secure_storage_wrapper.dart';

/// A backup master key together with the id of the backup it belongs to.
class VaultedKey {
  const VaultedKey(this.backupId, this.master);

  final String backupId;
  final Uint8List master;
}

/// Platform-synced custody of master keys (iCloud Keychain on iOS, Block
/// Store on Android), so a restored device can recover them silently.
///
/// One entry per backupId: every phone on the same Apple ID / Google account
/// sees the same synced store, so a phone only ever writes, reads or deletes
/// the entry of the backup it means, never another phone's.
abstract interface class CloudKeyStore {
  Future<bool> isAvailable();

  /// Creates or replaces the entry for [VaultedKey.backupId] only.
  Future<void> put(VaultedKey key);

  /// The entry for [backupId]; null when there is none.
  Future<VaultedKey?> get(String backupId);

  /// Removes the entry for [backupId] only; a missing entry is not an error.
  Future<void> delete(String backupId);
}

/// Holds this phone's backup master key on-device and, when possible, in a
/// platform-synced [CloudKeyStore]. Key material is never logged.
///
/// [read] is this phone's own backup (the local copy only): a synced entry
/// belongs to whichever phone wrote it, so it is consulted only for the
/// backup a restore names ([readFor]).
class BackupKeyVault {
  BackupKeyVault({required SecureStorageWrapper local, CloudKeyStore? cloud})
      : _local = local,
        _cloud = cloud;

  static const _bmkKey = 'balsm.backup.bmk';
  static const _idKey = 'balsm.backup.id';

  final SecureStorageWrapper _local;
  final CloudKeyStore? _cloud;

  /// This phone's backup key; null when it has none.
  Future<VaultedKey?> read() => _readLocal();

  /// The key of backup [backupId]: this phone's own when it is that backup,
  /// otherwise the synced entry for it (not cached; a restore writes it).
  Future<VaultedKey?> readFor(String backupId) async {
    final local = await _readLocal();
    if (local != null && local.backupId == backupId) return local;
    final fromCloud = await _cloud?.get(backupId);
    return fromCloud != null && fromCloud.backupId == backupId ? fromCloud : null;
  }

  /// Makes [key] this phone's backup key: always stored locally; mirrored to
  /// its own synced entry when the cloud is available. A previous backup's
  /// synced entry is left alone (it may be the only copy of that key).
  Future<void> write(VaultedKey key) async {
    await _writeLocal(key);
    final cloud = _cloud;
    if (cloud != null && await cloud.isAvailable()) await cloud.put(key);
  }

  /// Forgets this phone's backup key: the local copy and its synced entry.
  /// Other backups' synced entries are untouched.
  Future<void> delete() async {
    final id = await _local.readToken(_idKey);
    await _local.deleteToken(_bmkKey);
    await _local.deleteToken(_idKey);
    if (id != null) await _cloud?.delete(id);
  }

  /// Deletes the synced entry of backup [backupId] (a copy this phone has
  /// erased), and the local key too when it is that backup's.
  Future<void> deleteFor(String backupId) async {
    if (await _local.readToken(_idKey) == backupId) return delete();
    await _cloud?.delete(backupId);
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
