import 'dart:convert';

import '../../backup/keys/backup_key_vault.dart';
import '../../secure_storage/secure_storage_wrapper.dart';
import 'sync_keys.dart';

/// Keeps the key of each synced copy this phone uses in its secure storage,
/// and where the platform can, in the store it syncs between the patient's
/// phones (iCloud Keychain, Block Store). One entry per copy, apart from the
/// backup's. Nothing here is logged.
class SyncKeyVault {
  const SyncKeyVault({required SecureStorageWrapper local, CloudKeyStore? synced})
      : _local = local,
        _synced = synced;

  static const _prefix = 'balsm.own_sync.key.';

  final SecureStorageWrapper _local;
  final CloudKeyStore? _synced;

  /// This phone's own entry, or the one another phone left in the synced
  /// store. Null when there is none, or that store cannot be read.
  Future<SyncKeys?> read(String setId) async {
    final own = await _local.readToken('$_prefix$setId');
    if (own != null) return SyncKeys(base64Decode(own));
    final other = await _trying(() async => _synced?.get(setId));
    return other == null ? null : SyncKeys(other.master);
  }

  /// Only the phone's own storage has to work: the synced one is a
  /// convenience, and the password opens the copy without it.
  Future<void> write(String setId, SyncKeys keys) async {
    await _local.writeToken('$_prefix$setId', base64Encode(keys.master));
    await _trying(() async {
      if (await _synced?.isAvailable() ?? false) await _synced?.put(VaultedKey(setId, keys.master));
    });
  }

  /// Forgets the key here. [everywhere]: the copy is deleted, so the synced
  /// entry has no use either.
  Future<void> delete(String setId, {required bool everywhere}) async {
    await _local.deleteToken('$_prefix$setId');
    if (everywhere) await _trying(() async => _synced?.delete(setId));
  }

  static Future<T?> _trying<T>(Future<T?> Function() body) async {
    try {
      return await body();
    } on Exception {
      return null;
    }
  }
}
