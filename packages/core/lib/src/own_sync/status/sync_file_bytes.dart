import 'package:drift/drift.dart';

import '../../data_source/file_store.dart';
import '../../domain/value_objects/user_id.dart';
import '../engine/in_turn.dart';
import '../model/sync_entity.dart';
import '../model/sync_kind.dart';
import '../model/sync_table_map.dart';
import '../track/file_refs.dart';

/// How much the files on this phone take that sync with [kinds] of
/// [profiles] (by their ids here; empty: of everyone). Those over
/// [kSyncFileLimit] do not sync, and do not count.
Future<int> syncFileBytes(
  GeneratedDatabase db, {
  required String userId,
  required UserFileStore vault,
  required Iterable<SyncKind> kinds,
  required Set<String> profiles,
}) async {
  final paths = await inTurn(kSyncEntities.where((e) => e.fileGroup != null), (e) async {
    final group = e.fileGroup!;
    final rows = await db.customSelect(
      'SELECT t.*, ${e.profileSql} AS profile_here FROM ${e.table} t WHERE ${e.isOwnSql} '
      "AND COALESCE(t.${group.fileColumn}, '') <> ''"
      "${e.removal == RowRemoval.markDeletedAt ? ' AND t.deleted_at IS NULL' : ''}",
      variables: [Variable.withString(userId)],
    ).get();
    return rows
        .where((r) => group.isFile(r.data) && kinds.contains(e.kindOf(r.data)))
        .where((r) => profiles.isEmpty || profiles.contains(r.readNullable<String>('profile_here')))
        .map((r) => r.read<String>(group.fileColumn!));
  });
  final sizes = await inTurn(
    paths.expand((p) => p).toSet(),
    (path) => vault.sizeOf(path, scope: UserId.value(userId)),
  );
  return sizes.nonNulls.where((size) => size <= kSyncFileLimit).fold<int>(0, (all, size) => all + size);
}
