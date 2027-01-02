import 'dart:convert';

import 'package:core/core.dart';
import 'package:core/own_sync.dart';

import '../storage_target.dart';
import 'own_sync.dart';
import 'own_sync_ports.dart';

/// A copy to delete, and the installation that noted it.
typedef _Note = ({OwnSyncCopy copy, String? by});

/// Work on synced copies that has to happen even if the cloud cannot be
/// reached now, or the account is gone from this phone: kept in the secure
/// storage and tried again.
///
/// The iPhone's Keychain outlives the app, and what is in use is known only
/// from the database, which does not. So a note counts only for the database
/// it was made with; after installing Balsm again the patient is asked.
class OwnSyncOwed {
  const OwnSyncOwed(this._ports, this._db);

  final OwnSyncPorts _ports;
  final GeneratedDatabase _db;

  static const _toDelete = 'balsm.own_sync.to_delete';
  static const _password = 'balsm.own_sync.password.';
  static const String _owner = OwnSyncPorts.ownerEntry;

  /// Copies of an account that is gone, that a new one took the place of, or
  /// that never came into use.
  Future<List<OwnSyncCopy>> copiesToDelete() async => _copies(isOurs: true);

  /// Noted by an earlier installation: only the patient can say whether they
  /// may go.
  Future<List<OwnSyncCopy>> copiesToAskAbout() async => _copies(isOurs: false);

  Future<List<OwnSyncCopy>> _copies({required bool isOurs}) async {
    final notes = await _notes();
    if (notes.isEmpty) return const [];
    final inUse = await syncedCopiesInUse(_db);
    final here = await ownSyncInstallation(_db);
    return notes.where((n) => !inUse.contains(n.copy.setId) && (n.by == here) == isOurs).map((n) => n.copy).toList();
  }

  Future<List<_Note>> _notes() async => (jsonDecode(await _ports.tokens.readToken(_toDelete) ?? '[]') as List<Object?>)
      .cast<Map<String, Object?>>()
      .map(
        (c) => (
          copy: (
            cloud: StorageTarget.tryFromId(c['cloud']! as String)!,
            setId: c['set']! as String,
            account: c['account'] as String?,
          ),
          by: c['by'] as String?,
        ),
      )
      .toList();

  Future<void> _keepNotes(Iterable<_Note> notes) => notes.isEmpty
      ? _ports.tokens.deleteToken(_toDelete)
      : _ports.tokens.writeToken(
          _toDelete,
          jsonEncode(
            notes
                .map((n) => {'cloud': n.copy.cloud.id, 'set': n.copy.setId, 'account': n.copy.account, 'by': n.by})
                .toList(),
          ),
        );

  /// Notes that [copies] are to be deleted, once they are not in use. Before
  /// anything else, so that it is not lost when what follows breaks off.
  Future<void> owe(Iterable<OwnSyncCopy> copies) async {
    final here = await ownSyncInstallation(_db);
    final ids = copies.map((c) => c.setId).toSet();
    await _keepNotes([
      ...(await _notes()).where((n) => !ids.contains(n.copy.setId)),
      ...copies.map((c) => (copy: c, by: here)),
    ]);
  }

  /// A copy that is in use is not to be deleted, whatever was noted when
  /// something broke off. Only while nothing else changes what is in use.
  Future<void> dropInUse() async {
    final notes = await _notes();
    if (notes.isEmpty) return;
    final inUse = await syncedCopiesInUse(_db);
    if (notes.any((n) => inUse.contains(n.copy.setId))) {
      await _keepNotes(notes.where((n) => !inUse.contains(n.copy.setId)));
    }
  }

  /// [retry] at start-up and on coming back. Setting up a copy may be under
  /// way: then it is left for the next time.
  Future<void> retryAlone() async {
    if ((await _notes()).isEmpty || await _ports.isRestoring()) return;
    final lock = _ports.lock();
    if (!await lock.tryAcquire()) return;
    try {
      await retry();
    } finally {
      await lock.release();
    }
  }

  /// Deletes what is still to be deleted, and the keys with it. What cannot
  /// be reached stays owed, also when the phone is signed in to another
  /// account of the provider. Only with the clouds to itself.
  Future<void> retry() async {
    await dropInUse();
    final owed = await copiesToDelete();
    // iCloud is out of an Android phone's reach.
    await Future.forEach(owed.where((c) => ownSyncClouds.contains(c.cloud)), (copy) async {
      final open = _ports.openStore(copy.cloud);
      try {
        await deleteSyncedCopy(open.store, copy.setId, account: copy.account);
        await leave(copy.setId, everywhere: true);
      } on SyncStoreException {
        // Later.
      } finally {
        await open.close();
      }
    });
  }

  Future<void> _cancel(String setId) async => _keepNotes((await _notes()).where((n) => n.copy.setId != setId));

  /// "Stop on this phone": the copy stays, whatever was noted before.
  Future<void> leave(String setId, {String? owner, bool everywhere = false}) async {
    await _cancel(setId);
    await forget(setId, owner: owner, everywhere: everywhere);
  }

  /// This phone stops using the copy [setId]. [owner]: the tag of the account
  /// that does; else the one that was noted.
  Future<void> forget(String setId, {required bool everywhere, String? owner}) async {
    final noted = await _ports.ownerOf(setId);
    await Future.forEach({owner, noted}, (tag) => _ports.vault.delete(setId, owner: tag, everywhere: everywhere));
    await _ports.prefs.forget(setId);
    await Future.forEach(const [_password, _owner], (key) => _ports.tokens.deleteToken('$key$setId'));
  }

  /// The copy [setId] is used by the account with [ownerTag] from here on.
  Future<void> keepOwner(String setId, String ownerTag) => _ports.tokens.writeToken('$_owner$setId', ownerTag);

  /// [password] opens the copy from the next run on. Only the wrapped key is
  /// kept until then, never the password.
  Future<void> changePassword(String setId, SyncKeys keys, String password) async {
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
    final owner = await _ports.ownerOf(setId);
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
