import 'dart:convert';

import 'package:collection/collection.dart';
import 'package:drift/drift.dart';

import '../clock/sync_stamp.dart';
import '../engine/in_turn.dart';
import '../merge/item_merge.dart';
import '../merge/item_state.dart';
import '../model/sync_entity.dart';
import '../model/sync_table_map.dart';
import 'cloud_ids.dart';
import 'item_rows.dart';
import 'item_states.dart';

/// A kind of a profile.
typedef KindOfProfile = ({String kind, String profile});

/// Finds what the patient changed since the last look, by comparing, and
/// stamps only that. The triggers' marks say where to look and when it
/// happened; they never say what.
class ChangeCapture {
  ChangeCapture(this._db, this._userId)
      : _rows = ItemRows(_db, _userId),
        _states = ItemStates(_db, _userId);

  final GeneratedDatabase _db;
  final String _userId;
  final ItemRows _rows;
  final ItemStates _states;

  /// The deletion guard: more items than this, and more than half of a kind
  /// of a profile, gone in one look is asked about before it is sent.
  static const guardedCount = 20;

  /// Must run inside a transaction with whatever relies on the result.
  ///
  /// [at] turns this phone's time into the cloud's. Deletions in [confirmed]
  /// were made on purpose.
  Future<void> run({
    required DateTime now,
    required DateTime Function(DateTime phoneTime) at,
    required String phone,
    Set<KindOfProfile> confirmed = const {},
  }) async {
    final isFull = await _isFull();
    final marks = await _marks();
    if (!isFull && marks.isEmpty) return;
    final ids = await CloudIds.load(_db, _userId);
    final looks = await inTurn(
      kSyncEntities,
      (e) => _look(e, ids, marks[e.table] ?? const {}, isFull: isFull),
    );
    final before = await paused();
    final paused_ = {...before.difference(confirmed), ...await _guard(looks, confirmed)};
    DateTime when(int? mark) =>
        at(mark == null || mark > now.millisecondsSinceEpoch ? now : DateTime.fromMillisecondsSinceEpoch(mark));
    await Future.forEach(looks, (look) async {
      await Future.forEach(look.forgotten, _forget);
      await Future.forEach(look.present, (row) async {
        final family = look.families[row.itemId] ?? const {};
        if (paused_.contains(_scopeOf(family) ?? (kind: row.kind.name, profile: row.profile))) return;
        final change = _changed(
          look.entity,
          row,
          family,
          at: when(look.marks[row.localId]),
          phone: phone,
          isMarked: look.marks.containsKey(row.localId),
        );
        if (change == null) return;
        await _states.keep(
          (entity: look.entity.name, itemId: row.itemId),
          change,
          profile: row.profile,
          live: row,
          isHeld: family.values.any((s) => s.isHeld),
        );
      });
      await Future.forEach(look.gone, (family) async {
        if (paused_.contains(_scopeOf(family))) return;
        final item = family.values.first;
        await _states.keep(
          item.key,
          _deleted(look.entity, family, at: when(look.marks[look.localIdOf(item.itemId)]), phone: phone),
          profile: item.profile,
          live: null,
        );
      });
    });
    await _forgetMarks(looks, marks, paused_, now);
    if (isFull) {
      await _db.customStatement('UPDATE own_sync_account SET full_scan = 0 WHERE user_id = ?', [_userId]);
    }
  }

  /// The kinds waiting for "Were these deleted on purpose?".
  Future<Set<KindOfProfile>> paused() async => (await _db.customSelect(
        'SELECT kind, profile FROM own_sync_paused WHERE user_id = ?',
        variables: [Variable.withString(_userId)],
      ).get())
          .map((r) => (kind: r.read<String>('kind'), profile: r.read<String>('profile')))
          .toSet();

  Future<bool> _isFull() async => (await _db.customSelect(
        'SELECT full_scan FROM own_sync_account WHERE user_id = ?',
        variables: [Variable.withString(_userId)],
      ).getSingle())
          .read<bool>('full_scan');

  /// When each marked row was last touched, by table and local id.
  Future<Map<String, Map<String, int>>> _marks() async =>
      (await _db.customSelect('SELECT tbl, item_id, at FROM own_sync_dirty').get())
          .groupListsBy((r) => r.read<String>('tbl'))
          .map(
            (table, rows) => MapEntry(
              table,
              Map.fromEntries(rows.map((r) => MapEntry(r.read<String>('item_id'), r.read<int>('at')))),
            ),
          );

