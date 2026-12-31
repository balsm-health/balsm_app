import 'package:core/core.dart';
import 'package:core/own_sync.dart';

import 'own_sync_ports.dart';

/// Which key one account may use for a synced copy. A key that lies here, or
/// in the store iCloud or Google syncs, is no proof of whose data it opens:
/// two people may share the phone, or its Apple or Google account.
class OwnSyncKeys {
  const OwnSyncKeys(this._ports, this._db, this._userId);

  final OwnSyncPorts _ports;
  final GeneratedDatabase _db;
  final String _userId;

  /// [onlyHere]: the key is not given to the patient's other devices through
  /// their Apple or Google account ([SyncSetHeader.keepsKeyHere]). Null when
  /// that cannot be told now.
  Future<void> keep(String setId, SyncKeys keys, {bool? onlyHere = false}) async =>
      _ports.vault.write(setId, keys, owner: await backupOwnerTag(_userId), onlyHere: onlyHere);

  /// The key of a copy that was found; null when the password or a code has to
  /// be asked for.
  Future<SyncKeys?> ofFound(FoundCopy copy) async {
    final tag = await backupOwnerTag(_userId);
    final own = await _ports.vault.read(copy.setId, owner: tag);
    if (own != null || !copy.isOf(tag)) return own;
    return await _ports.vault.readFormer(copy.setId) ?? await _ports.vault.readSynced(copy.setId);
  }

  /// The key of a copy this account uses. Its first object is asked for
  /// ([copies]) only where nothing here says whose the key is.
  Future<SyncKeys?> ofCopyInUse(String setId, {required Future<List<FoundCopy>> Function() copies}) async {
    final tag = await backupOwnerTag(_userId);
    final own = await _ports.vault.read(setId, owner: tag);
    if (own != null) return own;
    final keys = await _ofFormerSelf(setId) ?? await _ofItsOwnCopy(setId, tag, copies);
    if (keys != null) await keep(setId, keys);
    return keys;
  }

  /// Stored by this account before keys had an owner, or before it went online
  /// under another id.
  Future<SyncKeys?> _ofFormerSelf(String setId) async {
    final noted = await _ports.ownerOf(setId);
    if (noted == null || (await _othersUsing(setId)).contains(noted)) return null;
    return await _ports.vault.read(setId, owner: noted) ?? await _ports.vault.readFormer(setId);
  }

  Future<SyncKeys?> _ofItsOwnCopy(String setId, String tag, Future<List<FoundCopy>> Function() copies) async {
    final keys = await _ports.vault.readFormer(setId) ?? await _ports.vault.readSynced(setId);
    if (keys == null) return null;
    try {
      return (await copies()).any((c) => c.setId == setId && c.isOf(tag)) ? keys : null;
    } on SyncStoreException {
      return null;
    }
  }

  /// The tags of the other accounts on this phone that use the copy.
  Future<Set<String>> _othersUsing(String setId) async {
    final users = await _db.customSelect(
      'SELECT user_id FROM own_sync_cloud WHERE set_id = ? AND user_id <> ?',
      variables: [Variable.withString(setId), Variable.withString(_userId)],
    ).get();
    return (await Future.wait(users.map((r) => backupOwnerTag(r.read<String>('user_id'))))).toSet();
  }
}
