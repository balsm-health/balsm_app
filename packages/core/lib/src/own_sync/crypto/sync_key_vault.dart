import 'dart:convert';

import '../../backup/keys/backup_key_vault.dart';
import '../../secure_storage/secure_storage_wrapper.dart';
import 'sync_keys.dart';

/// Keeps the key of each synced copy this phone uses in its secure storage,
/// and where the platform can, in the store it syncs between the patient's
/// phones (iCloud Keychain, Block Store). Here one entry per copy and account,
/// there one per copy, apart from the backup's. Nothing here is logged.
class SyncKeyVault {
  const SyncKeyVault({required SecureStorageWrapper local, CloudKeyStore? synced})
      : _local = local,
        _synced = synced;

  static const _prefix = 'balsm.own_sync.key.';

  final SecureStorageWrapper _local;
  final CloudKeyStore? _synced;

  /// The key that the account with the tag [owner] (`backupOwnerTag`) stored
  /// on this phone itself. Another account's is never given.
  Future<SyncKeys?> read(String setId, {required String owner}) => _local.readToken(_entry(setId, owner)).then(_keys);

  /// The key kept here before its owner was noted with it: nobody can tell
  /// from it whose it is.
  Future<SyncKeys?> readFormer(String setId) => _local.readToken('$_prefix$setId').then(_keys);

  /// The key another phone left in the synced store. Null when there is none,
  /// or that store cannot be read. The store belongs to the phone's Apple or
  /// Google account, which several Balsm accounts may share: only for the
  /// account whose copy it is.
  Future<SyncKeys?> readSynced(String setId) async {
    final other = await _trying(() async => _synced?.get(setId));
    return other == null ? null : SyncKeys(other.master);
  }

  /// Only the phone's own storage has to work: the synced one is a
  /// convenience, and the password opens the copy without it.
  Future<void> write(String setId, SyncKeys keys, {required String owner}) async {
    await _local.writeToken(_entry(setId, owner), base64Encode(keys.master));
    await _trying(() async {
      if (await _synced?.isAvailable() ?? false) await _synced?.put(VaultedKey(setId, keys.master));
    });
  }

  /// Forgets the key of [owner] here. [everywhere]: the copy is deleted, so
  /// the synced entry has no use either.
  Future<void> delete(String setId, {required String? owner, required bool everywhere}) async {
    if (owner != null) await _local.deleteToken(_entry(setId, owner));
    await _local.deleteToken('$_prefix$setId');
    if (everywhere) await _trying(() async => _synced?.delete(setId));
  }

  static String _entry(String setId, String owner) => '$_prefix$setId.$owner';

  static SyncKeys? _keys(String? stored) => stored == null ? null : SyncKeys(base64Decode(stored));

  static Future<T?> _trying<T>(Future<T?> Function() body) async {
    try {
      return await body();
    } on Exception {
      return null;
    }
  }
}
