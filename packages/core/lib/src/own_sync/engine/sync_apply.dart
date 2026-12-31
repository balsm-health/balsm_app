import 'dart:convert';

import 'package:collection/collection.dart';
import 'package:drift/drift.dart';
import 'package:meta/meta.dart';

import '../../data_source/phone_full.dart';
import '../clock/sync_stamp.dart';
import '../merge/item_merge.dart';
import '../merge/item_state.dart';
import '../model/sync_entity.dart';
import '../model/sync_table_map.dart';
import '../policy/sync_policy.dart';
import '../track/change_capture.dart';
import '../track/cloud_ids.dart';
import '../track/file_refs.dart';
import '../track/item_rows.dart';
import '../track/item_states.dart';
import '../track/sync_schema.dart';
import 'in_turn.dart';
import 'removed_rows.dart';
import 'sync_accounts.dart';
import 'sync_watch.dart';

/// An item as merged, to be put into the app's tables.
@immutable
class Arrival {
  const Arrival({required this.key, required this.profile, required this.merged});

  final ItemKey key;
  final String profile;
  final MergedItem merged;
}

/// Puts merged items into the app's tables and remembers what was decided.
/// An item that cannot be placed yet is kept and tried again later; it never
/// stops the others.
class SyncApply {
  SyncApply(
    this._db,
    this._userId, {
    required this.now,
    required this.addsProfiles,
    SyncWatch? watch,
    this.staying = const {},
  })  : _watch = watch,
        _rows = ItemRows(_db, _userId),
        _states = ItemStates(_db, _userId),
        _removed = RemovedRows(_db, _userId),
        _refs = FileRefs(_db, _userId);

  final GeneratedDatabase _db;
  final String _userId;
  final DateTime now;

  /// Whether a family member this phone does not know may be added without
  /// asking whether it is one it has.
  final bool addsProfiles;
  final SyncWatch? _watch;

  /// Items deleted elsewhere whose part of a row stays all the same, and goes
  /// back to the other phones.
  final Set<ItemKey> staying;
  final ItemRows _rows;
  final ItemStates _states;
  final RemovedRows _removed;
  final FileRefs _refs;

  /// Runs inside the caller's transaction.
  ///
  /// Each write that may be refused is undone alone. Should something else
  /// fail, the item it is about is looked for by halves and set aside, so the
  /// rest still goes in.
  Future<void> run(List<Arrival> arrivals) async {
    if (arrivals.isEmpty || await _tried(() => _putAll(arrivals))) return;
    if (arrivals.length > 1) {
      final half = arrivals.length ~/ 2;
      await run(arrivals.sublist(0, half));
      return run(arrivals.sublist(half));
    }
    final item = arrivals.single;
    return _states.keep(item.key, item.merged, profile: item.profile, live: null, hold: ItemHold.refused);
  }

  Future<void> _putAll(List<Arrival> arrivals) async {
    final byEntity = arrivals.groupListsBy((a) => a.key.entity);
    final timesBefore = await _timesOf(byEntity);
    final (:extras, :retimed) = await withoutSyncTracking(_db, () async {
      await Future.forEach(kSyncEntities.reversed, (e) => _remove(e, _where(byEntity[e.name], isDeleted: true)));
      await Future.forEach(kSyncEntities, (e) => _place(e, _where(byEntity[e.name], isDeleted: false)));
      // Items only a newer app version knows are kept and passed on.
      await Future.forEach(
        arrivals.where((a) => syncEntityNamed(a.key.entity) == null),
        (a) => _states.keep(a.key, a.merged, profile: a.profile, live: null, hold: ItemHold.waiting),
      );
      return (
        extras: byEntity.containsKey('emergency_contact') ? await _extraPrimaryContacts() : const <String>[],
        retimed: await _giveOneTime(byEntity, timesBefore),
      );
    });
    // As if the patient had added it again.
    await Future.forEach(
      arrivals.where((a) => a.merged.isDeleted && staying.contains(a.key)),
      (a) => _db.customStatement(
        'INSERT OR REPLACE INTO own_sync_dirty (tbl, item_id, at) VALUES (?, ?, ?)',
        [syncEntityNamed(a.key.entity)!.table, a.key.itemId, now.millisecondsSinceEpoch],
      ),
    );
    // A change of this phone's, so the others hear of it.
    await Future.forEach(
      extras,
      (id) => _db.customStatement('UPDATE emergency_contact SET is_primary = 0 WHERE id = ?', [id]),
    );
    if (extras.isNotEmpty) await ChangeCapture.markAsOurs(_db, 'emergency_contact', extras);
    // The half that had the other time takes this one, on every phone alike.
    await Future.forEach(
      retimed,
      (id) => _db.customStatement(
        'INSERT OR IGNORE INTO own_sync_dirty (tbl, item_id, at) VALUES (?, ?, ?)',
        [_shared, id, ChangeCapture.timeUnknown],
      ),
    );
  }

