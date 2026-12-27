import 'dart:convert';

import 'package:core/core.dart';
import 'package:core/own_sync.dart';

import '../storage_target.dart';
import 'own_sync.dart';
import 'own_sync_ports.dart';

/// A synced copy and the provider's account it is in; null for one made before
/// that was kept.
typedef OwnSyncCopy = ({StorageTarget cloud, String setId, String? account});

/// Work on synced copies that has to happen even if the cloud cannot be
/// reached now, or the account is gone from this phone: kept in the secure
/// storage and tried again.
class OwnSyncOwed {
  const OwnSyncOwed(this._ports);

  final OwnSyncPorts _ports;

  static const _toDelete = 'balsm.own_sync.to_delete';
  static const _password = 'balsm.own_sync.password.';
  static const _owner = 'balsm.own_sync.owner.';

  /// Copies of an account that is gone, or that a new one took the place of.
  /// [inUse] (`syncedCopiesInUse`) are left out: a deletion that was noted and
  /// then broke off before sync ended here is still to be decided.
  Future<List<OwnSyncCopy>> copiesToDelete({Set<String> inUse = const {}}) async =>
      (jsonDecode(await _ports.tokens.readToken(_toDelete) ?? '[]') as List<Object?>)
          .cast<Map<String, Object?>>()
          .map(
            (c) => (
              cloud: StorageTarget.tryFromId(c['cloud']! as String)!,
              setId: c['set']! as String,
              account: c['account'] as String?,
            ),
          )
          .where((c) => !inUse.contains(c.setId))
          .toList();

  Future<void> _keepToDelete(Iterable<OwnSyncCopy> copies) => copies.isEmpty
      ? _ports.tokens.deleteToken(_toDelete)
      : _ports.tokens.writeToken(
          _toDelete,
          jsonEncode(copies.map((c) => {'cloud': c.cloud.id, 'set': c.setId, 'account': c.account}).toList()),
        );

  /// Notes that [copies] are to be deleted. Before anything else, so that the
  /// deletion is not lost when what follows breaks off.
  Future<void> owe(Iterable<OwnSyncCopy> copies) async => _keepToDelete({...await copiesToDelete(), ...copies});

  /// Deletes what is still to be deleted. What cannot be reached stays owed,
  /// also when the phone is signed in to another account of the provider.
  Future<void> retry({required Set<String> inUse}) async {
    final owed = await copiesToDelete(inUse: inUse);
    // iCloud is out of an Android phone's reach.
    await Future.forEach(owed.where((c) => ownSyncClouds.contains(c.cloud)), (copy) async {
      final open = _ports.openStore(copy.cloud);
      try {
        await deleteSyncedCopy(open.store, copy.setId, account: copy.account);
        await _cancel(copy.setId);
      } on SyncStoreException {
        // Later.
      } finally {
        await open.close();
      }
    });
  }

  Future<void> _cancel(String setId) async => _keepToDelete((await copiesToDelete()).where((c) => c.setId != setId));

  /// "Stop on this phone": the copy stays, whatever was noted before.
  Future<void> leave(String setId) async {
    await _cancel(setId);
    await forget(setId, everywhere: false);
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
