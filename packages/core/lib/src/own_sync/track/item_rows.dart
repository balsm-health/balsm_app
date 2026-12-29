import 'dart:convert';

import 'package:collection/collection.dart';
import 'package:drift/drift.dart';
import 'package:meta/meta.dart';

import '../merge/item_state.dart';
import '../model/sync_entity.dart';
import '../model/sync_kind.dart';
import '../model/sync_table_map.dart';
import 'cloud_ids.dart';
import 'file_refs.dart';

/// One item as this phone's own tables hold it, in the cloud's terms.
@immutable
class ItemRow {
  const ItemRow({
    required this.itemId,
    required this.localId,
    required this.profile,
    required this.kind,
    required this.values,
    required this.added,
    required this.carried,
    required this.date,
  });

  final String itemId;
  final String localId;

  /// The profile's id in the cloud; empty for the account's own data.
  final String profile;
  final SyncKind kind;

  /// By group. Without the group of a file that could not be read so far.
  final Map<String, Values> values;
  final Map<String, Values> added;
  final Values carried;

  /// The item's own date, in milliseconds; 0 when it has none.
  final int date;
}

/// Reads items from the app's tables.
class ItemRows {
  const ItemRows(this._db, this._userId);

  final GeneratedDatabase _db;
  final String _userId;

  static const _profile = 'own_sync_profile_id';

  /// The account's items of [entity] that are there; only [localIds] when
  /// given.
  Future<List<ItemRow>> read(SyncEntity entity, CloudIds ids, {Iterable<String>? localIds}) async {
    if (localIds != null && localIds.isEmpty) return const [];
    final live = entity.removal == RowRemoval.markDeletedAt ? 'AND t.deleted_at IS NULL ' : '';
    final some = localIds == null ? '' : 'AND t.${entity.idColumn} IN (SELECT value FROM json_each(?)) ';
    final rows = await _db.customSelect(
      'SELECT t.*, t.${entity.idColumn} AS id, ${entity.profileSql ?? "''"} AS $_profile FROM ${entity.table} t '
      'WHERE ${entity.isOwnSql} $live$some',
      variables: [Variable.withString(_userId), if (localIds != null) _list(localIds)],
    ).get();
    if (rows.isEmpty) return const [];
    final found = localIds == null ? null : rows.map((r) => r.read<String>('id'));
    final children = {
      ...entity.groups.expand((g) => g.children),
    };
    final childRows = <String, Map<Object?, List<Values>>>{};
    await Future.forEach(children, (c) async => childRows[c.table] = await _children(c, ids, found));
    final added = entity.tracksProvenance ? await _added(entity, found) : const <Object?, Map<String, Values>>{};
    final carried = await _carried(entity);
    final refs = await _refsOf(entity, rows);
    return rows
        .map((r) => {...r.data, ...childRows.map((table, byParent) => MapEntry(table, byParent[r.data['id']] ?? []))})
        .where((row) => _isPresent(entity, row, refs))
        .map((row) => _item(entity, ids, row, added, carried, refs))
        .nonNulls
        .toList();
  }

  Future<Map<String, FileRef>> _refsOf(SyncEntity entity, List<QueryRow> rows) async {
    final column = entity.fileGroup?.fileColumn;
    if (column == null) return const {};
    return FileRefs(_db, _userId).read(paths: rows.map((r) => r.data[column]).whereType<String>());
  }

  static bool _isPresent(SyncEntity entity, Map<String, Object?> row, Map<String, FileRef> refs) =>
      entity.isPresent(row) && (!entity.isItsFile || FileRefs.valueOf(entity.fileGroup!, row, refs) != null);

  /// The ids here of the account's items of [entity].
  Future<List<String>> idsOf(SyncEntity entity) async => (await _db.customSelect(
        'SELECT t.${entity.idColumn} AS id FROM ${entity.table} t WHERE ${entity.isOwnSql} '
        '${entity.removal == RowRemoval.markDeletedAt ? 'AND t.deleted_at IS NULL ' : ''}ORDER BY t.rowid',
        variables: [Variable.withString(_userId)],
      ).get())
          .map((r) => r.read<String>('id'))
          .toList();

  /// Which of [localIds] have a row that is not this account's.
  Future<Set<String>> othersOf(SyncEntity entity, Iterable<String> localIds) async => localIds.isEmpty
      ? const {}
      : (await _db.customSelect(
          'SELECT t.${entity.idColumn} AS id FROM ${entity.table} t WHERE NOT COALESCE(${entity.isOwnSql}, 0) '
          'AND t.${entity.idColumn} IN (SELECT value FROM json_each(?))',
          variables: [Variable.withString(_userId), _list(localIds)],
        ).get())
          .map((r) => r.read<String>('id'))
          .toSet();

