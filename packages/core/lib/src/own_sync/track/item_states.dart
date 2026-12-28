import 'dart:convert';

import 'package:drift/drift.dart';
import 'package:meta/meta.dart';

import '../merge/item_merge.dart';
import '../merge/item_state.dart';
import '../model/sync_entity.dart';
import '../model/sync_table_map.dart';
import 'file_refs.dart';
import 'item_rows.dart';

/// Why an item, or a part of it, is not in its place.
enum ItemHold {
  /// For something else: a profile, or what it hangs on.
  waiting(1),

  /// This phone could not store it. The patient is told, and it is tried
  /// again at every run.
  refused(2);

  const ItemHold(this.stored);
  final int stored;
}

/// What is known of one item in one kind, as `own_sync_version` keeps it.
@immutable
class StoredItem {
  const StoredItem({
    required this.entity,
    required this.itemId,
    required this.kind,
    required this.profile,
    required this.state,
    this.hold,
    this.needsReview = false,
  });

  /// A `SyncEntity` name, or a newer app version's.
  final String entity;
  final String itemId;
  final String kind;
  final String profile;
  final ItemState state;

  /// Null when it is in its place, all of it.
  final ItemHold? hold;
  bool get isHeld => hold != null;
  final bool needsReview;

  ItemKey get key => (entity: entity, itemId: itemId);
}

/// A kind of a profile.
typedef KindOfProfile = ({String kind, String profile});

typedef ItemKey = ({String entity, String itemId});

/// Reads and writes `own_sync_version` for one account.
class ItemStates {
  const ItemStates(this._db, this._userId);

  final GeneratedDatabase _db;
  final String _userId;

  /// Which share of its kind an item is in, before "modulo the number of
  /// buckets": FNV-1a of its id, the same on every phone.
  static int spread(String itemId) =>
      utf8.encode(itemId).fold(0x811c9dc5, (h, b) => ((h ^ b) * 0x01000193) & 0x7fffffff);

  Future<List<StoredItem>> ofEntity(String entity, {Iterable<String>? itemIds}) => itemIds != null && itemIds.isEmpty
      ? Future.value(const [])
      : _select('entity = ?${itemIds == null ? '' : ' AND item_id IN (SELECT value FROM json_each(?))'}', [
          Variable.withString(entity),
          if (itemIds != null) Variable.withString(jsonEncode(itemIds.toList())),
        ]);

  /// The ids of the items of [entity] that are known.
  Future<Set<String>> knownIds(String entity) async => (await _db.customSelect(
        'SELECT DISTINCT item_id FROM own_sync_version WHERE user_id = ? AND entity = ?',
        variables: [Variable.withString(_userId), Variable.withString(entity)],
      ).get())
          .map((r) => r.read<String>('item_id'))
          .toSet();

  Future<List<StoredItem>> inBucket({
    required String kind,
    required String profile,
    required int buckets,
    required int index,
  }) =>
      _select('kind = ? AND profile = ? AND bucket % ? = ?', [
        Variable.withString(kind),
        Variable.withString(profile),
        Variable.withInt(buckets),
        Variable.withInt(index),
      ]);

  Future<List<StoredItem>> held() => _select('held > 0', const []);

  /// Where something is that this phone could not store.
  Future<Set<({String kind, String profile})>> refused() async => (await _db.customSelect(
        'SELECT DISTINCT kind, profile FROM own_sync_version WHERE user_id = ? AND held = ?',
        variables: [Variable.withString(_userId), Variable.withInt(ItemHold.refused.stored)],
      ).get())
          .map((r) => (kind: r.read<String>('kind'), profile: r.read<String>('profile')))
          .toSet();

  Future<List<StoredItem>> toReview() => _select('needs_review = 1', const []);

