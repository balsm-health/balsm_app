import 'package:collection/collection.dart';
import 'package:meta/meta.dart';

import '../clock/sync_stamp.dart';
import '../model/sync_entity.dart';
import 'item_state.dart';

/// What the merge decided for one item.
@immutable
class MergedItem {
  const MergedItem({required this.states, required this.kind, required this.values, required this.isDeleted});

  /// The item's state in every kind it is or was in.
  final Map<String, ItemState> states;

  /// The kind it belongs to now; null when it is deleted.
  final String? kind;

  /// The version of each group in use, without those that wait for the
  /// patient's choice ([ItemMerge.isUndecided]); empty when it is deleted or this
  /// phone knows only a mark.
  final Map<String, Values> values;
  final bool isDeleted;

  /// Whether the patient has to choose (spec: "Changed on two phones").
  bool needsReview(SyncEntity? entity) => switch (states[kind]) {
        final state? => state.deleted != null &&
                (entity?.deletion == DeletionRule.keepEdited ||
                    (entity?.sharesRow ?? false) ||
                    state.groupStamps.any((s) => s.isUnsure)) ||
            state.groups.entries.any((g) => ItemMerge(entity).isAsked(g.key, g.value)),
        null => false,
      };
}

/// The merge rules. Pure: the same states give the same result in any order,
/// so data can be relayed from phone to phone and cloud to cloud.
///
/// [entity] is null for an item only a newer app version knows; it is merged
/// field by field, newest first, and passed on.
@immutable
class ItemMerge {
  const ItemMerge(this.entity);

  final SyncEntity? entity;

  /// Both states of one item in one kind. Values must be filled in.
  ItemState join(ItemState a, ItemState b) => ItemState(
        groups: _joinKeys(a.groups, b.groups, _joinVersions),
        deleted: RemovalMark.later(a.deleted, b.deleted),
        withdrawn: RemovalMark.later(a.withdrawn, b.withdrawn),
        added: _joinKeys(a.added, b.added, (_, x, y) => _larger(x, y)! as Values),
        carried: a.carried.isEmpty ? b.carried : a.carried,
        unknown: _joinKeys(a.unknown, b.unknown, (_, x, y) => _larger(x, y)),
      );

  /// Decides what one item is, from what is known of it in every kind.
  ///
  /// An item sits in one kind at a time. When its type changed (a lab test
  /// refiled as a scan) it is *withdrawn* from the old kind, not deleted, so
  /// a phone that does not sync the new kind keeps its copy. That mark has the
  /// time of the choice of type and gives way only to a newer one: an edit of
  /// anything else says nothing of where the item belongs.
  MergedItem resolve(Map<String, ItemState> family) {
    final all = family.values.fold(const ItemState(), join);
    final deleted = all.deleted;
    if (deleted != null && !_survives(all, deleted)) {
      final gone = ItemState(deleted: deleted);
      return MergedItem(
        states: family.map((kind, _) => MapEntry(kind, gone)),
        kind: null,
        values: const {},
        isDeleted: true,
      );
    }
    if (!all.hasContent) {
      return MergedItem(states: family, kind: null, values: const {}, isDeleted: false);
    }
    final values = Map.fromEntries(
      all.groups.entries
          .whereNot((g) => isUndecided(g.key, g.value))
          .map((g) => MapEntry(g.key, inUse(g.key, g.value).value ?? const <String, Object?>{})),
    );
    final kind = _kindOf(values) ??
        family.keys
            .firstWhere((k) => family[k]!.hasContent && !family[k]!.isWithdrawn, orElse: () => family.keys.first);
    final filed = _filedAt(all);
    final withdrawn = family[kind]?.withdrawn;
    final here = ItemState(
      groups: all.groups,
      deleted: _keepsMark(all, deleted) ? deleted : null,
      withdrawn: withdrawn != null && withdrawn.stamp >= filed ? withdrawn : null,
      added: all.added,
      carried: all.carried,
      unknown: all.unknown,
    );
    final elsewhere = Map.fromEntries(
      family.entries
          .where((e) => e.key != kind)
          .map((e) => MapEntry(e.key, entity == null ? e.value : _withdraw(e.value, filed))),
    );
    return MergedItem(states: {...elsewhere, kind: here}, kind: kind, values: values, isDeleted: false);
  }

  /// Whether only the patient can say which of [versions] is right: they say
  /// different things, and one of them is worth choosing. A medicine that was
  /// stopped on both phones is not.
  bool isAsked(String group, List<GroupVersion> versions) =>
      versions.map((v) => canonicalJson(v.value)).toSet().length > 1 &&
      versions.any((v) => entity?.useFirst?.call(group, v.value ?? const {}, v.stamp.time) ?? true);

  /// Whether each phone keeps its own value of [group] until the patient has
  /// chosen among [versions].
  bool isUndecided(String group, List<GroupVersion> versions) =>
      _rule(group) == GroupRule.reviewFirst && isAsked(group, versions);

  /// The version of a group that is used while [versions] wait for an answer.
  GroupVersion inUse(String group, List<GroupVersion> versions) {
    final prefer = entity?.useFirst;
    final first =
        prefer == null ? versions : versions.where((v) => prefer(group, v.value ?? const {}, v.stamp.time)).toList();
    return (first.isEmpty ? versions : first).reduce((a, b) => a.stamp > b.stamp ? a : b);
  }

