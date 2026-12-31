import 'dart:convert';

import '../../backup/keys/backup_key_vault.dart';
import '../../secure_storage/secure_storage_wrapper.dart';
import 'sync_keys.dart';

/// Keeps the key of each synced copy this phone uses in its secure storage,
/// and where the platform can, in the store it syncs between the patient's
/// phones (iCloud Keychain, Block Store). Here one entry per copy and account,
/// there one per copy, apart from the backup's. Nothing here is logged.
///
/// The patient may have started again because someone else has one of the
/// devices: the key of such a copy is never put into the synced store.
class SyncKeyVault {
  const SyncKeyVault({required SecureStorageWrapper local, CloudKeyStore? synced})
      : _local = local,
        _synced = synced;

  static const _prefix = 'balsm.own_sync.key.';

  /// Beside the key of a copy that stays on this device.
  static const _onlyHere = 'balsm.own_sync.key_only_here.';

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
  ///
  /// [onlyHere]: the key is not for the synced store, from now on and however
  /// often it is written again. Null where that cannot be told now: the synced
  /// store is left as it is.
  Future<void> write(String setId, SyncKeys keys, {required String owner, bool? onlyHere = false}) async {
    // Noted first: ended in between, the key is not taken for a shared one.
    if (onlyHere ?? false) await _local.writeToken('$_onlyHere$setId', '1');
    await _local.writeToken(_entry(setId, owner), base64Encode(keys.master));
    if (await isOnlyHere(setId)) {
      await _trying(() async => _synced?.delete(setId));
      return;
    }
    if (onlyHere == null) return;
    await _trying(() async {
      if (await _synced?.isAvailable() ?? false) await _synced?.put(VaultedKey(setId, keys.master));
    });
  }

  /// Whether the key of the copy never goes into the synced store.
  Future<bool> isOnlyHere(String setId) async => await _local.readToken('$_onlyHere$setId') != null;

  /// Forgets the key of [owner] here. [everywhere]: the copy is deleted, so
  /// the synced entry has no use either. Else it stays known that a key is not
  /// for the synced store: the copy may be joined again.
  Future<void> delete(String setId, {required String? owner, required bool everywhere}) async {
    if (owner != null) await _local.deleteToken(_entry(setId, owner));
    await _local.deleteToken('$_prefix$setId');
    if (!everywhere) return;
    await _trying(() async => _synced?.delete(setId));
    await _local.deleteToken('$_onlyHere$setId');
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