  Future<List<StoredItem>> _select(String where, List<Variable<Object>> variables) async => (await _db.customSelect(
        'SELECT entity, item_id, kind, profile, state, held, needs_review FROM own_sync_version '
        'WHERE user_id = ? AND $where',
        variables: [Variable.withString(_userId), ...variables],
      ).get())
          .map(
            (r) => StoredItem(
              entity: r.read<String>('entity'),
              itemId: r.read<String>('item_id'),
              kind: r.read<String>('kind'),
              profile: r.read<String>('profile'),
              state: ItemState.fromJson(jsonDecode(r.read<String>('state'))),
              hold: ItemHold.values.where((h) => h.stored == r.read<int>('held')).firstOrNull,
              needsReview: r.read<int>('needs_review') == 1,
            ),
          )
          .toList();

  /// Every file that any version of an item in [scopes] names, those of kinds
  /// of items only a newer app version knows included. One filed under another
  /// kind belongs to the copy there ([ItemState.isWithdrawn]).
  Future<List<({KindOfProfile scope, String hash, int size})>> filesNamedIn(Set<KindOfProfile> scopes) async =>
      (await _select('content = 1 AND state LIKE ?', [Variable.withString('%"${SyncGroup.attachment}"%')]))
          .where((i) => scopes.contains((kind: i.kind, profile: i.profile)) && !i.state.isWithdrawn)
          .expand(
            (i) => (i.state.groups[SyncGroup.attachment] ?? const <GroupVersion>[])
                .map((v) => FileRefs.namedBy(v.value))
                .nonNulls
                .map((f) => (scope: (kind: i.kind, profile: i.profile), hash: f.hash, size: f.size)),
          )
          .toList();

  /// How many items there are in each kind of each profile.
  Future<Map<({String kind, String profile}), int>> counts() async => Map.fromEntries(
        (await _db.customSelect(
          'SELECT kind, profile, COUNT(*) AS n FROM own_sync_version WHERE user_id = ? AND content = 1 '
          'GROUP BY kind, profile',
          variables: [Variable.withString(_userId)],
        ).get())
            .map((r) => MapEntry((kind: r.read<String>('kind'), profile: r.read<String>('profile')), r.read<int>('n'))),
      );

  /// The newest change in each bucket that holds anything.
  Future<Map<int, int>> revisions({required String kind, required String profile, required int buckets}) async =>
      Map.fromEntries(
        (await _db.customSelect(
          'SELECT bucket % ? AS b, MAX(rev) AS r FROM own_sync_version WHERE user_id = ? AND kind = ? AND profile = ? '
          'GROUP BY b',
          variables: [
            Variable.withInt(buckets),
            Variable.withString(_userId),
            Variable.withString(kind),
            Variable.withString(profile),
          ],
        ).get())
            .map((r) => MapEntry(r.read<int>('b'), r.read<int>('r'))),
      );

  Future<int> revision() async => (await _db.customSelect(
        'SELECT rev FROM own_sync_account WHERE user_id = ?',
        variables: [Variable.withString(_userId)],
      ).getSingle())
          .read<int>('rev');

  /// Keeps what was decided about an item. [live] is its row as it is now;
  /// what the row holds is not kept twice. Writes nothing when nothing is
  /// new.
  Future<void> keep(
    ItemKey key,
    MergedItem merged, {
    required String profile,
    required ItemRow? live,
    ItemHold? hold,
  }) async {
    final entity = syncEntityNamed(key.entity);
    final merge = ItemMerge(entity);
    final before = Map.fromEntries((await ofEntity(key.entity, itemIds: [key.itemId])).map((s) => MapEntry(s.kind, s)));
    await Future.forEach(merged.states.entries, (e) async {
      final isHere = e.key == merged.kind;
      final next = StoredItem(
        entity: key.entity,
        itemId: key.itemId,
        kind: e.key,
        profile: profile,
        state: withoutRowValues(e.value, merge, live),
        hold: isHere || merged.isDeleted ? hold : null,
        needsReview: isHere && merged.needsReview(entity),
      );
      final old = before[e.key];
      final isSame = old != null && old.profile == next.profile && _text(old.state) == _text(next.state);
      if (isSame && old.hold == next.hold && old.needsReview == next.needsReview) return;
      await _write(next, isChange: !isSame);
    });
  }

