import 'package:collection/collection.dart';

import '../crypto/join_code.dart';
import '../crypto/sync_exceptions.dart';
import '../crypto/sync_join_offer.dart';
import '../crypto/sync_keys.dart';
import '../store/sync_store.dart';
import 'in_turn.dart';
import 'join_claims.dart';

/// How long a [JoinCode] opens the copy, by the cloud's own clock.
const Duration kJoinCodeLasts = Duration(minutes: 5);

/// The key of the copy [setId], opened with the [code] that another phone
/// shows. The offer is deleted from the cloud before the key is given, so the
/// code works once and opens nothing afterwards, whatever reads the cloud.
///
/// Throws [SyncJoinCodeException] when there is no such offer: it was used or
/// withdrawn, is too old, or the code is another one. A mistyped code leaves
/// the offer as it is. What the [store] throws says nothing of the code: the
/// same phone, which [claims] remembers, can use it again. When the offer went
/// meanwhile, that is a [SyncJoinOfferGoneException].
Future<SyncKeys> takeJoinOffer(
  SyncStore store, {
  required String setId,
  required JoinCode code,
  JoinClaims? claims,
}) async {
  final mine = claims ?? JoinClaims.ofThisPhone;
  Future<List<SyncObjectInfo>> listed() async =>
      (await store.changes(setId, null)).present.where((o) => o.tag == SyncJoinOffer.tag).toList();
  final opened = (await inTurn(await listed(), (o) async {
    final bytes = await store.get(setId, o.name);
    final keys = bytes == null ? null : await SyncJoinOffer.tryDecode(bytes)?.openWith(code);
    return keys == null ? null : (offer: o, keys: keys);
  }))
      .nonNulls
      .firstOrNull;
  if (opened == null) {
    throw mine.offerOf(code) == null ? const SyncJoinCodeException() : const SyncJoinOfferGoneException();
  }
  final offer = opened.offer;
  mine.begin(code, offer: offer.name);
  // A new claim each time, also when one was stored before: its time is now,
  // and whoever comes after it sees it.
  final name = await store.newName();
  mine.add(code, name);
  final claim = await store.putNew(
    setId,
    name: name,
    tag: SyncJoinOffer.tag,
    bytes: SyncJoinOffer.claimOn(offer.name),
  );
  final own = mine.of(code);
  final others = await inTurn((await listed()).where((o) => !own.contains(o.name)), (o) async {
    final bytes = await store.get(setId, o.name);
    return bytes != null && SyncJoinOffer.isClaimOn(offer.name, bytes);
  });
  // Looked at after the claims: whoever takes it deletes the offer first.
  final isThere = await store.has(setId, offer.name);
  await store.delete(setId, offer.name);
  try {
    await inTurn(own, (name) => store.delete(setId, name));
  } on SyncStoreException {
    // It says nothing, and a later sync removes it.
  }
  final isTooOld = claim.createdAt.difference(offer.createdAt) > kJoinCodeLasts;
  if (others.contains(true) || isTooOld) {
    mine.end(code);
    throw const SyncJoinCodeException();
  }
  if (!isThere) throw const SyncJoinOfferGoneException();
  mine.end(code);
  return opened.keys;
}
