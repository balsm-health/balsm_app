import '../crypto/sync_set_header.dart';
import '../store/sync_store.dart';
import 'in_turn.dart';

/// Deletes the synced copy [setId] from [store] for every phone: its first
/// object first, so that a phone that looks meanwhile finds the copy gone.
/// Can be repeated when it was cut short.
///
/// [account]: whose cloud the copy is in. Throws [SyncOtherAccountException]
/// in another one, where not finding it means nothing. Null when that was
/// never kept: then only finding the copy shows that this is the right one.
///
/// [alsoNamed]: objects this phone knows of, as a listing may lag behind.
Future<void> deleteSyncedCopy(
  SyncStore store,
  String setId, {
  required String? account,
  Set<String> alsoNamed = const {},
}) async {
  if (account != null && account != await store.accountId()) throw const SyncOtherAccountException();
  final listed = (await store.changes(setId, null)).present;
  if (account == null && listed.isEmpty) throw const SyncOtherAccountException();
  final all = {
    ...listed.where((o) => o.tag == SyncSetHeader.tag).map((o) => o.name),
    ...listed.where((o) => o.tag != SyncSetHeader.tag).map((o) => o.name),
    ...alsoNamed,
  };
  await inTurn(all, (name) => store.delete(setId, name));
  // Written by another phone meanwhile. What one writes later still, it
  // removes itself when it finds the copy gone.
  final late = (await store.changes(setId, null)).present.map((o) => o.name).toSet().difference(all);
  await inTurn(late, (name) => store.delete(setId, name));
}
