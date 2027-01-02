import 'dart:convert';

import 'package:drift/drift.dart';

import '../policy/sync_policy.dart';
import '../track/file_refs.dart';

/// What each cloud of an account is known to hold: the newest change of every
/// bucket, as `own_sync_sent` keeps it.
class SentChanges {
  const SentChanges(this._db, this._userId, this._cloud);
  final GeneratedDatabase _db;
  final String _userId;
  final String _cloud;

  /// Notes that the cloud holds everything of a bucket up to [revision]. Files
  /// that wait are told apart by `own_sync_waiting`.
  Future<void> note(SyncScope scope, int index, int revision) => _db.customStatement(
        'INSERT INTO own_sync_sent (user_id, cloud, kind, profile, bucket, buckets, rev) VALUES (?, ?, ?, ?, ?, ?, ?) '
        'ON CONFLICT DO UPDATE SET buckets = excluded.buckets, rev = excluded.rev '
        'WHERE buckets != excluded.buckets OR rev != excluded.rev',
        [_userId, _cloud, scope.kind, scope.profile, index, scope.buckets, revision],
      );

  /// Forgets what does not sync here any more.
  Future<void> keepOnly(Iterable<SyncScope> scopes) => _db.customStatement(
        'DELETE FROM own_sync_sent WHERE user_id = ? AND cloud = ? '
        'AND json_array(kind, profile) NOT IN (SELECT value FROM json_each(?))',
        [
          _userId,
          _cloud,
          jsonEncode(scopes.map((s) => jsonEncode([s.kind, s.profile])).toSet().toList()),
        ],
      );
}

/// The clouds each record of an account has reached, by the record's id: as it
/// is now, with its file. One that is not named is on this phone only.
Future<Map<String, Set<String>>> recordClouds(GeneratedDatabase db, {required String userId}) async {
  final rows = await db.customSelect(
    'SELECT DISTINCT v.item_id AS id, s.cloud AS cloud FROM own_sync_version v '
    'JOIN own_sync_sent s ON s.user_id = v.user_id AND s.kind = v.kind AND s.profile = v.profile '
    'AND s.bucket = v.bucket % s.buckets AND s.rev >= v.rev '
    'JOIN health_record r ON r.id = v.item_id '
    "WHERE v.user_id = ? AND v.entity = 'health_record' AND v.content = 1 AND v.held = 0 "
    "AND NOT EXISTS (SELECT 1 FROM own_sync_dirty d WHERE d.tbl = 'health_record' AND d.item_id = v.item_id) "
    'AND NOT EXISTS (SELECT 1 FROM own_sync_file f LEFT JOIN own_sync_waiting w '
    'ON w.user_id = f.user_id AND w.cloud = s.cloud AND w.hash = f.hash '
    'WHERE f.user_id = v.user_id AND f.path = r.file_path AND (w.hash IS NOT NULL OR f.size > ?))',
    variables: [Variable.withString(userId), Variable.withInt(kSyncFileLimit)],
  ).get();
  return rows.fold<Map<String, Set<String>>>(
    {},
    (all, r) => all..putIfAbsent(r.read<String>('id'), () => {}).add(r.read<String>('cloud')),
  );
}
