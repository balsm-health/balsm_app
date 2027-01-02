import 'package:drift/drift.dart';

import '../../data_source/vault_references.dart';
import '../model/sync_table_map.dart';

/// Sync's own tables, in the encrypted database with the rows they describe.
///
/// Rows with a `user_id` go with their account like every other table's
/// (`owner_rekey.dart`): moved when the account goes online, dropped when it
/// is discarded. No column is called `health_profile_id` on purpose, so an
/// account merge never rewrites one.
const kSyncTables = {
  'own_sync_installation',
  'own_sync_account',
  'own_sync_cloud',
  'own_sync_profile',
  'own_sync_version',
  'own_sync_object',
  'own_sync_paused',
  'own_sync_agreed',
  'own_sync_dirty',
  'own_sync_suspended',
  'own_sync_removed_row',
  'own_sync_left_file',
  'own_sync_file',
  'own_sync_attempt',
  'own_sync_upload',
  'own_sync_waiting',
  'own_sync_sent',
};

/// The tables a restore empties: what they say is about the phone the backup
/// was made on. With no `own_sync_installation` row the next run takes a new
/// phone id and reads the cloud again from the start.
const kSyncTablesOfInstallation = [
  'own_sync_installation',
  'own_sync_object',
  'own_sync_suspended',
  'own_sync_attempt',
  'own_sync_upload',
  'own_sync_waiting',
  'own_sync_sent',
];

