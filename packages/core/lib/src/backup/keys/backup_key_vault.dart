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
    await forgetLocal();
    if (id != null) await _cloud?.delete(id);
  }

  /// Forgets this phone's copy only: another phone writes that backup now
  /// and needs its synced entry.
  Future<void> forgetLocal() async {
    await _local.deleteToken(_bmkKey);
    await _local.deleteToken(_idKey);
  }

  /// Deletes the synced entry of backup [backupId] (a copy this phone has
  /// erased), and the local key too when it is that backup's.
  Future<void> deleteFor(String backupId) async {
    if (await _local.readToken(_idKey) == backupId) return delete();
    await _cloud?.delete(backupId);
  }

  Future<bool> cloudCopyAvailable() async => await _cloud?.isAvailable() ?? false;

  /// Whether this phone's backup key is held by the synced store: true only
  /// when the store is available and has (or has just been given) the same
  /// key. A key made while the store was off (no screen lock yet) is mirrored
  /// here once it is on, so "the key syncs" never means a key that stayed on
  /// the phone. With no key yet, the store's availability (a new key is
  /// mirrored when written). Errors propagate; the caller treats them as
  /// "does not sync".
  Future<bool> keepSynced() async {
    final cloud = _cloud;
    if (cloud == null || !await cloud.isAvailable()) return false;
    final local = await _readLocal();
    if (local == null) return true;
    final synced = await cloud.get(local.backupId);
    if (synced == null || !_sameBytes(synced.master, local.master)) await cloud.put(local);
    return true;
  }

  static bool _sameBytes(Uint8List a, Uint8List b) =>
      a.length == b.length && Iterable<int>.generate(a.length).every((i) => a[i] == b[i]);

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
