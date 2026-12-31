import 'package:collection/collection.dart';
import 'package:drift/drift.dart';
import 'package:meta/meta.dart';

import '../crypto/sync_envelope.dart';
import '../crypto/sync_exceptions.dart';
import '../crypto/sync_keys.dart';
import '../model/sync_kind.dart';
import '../model/sync_table_map.dart';
import '../policy/sync_policy.dart';
import '../store/sync_store.dart';
import '../track/cloud_ids.dart';
import '../track/item_rows.dart';
import '../track/item_states.dart';
import 'in_turn.dart';
import 'sync_body.dart';

/// What joining a synced copy will do: how many items of each kind arrive on
/// this phone, and how many go from it to the patient's other phones.
@immutable
class JoinPreview {
  const JoinPreview({required this.kinds, required this.arriving, required this.leaving});

  /// The kinds that sync there.
  final Set<SyncKind> kinds;
  final Map<SyncKind, int> arriving;
  final Map<SyncKind, int> leaving;
}

/// Reads the copy without changing anything, here or there. Null when its
/// choice list cannot be read just now.
Future<JoinPreview?> previewJoin({
  required GeneratedDatabase db,
  required String userId,
  required SyncStore store,
  required String setId,
  required SyncKeys keys,
  required Set<SyncKind> supported,
}) async {
  final envelope = SyncEnvelope(keys);
  final objects = (await store.changes(setId, null)).present;
  Future<List<({SyncObjectInfo object, Map<String, Object?> body})>> open(Set<String> tags) async => (await inTurn(
        objects.where((o) => tags.contains(o.tag)),
        (o) async {
          final bytes = await store.get(setId, o.name);
          if (bytes == null) return null;
          try {
            return (object: o, body: await envelope.open(bytes, setId: setId, name: o.name, tag: o.tag));
          } on SyncObjectException {
            return null;
          }
        },
      ))
          .nonNulls
          .toList();

  final lists = await open({await keys.tagOf(SyncBody.policyBucket)});
  final policy = lists
      .map((l) => SyncBody.policyFrom(l.body, writtenAt: l.object.createdAt))
      .fold<SyncPolicy?>(null, (all, p) => all?.merge(p) ?? p);
  if (policy == null) return null;
  final scopes = policy.scopes.where((s) => supported.contains(SyncKind.tryParse(s.kind))).toList();
  final on = scopes.map((s) => (s.kind, s.profile)).toSet();
  final buckets = Map.fromEntries(
    await inTurn(
      scopes.expand((s) => Iterable.generate(s.buckets, (i) => (scope: s, index: i))),
      (b) async => MapEntry(await keys.tagOf(b.scope.bucketName(b.index)), b),
    ),
  );
  // What does not belong there is not taken in either.
  List<StoredItem> itemsOf(({SyncObjectInfo object, Map<String, Object?> body}) o) {
    final (:scope, :index) = buckets[o.object.tag]!;
    try {
      return SyncBody.itemsFrom(
        o.body,
        scope: scope,
        index: index,
        isOn: (kind) => on.contains((kind, scope.profile)),
        writtenAt: o.object.createdAt,
      );
    } on SyncObjectException {
      return const [];
    }
  }

  final inCloud = (await open(buckets.keys.toSet()))
      .expand(itemsOf)
      .where((i) => i.state.hasContent && _isCounted(i.entity))
      .map((i) => (entity: i.entity, id: i.itemId, kind: SyncKind.tryParse(i.kind)!))
      .toSet();
  final ids = await CloudIds.load(db, userId);
  final here = (await inTurn(
    kSyncEntities.where((e) => _isCounted(e.name)),
    (e) async => (await ItemRows(db, userId).read(e, ids)).map(
      (r) => (item: (entity: e.name, id: r.itemId, kind: r.kind), isSent: on.contains((r.kind.name, r.profile))),
    ),
  ))
      .expand((r) => r)
      .toList();
  final hereIds = here.map((r) => (r.item.entity, r.item.id)).toSet();
  final cloudIds = inCloud.map((i) => (i.entity, i.id)).toSet();
  Map<SyncKind, int> count(Iterable<({String entity, String id, SyncKind kind})> items) =>
      items.groupListsBy((i) => i.kind).map((kind, items) => MapEntry(kind, items.length));
  return JoinPreview(
    kinds: scopes.map((s) => SyncKind.tryParse(s.kind)!).toSet(),
    arriving: count(inCloud.where((i) => !hereIds.contains((i.entity, i.id)))),
    leaving: count(here.where((r) => r.isSent && !cloudIds.contains((r.item.entity, r.item.id))).map((r) => r.item)),
  );
}

/// Whether the patient thinks of it as an entry: a profile's own columns and
/// the family groups are not.
bool _isCounted(String entity) =>
    syncEntityNamed(entity)?.table != 'health_profile' && syncEntityNamed(entity)?.table != 'member_group';