const _tables = <String>[
  // One row: the random id this installation signs its changes with.
  'CREATE TABLE IF NOT EXISTS own_sync_installation (phone_id TEXT PRIMARY KEY)',
  // An account that syncs. No row, no tracking. `rev` counts changes of item
  // state; `full_scan` asks for every item to be compared, not only the
  // recorded ones; `paused` says why nothing may be sent; `clock_offset` is
  // how many milliseconds this phone was behind the cloud's clock.
  '''
  CREATE TABLE IF NOT EXISTS own_sync_account (
    user_id TEXT PRIMARY KEY,
    paused TEXT,
    full_scan INTEGER NOT NULL DEFAULT 1,
    rev INTEGER NOT NULL DEFAULT 0,
    clock_offset INTEGER NOT NULL DEFAULT 0
  )''',
  // A synced copy this phone uses. `policy` is the choice list as last known;
  // `seen_copy` is set once the copy has been read, so one that vanished is
  // told from a new one; `joined` once the patient has said whose it is.
  // `header` is the name of its first object; `missing_since`, when the cloud
  // was first asked for it in vain; `gone`, that it was deleted. `listed_at`:
  // when everything was last listed. `account`: whose cloud it is in.
  '''
  CREATE TABLE IF NOT EXISTS own_sync_cloud (
    user_id TEXT NOT NULL,
    cloud TEXT NOT NULL,
    set_id TEXT NOT NULL,
    policy TEXT NOT NULL,
    cursor TEXT,
    seen_copy INTEGER NOT NULL DEFAULT 0,
    joined INTEGER NOT NULL DEFAULT 0,
    header TEXT,
    missing_since INTEGER,
    gone INTEGER NOT NULL DEFAULT 0,
    listed_at INTEGER,
    account TEXT,
    PRIMARY KEY (user_id, cloud)
  )''',
  // Which profile here is which in the cloud, where the ids differ.
  '''
  CREATE TABLE IF NOT EXISTS own_sync_profile (
    user_id TEXT NOT NULL,
    cloud_profile TEXT NOT NULL,
    local_profile TEXT NOT NULL,
    PRIMARY KEY (user_id, cloud_profile)
  )''',
  // What is known of each item (`ItemState`): stamps and fingerprints, and
  // values only where the row does not hold them. `content`: more than a mark
  // that it is gone. `held` marks an item that is not in
  // its place (`ItemHold`): 1, it waits; 2, this phone could not store it.
  '''
  CREATE TABLE IF NOT EXISTS own_sync_version (
    user_id TEXT NOT NULL,
    kind TEXT NOT NULL,
    entity TEXT NOT NULL,
    item_id TEXT NOT NULL,
    profile TEXT NOT NULL,
    bucket INTEGER NOT NULL,
    state TEXT NOT NULL,
    rev INTEGER NOT NULL,
    content INTEGER NOT NULL DEFAULT 0,
    held INTEGER NOT NULL DEFAULT 0,
    needs_review INTEGER NOT NULL DEFAULT 0,
    PRIMARY KEY (user_id, kind, entity, item_id)
  )''',
  '''
  CREATE INDEX IF NOT EXISTS idx_own_sync_version_scope
    ON own_sync_version(user_id, kind, profile, bucket, rev)''',
  'CREATE INDEX IF NOT EXISTS idx_own_sync_version_item ON own_sync_version(user_id, entity, item_id)',
  // The objects known to be in a cloud. `merged`: its content is in this
  // phone's data. `content` fingerprints that content; `rev` is the newest
  // change known to be in it; `unexplained_since`, when this phone first found
  // nothing that it belongs to.
  '''
  CREATE TABLE IF NOT EXISTS own_sync_object (
    user_id TEXT NOT NULL,
    cloud TEXT NOT NULL,
    name TEXT NOT NULL,
    tag TEXT NOT NULL,
    created_at INTEGER NOT NULL,
    merged INTEGER NOT NULL DEFAULT 0,
    content TEXT,
    rev INTEGER NOT NULL DEFAULT -1,
    unexplained_since INTEGER,
    PRIMARY KEY (user_id, cloud, name)
  )''',
  // A kind of a profile that waits for "Were these deleted on purpose?".
  '''
  CREATE TABLE IF NOT EXISTS own_sync_paused (
    user_id TEXT NOT NULL,
    kind TEXT NOT NULL,
    profile TEXT NOT NULL,
    missing INTEGER NOT NULL,
    PRIMARY KEY (user_id, kind, profile)
  )''',
  // Who agreed to syncing, and when: 'self', or an adult family profile.
  '''
  CREATE TABLE IF NOT EXISTS own_sync_agreed (
    user_id TEXT NOT NULL,
    profile TEXT NOT NULL,
    at INTEGER NOT NULL,
    PRIMARY KEY (user_id, profile)
  )''',
  // Written by the triggers: "look at this item again".
  '''
  CREATE TABLE IF NOT EXISTS own_sync_dirty (
    tbl TEXT NOT NULL,
    item_id TEXT NOT NULL,
    at INTEGER NOT NULL,
    PRIMARY KEY (tbl, item_id)
  )''',
  // A row while tracking is suspended.
  'CREATE TABLE IF NOT EXISTS own_sync_suspended (id INTEGER PRIMARY KEY AUTOINCREMENT)',
  // Rows with a file that sync removed here, as they were (`RemovedRows`), for
  // as long as the file is kept. `is_back`: put back for a check-in that stays.
  '''
  CREATE TABLE IF NOT EXISTS own_sync_removed_row (
    user_id TEXT NOT NULL,
    entity TEXT NOT NULL,
    item_id TEXT NOT NULL,
    content TEXT NOT NULL,
    at INTEGER NOT NULL,
    is_back INTEGER NOT NULL DEFAULT 0,
    PRIMARY KEY (user_id, entity, item_id)
  )''',
  // Which content a file path of a record stands for, on this phone or not
  // yet (`FileRefs`), and why it cannot be had.
  '''
  CREATE TABLE IF NOT EXISTS own_sync_file (
    user_id TEXT NOT NULL,
    path TEXT NOT NULL,
    hash TEXT NOT NULL,
    size INTEGER NOT NULL,
    name TEXT NOT NULL,
    problem INTEGER NOT NULL DEFAULT 0,
    tried_at INTEGER NOT NULL DEFAULT 0,
    PRIMARY KEY (user_id, path)
  )''',
  // Files that are being taken into memory whole; what is still here when the
  // next run begins (`is_ended`) ended Balsm, or was ended with it.
  '''
  CREATE TABLE IF NOT EXISTS own_sync_attempt (
    user_id TEXT NOT NULL,
    path TEXT NOT NULL,
    at INTEGER NOT NULL,
    is_ended INTEGER NOT NULL DEFAULT 0,
    PRIMARY KEY (user_id, path)
  )''',
  // Files on their way to a cloud, from before the first byte is sent
  // (`SyncFiles`). `session`: where the cloud goes on with one.
  '''
  CREATE TABLE IF NOT EXISTS own_sync_upload (
    user_id TEXT NOT NULL,
    cloud TEXT NOT NULL,
    tag TEXT NOT NULL,
    set_id TEXT NOT NULL,
    name TEXT NOT NULL,
    session TEXT,
    PRIMARY KEY (user_id, cloud, tag)
  )''',
  // Contents that a cloud does not have yet.
  '''
  CREATE TABLE IF NOT EXISTS own_sync_waiting (
    user_id TEXT NOT NULL,
    cloud TEXT NOT NULL,
    hash TEXT NOT NULL,
    PRIMARY KEY (user_id, cloud, hash)
  )''',
  // The newest change of each bucket (`rev` of `own_sync_version`) that a run
  // found or put in a cloud, but for files that wait (`own_sync_waiting`).
  // `buckets`: how many the kind was spread over.
  '''
  CREATE TABLE IF NOT EXISTS own_sync_sent (
    user_id TEXT NOT NULL,
    cloud TEXT NOT NULL,
    kind TEXT NOT NULL,
    profile TEXT NOT NULL,
    bucket INTEGER NOT NULL,
    buckets INTEGER NOT NULL,
    rev INTEGER NOT NULL,
    PRIMARY KEY (user_id, cloud, kind, profile, bucket)
  )''',
  // Files of the vault that nothing uses, `<owner>/<name>`, since when, and on
  // how many `days` that was seen, `seen_on` (days since 1970) the last time
  // (`LeftFiles`). Of the whole phone, so it has no account.
  '''
  CREATE TABLE IF NOT EXISTS own_sync_left_file (
    file TEXT PRIMARY KEY,
    since INTEGER NOT NULL,
    days INTEGER NOT NULL DEFAULT 1,
    seen_on INTEGER
  )''',
];

