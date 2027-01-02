import 'dart:convert';

import 'package:collection/collection.dart';
import 'package:drift/drift.dart';

import '../clock/sync_stamp.dart';
import '../engine/in_turn.dart';
import '../engine/sync_watch.dart';
import '../merge/item_merge.dart';
import '../merge/item_state.dart';
import '../model/sync_entity.dart';
import '../model/sync_table_map.dart';
import 'cloud_ids.dart';
import 'item_rows.dart';
import 'item_states.dart';

/// Finds what the patient changed since the last look, by comparing, and
/// stamps only that. The triggers' marks say where to look and when it
/// happened; they never say what.
///
/// A value this phone never compared before is not a change made now: it
/// becomes a starting version and is joined with what is known of the item. A
/// difference no mark tells the time of counts as made just after what it
/// replaces.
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

  /// The long part of a full look, ahead of it and in small transactions:
  /// gives what was never looked at its first version, the same one [run]
  /// would give it. May stop anywhere and be repeated; [run] still has to
  /// follow, and then finds little to write.
  Future<void> prepare({
    required DateTime Function() now,
    required DateTime Function(DateTime phoneTime) at,
    required String phone,
    required SyncWatch watch,
  }) async {
    if (!await _isFull()) return;
    final before = await CloudIds.load(_db, _userId);
    final unseen = await inTurn(kSyncEntities, (entity) async {
      final known = await _states.knownIds(entity.name);
      final ids = await _rows.idsOf(entity);
      return ids.where((id) => !known.contains(before.itemOut(entity, id) ?? id)).slices(SyncWatch.itemsAtOnce).map(
            (part) => (entity: entity, ids: part),
          );
    });
    final parts = unseen.expand((p) => p).toList();
    final total = parts.map((p) => p.ids.length).sum;
    await Future.forEach(parts.indexed, (p) async {
      final (index, part) = p;
      await watch.report(SyncStep.looking, parts.take(index).map((p) => p.ids.length).sum, total);
      await _db.transaction(() async {
        final ids = await CloudIds.load(_db, _userId);
        final touched = (await _marks())[part.entity.table] ?? const {};
        final marks = Map.fromEntries(part.ids.map((id) => MapEntry(id, touched[id] ?? timeUnknown)));
        final look = await _look(part.entity, ids, marks, isFull: false);
        await _keepChanges(look, now: now(), at: at, phone: phone, isFull: true, paused: await paused());
      });
    });
    if (total > 0) await watch.report(SyncStep.looking, total, total);
  }

  /// Must run inside a transaction with whatever relies on the result. The
  /// account's `full_scan` stays set: clear it once what is held was tried
  /// again too.
  ///
  /// [at] turns this phone's time into the cloud's. Deletions in [confirmed]
  /// were made on purpose. [isRepeated]: everything was compared a moment ago,
  /// by the same work, so only what is marked needs a look.
  Future<void> run({
    required DateTime now,
    required DateTime Function(DateTime phoneTime) at,
    required String phone,
    Set<KindOfProfile> confirmed = const {},
    SyncWatch watch = const SyncWatch(),
    bool isRepeated = false,
  }) async {
    final isFull = !isRepeated && await _isFull();
    final marks = await _marks();
    if (!isFull && marks.isEmpty) return;
    final ids = await CloudIds.load(_db, _userId);
    final looks = await inTurn(kSyncEntities, (e) async {
      if (isFull) await watch.pause();
      return _look(e, ids, marks[e.table] ?? const {}, isFull: isFull);
    });
    final before = await paused();
    final paused_ = {...before.difference(confirmed), ...await _guard(looks, confirmed)};
    DateTime? when(int? mark) => _when(mark, now, at);
    await Future.forEach(looks, (look) async {
      await Future.forEach(look.forgotten, _forget);
      await _keepChanges(look, now: now, at: at, phone: phone, isFull: isFull, paused: paused_, watch: watch);
      await Future.forEach(look.gone, (family) async {
        if (paused_.contains(_Look.scopeOfFamily(family))) return;
        final item = family.values.first;
        await _states.keep(
          item.key,
          _deleted(look.entity, family, at: when(look.marks[look.localIdOf(item.itemId)]), phone: phone),
          profile: item.profile,
          live: null,
        );
      });
    });
    if (isFull) await _keepUnseenDeletions(looks, marks, when: when, phone: phone);
    await _forgetMarks(looks, marks, paused_);
  }

  /// What was deleted before it was ever looked at: only the mark is left. It
  /// counts as deleted then, so it does not come back from the cloud.
  ///
  /// More than [guardedCount] at once, or together with a whole profile, is
  /// left alone and does come back: nobody can be asked about items this
  /// phone knows nothing of.
  Future<void> _keepUnseenDeletions(
    List<_Look> looks,
    Map<String, Map<String, int>> marks, {
    required DateTime? Function(int? mark) when,
    required String phone,
  }) async {
    final gone = Map.fromEntries(
      await inTurn(marks.entries, (t) async {
        final entity = kSyncEntities.where((e) => e.table == t.key).firstOrNull;
        final touched = t.value.entries.where((m) => m.value != timeUnknown).map((m) => m.key).toSet();
        return MapEntry(t.key, entity == null ? const <String>{} : await _rows.goneOf(entity, touched));
      }),
    );
    if (gone['health_profile']?.isNotEmpty ?? false) return;
    final unseen = looks
        .where((l) => l.entity.deletion != DeletionRule.never)
        .expand((l) => (gone[l.entity.table] ?? const <String>{}).map((id) => (look: l, id: id)))
        .where((d) => !d.look.families.containsKey(d.look.itemIdOf(d.id)))
        .toList();
    if (unseen.map((d) => d.id).toSet().length > guardedCount) return;
    await Future.forEach(unseen, (d) {
      final entity = d.look.entity;
      final mark = RemovalMark(stamp: SyncStamp.next(when(marks[entity.table]![d.id])!, phone));
      return _states.keep(
        (entity: entity.name, itemId: d.look.itemIdOf(d.id)),
        ItemMerge(entity).resolve({entity.kindOf(const {}).name: ItemState(deleted: mark)}),
        profile: '',
        live: null,
      );
    });
  }

  static DateTime? _when(int? mark, DateTime now, DateTime Function(DateTime phoneTime) at) =>
      mark == null || mark == timeUnknown
          ? null
          : at(mark > now.millisecondsSinceEpoch ? now : DateTime.fromMillisecondsSinceEpoch(mark));

  /// Remembers what the rows of [look] say that is new.
  Future<void> _keepChanges(
    _Look look, {
    required DateTime now,
    required DateTime Function(DateTime phoneTime) at,
    required String phone,
    required bool isFull,
    required Set<KindOfProfile> paused,
    SyncWatch? watch,
  }) =>
      Future.forEach(look.present.indexed, (r) async {
        final (index, row) = r;
        if (index % SyncWatch.itemsAtOnce == SyncWatch.itemsAtOnce - 1) await watch?.pause();
        if (paused.contains(look.scopeOf(row))) return;
        final family = look.families[row.itemId] ?? const {};
        final change = _changed(
          look.entity,
          row,
          family,
          at: _when(look.marks[row.localId], now, at),
          now: at(now),
          phone: phone,
          isFull: isFull,
        );
        if (change == null) return;
        await _states.keep(
          (entity: look.entity.name, itemId: row.itemId),
          change.item,
          profile: row.profile,
          live: row,
          hold: family.values.map((s) => s.hold).nonNulls.firstOrNull ?? (change.isBehind ? ItemHold.waiting : null),
        );
        // The row is written when everything is compared.
        if (change.isBehind) await _compareAll();
      });

  /// In place of a time in `own_sync_dirty`: look at the item, but nobody
  /// knows when it changed.
  static const timeUnknown = 0;

  /// Records that these rows of [table] were changed by the app and not by
  /// the patient: the other phones hear of it, and it beats no edit.
  static Future<void> markAsOurs(GeneratedDatabase db, String table, Iterable<String> ids) => db.customStatement(
        'UPDATE own_sync_dirty SET at = $timeUnknown WHERE tbl = ? AND item_id IN (SELECT value FROM json_each(?))',
        [table, jsonEncode(ids.toList())],
      );

  Future<void> _compareAll() =>
      _db.customStatement('UPDATE own_sync_account SET full_scan = 1 WHERE user_id = ?', [_userId]);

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

  /// Pauses each kind of a profile that lost too much at once, and gives them.
  Future<Set<KindOfProfile>> _guard(List<_Look> looks, Set<KindOfProfile> confirmed) async {
    final missing = looks
        .expand((l) => l.gone.map((f) => (look: l, family: f)))
        .groupListsBy((m) => _Look.scopeOfFamily(m.family)!);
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

  /// What the row says that is not known yet; null when that is nothing.
  /// `isBehind`: the row is not what is to be used, and has to be written.
  ///
  /// [at] is null when nobody knows the time. While [isFull], rows may have
  /// arrived unrecorded, so an item seen for the first time is not taken for
  /// one the patient just added: something in it was changed at [at], and
  /// nobody can tell what ([SyncStamp.unsure]).
  ({MergedItem item, bool isBehind})? _changed(
    SyncEntity entity,
    ItemRow row,
    Map<String, StoredItem> family, {
    required DateTime? at,
    required DateTime now,
    required String phone,
    required bool isFull,
  }) {
    final merge = ItemMerge(entity);
    final states = family.map((kind, s) => MapEntry(kind, ItemStates.withRowValues(s.state, row)));
    final known = states.entries.where((s) => s.value.hasContent).firstOrNull;
    // No file here is no news while nobody said that there was one: another
    // phone may have one that it could not read so far.
    final values = {...row.values};
    if (states.values.every((s) => s.groups[SyncGroup.attachment] == null)) {
      values.removeWhere((name, value) => name == SyncGroup.attachment && _isEmpty(value));
    }
    final everything = states.values.fold(SeenStamps.none, (seen, s) => seen.union(s.allSeen));
    final isAgain = known == null && everything.stamps.isNotEmpty;
    // Deleted before, and here though the patient did not add it again.
    if (isAgain && at == null) return null;
    GroupVersion first(Values value) => switch (at) {
          final at? when isAgain =>
            GroupVersion(stamp: SyncStamp.next(at, phone, after: everything.stamps), seen: everything, value: value),
          final at? when !isFull && !_isEmpty(value) =>
            GroupVersion(stamp: SyncStamp.next(at, phone, after: everything.stamps), value: value),
          _ => _starting(value, row.date, now, isUnsure: at != null),
        };
    if (known == null) {
      final item = merge.resolve({
        ...states,
        row.kind.name: ItemState(
          groups: values.map((name, value) => MapEntry(name, [first(value)])),
          deleted: states[row.kind.name]?.deleted,
          added: row.added,
          carried: row.carried,
        ),
      });
      return (item: item, isBehind: false);
    }
    bool isCompared(String group) => _inUse(merge, known.value, group)?.hash != null;
    final edited = values.entries
        .where((g) => isCompared(g.key) && _inUse(merge, known.value, g.key)?.hash != fingerprint(g.value))
        .map((g) {
      final versions = known.value.groups[g.key] ?? const <GroupVersion>[];
      final stamp = at == null
          ? SyncStamp.justAfter(versions.map((v) => v.stamp), phone)
          : SyncStamp.next(at, phone, after: everything.stamps);
      return MapEntry(g.key, _edited(merge, g.key, versions, g.value, stamp));
    });
    final firsts = Map.fromEntries(
      values.entries.whereNot((g) => isCompared(g.key)).map((g) => MapEntry(g.key, [first(g.value)])),
    );
    final added = {...row.added, ...known.value.added};
    if (edited.isEmpty && firsts.isEmpty && added.length == known.value.added.length && row.kind.name == known.key) {
      return null;
    }
    final item = merge.resolve({
      ...states,
      known.key: merge.join(
        known.value.copyWith(
          groups: {...known.value.groups, ...Map.fromEntries(edited)},
          added: added,
          carried: row.carried,
        ),
        ItemState(groups: firsts),
      ),
    });
    return (
      item: item,
      isBehind: firsts.keys
          .whereNot((g) => merge.isUndecided(g, item.states[item.kind]?.groups[g] ?? const []))
          .any((g) => fingerprint(item.values[g]) != fingerprint(values[g])),
    );
  }

  static GroupVersion? _inUse(ItemMerge merge, ItemState state, String group) {
    final versions = state.groups[group] ?? const <GroupVersion>[];
    return versions.where((v) => v.hash != null).firstOrNull ??
        (versions.isEmpty ? null : merge.inUse(group, versions));
  }

  /// [value] in place of the version the patient saw, and of others that say
  /// the same. The rest, waiting for an answer, keep waiting, unless this edit
  /// would lose to them unseen.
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
    // What waits for an answer was never shown here, unless it is the row's
    // own: then its value was read from the row just now.
    final isShown = !merge.isUndecided(group, versions) || fingerprint(seenOne?.value) == fingerprint(value);
    bool isSeen(GroupVersion v) => isShown && v.stamp == seenOne?.stamp || fingerprint(v.value) == seenOne?.hash;
    final waiting = versions.whereNot(isSeen).toList();
    final mine = having(versions.where(isSeen));
    final next = [...waiting, mine];
    return merge.inUse(group, next).stamp == stamp ? next : [having(versions)];
  }

  /// The version of a value that was here before sync, or that may have been.
  static GroupVersion _starting(Values value, int date, DateTime now, {required bool isUnsure}) {
    final isEmpty = _isEmpty(value);
    final ms = isEmpty ? 0 : date.clamp(0, now.millisecondsSinceEpoch);
    final hash = fingerprint(value);
    return GroupVersion(
      stamp: isUnsure
          ? SyncStamp.unsure(ms, isEmpty: isEmpty, valueHash: hash)
          : SyncStamp.starting(ms, isEmpty: isEmpty, valueHash: hash),
      value: value,
    );
  }

  /// Never filled in, as far as the value alone tells.
  static bool _isEmpty(Values value) => value.values.every((v) => v == null || v is List && v.isEmpty);

  static MergedItem _deleted(
    SyncEntity entity,
    Map<String, StoredItem> family, {
    required DateTime? at,
    required String phone,
  }) {
    final states = family.map((kind, s) => MapEntry(kind, s.state));
    final seen = states.values.fold(SeenStamps.none, (seen, s) => seen.union(s.allSeen));
    final stamp = at == null ? SyncStamp.justAfter(seen.stamps, phone) : SyncStamp.next(at, phone, after: seen.stamps);
    final mark = RemovalMark(stamp: stamp, seen: seen);
    return ItemMerge(entity).resolve({
      ...states,
      states.keys.first: ItemMerge(entity).join(states.values.first, ItemState(deleted: mark)),
    });
  }

  /// Clears the marks that were looked at. Whatever a pause left out, new
  /// items included, keeps its mark or gets one, so it is looked at again. A
  /// mark that may belong to another account that syncs here is left to it.
  Future<void> _forgetMarks(List<_Look> looks, Map<String, Map<String, int>> marks, Set<KindOfProfile> paused) async {
    final waiting = looks.expand(
      (l) => [
        ...l.gone.where((f) => paused.contains(_Look.scopeOfFamily(f))).map((f) => l.localIdOf(f.values.first.itemId)),
        ...l.present.where((r) => paused.contains(l.scopeOf(r))).map((r) => r.localId),
      ].map((id) => (table: l.entity.table, id: id)),
    );
    await Future.forEach(
      waiting,
      (w) => _db.customStatement(
        'INSERT OR IGNORE INTO own_sync_dirty (tbl, item_id, at) VALUES (?, ?, ?)',
        [w.table, w.id, timeUnknown],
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

  /// The kind and profile [row] is known under, or else belongs to.
  KindOfProfile scopeOf(ItemRow row) =>
      scopeOfFamily(families[row.itemId] ?? const {}) ?? (kind: row.kind.name, profile: row.profile);

  static KindOfProfile? scopeOfFamily(Map<String, StoredItem> family) =>
      family.values.where((s) => s.state.hasContent).map((s) => (kind: s.kind, profile: s.profile)).firstOrNull;

  String localIdOf(String itemId) => ids?.itemIn(entity, itemId) ?? itemId;

  String itemIdOf(String localId) => ids?.itemOut(entity, localId) ?? localId;
}