  /// Which of [localIds] have no row left, whoever's it was.
  Future<Set<String>> goneOf(SyncEntity entity, Set<String> localIds) async => localIds.isEmpty
      ? const {}
      : localIds.difference(
          (await _db.customSelect(
            'SELECT t.${entity.idColumn} AS id FROM ${entity.table} t WHERE t.${entity.idColumn} IN (SELECT value FROM json_each(?)) '
            '${entity.removal == RowRemoval.markDeletedAt ? 'AND t.deleted_at IS NULL' : ''}',
            variables: [_list(localIds)],
          ).get())
              .map((r) => r.read<String>('id'))
              .toSet(),
        );

  static Variable<String> _list(Iterable<String> ids) => Variable.withString(jsonEncode(ids.toList()));

  static ItemRow? _item(
    SyncEntity entity,
    CloudIds ids,
    Map<String, Object?> row,
    Map<Object?, Map<String, Values>> added,
    Map<Object?, Values> carried,
    Map<String, FileRef> refs,
  ) {
    final localId = row['id']! as String;
    final itemId = ids.itemOut(entity, localId);
    final profile = entity.profileSql == null ? '' : ids.profileOut(row[_profile]);
    if (itemId == null || profile == null) return null;
    return ItemRow(
      itemId: itemId,
      localId: localId,
      profile: profile,
      kind: entity.kindOf(row),
      values: Map.fromEntries(
        entity.groups.map((g) => (g.name, _value(entity, g, ids, row, refs))).where((v) => v.$2 != null).map(
              (v) => MapEntry(v.$1, v.$2!),
            ),
      ),
      added: added[localId] ?? const {},
      carried: carried[row[entity.parent?.column]] ?? const {},
      date: _date(row[entity.dateColumn]),
    );
  }

  /// Null when it is not known: a file that was not read yet.
  static Values? _value(
    SyncEntity entity,
    SyncGroup group,
    CloudIds ids,
    Map<String, Object?> row,
    Map<String, FileRef> refs,
  ) =>
      group.fileColumn != null
          ? FileRefs.valueOf(group, row, refs)
          : Map.fromEntries(
              group.keys.map(
                (k) => MapEntry(
                  k,
                  switch (entity.refs[k]) {
                    final ref? => ids.refOut(ref, row[k]),
                    null => row[k],
                  },
                ),
              ),
            );

  Future<Map<Object?, List<Values>>> _children(SyncChild child, CloudIds ids, Iterable<String>? parents) async {
    final rows = await _db.customSelect(
      'SELECT * FROM ${child.table} ${parents == null ? '' : 'WHERE ${child.parentColumn} IN '
          '(SELECT value FROM json_each(?))'}',
      variables: [if (parents != null) _list(parents)],
    ).get();
    return rows.map((r) => r.data).groupListsBy((r) => r[child.parentColumn]).map(
          (parent, rows) => MapEntry(
            parent,
            rows
                .map(
                  (r) => Map.fromEntries(
                    child.columns.map(
                      (c) => MapEntry(c, child.refs[c] == null ? r[c] : ids.refOut(child.refs[c]!, r[c])),
                    ),
                  ),
                )
                .sortedBy(canonicalJson),
          ),
        );
  }

  Future<Map<Object?, Map<String, Values>>> _added(SyncEntity entity, Iterable<String>? ids) async {
    final rows = await _db.customSelect(
      'SELECT id, entry_id, ${kProvenanceColumns.join(', ')} FROM $kProvenanceTable WHERE entry_kind = ? '
      '${ids == null ? '' : 'AND entry_id IN (SELECT value FROM json_each(?))'}',
      variables: [Variable.withString(entity.table), if (ids != null) _list(ids)],
    ).get();
    return rows.map((r) => r.data).groupListsBy((r) => r['entry_id']).map(
          (entry, rows) => MapEntry(
            entry,
            Map.fromEntries(
              rows.map(
                (r) => MapEntry(r['id']! as String, Map.fromEntries(kProvenanceColumns.map((c) => MapEntry(c, r[c])))),
              ),
            ),
          ),
        );
  }

  /// The few parents there are, read whole.
  Future<Map<Object?, Values>> _carried(SyncEntity entity) async => entity.carried.isEmpty
      ? const {}
      : Map.fromEntries(
          (await _db.customSelect('SELECT id, ${entity.carried.join(', ')} FROM ${entity.parent!.table}').get()).map(
            (r) => MapEntry(r.data['id'], {...r.data}..remove('id')),
          ),
        );

  static int _date(Object? value) => switch (value) {
        final int ms when ms > 0 => ms,
        final String text => _date(int.tryParse(text) ?? DateTime.tryParse(text)?.millisecondsSinceEpoch),
        _ => 0,
      };
}