/// Columns added to a table after a build had already made it.
const List<({String table, String column, String type})> _addedColumns = [
  (table: 'own_sync_cloud', column: 'header', type: 'TEXT'),
  (table: 'own_sync_cloud', column: 'missing_since', type: 'INTEGER'),
  (table: 'own_sync_cloud', column: 'gone', type: 'INTEGER NOT NULL DEFAULT 0'),
  (table: 'own_sync_cloud', column: 'listed_at', type: 'INTEGER'),
  (table: 'own_sync_cloud', column: 'account', type: 'TEXT'),
  (table: 'own_sync_account', column: 'device_only', type: 'INTEGER NOT NULL DEFAULT 0'),
  (table: 'own_sync_object', column: 'unexplained_since', type: 'INTEGER'),
  (table: 'own_sync_left_file', column: 'days', type: 'INTEGER NOT NULL DEFAULT 1'),
  (table: 'own_sync_left_file', column: 'seen_on', type: 'INTEGER'),
];

const _tracking = 'EXISTS (SELECT 1 FROM own_sync_account) AND NOT EXISTS (SELECT 1 FROM own_sync_suspended)';

/// Unix time in milliseconds.
const _now = "CAST((julianday('now') - 2440587.5) * 86400000 AS INTEGER)";

/// The triggers, by name. Each only says "look at this item again": what
/// really changed is worked out by comparing (`ChangeCapture`), because
/// `INSERT OR REPLACE` fires an insert and never a delete.
final Map<String, String> _triggers = Map.fromEntries([
  ...kSyncEntities
      .map((e) => (table: e.table, id: e.idColumn))
      .toSet()
      .expand((t) => _watching(t.table, item: "'${t.table}'", idColumn: t.id)),
  ...kSyncEntities
      .expand((e) => e.groups.expand((g) => g.children).map((c) => (parent: e.table, child: c)))
      .expand((c) => _watching(c.child.table, item: "'${c.parent}'", idColumn: c.child.parentColumn)),
  ..._watching(kProvenanceTable, item: null, idColumn: 'entry_id'),
  ...kVaultColumns.expand(_usingFiles),
]);