  static List<Arrival> _where(List<Arrival>? arrivals, {required bool isDeleted}) =>
      (arrivals ?? const []).where((a) => a.merged.isDeleted == isDeleted).toList();

  // Removing.

  Future<void> _remove(SyncEntity entity, List<Arrival> items) async {
    if (items.isEmpty) return;
    final ids = await CloudIds.load(_db, _userId);
    final others = await _rows.othersOf(entity, items.map((a) => a.key.itemId));
    await Future.forEach(items, (item) async {
      final localId = ids.itemIn(entity, item.key.itemId);
      final isRemoved = localId == null ||
          staying.contains(item.key) ||
          others.contains(localId) ||
          await _tried(() => _removeRow(entity, localId, item));
      await _states.keep(
        item.key,
        item.merged,
        profile: item.profile,
        live: null,
        hold: isRemoved ? null : ItemHold.refused,
      );
    });
  }

  Future<void> _removeRow(SyncEntity entity, String localId, Arrival item) async {
    switch (entity.removal) {
      case RowRemoval.markDeletedAt:
        await _db.customStatement(
          'UPDATE ${entity.table} SET deleted_at = ? WHERE id = ? AND deleted_at IS NULL',
          [now.millisecondsSinceEpoch, localId],
        );
      case RowRemoval.clearColumns:
        await _clearPart(entity, localId);
      case RowRemoval.delete:
        await _removeDependents(entity, localId, item.merged.states.values.map((s) => s.deleted).nonNulls.first);
        await _removed.remember(entity, localId, now: now);
        await _db.customStatement('DELETE FROM ${entity.table} WHERE id = ?', [localId]);
    }
  }

  /// Empties this item's part of a row two items share, and removes the row
  /// when the other part is not there.
  Future<void> _clearPart(SyncEntity entity, String localId) async {
    final ids = await CloudIds.load(_db, _userId);
    final others = await inTurn(
      entity.others,
      (e) => _rows.read(e, ids, localIds: [localId]),
    );
    if (others.every((rows) => rows.isEmpty)) {
      return _db.customStatement('DELETE FROM ${entity.table} WHERE id = ?', [localId]);
    }
    final columns = entity.columns.where((c) => c != entity.dateColumn);
    await _db.customStatement(
      'UPDATE ${entity.table} SET ${columns.map((c) => '$c = ?').join(', ')} WHERE id = ?',
      [...columns.map((c) => entity.insertDefaults[c]), localId],
    );
    await Future.forEach(
      entity.groups.expand((g) => g.children),
      (c) => _db.customStatement('DELETE FROM ${c.table} WHERE ${c.parentColumn} = ?', [localId]),
    );
  }

  /// Items that cannot exist without the row being removed go with it, the
  /// same way on every phone.
  Future<void> _removeDependents(SyncEntity parent, String localId, RemovalMark mark) =>
      Future.forEach(kSyncEntities.where((e) => e.parent?.table == parent.table), (e) async {
        final ids = await _db.customSelect(
          'SELECT id FROM ${e.table} WHERE ${e.parent!.column} = ?',
          variables: [Variable.withString(localId)],
        ).get();
        final families = familiesOf(await _states.ofEntity(e.name, itemIds: ids.map((r) => r.read<String>('id'))));
        await Future.forEach(
          families.values.where((f) => f.values.any((s) => s.state.hasContent)),
          (f) => _states.keep(
            f.values.first.key,
            _goneWith(e, f.map((kind, s) => MapEntry(kind, s.state)), mark),
            profile: f.values.first.profile,
            live: null,
          ),
        );
      });

  static MergedItem _goneWith(SyncEntity entity, Map<String, ItemState> states, RemovalMark parent) {
    final seen = states.values.fold(SeenStamps.none, (seen, s) => seen.union(s.allSeen));
    final last = [parent.stamp, ...states.values.expand((s) => s.groupStamps)].reduce((a, b) => a > b ? a : b);
    return ItemMerge(entity).resolve(
      states.map(
        (kind, s) => MapEntry(kind, ItemState(groups: s.groups, deleted: RemovalMark(stamp: last.bumped, seen: seen))),
      ),
    );
  }

