import 'package:drift/drift.dart';

import '../merge/item_merge.dart';
import '../merge/item_state.dart';
import '../model/sync_table_map.dart';
import '../track/cloud_ids.dart';
import '../track/item_rows.dart';
import '../track/item_states.dart';

/// "Same person?": from now on a family profile of this phone goes by the id
/// another phone gave it.
///
/// What was known of it, and of everything that belongs to it, moves along
/// with its versions, and is joined with what the cloud already said. Nothing
/// counts as changed by the answer.
class ProfileLink {
  ProfileLink(this._db, this._userId)
      : _rows = ItemRows(_db, _userId),
        _states = ItemStates(_db, _userId);

  final GeneratedDatabase _db;
  final String _userId;
  final ItemRows _rows;
  final ItemStates _states;

  /// Must run inside a transaction, after a look at what changed here. The
  /// next run has to compare everything.
  Future<void> call({required String cloudProfile, required String localProfile}) async {
    final ids = await CloudIds.load(_db, _userId);
    final former = ids.profileOut(localProfile) ?? localProfile;
    if (former == cloudProfile) return _remember(cloudProfile, localProfile);
    final own = kSyncEntities.where((e) => e.table == 'health_profile').toList();
    final before = [for (final entity in own) await _known(entity.name, former, await _row(ids, entity.name, former))];
    await _remember(cloudProfile, localProfile);
    final after = await CloudIds.load(_db, _userId);
    for (final (index, entity) in own.indexed) {
      final mine = before[index];
      if (mine.isEmpty) continue;
      final row = await _row(after, entity.name, cloudProfile);
      final theirs = await _known(entity.name, cloudProfile, null);
      final merge = ItemMerge(entity);
      final joined = theirs.entries.fold(
        mine,
        (all, s) => {...all, s.key: all[s.key] == null ? s.value : merge.join(all[s.key]!, s.value)},
      );
      await _states.forget((entity: entity.name, itemId: former));
      // Held until the next run has written what the other phone knew.
      await _states.keep(
        (entity: entity.name, itemId: cloudProfile),
        merge.resolve(joined),
        profile: cloudProfile,
        live: row,
        hold: ItemHold.waiting,
      );
    }
    await _states.moveProfile(from: former, to: cloudProfile);
  }

  Future<void> _remember(String cloudProfile, String localProfile) async {
    await _db.customStatement(
      'DELETE FROM own_sync_profile WHERE user_id = ? AND local_profile = ?',
      [_userId, localProfile],
    );
    await _db.customStatement(
      'INSERT OR REPLACE INTO own_sync_profile (user_id, cloud_profile, local_profile) VALUES (?, ?, ?)',
      [_userId, cloudProfile, localProfile],
    );
  }

  Future<ItemRow?> _row(CloudIds ids, String entity, String profile) async {
    final localId = ids.profileIn(profile);
    return localId == null ? null : (await _rows.read(syncEntityNamed(entity)!, ids, localIds: [localId])).firstOrNull;
  }

  Future<Map<String, ItemState>> _known(String entity, String profile, ItemRow? row) async => {
        for (final item in await _states.ofEntity(entity, itemIds: [profile]))
          item.kind: ItemStates.withRowValues(item.state, row),
      };
}