/// A row that names a file uses it (again): how long nothing did is forgotten
/// at once, whether sync is on or not. `file` is `<owner>/<name>`, and the
/// row's path holds that `<name>`.
Iterable<MapEntry<String, String>> _usingFiles(VaultColumn c) => const ['INSERT', 'UPDATE'].map((verb) {
      final name = 'own_sync_${c.table}_uses_file_${verb.toLowerCase()}';
      return MapEntry(
        name,
        'CREATE TRIGGER $name AFTER $verb ON ${c.table} '
        "WHEN COALESCE(NEW.${c.column}, '') <> '' AND EXISTS (SELECT 1 FROM own_sync_left_file) BEGIN "
        "DELETE FROM own_sync_left_file WHERE instr(NEW.${c.column}, substr(file, instr(file, '/') + 1)) > 0; END",
      );
    });

Iterable<MapEntry<String, String>> _watching(String table, {required String? item, required String idColumn}) =>
    const [('INSERT', 'NEW'), ('UPDATE', 'NEW'), ('DELETE', 'OLD')].map((event) {
      final (verb, row) = event;
      final name = 'own_sync_${table}_${verb.toLowerCase()}';
      final of = item ?? '$row.entry_kind';
      // Delete, then insert: the conflict clause of the statement that fired
      // the trigger would replace one written here.
      return MapEntry(
        name,
        'CREATE TRIGGER $name AFTER $verb ON $table WHEN $_tracking BEGIN '
        'DELETE FROM own_sync_dirty WHERE tbl = $of AND item_id = $row.$idColumn; '
        'INSERT INTO own_sync_dirty (tbl, item_id, at) VALUES ($of, $row.$idColumn, $_now); END',
      );
    });

/// Creates sync's tables and triggers. Runs on every open, after the column
/// patches (one of them rebuilds a table, which drops its triggers), and
/// writes nothing when all is in place.
Future<void> ensureSyncSchema(GeneratedDatabase db) async {
  await Future.forEach(_tables, db.customStatement);
  for (final (:table, :column, :type) in _addedColumns) {
    if (!await _hasColumn(db, table, column)) await db.customStatement('ALTER TABLE $table ADD COLUMN $column $type');
  }
  final existing = Map.fromEntries(
    (await db
            .customSelect("SELECT name, sql FROM sqlite_master WHERE type = 'trigger' AND name LIKE 'own_sync_%'")
            .get())
        .map((r) => MapEntry(r.read<String>('name'), r.read<String>('sql'))),
  );
  final stale = existing.keys.where((name) => existing[name] != _triggers[name]);
  await Future.forEach(stale.map((name) => 'DROP TRIGGER $name'), db.customStatement);
  final missing = _triggers.entries.where((t) => existing[t.key] != t.value).map((t) => t.value);
  await Future.forEach(missing, db.customStatement);
}