  // Placing.

  Future<void> _place(SyncEntity entity, List<Arrival> items) async {
    if (items.isEmpty) return;
    var ids = await CloudIds.load(_db, _userId);
    final others = await _rows.othersOf(entity, items.map((a) => ids.itemIn(entity, a.key.itemId)).nonNulls);
    final placed = await inTurn(items.indexed, (i) async {
      final (index, a) = i;
      if (index % SyncWatch.itemsAtOnce == SyncWatch.itemsAtOnce - 1) await _watch?.pause();
      final parentMark = await _markOfMissingParent(entity, a);
      if (parentMark != null) {
        final gone = _goneWith(entity, a.merged.states, parentMark);
        await _states.keep(a.key, gone, profile: a.profile, live: null);
        return _Placed.gone;
      }
      final result = await _placeOne(entity, a, ids, others);
      if (result == _Placed.asNewId) ids = await CloudIds.load(_db, _userId);
      return result;
    });
    final live = Map.fromEntries(
      (await _rows.read(
        entity,
        ids,
        localIds: items.map((a) => ids.itemIn(entity, a.key.itemId)).nonNulls,
      ))
          .map((r) => MapEntry(r.itemId, r)),
    );
    await Future.forEach(items.indexed.where((i) => placed[i.$1] != _Placed.gone), (i) async {
      final (index, item) = i;
      if (index % SyncWatch.itemsAtOnce == SyncWatch.itemsAtOnce - 1) await _watch?.pause();
      final row = const {_Placed.no, _Placed.refused}.contains(placed[index]) ? null : live[item.key.itemId];
      return _states.keep(
        item.key,
        item.merged,
        profile: item.profile,
        live: row,
        hold: switch (placed[index]) {
          _Placed.refused => ItemHold.refused,
          _ => row == null || !_isWhole(entity, item, ids) ? ItemHold.waiting : null,
        },
      );
    });
  }

  Future<_Placed> _placeOne(SyncEntity entity, Arrival item, CloudIds ids, Set<String> others) async {
    if (entity.isForDeviceOnly && !await SyncAccounts(_db, _userId).isDeviceOnly()) return _Placed.no;
    final isAccounts = entity.profileSql == null;
    final profile = isAccounts ? null : ids.profileIn(item.profile);
    final isNewProfile = entity.name == 'profile_card' && profile == null;
    if (isNewProfile) {
      if (!_isWelcome(item.profile, ids)) return _Placed.no;
      return await _tried(() => _addProfile(entity, item, ids)) ? _Placed.asNewId : _Placed.refused;
    }
    if (!isAccounts && profile == null || item.merged.values.isEmpty) return _Placed.no;
    final localId = ids.itemIn(entity, item.key.itemId);
    if (localId == null) {
      return await _tried(() => _addGroup(entity, item, ids)) ? _Placed.asNewId : _Placed.refused;
    }
    if (others.contains(localId)) return _Placed.no;
    if (await _tried(() => _write(entity, item, ids, localId: localId, profile: profile))) return _Placed.yes;
    return await _isParentHere(entity, item) ? _Placed.refused : _Placed.no;
  }

  /// Without what it hangs on, an item only waits.
  Future<bool> _isParentHere(SyncEntity entity, Arrival item) async {
    final parent = entity.parent;
    final id = parent == null ? null : _parentIdOf(entity, item);
    return id is! String || await _exists(parent!.table, id);
  }

  static Object? _parentIdOf(SyncEntity entity, Arrival item) =>
      item.merged.values.values.map((v) => v[entity.parent!.column]).nonNulls.firstOrNull;

  bool _isWelcome(String cloudProfile, CloudIds ids) =>
      cloudProfile != SyncPolicy.selfProfile && (addsProfiles || ids.isLinked(cloudProfile));

  /// Whether everything the item points at is here.
  static bool _isWhole(SyncEntity entity, Arrival item, CloudIds ids) {
    final values = item.merged.values.values.fold(<String, Object?>{}, (all, v) => {...all, ...v});
    final own = entity.refs.entries.every((r) => values[r.key] == null || ids.refIn(r.value, values[r.key]) != null);
    final children = entity.groups.expand((g) => g.children).every(
          (c) => c.refs.entries.every(
            (r) => _list(values[c.table]).every((row) => ids.refIn(r.value, row[r.key]) != null),
          ),
        );
    return own && children;
  }

