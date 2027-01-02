import 'dart:convert';

import 'package:drift/drift.dart';

import '../model/sync_entity.dart';

/// Rows with a file that sync removed here because another phone deleted
/// them. The file stays for a while (`LeftFiles`), and with what is kept here
/// it is found again when the record comes back.
class RemovedRows {
  const RemovedRows(this._db, this._userId);

  final GeneratedDatabase _db;
  final String _userId;

  /// Before the row [localId] of [entity] is deleted.
  Future<void> remember(SyncEntity entity, String localId, {required DateTime now}) async {
    if (entity.fileColumns.isEmpty) return;
    final row = (await _db.customSelect(
      'SELECT * FROM ${entity.table} WHERE id = ?',
      variables: [Variable.withString(localId)],
    ).get())
        .firstOrNull
        ?.data;
    if (row == null || entity.fileColumns.every((c) => row[c] == null)) return;
    await _db.customStatement(
      'INSERT OR REPLACE INTO own_sync_removed_row (user_id, entity, item_id, content, at) VALUES (?, ?, ?, ?, ?)',
      [_userId, entity.name, localId, jsonEncode(row), now.millisecondsSinceEpoch],
    );
  }

  /// Where the files of [localId] are, when it comes back in time. Once: from
  /// then on its row says so again.
  Future<Map<String, Object?>> takeFiles(SyncEntity entity, String localId) async {
    if (entity.fileColumns.isEmpty) return const {};
    final row = (await _db.customSelect(
      'SELECT content FROM own_sync_removed_row WHERE user_id = ? AND entity = ? AND item_id = ?',
      variables: [Variable.withString(_userId), Variable.withString(entity.name), Variable.withString(localId)],
    ).get())
        .map((r) => jsonDecode(r.read<String>('content')) as Map<String, Object?>)
        .firstOrNull;
    if (row == null) return const {};
    await _db.customStatement(
      'DELETE FROM own_sync_removed_row WHERE user_id = ? AND entity = ? AND item_id = ?',
      [_userId, entity.name, localId],
    );
    return Map.fromEntries(entity.fileColumns.map((c) => MapEntry(c, row[c])));
  }

  static const _photos = "user_id = ? AND entity = 'health_record'";
  static const _isUsed = 'item_id IN (SELECT photo_record_id FROM check_in WHERE photo_record_id IS NOT NULL)';

  /// A check-in and its photo are two items. When a check-in deleted on one
  /// phone stays because it was edited on another, only the photo is gone: it
  /// is put back, as this phone's own change. Should the check-in go after
  /// all, the photo goes with it.
  Future<void> followCheckIns() async {
    final back = await _db.customSelect(
      'SELECT item_id, content, '
      '(SELECT health_profile_id FROM check_in WHERE photo_record_id = item_id LIMIT 1) AS profile '
      'FROM own_sync_removed_row WHERE $_photos AND $_isUsed AND item_id NOT IN (SELECT id FROM health_record)',
      variables: [Variable.withString(_userId)],
    ).get();
    await Future.forEach(back, (r) async {
      final row = {
        ...jsonDecode(r.read<String>('content')) as Map<String, Object?>,
        // The account may have gone online, or been merged, since.
        'user_id': _userId,
        'health_profile_id': r.data['profile'],
      }.entries.toList();
      await _db.customStatement(
        'INSERT INTO health_record (${row.map((c) => c.key).join(', ')}) VALUES (${row.map((_) => '?').join(', ')})',
        row.map((c) => c.value).toList(),
      );
      await _db.customStatement(
        'UPDATE own_sync_removed_row SET is_back = 1 WHERE $_photos AND item_id = ?',
        [_userId, r.read<String>('item_id')],
      );
    });
    await _db.customStatement(
      'DELETE FROM health_record WHERE id IN '
      '(SELECT item_id FROM own_sync_removed_row WHERE $_photos AND is_back = 1 AND NOT $_isUsed)',
      [_userId],
    );
  }
}