  List<GroupVersion> _joinVersions(String group, List<GroupVersion> a, List<GroupVersion> b) {
    final versions = [...a, ...b].groupListsBy((v) => v.stamp).values.map((same) => same.reduce(_same)).toList();
    final kept = switch (_rule(group)) {
      GroupRule.newestWins => _newest(versions),
      GroupRule.review => _notReplaced(versions),
      GroupRule.reviewFirst => _notReplaced(_filledIn(versions)),
    };
    return kept..sortBy((v) => v.stamp);
  }

  static List<GroupVersion> _notReplaced(List<GroupVersion> versions) =>
      versions.where((v) => !versions.any((o) => _replaces(o, v))).toList();

  /// Without those of phones where it was never filled in, unless all are.
  static List<GroupVersion> _filledIn(List<GroupVersion> versions) {
    final filled = versions.whereNot((v) => v.stamp.isNeverFilled).toList();
    return filled.isEmpty ? versions : filled;
  }

  /// One version read twice. An older app may have dropped a field from it,
  /// so the fuller copy is kept.
  static GroupVersion _same(GroupVersion a, GroupVersion b) => GroupVersion(
        stamp: a.stamp,
        seen: a.seen.union(b.seen),
        value: _larger(a.value, b.value) as Values?,
        hash: a.hash ?? b.hash,
      );

  /// The newest one, and beside it those nobody knows the age of
  /// ([SyncStamp.unsure]) until someone has seen them.
  static List<GroupVersion> _newest(List<GroupVersion> versions) {
    final unsure = versions.where((v) => v.stamp.isUnsure && !versions.any((o) => o.sees(v))).toList();
    final dated = versions.where((v) => !v.stamp.isUnsure).toList();
    return [if (dated.isNotEmpty) ..._newestDated(dated), ...unsure];
  }

  /// The newest one, having seen what the others had. Two starting versions
  /// of the same date are both kept: nothing says which is right.
  static List<GroupVersion> _newestDated(List<GroupVersion> versions) {
    final newest = versions.reduce((a, b) => a.stamp > b.stamp ? a : b);
    final ties = versions.where(
      (v) => newest.stamp.isStarting && v.stamp.ms == newest.stamp.ms && v.stamp.counter == newest.stamp.counter,
    );
    final seen = versions.fold(SeenStamps.none, (s, v) => s.union(v.seen).including([v.stamp]));
    return ties.length > 1
        ? ties.toList()
        : [GroupVersion(stamp: newest.stamp, seen: seen, value: newest.value, hash: newest.hash)];
  }

  static bool _replaces(GroupVersion newer, GroupVersion older) =>
      newer.stamp != older.stamp &&
      (newer.sees(older) || newer.stamp.phone == older.stamp.phone && newer.stamp > older.stamp);

  bool _survives(ItemState all, RemovalMark deleted) => switch (entity?.deletion ?? DeletionRule.laterActionWins) {
        DeletionRule.never => true,
        DeletionRule.keepEdited => all.groupStamps.any((s) => !deleted.seen.has(s)),
        DeletionRule.laterActionWins =>
          all.groupStamps.any((s) => s.isUnsure ? !deleted.seen.has(s) : s > deleted.stamp),
      };

  /// A deletion mark is forgotten once an edit has seen it: the patient has
  /// answered, or added the item again.
  bool _keepsMark(ItemState all, RemovalMark? deleted) =>
      deleted != null && !all.groups.values.expand((v) => v).any((v) => v.seen.has(deleted.stamp));

  /// When the type in use was chosen.
  SyncStamp _filedAt(ItemState all) => switch (all.groups[SyncGroup.filing]) {
        final versions? when versions.isNotEmpty => inUse(SyncGroup.filing, versions).stamp,
        _ => all.groupStamps.reduce((a, b) => a > b ? a : b),
      };

  /// The mark names every edit that went along to the new kind.
  static ItemState _withdraw(ItemState state, SyncStamp filed) => switch (state.withdrawn) {
        final mark? when !state.hasContent => ItemState(withdrawn: mark),
        final mark => ItemState(
            withdrawn: RemovalMark(
              stamp: mark != null && mark.stamp > filed ? mark.stamp : filed,
              seen: (mark?.seen ?? SeenStamps.none).including(state.groupStamps),
            ),
          ),
      };

  String? _kindOf(Map<String, Values> values) =>
      entity?.kindOf(values.values.fold(<String, Object?>{}, (row, v) => {...row, ...v})).name;

  GroupRule _rule(String group) => entity?.group(group)?.rule ?? GroupRule.newestWins;

  static Object? _larger(Object? a, Object? b) => switch ((a, b)) {
        (null, _) => b,
        (_, null) => a,
        _ => canonicalJson(a).compareTo(canonicalJson(b)) >= 0 ? a : b,
      };

  static Map<String, T> _joinKeys<T>(Map<String, T> a, Map<String, T> b, T Function(String key, T a, T b) both) => {
        ...a,
        ...b.map((k, v) => MapEntry(k, a.containsKey(k) ? both(k, a[k] as T, v) : v)),
      };
}