/// Runs [body] in one transaction with nothing recorded as the patient's own
/// change: for data arriving from the cloud, and for moving or removing an
/// account's rows. The other phones never hear of it.
///
/// Works on a database without sync's tables (a backup being prepared).
Future<T> withoutSyncTracking<T>(GeneratedDatabase db, Future<T> Function() body) => db.transaction(() async {
      if (!await _has(db, 'own_sync_suspended')) return body();
      await db.customStatement('INSERT INTO own_sync_suspended DEFAULT VALUES');
      final result = await body();
      await db.customStatement(
        'DELETE FROM own_sync_suspended WHERE id = (SELECT MAX(id) FROM own_sync_suspended)',
      );
      return result;
    });

/// Forgets everything sync knows of account [owner] on this phone. Nothing
/// in a cloud changes, and nothing is sent.
Future<void> endOwnSync(GeneratedDatabase db, {required String owner}) => _ownedSyncTables(db).then(
      (tables) => Future.forEach(tables, (t) => db.customStatement('DELETE FROM $t WHERE user_id = ?', [owner])),
    );

/// Stops account [owner] from sending until the patient has seen the choices
/// again; everything is compared afresh then.
Future<void> pauseOwnSync(GeneratedDatabase db, {required String owner}) async {
  if (!await _has(db, 'own_sync_account')) return;
  await db.customStatement(
    "UPDATE own_sync_account SET paused = 'account', full_scan = 1 WHERE user_id = ?",
    [owner],
  );
}

/// Has every item of account [owner] compared at the next run, for rows that
/// changed while tracking was suspended.
Future<void> rescanOwnSync(GeneratedDatabase db, {required String owner}) async {
  if (!await _has(db, 'own_sync_account')) return;
  await db.customStatement('UPDATE own_sync_account SET full_scan = 1 WHERE user_id = ?', [owner]);
}

/// The same for every account that syncs here.
Future<void> rescanAllOwnSync(GeneratedDatabase db) async {
  if (!await _has(db, 'own_sync_account')) return;
  await db.customStatement('UPDATE own_sync_account SET full_scan = 1');
}

/// Before account [from]'s rows move into [to]: leaves the sync records of
/// one of them. [to]'s stay, unless only [from] syncs now and [to] stopped.
Future<void> keepOneOwnSync(GeneratedDatabase db, {required String from, required String to}) async {
  if (!await _has(db, 'own_sync_account')) return;
  Future<bool> isIn(String table, String owner) async => (await db.customSelect(
        'SELECT 1 FROM $table WHERE user_id = ?',
        variables: [Variable.withString(owner)],
      ).get())
          .isNotEmpty;
  if (!await isIn('own_sync_account', to) && !await isIn('own_sync_agreed', to)) return;
  final fromTakesOver = await isIn('own_sync_cloud', from) && !await isIn('own_sync_cloud', to);
  await endOwnSync(db, owner: fromTakesOver ? to : from);
}

const _ownedTables = [
  'own_sync_account',
  'own_sync_cloud',
  'own_sync_profile',
  'own_sync_version',
  'own_sync_object',
  'own_sync_paused',
  'own_sync_agreed',
  'own_sync_removed_row',
  'own_sync_file',
  'own_sync_attempt',
  'own_sync_upload',
  'own_sync_waiting',
  'own_sync_sent',
];

Future<List<String>> _ownedSyncTables(GeneratedDatabase db) async =>
    await _has(db, 'own_sync_account') ? _ownedTables : const [];

/// Whether [db] has sync's tables: a backup being prepared may not.
Future<bool> hasSyncTables(GeneratedDatabase db) => _has(db, 'own_sync_account');

Future<bool> _hasColumn(GeneratedDatabase db, String table, String column) async => (await db.customSelect(
      'SELECT 1 FROM pragma_table_info(?) WHERE name = ?',
      variables: [Variable.withString(table), Variable.withString(column)],
    ).get())
        .isNotEmpty;

Future<bool> _has(GeneratedDatabase db, String table) async => (await db.customSelect(
      "SELECT 1 FROM sqlite_master WHERE type = 'table' AND name = ?",
      variables: [Variable.withString(table)],
    ).get())
        .isNotEmpty;