  Future<void> _write(
    SyncEntity entity,
    Arrival item,
    CloudIds ids, {
    required String localId,
    required String? profile,
  }) async {
    final target = _targetColumns(entity, item, ids);
    final parent = entity.parent;
    if (parent != null) await _ensureParent(entity, item, target[parent.column], profile);
    final old = (await _db.customSelect(
      'SELECT * FROM ${entity.table} WHERE ${entity.idColumn} = ?',
      variables: [Variable.withString(localId)],
    ).get())
        .firstOrNull
        ?.data;
    if (old == null) {
      final local = localColumnsOf(entity.table);
      await _insert(entity.table, {
        ...entity.insertDefaults,
        ...await _file(entity, item, await _removed.takeFiles(entity, localId), target),
        ...target,
        entity.idColumn: localId,
        if (local.contains('updated_at')) 'updated_at': now.millisecondsSinceEpoch,
        if (local.contains('user_id')) 'user_id': _userId,
        if (local.contains('health_profile_id')) 'health_profile_id': profile,
      });
    } else {
      final changed = {
        ...target,
        ...await _file(entity, item, old, target),
        if (entity.removal == RowRemoval.markDeletedAt) 'deleted_at': null,
      }.entries.where((c) => old[c.key] != c.value).toList();
      if (changed.isNotEmpty) {
        await _db.customStatement(
          'UPDATE ${entity.table} SET ${changed.map((c) => '${c.key} = ?').join(', ')} WHERE ${entity.idColumn} = ?',
          [...changed.map((c) => c.value), localId],
        );
      }
    }
    await Future.forEach(entity.groups.where((g) => item.merged.values.containsKey(g.name)), (g) {
      final value = item.merged.values[g.name]!;
      return Future.forEach(g.children, (c) => _writeChildren(c, ids, localId, _list(value[c.table])));
    });
    await _writeAdded(entity, item, localId, profile);
  }

  /// Where the item's file is, or will be once it is here. [row] says where it
  /// was so far, and [target] what else it will hold.
  Future<Map<String, Object?>> _file(
    SyncEntity entity,
    Arrival item,
    Map<String, Object?> row,
    Map<String, Object?> target,
  ) async {
    final group = entity.fileGroup;
    final column = group?.fileColumn;
    if (group == null || column == null) return const {};
    final current = row[column] as String?;
    final value = item.merged.values[SyncGroup.attachment];
    if (value == null) return {column: current};
    final isFile = group.isFile({...row, ...target});
    return {column: await _refs.place(item.key.itemId, value, current: current, isFile: isFile)};
  }

  static Map<String, Object?> _targetColumns(SyncEntity entity, Arrival item, CloudIds ids) => Map.fromEntries(
        entity.groups.where((g) => item.merged.values.containsKey(g.name)).expand((g) {
          final value = item.merged.values[g.name]!;
          return g.columns.map(
            (c) => MapEntry(
              c,
              switch (entity.refs[c]) {
                final ref? => ids.refIn(ref, value[c]),
                null => value[c],
              },
            ),
          );
        }),
      );

  Future<void> _writeChildren(SyncChild child, CloudIds ids, String localId, List<Values> rows) async {
    final target = rows
        .map(
          (r) => Map.fromEntries(
            child.columns.map((c) => MapEntry(c, child.refs[c] == null ? r[c] : ids.refIn(child.refs[c]!, r[c]))),
          ),
        )
        .where((r) => child.refs.keys.every((c) => r[c] != null))
        .toList();
    final old = (await _db.customSelect(
      'SELECT ${child.columns.join(', ')} FROM ${child.table} WHERE ${child.parentColumn} = ?',
      variables: [Variable.withString(localId)],
    ).get())
        .map((r) => r.data);
    if (const SetEquality<String>().equals(old.map(canonicalJson).toSet(), target.map(canonicalJson).toSet())) return;
    await _db.customStatement('DELETE FROM ${child.table} WHERE ${child.parentColumn} = ?', [localId]);
    await Future.forEach(target, (r) => _insert(child.table, {...r, child.parentColumn: localId}));
  }

