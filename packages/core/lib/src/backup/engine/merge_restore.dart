import 'package:drift/drift.dart';

import '../../db/owner_rekey.dart';
import '../../own_sync/engine/restored_items.dart';
import '../../own_sync/track/sync_schema.dart';

/// Whose rows a merge restore ("Add what's missing") brings in, and as whose.
sealed class MergeInto {
  const MergeInto();

  /// The account in the backup whose rows and files are brought in; every
  /// other account's are left out.
  String get backupOwner;

  /// The account on this phone that owns them afterwards.
  String get owner;
}

/// The backup is [userId]'s own, the account on this phone: its rows join
/// this account's, and its own (self) profile folds into this phone's self
/// profile (one person, one journal).
class MergeOwnAccount extends MergeInto {
  const MergeOwnAccount(this.userId);

  final String userId;

  @override
  String get backupOwner => userId;

  @override
  String get owner => userId;
}

/// Someone else's backup ([from]'s), added to account [to] as a separate
/// family profile named [displayName] when it has no name: never merged into
/// [to]'s own profile.
class MergeAsSeparateProfile extends MergeInto {
  const MergeAsSeparateProfile({required this.from, required this.to, required this.displayName});

  final String from;
  final String to;
  final String displayName;

  @override
  String get backupOwner => from;

  @override
  String get owner => to;
}

/// Tables a merge leaves alone: sync state and caches belong to the
/// installation (and `sync_outbox`'s ids are AUTOINCREMENT numbers, which
/// would collide meaninglessly), the profile selection is the phone's own,
/// and offline map packs are never in a backup's files.
const kMergeSkippedTables = <String>{
  'sync_outbox',
  'sync_cursor',
  'cache_entry',
  'active_profile',
  'map_pack_download',
  'map_pack_name',
  ...kSyncTables,
};

/// Readies [staged] (a backup snapshot opened as the app's database, already
/// upgraded to this app's schema) to be merged into [live]. Changes [staged]
/// only:
///
/// 1. every account other than [MergeInto.backupOwner] is dropped, with all
///    its rows ([discardOwner]);
/// 2. someone else's backup becomes a separate family profile of the phone's
///    account ([adoptOwnerAsDependent]);
/// 3. the own account's self profile takes the id of the phone's self
///    profile, so its rows join the phone's self and no second self appears
///    (the phone's profile row is kept as it is);
/// 4. a default group (`member_group.system_key`) the phone already has for
///    the account takes the phone's id, so no second "My family" appears;
/// 5. emergency contacts of a profile that already has a primary one on the
///    phone join as non-primary.
Future<void> prepareForMerge(
  GeneratedDatabase staged, {
  required GeneratedDatabase live,
  required MergeInto into,
}) async {
  final keep = into.backupOwner;
  final others = (await _owners(staged)).where((o) => o != keep).toList();
  for (final other in others) {
    await discardOwner(staged, owner: other);
  }
  if (into case MergeAsSeparateProfile(:final from, :final to, :final displayName)) {
    await adoptOwnerAsDependent(staged, from: from, to: to, displayName: displayName);
  }
  final owner = into.owner;
  // A profile the phone already holds under another account (e.g. this
  // backup was added earlier as someone's separate profile): rows merged
  // under it would belong to two accounts at once. Refuse; nothing written.
  final profiles = (await staged.customSelect('SELECT id FROM health_profile').get()).map((r) => r.read<String>('id'));
  for (final id in profiles) {
    final clash = await live.customSelect(
      'SELECT 1 FROM health_profile WHERE id = ? AND user_id <> ?',
      variables: [Variable.withString(id), Variable.withString(owner)],
    ).get();
    if (clash.isNotEmpty) throw StateError('a profile in the backup belongs to another account on this phone');
  }
  if (into is MergeOwnAccount) {
    final phoneSelf = await _selfProfile(live, owner);
    final backupSelf = await _selfProfile(staged, owner);
    if (phoneSelf != null && backupSelf != null && phoneSelf != backupSelf) {
      await _renameProfile(staged, from: backupSelf, to: phoneSelf);
    }
  }
  await _foldDefaultGroups(staged, live: live, owner: owner);
  await _demoteSecondPrimary(staged, live: live);
}