  Future<_Look> _look(SyncEntity entity, CloudIds ids, Map<String, int> marks, {required bool isFull}) async {
    if (!isFull && marks.isEmpty) return _Look.nothing(entity);
    final present = await _rows.read(entity, ids, localIds: isFull ? null : marks.keys);
    final known = await _states.ofEntity(
      entity.name,
      itemIds: isFull ? null : marks.keys.map((id) => ids.itemOut(entity, id) ?? id),
    );
    final families = familiesOf(known).map((key, family) => MapEntry(key.itemId, family));
    final there = present.map((r) => r.itemId).toSet();
    final missing = families.entries
        .where((f) => !there.contains(f.key) && f.value.values.any((s) => s.state.hasContent && !s.isHeld))
        .map((f) => f.value)
        .toList();
    final elsewhere = await _rows.othersOf(entity, missing.map((f) => f.values.first.itemId));
    // A row that moved to another account or whose profile is gone was not
    // deleted by the patient.
    bool isForgotten(Map<String, StoredItem> family) {
      final item = family.values.first;
      return entity.deletion == DeletionRule.never ||
          elsewhere.contains(item.itemId) ||
          item.profile.isNotEmpty && ids.profileIn(item.profile) == null;
    }

    return _Look(
      entity: entity,
      ids: ids,
      marks: marks,
      present: present,
      families: families,
      forgotten: missing.where(isForgotten).toList(),
      gone: missing.whereNot(isForgotten).toList(),
    );
  }

  static KindOfProfile? _scopeOf(Map<String, StoredItem> family) =>
      family.values.where((s) => s.state.hasContent).map((s) => (kind: s.kind, profile: s.profile)).firstOrNull;

  /// Pauses each kind of a profile that lost too much at once, and gives them.
  Future<Set<KindOfProfile>> _guard(List<_Look> looks, Set<KindOfProfile> confirmed) async {
    final missing =
        looks.expand((l) => l.gone.map((f) => (look: l, family: f))).groupListsBy((m) => _scopeOf(m.family)!);
    if (missing.values.every((m) => m.length <= guardedCount)) return const {};
    final counts = await _states.counts();
    final tooMany = missing.entries.where(
      (m) => m.value.length > guardedCount && m.value.length * 2 > (counts[m.key] ?? 0) && !confirmed.contains(m.key),
    );
    await Future.forEach(
      tooMany,
      (scope) => _db.customStatement(
        'INSERT OR REPLACE INTO own_sync_paused (user_id, kind, profile, missing) VALUES (?, ?, ?, ?)',
        [_userId, scope.key.kind, scope.key.profile, scope.value.length],
      ),
    );
    return tooMany.map((m) => m.key).toSet();
  }

  /// Not known here any more: the objects that may hold it are read again.
  Future<void> _forget(Map<String, StoredItem> family) async {
    await _states.forget(family.values.first.key);
    await readAgain();
  }

  /// Has every object read and merged again at the next run.
  Future<void> readAgain() =>
      _db.customStatement('UPDATE own_sync_object SET merged = 0 WHERE user_id = ? AND merged = 1', [_userId]);

  MergedItem? _changed(
    SyncEntity entity,
    ItemRow row,
    Map<String, StoredItem> family, {
    required DateTime at,
    required String phone,
    required bool isMarked,
  }) {
    final merge = ItemMerge(entity);
    final states = family.map((kind, s) => MapEntry(kind, ItemStates.withRowValues(s.state, row)));
    final known = states.entries.where((s) => s.value.hasContent).firstOrNull;
    final everything = states.values.fold(SeenStamps.none, (seen, s) => seen.union(s.allSeen));
    final stamp = SyncStamp.next(at, phone, after: everything.stamps);
    if (known == null) {
      final isNew = everything.stamps.isEmpty && !isMarked;
      return merge.resolve({
        ...states,
        row.kind.name: ItemState(
          groups: row.values.map(
            (name, value) => MapEntry(name, [
              if (isNew) _starting(value, row.date, at) else GroupVersion(stamp: stamp, seen: everything, value: value),
            ]),
          ),
          deleted: states[row.kind.name]?.deleted,
          added: row.added,
          carried: row.carried,
        ),
      });
    }
    final edited = row.values.entries
        .where((g) => _inUse(merge, known.value, g.key)?.hash != fingerprint(g.value))
        .map((g) => MapEntry(g.key, _edited(merge, g.key, known.value.groups[g.key] ?? const [], g.value, stamp)));
    final added = {...row.added, ...known.value.added};
    if (edited.isEmpty && added.length == known.value.added.length && row.kind.name == known.key) return null;
    return merge.resolve({
      ...states,
      known.key: known.value.copyWith(
        groups: {...known.value.groups, ...Map.fromEntries(edited)},
        added: added,
        carried: row.carried,
      ),
    });
  }

  static GroupVersion? _inUse(ItemMerge merge, ItemState state, String group) {
    final versions = state.groups[group] ?? const <GroupVersion>[];
    return versions.where((v) => v.hash != null).firstOrNull ??
        (versions.isEmpty ? null : merge.inUse(group, versions));
  }

