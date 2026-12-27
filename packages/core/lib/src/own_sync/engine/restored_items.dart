import 'package:drift/drift.dart';

import '../merge/item_merge.dart';
import '../model/sync_table_map.dart';
import '../policy/sync_policy.dart';
import '../track/change_capture.dart';
import '../track/cloud_ids.dart';
import '../track/item_rows.dart';
import '../track/item_states.dart';
import '../track/sync_schema.dart';
import 'in_turn.dart';
import 'sync_accounts.dart';
import 'sync_apply.dart';

/// Before "Add what's missing": takes note of what the patient deleted and no
/// run has looked at yet. Once the rows are back it could not be told.
Future<void> noteDeletionsBeforeRestore(GeneratedDatabase db, {required DateTime now}) async {
  if (!await hasSyncTables(db)) return;
  final users = await db.customSelect('SELECT user_id FROM own_sync_account').get();
  for (final user in users.map((r) => r.read<String>('user_id'))) {
    final accounts = SyncAccounts(db, user);
    final offset = (await accounts.cloudTime(now)).difference(now);
    await ChangeCapture(db, user).run(now: now, at: (t) => t.add(offset), phone: await accounts.phoneId());
  }
}

/// After "Add what's missing" from a backup: what was deleted while it syncs
/// does not come back, so the phones keep agreeing. What was deleted and does
/// not sync now does, and counts as added again by the patient.
///
/// Runs inside the restore's transaction. Gives how many items were left out.
Future<int> settleRestoredItems(GeneratedDatabase db, {required DateTime now}) async {
  if (!await hasSyncTables(db)) return 0;
  final users = await db.customSelect('SELECT user_id FROM own_sync_account').get();
  final counts = await inTurn(users, (r) => _RestoredItems(db, r.read<String>('user_id'), now).settle());
  await rescanAllOwnSync(db);
  return counts.fold<int>(0, (sum, n) => sum + n);
}

class _RestoredItems {
  _RestoredItems(this._db, this._userId, this._now);

  final GeneratedDatabase _db;
  final String _userId;
  final DateTime _now;

  Future<int> settle() async {
    final copies = await SyncAccounts(_db, _userId).copies();
    final syncing =
        copies.expand((c) => c.policy?.scopes ?? const <SyncScope>{}).map((s) => (s.kind, s.profile)).toSet();
    final ids = await CloudIds.load(_db, _userId);
    final leftOut = <Arrival>[];
    for (final entity in kSyncEntities) {
      final families = familiesOf(await ItemStates(_db, _userId).ofEntity(entity.name));
      final deleted = families.values.where(
        (f) => f.values.every((s) => !s.state.hasContent) && f.values.any((s) => s.state.deleted != null),
      );
      final byLocalId = {for (final f in deleted) ids.itemIn(entity, f.values.first.itemId): f};
      final here = await ItemRows(_db, _userId).read(entity, ids, localIds: byLocalId.keys.nonNulls);
      for (final row in here) {
        final family = byLocalId[row.localId]!;
        if (family.values.any((s) => syncing.contains((s.kind, s.profile)))) {
          final states = family.map((kind, s) => MapEntry(kind, s.state));
          leftOut.add(
            Arrival(key: family.values.first.key, profile: row.profile, merged: ItemMerge(entity).resolve(states)),
          );
        } else {
          await _addedAgain(entity.table, row.localId);
        }
      }
    }
    await SyncApply(_db, _userId, now: _now, addsProfiles: false).run(leftOut);
    // What belongs to another item went with it, and is not counted twice.
    return leftOut.where((a) => syncEntityNamed(a.key.entity)?.parent == null).length;
  }

  Future<void> _addedAgain(String table, String id) => _db.customStatement(
        'INSERT OR REPLACE INTO own_sync_dirty (tbl, item_id, at) VALUES (?, ?, ?)',
        [table, id, _now.millisecondsSinceEpoch],
      );
}