/// Copies into [into] every row of [from] whose primary key [into] does not
/// have, table by table with parents before children (foreign keys), all in
/// one transaction: a failure leaves [into] as it was. A row [into] already
/// has (same primary key, or same value in another unique column) is left as
/// [into] has it, except that what describes a person ([_filledWhenEmpty]) is
/// filled in where [into] has nothing. Only the columns both tables have are copied; tables only
/// one side has, and [skip], are left out. Append-only guards (dose events,
/// provenance) are never touched: nothing is updated or deleted.
///
/// Returns how many rows were added or completed, and how many items were left out because
/// they were deleted while syncing to the patient's own cloud
/// ([settleRestoredItems]).
Future<({int added, int leftOut})> mergeDatabase({
  required GeneratedDatabase into,
  required GeneratedDatabase from,
  Set<String> skip = kMergeSkippedTables,
}) async {
  final source = (await _tables(from)).toSet();
  final tables = (await _tables(into)).where((t) => source.contains(t) && !skip.contains(t)).toList();
  final ordered = await _parentsFirst(into, tables);
  final plan = <({String table, List<String> columns, List<Map<String, Object?>> rows})>[];
  for (final t in ordered) {
    final target = await _columnsOf(into, t);
    final columns = (await _columnsOf(from, t)).where(target.contains).toList();
    if (columns.isEmpty) continue;
    final rows = await from.customSelect('SELECT ${columns.map((c) => '"$c"').join(', ')} FROM "$t"').get();
    plan.add((table: t, columns: columns, rows: rows.map((r) => r.data).toList()));
  }
  // Old values, not changes the patient makes now.
  return withoutSyncTracking(into, () async {
    // Checked once, at commit: rows arrive table by table.
    await into.customStatement('PRAGMA defer_foreign_keys = ON');
    await noteDeletionsBeforeRestore(into, now: DateTime.now());
    var added = 0;
    for (final step in plan) {
      final sql = 'INSERT OR IGNORE INTO "${step.table}" (${step.columns.map((c) => '"$c"').join(', ')}) '
          'VALUES (${List.filled(step.columns.length, '?').join(', ')})';
      for (final row in step.rows) {
        added += await into.customUpdate(
          sql,
          variables: step.columns.map((c) => Variable<Object>(row[c])).toList(),
          updateKind: UpdateKind.insert,
        );
      }
      added += await _fillEmpty(into, step.table, step.columns, step.rows);
    }
    return (added: added, leftOut: added == 0 ? 0 : await settleRestoredItems(into, now: DateTime.now()));
  });
}

/// The fields that describe a person, and the key their row is found by.
/// Bookkeeping (whose row it is, its state, its group) is never touched.
const _filledWhenEmpty = <String, ({String key, List<String> fields})>{
  'health_profile': (
    key: 'id',
    fields: ['blood_type', 'weight_kg', 'height_cm', 'display_name', 'date_of_birth', 'sex', 'relationship', 'tone'],
  ),
  'account_details': (
    key: 'user_id',
    fields: [
      'first_name',
      'last_name',
      'handle',
      'bio',
      'gender',
      'nationality',
      'phone',
      'date_of_birth',
      'national_id',
    ],
  ),
};

/// Fills the empty fields of the rows of [table] from [rows]; a field that
/// holds something stays. Returns how many rows gained something.
Future<int> _fillEmpty(
  GeneratedDatabase db,
  String table,
  List<String> columns,
  List<Map<String, Object?>> rows,
) async {
  final rule = _filledWhenEmpty[table];
  if (rule == null) return 0;
  final given = [
    for (final row in rows)
      for (final field in rule.fields.where(columns.contains))
        if (row[field] case final Object value when value != '') (id: row[rule.key], field: field, value: value),
  ];
  final filled = <Object?>{};
  for (final g in given) {
    final changed = await db.customUpdate(
      'UPDATE "$table" SET "${g.field}" = ? WHERE "${rule.key}" = ? AND COALESCE("${g.field}", \'\') = \'\'',
      variables: [Variable<Object>(g.value), Variable<Object>(g.id)],
      updateKind: UpdateKind.update,
    );
    if (changed > 0) filled.add(g.id);
  }
  return filled.length;
}

Future<List<String>> _tables(GeneratedDatabase db) async => (await db
        .customSelect(
          "SELECT name FROM sqlite_master WHERE type = 'table' AND name NOT LIKE 'sqlite_%' ORDER BY name",
        )
        .get())
    .map((r) => r.read<String>('name'))
    .toList();

Future<Set<String>> _columnsOf(GeneratedDatabase db, String table) async =>
    (await db.customSelect('SELECT name FROM pragma_table_info(?)', variables: [Variable.withString(table)]).get())
        .map((r) => r.read<String>('name'))
        .toSet();

/// [tables] ordered so that a table comes after every table it references
/// (self references and cycles do not hold anything back: the foreign keys
/// are checked at commit anyway).
Future<List<String>> _parentsFirst(GeneratedDatabase db, List<String> tables) async {
  final wanted = tables.toSet();
  final parents = <String, Set<String>>{};
  for (final t in tables) {
    final refs = await db.customSelect(
      'SELECT DISTINCT "table" AS parent FROM pragma_foreign_key_list(?)',
      variables: [Variable.withString(t)],
    ).get();
    parents[t] = refs.map((r) => r.read<String>('parent')).where((p) => p != t && wanted.contains(p)).toSet();
  }
  final done = <String>[];
  var left = [...tables];
  while (left.isNotEmpty) {
    final ready = left.where((t) => parents[t]!.every(done.contains)).toList();
    // A cycle: take the rest as they are.
    final next = ready.isEmpty ? left : ready;
    done.addAll(next);
    left = left.where((t) => !next.contains(t)).toList();
  }
  return done;
}