  /// [value] in place of the version the patient saw. Others that wait for an
  /// answer keep waiting, unless this edit would lose to them unseen.
  static List<GroupVersion> _edited(
    ItemMerge merge,
    String group,
    List<GroupVersion> versions,
    Values value,
    SyncStamp stamp,
  ) {
    final seenOne = _inUse(merge, ItemState(groups: {group: versions}), group);
    final columns = merge.entity?.group(group)?.keys ?? const <String>{};
    final unknown = Map.fromEntries((seenOne?.value ?? const {}).entries.where((e) => !columns.contains(e.key)));
    GroupVersion having(Iterable<GroupVersion> seen) => GroupVersion(
          stamp: stamp,
          seen: seen.fold(SeenStamps.none, (all, v) => all.union(v.seen).including([v.stamp])),
          value: {...unknown, ...value},
        );
    final waiting = versions.where((v) => v.stamp != seenOne?.stamp).toList();
    final mine = having([if (seenOne != null) seenOne]);
    final next = [...waiting, mine];
    return merge.inUse(group, next).stamp == stamp ? next : [having(versions)];
  }

  /// The version of a value that was here before sync.
  static GroupVersion _starting(Values value, int date, DateTime now) {
    final isEmpty = value.values.every((v) => v == null || v is List && v.isEmpty);
    final ms = isEmpty ? 0 : date.clamp(0, now.millisecondsSinceEpoch);
    return GroupVersion(
      stamp: SyncStamp.starting(ms, isEmpty: isEmpty, valueHash: fingerprint(value)),
      value: value,
    );
  }

  static MergedItem _deleted(
    SyncEntity entity,
    Map<String, StoredItem> family, {
    required DateTime at,
    required String phone,
  }) {
    final states = family.map((kind, s) => MapEntry(kind, s.state));
    final seen = states.values.fold(SeenStamps.none, (seen, s) => seen.union(s.allSeen));
    final mark = RemovalMark(stamp: SyncStamp.next(at, phone, after: seen.stamps), seen: seen);
    return ItemMerge(entity).resolve({
      ...states,
      states.keys.first: ItemMerge(entity).join(states.values.first, ItemState(deleted: mark)),
    });
  }

  /// Clears the marks that were looked at. Those of a paused kind stay, and
  /// each of its missing items gets one, so it is looked at again. A mark
  /// that may belong to another account that syncs here is left to it.
  Future<void> _forgetMarks(
    List<_Look> looks,
    Map<String, Map<String, int>> marks,
    Set<KindOfProfile> paused,
    DateTime now,
  ) async {
    final waiting = looks.expand(
      (l) => [...l.gone, ...l.present.map((r) => l.families[r.itemId]).nonNulls]
          .where((f) => paused.contains(_scopeOf(f)))
          .map((f) => (table: l.entity.table, id: l.localIdOf(f.values.first.itemId))),
    );
    await Future.forEach(
      waiting,
      (w) => _db.customStatement(
        'INSERT OR IGNORE INTO own_sync_dirty (tbl, item_id, at) VALUES (?, ?, ?)',
        [w.table, w.id, now.millisecondsSinceEpoch],
      ),
    );
    final isAlone = (await _db.customSelect('SELECT 1 FROM own_sync_account').get()).length == 1;
    final mine = looks.expand(
      (l) => [...l.present.map((r) => r.localId), ...l.families.keys.map(l.localIdOf)]
          .map((id) => (table: l.entity.table, id: id)),
    );
    final done = (isAlone ? marks.entries.expand((t) => t.value.keys.map((id) => (table: t.key, id: id))) : mine)
        .toSet()
        .difference(waiting.toSet());
    await Future.forEach(
      done.groupListsBy((m) => m.table).entries,
      (t) => _db.customStatement(
        'DELETE FROM own_sync_dirty WHERE tbl = ? AND item_id IN (SELECT value FROM json_each(?))',
        [t.key, jsonEncode(t.value.map((m) => m.id).toList())],
      ),
    );
  }
}

class _Look {
  const _Look({
    required this.entity,
    required this.ids,
    required this.marks,
    required this.present,
    required this.families,
    required this.forgotten,
    required this.gone,
  });

  const _Look.nothing(this.entity)
      : ids = null,
        marks = const {},
        present = const [],
        families = const {},
        forgotten = const [],
        gone = const [];

  final SyncEntity entity;
  final CloudIds? ids;
  final Map<String, int> marks;
  final List<ItemRow> present;

  /// By item id.
  final Map<String, Map<String, StoredItem>> families;
  final List<Map<String, StoredItem>> forgotten;
  final List<Map<String, StoredItem>> gone;

  String localIdOf(String itemId) => ids?.itemIn(entity, itemId) ?? itemId;
}
