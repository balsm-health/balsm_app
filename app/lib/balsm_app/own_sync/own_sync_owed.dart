import 'dart:convert';

import 'package:core/core.dart';
import 'package:core/own_sync.dart';

import '../storage_target.dart';
import 'own_sync_ports.dart';

typedef OwnSyncCopy = ({StorageTarget cloud, String setId});

/// Work on synced copies that has to happen even if the cloud cannot be
/// reached now, or the account is gone from this phone: kept in the secure
/// storage and tried again.
class OwnSyncOwed {
  const OwnSyncOwed(this._ports);

  final OwnSyncPorts _ports;

  static const _toDelete = 'balsm.own_sync.to_delete';
  static const _password = 'balsm.own_sync.password.';
  static const _owner = 'balsm.own_sync.owner.';

  Future<List<OwnSyncCopy>> copiesToDelete() async =>
      (jsonDecode(await _ports.tokens.readToken(_toDelete) ?? '[]') as List<Object?>)
          .cast<Map<String, Object?>>()
          .map((c) => (cloud: StorageTarget.tryFromId(c['cloud']! as String)!, setId: c['set']! as String))
          .toList();

  Future<void> _keepToDelete(Iterable<OwnSyncCopy> copies) => copies.isEmpty
      ? _ports.tokens.deleteToken(_toDelete)
      : _ports.tokens.writeToken(
          _toDelete,
          jsonEncode(copies.map((c) => {'cloud': c.cloud.id, 'set': c.setId}).toList()),
        );

  /// Forgets the key of each copy, and deletes the copies now or later.
  Future<void> deleteCopies(Iterable<OwnSyncCopy> copies) async {
    await _keepToDelete({...await copiesToDelete(), ...copies});
    await Future.forEach(copies, (c) => forget(c.setId, everywhere: true));
    await retry();
  }

  /// Deletes what is still to be deleted. What cannot be reached stays owed.
  Future<void> retry() async {
    await Future.forEach(await copiesToDelete(), (copy) async {
      final open = _ports.openStore(copy.cloud);
      try {
        await deleteSyncedCopy(open.store, copy.setId);
        await _keepToDelete((await copiesToDelete()).where((c) => c != copy));
      } on SyncStoreException {
        // Later.
      } finally {
        await open.close();
      }
    });
  }

  /// This phone stops using the copy [setId].
  Future<void> forget(String setId, {required bool everywhere}) async {
    await _ports.vault.delete(setId, everywhere: everywhere);
    await _ports.prefs.forget(setId);
    await Future.forEach(const [_password, _owner], (key) => _ports.tokens.deleteToken('$key$setId'));
  }

  /// The copy [setId] is used by the account with [ownerTag] from here on.
  Future<void> keepOwner(String setId, String ownerTag) => _ports.tokens.writeToken('$_owner$setId', ownerTag);

  /// [password] opens the copy from the next run on. Only the wrapped key is
  /// kept until then, never the password.
  Future<void> changePassword(String setId, String password) async {
    final keys = await _ports.vault.read(setId);
    if (keys == null) return;
    await _ports.tokens.writeToken(
      '$_password$setId',
      jsonEncode((await wrapMaster(keys.master, password)).toJson()),
    );
  }

  /// Brings the first object of [setId] up to date: a new password, or the
  /// account having gone online under another id.
  Future<void> settle(
    OwnSyncEngine engine,
    String setId,
    SyncStore store, {
    required String cloud,
    required String ownerTag,
  }) async {
    final password = await _ports.tokens.readToken('$_password$setId');
    final owner = await _ports.tokens.readToken('$_owner$setId');
    if (password == null && owner == ownerTag) return;
    await engine.updateHeader(
      cloud: cloud,
      store: store,
      change: (header) => header.copyWith(
        ownerTag: owner == ownerTag ? null : ownerTag,
        password: password == null ? null : WrappedKey.fromJson(jsonDecode(password) as Map<String, dynamic>),
      ),
    );
    await keepOwner(setId, ownerTag);
    if (password == await _ports.tokens.readToken('$_password$setId')) {
      await _ports.tokens.deleteToken('$_password$setId');
    }
  }
}
