import 'package:collection/collection.dart';

import '../crypto/join_code.dart';
import '../crypto/sync_exceptions.dart';
import '../crypto/sync_keys.dart';
import '../crypto/sync_set_header.dart';
import '../store/sync_store.dart';

/// How long a [JoinCode] opens the copy, by the cloud's own clock.
const Duration kJoinCodeLasts = Duration(minutes: 5);

/// The key of the copy [setId], opened with the [code] that another phone
/// shows. The offer is taken out of the cloud before the key is given, so the
/// code works once.
///
/// Throws [SyncJoinCodeException] when there is no such offer: it was used or
/// withdrawn, is too old, or the code is another one. A mistyped code leaves
/// the offer as it is.
Future<SyncKeys> takeJoinOffer(SyncStore store, {required String setId, required JoinCode code}) async {
  Future<List<FoundHeader>> headers() async => (await store.headers()).where((h) => h.setId == setId).toList();
  final before = await headers();
  final newest = maxBy(before, (h) => h.object.createdAt);
  if (newest == null) throw const SyncJoinCodeException();
  final header = SyncSetHeader.decode(newest.bytes);
  final keys = await header.openWithCode(code);
  final mine = await store.putNew(
    setId,
    name: await store.newName(),
    tag: SyncSetHeader.tag,
    bytes: header.copyWith().encode(),
  );
  // Written meanwhile: somebody else took it, or the first phone withdrew it.
  final known = {mine.name, ...before.map((h) => h.object.name)};
  final isTaken = (await headers()).any((h) => !known.contains(h.object.name));
  final age = mine.createdAt.difference(newest.object.createdAt);
  if (isTaken || age > kJoinCodeLasts) throw const SyncJoinCodeException();
  return keys;
}
