import 'package:drift/drift.dart';

import '../model/sync_entity.dart';
import '../model/sync_table_map.dart';
import '../policy/sync_policy.dart';

/// Translates the ids that differ between phones: profiles and the family
/// groups every phone makes for itself. All other ids are the same everywhere.
class CloudIds {
  CloudIds._({
    required String userId,
    required this.self,
    required this.profiles,
    required Map<String, String> links,
    required List<({String id, String? key})> groups,
  })  : _userId = userId,
        _links = links,
        _groups = groups;

  static Future<CloudIds> load(GeneratedDatabase db, String userId) async {
    final user = [Variable.withString(userId)];
    final profiles = await db
        .customSelect('SELECT id, is_self FROM health_profile WHERE user_id = ? ORDER BY rowid', variables: user)
        .get();
    final links = await db
        .customSelect('SELECT cloud_profile, local_profile FROM own_sync_profile WHERE user_id = ?', variables: user)
        .get();
    // A default group that was removed and made again: the live row is it.
    final groups = await db
        .customSelect(
          'SELECT id, system_key FROM member_group WHERE user_id = ? ORDER BY deleted_at IS NOT NULL, rowid',
          variables: user,
        )
        .get();
    return CloudIds._(
      userId: userId,
      self: profiles.where((r) => r.read<int>('is_self') == 1).firstOrNull?.read<String>('id'),
      profiles: profiles.map((r) => r.read<String>('id')).toSet(),
      links: Map.fromEntries(
        links.map((r) => MapEntry(r.read<String>('cloud_profile'), r.read<String>('local_profile'))),
      ),
      groups: groups.map((r) => (id: r.read<String>('id'), key: r.readNullable<String>('system_key'))).toList(),
    );
  }

  static const _systemGroup = 'system:';

  /// The account holder's own profile here.
  final String? self;

  /// The account's profiles here, by their ids on this phone.
  final Set<String> profiles;
  final String _userId;
  final Map<String, String> _links;
  final List<({String id, String? key})> _groups;

  bool isLinked(String cloudProfile) => _links.containsKey(cloudProfile);

  /// Null for a profile that is not this account's.
  String? profileOut(Object? local) => !profiles.contains(local)
      ? null
      : local == self
          ? SyncPolicy.selfProfile
          : _links.entries.where((e) => e.value == local).firstOrNull?.key ?? local! as String;

  /// Null for a profile this phone does not have.
  String? profileIn(Object? cloud) {
    final local = cloud == SyncPolicy.selfProfile ? self : _links[cloud] ?? cloud;
    return profiles.contains(local) ? local! as String : null;
  }

  /// The id to give a profile that arrives.
  String newProfileId(String cloud) => _links[cloud] ?? cloud;

  String groupOut(String local) => switch (_groups.where((g) => g.id == local).firstOrNull?.key) {
        final key? => '$_systemGroup$key',
        null => local,
      };

  String? groupIn(String cloud) => _groups
      .where((g) => cloud.startsWith(_systemGroup) ? '$_systemGroup${g.key}' == cloud : g.id == cloud)
      .firstOrNull
      ?.id;

  static bool isSystemGroup(String cloud) => cloud.startsWith(_systemGroup);

  Object? refOut(RefKind kind, Object? id) => switch (id) {
        final String id => kind == RefKind.group ? groupOut(id) : profileOut(id) ?? id,
        _ => id,
      };

  /// Null when it points at something this phone does not have.
  Object? refIn(RefKind kind, Object? id) => switch (id) {
        final String id => kind == RefKind.group ? groupIn(id) : profileIn(id),
        _ => id,
      };

  /// Null for a profile that is not this account's.
  String? itemOut(SyncEntity entity, String localId) => switch (entity.table) {
        'health_profile' => profileOut(localId),
        'member_group' => groupOut(localId),
        // There is one, though the account has another id on each phone.
        'account_details' || 'account_settings' => localId == _userId ? SyncPolicy.selfProfile : null,
        _ => localId,
      };

  /// Null for a profile or group this phone does not have.
  String? itemIn(SyncEntity entity, String itemId) => switch (entity.table) {
        'health_profile' => profileIn(itemId),
        'member_group' => groupIn(itemId),
        'account_details' || 'account_settings' => itemId == SyncPolicy.selfProfile ? _userId : null,
        _ => itemId,
      };
}

/// Columns of [table] that sync fills in itself.
Set<String> localColumnsOf(String table) =>
    kSyncEntities.where((e) => e.table == table).expand((e) => e.localColumns).toSet();
