import 'package:collection/collection.dart';
import 'package:meta/meta.dart';

import '../crypto/sync_exceptions.dart';
import '../crypto/sync_set_header.dart';
import '../store/sync_store.dart';
import 'in_turn.dart';

/// A synced copy that is in the patient's cloud, before this phone uses it.
@immutable
class FoundCopy {
  const FoundCopy({required this.setId, required this.account, required this.madeAt, required this.header});

  final String setId;

  /// The provider's account it was found in (`SyncStore.accountId`).
  final String account;

  /// When its first object was written, by the cloud's clock.
  final DateTime madeAt;

  /// Null when a newer app version wrote it: this one cannot open it.
  final SyncSetHeader? header;

  bool isOf(String ownerTag) => header?.ownerTag == ownerTag;
}

/// Every synced copy in [store], the newest first. A damaged one is left out:
/// nothing can be done with it.
Future<List<FoundCopy>> findSyncedCopies(SyncStore store) async {
  final account = await store.accountId();
  final newest = (await store.headers())
      .groupListsBy((h) => h.setId)
      .values
      // A changed password leaves the former header there for a while.
      .map((headers) => maxBy(headers, (h) => h.object.createdAt)!);
  return newest.map((h) => _read(h, account)).nonNulls.sorted((a, b) => b.madeAt.compareTo(a.madeAt));
}

/// The one of [copies], newest first, to use: the newest that anything was
/// written to beside its first object. One that has nothing more is what is
/// left when turning sync on, or starting again, broke off: the phone that
/// made it deletes it, so it is never given (`isUnfinished`).
Future<({FoundCopy? copy, bool isUnfinished})> pickSyncedCopy(SyncStore store, Iterable<FoundCopy> copies) async {
  final filled = await inTurn(
    copies,
    (c) async => (await store.changes(c.setId, null)).present.any((o) => o.tag != SyncSetHeader.tag) ? c : null,
  );
  final copy = filled.nonNulls.firstOrNull;
  return (copy: copy, isUnfinished: copy == null && copies.isNotEmpty);
}

FoundCopy? _read(FoundHeader found, String account) {
  FoundCopy copy(SyncSetHeader? header) =>
      FoundCopy(setId: found.setId, account: account, madeAt: found.object.createdAt, header: header);
  try {
    return copy(SyncSetHeader.decode(found.bytes));
  } on SyncTooNewException {
    return copy(null);
  } on SyncObjectException {
    return null;
  }
}
