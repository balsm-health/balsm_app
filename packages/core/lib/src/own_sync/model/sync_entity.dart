import 'package:meta/meta.dart';

import 'sync_kind.dart';

/// What happens to a group of fields edited on two phones that had not seen
/// each other's edit.
enum GroupRule {
  /// The newer edit is used.
  newestWins,

  /// One version is used and the others are kept until the patient answers.
  review,

  /// Like [review], but nothing is used before the patient answers: each phone
  /// keeps showing its own. Never having been filled in is no version.
  reviewFirst,
}

/// What a deletion does when the item was edited on another phone that had
/// not seen it.
enum DeletionRule {
  laterActionWins,

  /// The item is kept and the patient is asked.
  keepEdited,

  /// The item is never deleted by sync (append-only rows, profiles).
  never,
}

/// How a deletion that arrives is carried out on this phone.
enum RowRemoval { delete, markDeletedAt, clearColumns }

/// A column whose value is an id that differs between phones and is
/// translated on the way out and in.
enum RefKind { profile, group }

/// Rows of another table that are part of the item (a check-in's symptoms).
@immutable
class SyncChild {
  const SyncChild({required this.table, required this.parentColumn, required this.columns, this.refs = const {}});

  final String table;
  final String parentColumn;

  /// Besides [parentColumn]. The first ones identify the row.
  final List<String> columns;
  final Map<String, RefKind> refs;
}

/// Fields that change together: the unit that is stamped and merged.
@immutable
class SyncGroup {
  const SyncGroup(this.name, this.columns, {this.rule = GroupRule.newestWins, this.children = const []})
      : fileColumn = null,
        isFile = _always;

  /// The file at [column]: which content it is, never where. A row for which
  /// [isFile] says no has text there (a link), and that is sent.
  const SyncGroup.attached(String column, {this.isFile = _always})
      : name = attachment,
        columns = const [],
        rule = GroupRule.newestWins,
        children = const [],
        fileColumn = column;

  /// A group of one column, named after it.
  SyncGroup.field(String column, {GroupRule rule = GroupRule.newestWins}) : this(column, [column], rule: rule);

  /// The name of the group that says which file an item has.
  static const attachment = 'attachment';

  /// The name of the group that decides which kind an item belongs to.
  static const filing = 'filing';
  static const file = 'file';
  static const text = 'text';

  final String name;
  final List<String> columns;
  final GroupRule rule;
  final List<SyncChild> children;

  /// Where a file is on this phone. The path never leaves it.
  final String? fileColumn;
  final bool Function(Map<String, Object?> row) isFile;

  /// The keys this group's value has: its columns and its child tables.
  Set<String> get keys => {
        ...columns,
        ...children.map((c) => c.table),
        if (fileColumn != null) ...const {file, text},
      };

  static bool _always(Map<String, Object?> row) => true;
}

/// One kind of item that syncs: a row of [table] (or part of one), with its
/// child rows. Its id is the same on every phone, except a profile's.
@immutable
class SyncEntity {
  const SyncEntity({
    required this.name,
    required this.table,
    required this.kindOf,
    required this.profileSql,
    required this.groups,
    required this.deletion,
    this.removal = RowRemoval.delete,
    this.refs = const {},
    this.isPresent = _always,
    this.dateColumn,
    this.localColumns = const [],
    this.isItsFile = false,
    this.insertDefaults = const {},
    this.parent,
    this.carried = const [],
    this.tracksProvenance = false,
    this.useFirst,
    this.idColumn = 'id',
    this.isForDeviceOnly = false,
    this.severalKinds,
  });

  /// Stored in the cloud (encrypted). Never rename one.
  final String name;
  final String table;

  /// The kind a row belongs to, from the values of its columns.
  final SyncKind Function(Map<String, Object?> row) kindOf;

  /// The kinds [kindOf] can give, where that hangs on the row.
  final Set<SyncKind>? severalKinds;

  /// The kinds an item can be in.
  Set<SyncKind> get kinds => severalKinds ?? {kindOf(const {})};

  /// SQL for the local profile id of row `t`; null for rows that belong to
  /// the account.
  final String? profileSql;
  final List<SyncGroup> groups;
  final DeletionRule deletion;
  final RowRemoval removal;
  final Map<String, RefKind> refs;

  /// Whether this part of the row holds anything (a check-in is two items).
  final bool Function(Map<String, Object?> row) isPresent;

  /// The item's own date: decides between two phones restored from one backup.
  final String? dateColumn;

  /// Columns that stay on this phone, each on purpose: ids sync fills in
  /// itself and bookkeeping.
  final List<String> localColumns;

  /// Whether the item is nothing without its file: it is sent only once that
  /// is in the cloud. Others go ahead of theirs.
  final bool isItsFile;

  /// Values a row needs when only this part of it has arrived.
  final Map<String, Object?> insertDefaults;

  /// The row this one cannot exist without.
  final ({String table, String column})? parent;

  /// Columns of the parent sent with the item, so the parent can be created
  /// when its own kind does not sync.
  final List<String> carried;

  /// Whether "added by…" rows (`entry_provenance`) describe this item.
  final bool tracksProvenance;

  /// Picks among versions made on phones that had not seen each other, before
  /// the time does: true for the ones to prefer. Null when only time decides.
  final bool Function(String group, Map<String, Object?> value, DateTime at)? useFirst;

  /// The column of [table] that names the row.
  final String idColumn;

  /// Whether only an account without a login on Balsm's server has it: another
  /// one passes it on like an item only a newer app knows.
  final bool isForDeviceOnly;

  /// Which file the item has, for one that may have a file.
  SyncGroup? get fileGroup => group(SyncGroup.attachment);
  List<String> get fileColumns => [if (fileGroup?.fileColumn case final column?) column];

  /// SQL for whether row `t` is the account's, with its id as the variable.
  String get isOwnSql => switch (profileSql) {
        null => '(t.user_id = ?)',
        _ when isForDeviceOnly =>
          '(EXISTS (SELECT 1 FROM own_sync_account a WHERE a.user_id = t.user_id AND a.device_only = 1 '
              'AND a.user_id = ?))',
        final profile => '($profile IN (SELECT id FROM health_profile WHERE user_id = ?))',
      };

  SyncGroup? group(String name) => groups.where((g) => g.name == name).firstOrNull;

  Set<String> get columns => groups.expand((g) => g.columns).toSet();

  /// Whether there is one for each profile, which goes by the profile's id.
  bool get isOnePerProfile => const {'health_profile', 'account_details', 'account_settings'}.contains(table);

  /// Whether another item is part of the same row (a check-in's report and its
  /// readings). For the patient the two are one thing.
  bool get sharesRow => removal == RowRemoval.clearColumns;

  static bool _always(Map<String, Object?> row) => true;
}