  static String _text(ItemState state) => jsonEncode(state.toJson(forCloud: false));

  Future<void> _write(StoredItem item, {required bool isChange}) async {
    if (isChange) {
      await _db.customStatement('UPDATE own_sync_account SET rev = rev + 1 WHERE user_id = ?', [_userId]);
    }
    await _db.customStatement(
      'INSERT INTO own_sync_version '
      '(user_id, kind, entity, item_id, profile, bucket, state, content, held, needs_review, rev) '
      'VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, (SELECT rev FROM own_sync_account WHERE user_id = ?)) '
      'ON CONFLICT (user_id, kind, entity, item_id) DO UPDATE SET profile = excluded.profile, '
      'state = excluded.state, content = excluded.content, held = excluded.held, '
      'needs_review = excluded.needs_review${isChange ? ', rev = excluded.rev' : ''}',
      [
        _userId,
        item.kind,
        item.entity,
        item.itemId,
        item.profile,
        spread(item.itemId),
        _text(item.state),
        if (item.state.hasContent) 1 else 0,
        item.hold?.stored ?? 0,
        if (item.needsReview) 1 else 0,
        _userId,
      ],
    );
  }

  /// As if it had never been seen here. Nothing is sent about it.
  Future<void> forget(ItemKey key) => _db.customStatement(
        'DELETE FROM own_sync_version WHERE user_id = ? AND entity = ? AND item_id = ?',
        [_userId, key.entity, key.itemId],
      );

  /// Everything known under profile [from] belongs to [to], and counts as new
  /// there: its place in a cloud is another one.
  Future<void> moveProfile({required String from, required String to}) async {
    await _db.customStatement('UPDATE own_sync_account SET rev = rev + 1 WHERE user_id = ?', [_userId]);
    await _db.customStatement(
      'UPDATE own_sync_version SET profile = ?, rev = (SELECT rev FROM own_sync_account WHERE user_id = ?) '
      'WHERE user_id = ? AND profile = ?',
      [to, _userId, _userId, from],
    );
    await _db.customStatement(
      'UPDATE OR REPLACE own_sync_paused SET profile = ? WHERE user_id = ? AND profile = ?',
      [to, _userId, from],
    );
  }

  /// [state] with the values its row holds filled in.
  static ItemState withRowValues(ItemState state, ItemRow? live) => live == null
      ? state
      : state.copyWith(
          groups: state.groups.map(
            (name, versions) => MapEntry(
              name,
              versions.map((v) => v.value == null && v.hash != null ? v.withValue(live.values[name]) : v).toList(),
            ),
          ),
        );

  /// The reverse of [withRowValues]. A value the row could not hold in full
  /// (a field only a newer app knows) stays, and so does which file it has: the
  /// row says only where that is. While the file cannot be read, that is what
  /// is known of it.
  static ItemState withoutRowValues(ItemState state, ItemMerge merge, ItemRow? live) => state.copyWith(
        groups: state.groups.map((name, versions) {
          final held = live?.values[name];
          final isAttached = name == SyncGroup.attachment;
          if (held == null && isAttached && live != null) return MapEntry(name, versions);
          if (held == null) return MapEntry(name, versions.map((v) => v.withHash(null)).toList());
          final hash = fingerprint(held);
          final used = merge.inUse(name, versions);
          return MapEntry(
            name,
            versions
                .map(
                  (v) => v.stamp != used.stamp
                      ? v.withHash(null)
                      : v.withHash(hash).withValue(!isAttached && fingerprint(v.value) == hash ? null : v.value),
                )
                .toList(),
          );
        }),
      );
}

/// Items grouped by what they are, each with its state in every kind.
Map<ItemKey, Map<String, StoredItem>> familiesOf(Iterable<StoredItem> items) => items.fold(
      {},
      (all, s) => all..putIfAbsent(s.key, () => {})[s.kind] = s,
    );