/// The accounts that own a row in [db].
Future<Set<String>> _owners(GeneratedDatabase db) async {
  final ids = <String>{};
  for (final t in await ownedTables(db)) {
    final rows = await db.customSelect('SELECT DISTINCT user_id AS u FROM "$t" WHERE user_id IS NOT NULL').get();
    ids.addAll(rows.map((r) => r.read<String>('u')));
  }
  return ids;
}

Future<String?> _selfProfile(GeneratedDatabase db, String owner) async {
  if (!(await _columnsOf(db, 'health_profile')).contains('is_self')) return null;
  final rows = await db.customSelect(
    'SELECT id FROM health_profile WHERE user_id = ? AND is_self = 1 ORDER BY rowid LIMIT 1',
    variables: [Variable.withString(owner)],
  ).get();
  return rows.isEmpty ? null : rows.first.read<String>('id');
}

/// Gives profile [from] the id [to] in [db]: a copy of its row under [to],
/// every reference re-pointed (declared foreign keys and every
/// `health_profile_id` column), then the old row deleted. Foreign keys stay
/// on throughout.
Future<void> _renameProfile(GeneratedDatabase db, {required String from, required String to}) =>
    db.transaction(() async {
      final cols = (await _columnsOf(db, 'health_profile')).toList();
      await db.customStatement(
        'INSERT OR IGNORE INTO health_profile (${cols.map((c) => '"$c"').join(', ')}) '
        'SELECT ${cols.map((c) => c == 'id' ? '?' : '"$c"').join(', ')} FROM health_profile WHERE id = ?',
        [to, from],
      );
      final refs = await db
          .customSelect(
            'SELECT m.name AS t, f."from" AS c FROM sqlite_master m, pragma_foreign_key_list(m.name) f '
            "WHERE m.type = 'table' AND lower(f.\"table\") = 'health_profile'",
          )
          .get();
      final columns = {
        ...refs.map((r) => (r.read<String>('t'), r.read<String>('c'))),
        ...(await tablesWithColumn(db, 'health_profile_id')).map((t) => (t, 'health_profile_id')),
      };
      for (final (table, column) in columns) {
        await db.customUpdate(
          'UPDATE "$table" SET "$column" = ? WHERE "$column" = ?',
          variables: [Variable.withString(to), Variable.withString(from)],
          updateKind: UpdateKind.update,
        );
      }
      await db.customUpdate(
        'DELETE FROM health_profile WHERE id = ?',
        variables: [Variable.withString(from)],
        updateKind: UpdateKind.delete,
      );
    });

/// A default group of [owner]'s ([live] has one with the same `system_key`)
/// takes [live]'s id in [db]; the backup's duplicate goes.
Future<void> _foldDefaultGroups(GeneratedDatabase db, {required GeneratedDatabase live, required String owner}) async {
  const groups = 'member_group';
  final cols = await _columnsOf(db, groups);
  if (!cols.contains('system_key') || !(await _columnsOf(live, groups)).contains('system_key')) return;
  final phone = await live.customSelect(
    'SELECT id, system_key FROM member_group WHERE user_id = ? AND system_key IS NOT NULL ORDER BY rowid',
    variables: [Variable.withString(owner)],
  ).get();
  final phoneIds = <String, String>{};
  for (final r in phone) {
    phoneIds.putIfAbsent(r.read<String>('system_key'), () => r.read<String>('id'));
  }
  final backup = await db.customSelect(
    'SELECT id, system_key FROM member_group WHERE user_id = ? AND system_key IS NOT NULL',
    variables: [Variable.withString(owner)],
  ).get();
  final referencing = await tablesWithColumn(db, 'group_id');
  for (final r in backup) {
    final id = r.read<String>('id');
    final target = phoneIds[r.read<String>('system_key')];
    if (target == null || target == id) continue;
    for (final t in referencing) {
      await db.customUpdate(
        'UPDATE "$t" SET group_id = ? WHERE group_id = ?',
        variables: [Variable.withString(target), Variable.withString(id)],
        updateKind: UpdateKind.update,
      );
    }
    await db.customUpdate(
      'DELETE FROM member_group WHERE id = ?',
      variables: [Variable.withString(id)],
      updateKind: UpdateKind.delete,
    );
  }
}

/// One primary emergency contact per profile: [db]'s contacts of a profile
/// that has a primary one in [live] become non-primary.
Future<void> _demoteSecondPrimary(GeneratedDatabase db, {required GeneratedDatabase live}) async {
  const table = 'emergency_contact';
  if (!(await _columnsOf(db, table)).contains('is_primary')) return;
  if (!(await _columnsOf(live, table)).contains('is_primary')) return;
  final withPrimary = await live
      .customSelect('SELECT DISTINCT health_profile_id AS p FROM emergency_contact WHERE is_primary <> 0')
      .get();
  for (final r in withPrimary) {
    await db.customUpdate(
      'UPDATE emergency_contact SET is_primary = 0 WHERE health_profile_id = ? AND is_primary <> 0',
      variables: [Variable.withString(r.read<String>('p'))],
      updateKind: UpdateKind.update,
    );
  }
}
