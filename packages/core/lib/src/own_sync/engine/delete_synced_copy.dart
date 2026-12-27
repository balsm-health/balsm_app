import '../crypto/sync_set_header.dart';
import '../store/sync_store.dart';
import 'in_turn.dart';

/// Deletes the synced copy [setId] from [store] for every phone: its first
/// object first, so that a phone that looks meanwhile finds the copy gone.
/// Can be repeated when it was cut short.
///
/// [alsoNamed]: objects this phone knows of, as a listing may lag behind.
Future<void> deleteSyncedCopy(SyncStore store, String setId, {Set<String> alsoNamed = const {}}) async {
  final listed = (await store.changes(setId, null)).present;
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