  /// "Added by…" rows are only ever added to.
  Future<void> _writeAdded(SyncEntity entity, Arrival item, String localId, String? profile) async {
    final added = item.merged.states[item.merged.kind]?.added ?? const <String, Values>{};
    if (added.isEmpty) return;
    final here = (await _db.customSelect(
      'SELECT id FROM $kProvenanceTable WHERE id IN (SELECT value FROM json_each(?))',
      variables: [Variable.withString(jsonEncode(added.keys.toList()))],
    ).get())
        .map((r) => r.read<String>('id'))
        .toSet();
    await Future.forEach(
      added.entries.where((a) => !here.contains(a.key)),
      (a) => _insert(kProvenanceTable, {
        ...Map.fromEntries(kProvenanceColumns.map((c) => MapEntry(c, a.value[c]))),
        'id': a.key,
        'health_profile_id': profile,
        'entry_kind': entity.table,
        'entry_id': localId,
      }),
    );
  }

  /// The parent's deletion mark, when it was deleted and is not here.
  Future<RemovalMark?> _markOfMissingParent(SyncEntity entity, Arrival item) async {
    final parent = entity.parent;
    if (parent == null || entity.deletion == DeletionRule.never) return null;
    final id = _parentIdOf(entity, item);
    if (id is! String || await _exists(parent.table, id)) return null;
    final states = await _states.ofEntity(
      kSyncEntities.firstWhere((e) => e.table == parent.table).name,
      itemIds: [id],
    );
    return states.where((s) => !s.state.hasContent).map((s) => s.state.deleted).nonNulls.firstOrNull;
  }

  /// Creates the least of a parent whose own kind does not sync here. Without
  /// one the write fails, and the item waits for its parent.
  Future<void> _ensureParent(SyncEntity entity, Arrival item, Object? id, String? profile) async {
    final carried = item.merged.states[item.merged.kind]?.carried ?? const {};
    if (carried.isEmpty || id is! String || await _exists(entity.parent!.table, id)) return;
    await _insert(entity.parent!.table, {
      ...Map.fromEntries(entity.carried.map((c) => MapEntry(c, carried[c]))),
      'id': id,
      'health_profile_id': profile,
    });
  }

  Future<void> _addProfile(SyncEntity entity, Arrival item, CloudIds ids) async {
    final wanted = ids.newProfileId(item.profile);
    // Another account on this phone may hold a profile with that id.
    final id = await _exists(entity.table, wanted) ? SyncStamp.newPhoneId() : wanted;
    await _insert(entity.table, {
      ..._targetColumns(entity, item, ids),
      'id': id,
      'user_id': _userId,
      'is_self': 0,
      'updated_at': '${now.millisecondsSinceEpoch}',
    });
    if (id == item.profile) return;
    await _db.customStatement(
      'INSERT OR REPLACE INTO own_sync_profile (user_id, cloud_profile, local_profile) VALUES (?, ?, ?)',
      [_userId, item.profile, id],
    );
  }

  Future<void> _addGroup(SyncEntity entity, Arrival item, CloudIds ids) => _insert(entity.table, {
        ..._targetColumns(entity, item, ids),
        'id': CloudIds.isSystemGroup(item.key.itemId) ? SyncStamp.newPhoneId() : item.key.itemId,
        'user_id': _userId,
      });

  /// Primary contacts beyond the newest one of each profile.
  Future<List<String>> _extraPrimaryContacts() async {
    final primary = await _db.customSelect(
      'SELECT id, health_profile_id FROM emergency_contact WHERE is_primary = 1 AND health_profile_id IN '
      '(SELECT id FROM health_profile WHERE user_id = ?)',
      variables: [Variable.withString(_userId)],
    ).get();
    final crowded = primary.groupListsBy((r) => r.read<String>('health_profile_id')).values.where((c) => c.length > 1);
    final stamps = Map.fromEntries(
      (await _states.ofEntity('emergency_contact', itemIds: crowded.expand((c) => c).map((r) => r.read<String>('id'))))
          .where((s) => s.state.hasContent)
          .map((s) => MapEntry(s.itemId, s.state.groups['is_primary']?.lastOrNull?.stamp)),
    );
    return crowded.expand((contacts) {
      final newestFirst = contacts.map((r) => r.read<String>('id')).toList()
        ..sort(
          (a, b) => switch ((stamps[a], stamps[b])) {
            (final x?, final y?) when x != y => y.compareTo(x),
            _ => a.compareTo(b),
          },
        );
      return newestFirst.skip(1);
    }).toList();
  }

  // A check-in's two halves share a row, and with it one time.

  static const _shared = 'check_in';
  static const _time = 'recorded_at';
  static final List<SyncEntity> _halves = kSyncEntities.where((e) => e.table == _shared).toList();

  /// The time each check-in that arrives has here; null when it is new.
  Future<Map<String, Object?>> _timesOf(Map<String, List<Arrival>> arrivals) async {
    final ids = _halves.expand((e) => _where(arrivals[e.name], isDeleted: false)).map((a) => a.key.itemId).toSet();
    if (ids.isEmpty) return const {};
    final rows = await _db.customSelect(
      'SELECT id, $_time FROM $_shared WHERE id IN (SELECT value FROM json_each(?))',
      variables: [Variable.withString(jsonEncode(ids.toList()))],
    ).get();
    return {
      ...Map.fromIterables(ids, List.filled(ids.length, null)),
      ...Map.fromEntries(rows.map((r) => MapEntry(r.read<String>('id'), r.data[_time]))),
    };
  }

  /// Where the time was edited on one phone and the other half on another,
  /// the halves arrive with two times. The newer edit has the right one,
  /// whatever the order they came in. A half that is not in its place yet has
  /// no time here, and says nothing. Gives the check-ins this was done for.
  Future<List<String>> _giveOneTime(Map<String, List<Arrival>> arrivals, Map<String, Object?> before) async {
    final halves = await inTurn(_halves, (entity) async {
      final merge = ItemMerge(entity);
      final group = entity.groups.single.name;
      final arrived = Map.fromEntries(
        _where(arrivals[entity.name], isDeleted: false).map((a) => MapEntry(a.key.itemId, a.merged)),
      );
      final stored = await _states.ofEntity(entity.name, itemIds: before.keys);
      return Map.fromEntries(
        stored.where((s) => s.state.groups[group]?.isNotEmpty ?? false).map(
              (s) => MapEntry(
                s.itemId,
                (
                  stamp: merge.inUse(group, s.state.groups[group]!).stamp,
                  time: arrived[s.itemId]?.values[group]?[_time] ?? before[s.itemId],
                ),
              ),
            ),
      );
    });
    final differing = before.keys
        .map((id) => (id: id, halves: halves.map((h) => h[id]).nonNulls.where((h) => h.time != null).toList()))
        .where((c) => c.halves.map((h) => h.time).toSet().length > 1)
        .toList();
    await Future.forEach(differing, (c) {
      final newest = c.halves.reduce((a, b) => a.stamp > b.stamp ? a : b);
      return _db.customStatement('UPDATE $_shared SET $_time = ? WHERE id = ?', [newest.time, c.id]);
    });
    return differing.map((c) => c.id).toList();
  }

  // Small things.

  Future<bool> _exists(String table, String id) async => (await _db.customSelect(
        'SELECT 1 FROM $table WHERE id = ?',
        variables: [Variable.withString(id)],
      ).get())
          .isNotEmpty;

  /// Without the empty ones, so a column's own default applies.
  Future<void> _insert(String table, Map<String, Object?> values) {
    final given = values.entries.where((v) => v.value != null).toList();
    return _db.customStatement(
      'INSERT INTO $table (${given.map((v) => v.key).join(', ')}) VALUES (${given.map((_) => '?').join(', ')})',
      given.map((v) => v.value).toList(),
    );
  }

  /// Whether [write] was accepted. One the database refuses (a parent that is
  /// not here, an append-only row), or that has a value nobody can make sense
  /// of, is undone whole, and the run goes on.
  Future<bool> _tried(Future<void> Function() write) async {
    await _db.customStatement('SAVEPOINT own_sync_item');
    try {
      await write();
      await _db.customStatement('RELEASE own_sync_item');
      return true;
    } on SyncStoppedException {
      rethrow;
    } on Object catch (e) {
      // Nothing else would go in either, and the whole transaction is gone.
      if (isPhoneFull(e)) rethrow;
      await _db.customStatement('ROLLBACK TO own_sync_item');
      await _db.customStatement('RELEASE own_sync_item');
      return false;
    }
  }

  static List<Values> _list(Object? rows) => (rows as List<Object?>? ?? const []).cast<Values>();
}

enum _Placed {
  yes,

  /// Placed as a profile or group this phone did not have.
  asNewId,

  /// It waits: for an answer of the patient, or for what it hangs on.
  no,

  /// This phone could not store it.
  refused,

  /// Removed together with its parent.
  gone,
}
