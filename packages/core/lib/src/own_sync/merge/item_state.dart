import 'dart:convert';

import 'package:cryptography/dart.dart';
import 'package:meta/meta.dart';

import '../clock/sync_stamp.dart';

typedef Values = Map<String, Object?>;

/// [value] as text that is the same for equal values: keys sorted, nulls left
/// out (a field an older app does not know reads as empty).
String canonicalJson(Object? value) => jsonEncode(_canonical(value));

Object? _canonical(Object? value) => switch (value) {
      final Map<String, Object?> m => Map.fromEntries(
          (m.entries.where((e) => e.value != null).toList()..sort((a, b) => a.key.compareTo(b.key)))
              .map((e) => MapEntry(e.key, _canonical(e.value))),
        ),
      final List<Object?> l => l.map(_canonical).toList(),
      _ => value,
    };

/// A short fingerprint of [value]; equal values give equal ones.
String fingerprint(Object? value) => const DartSha256()
    .hashSync(utf8.encode(canonicalJson(value)))
    .bytes
    .take(12)
    .map((b) => b.toRadixString(16).padLeft(2, '0'))
    .join();

/// Each of [values] once, as text, in an order of its own.
List<String> distinctValues(Iterable<Values?> values) =>
    values.map((v) => canonicalJson(v ?? const <String, Object?>{})).toSet().toList()..sort();

/// The latest stamp seen from each phone.
@immutable
class SeenStamps {
  const SeenStamps(this._byPhone);

  factory SeenStamps.of(Iterable<SyncStamp> stamps) => none.including(stamps);

  static const none = SeenStamps({});

  final Map<String, SyncStamp> _byPhone;

  bool has(SyncStamp stamp) => switch (_byPhone[stamp.phone]) {
        final seen? => seen >= stamp,
        null => false,
      };

  Iterable<SyncStamp> get stamps => _byPhone.values;

  SeenStamps including(Iterable<SyncStamp> stamps) => SeenStamps(
        stamps.fold(
          _byPhone,
          (seen, s) => switch (seen[s.phone]) {
            final old? when old >= s => seen,
            _ => {...seen, s.phone: s},
          },
        ),
      );

  SeenStamps union(SeenStamps other) => including(other.stamps);

  SeenStamps clampedTo(DateTime ceiling) => SeenStamps(_byPhone.map((k, v) => MapEntry(k, v.clampedTo(ceiling))));
}

/// One version of a group of fields.
@immutable
class GroupVersion {
  const GroupVersion({required this.stamp, this.seen = SeenStamps.none, this.value, this.hash});

  final SyncStamp stamp;

  /// What its author had seen of this group when writing it.
  final SeenStamps seen;

  /// Null in the database when the item's own row holds it (see [hash]).
  final Values? value;

  /// [fingerprint] of the row's value when it was last looked at. On this
  /// phone only.
  final String? hash;

  bool sees(GroupVersion other) => seen.has(other.stamp);

  GroupVersion withValue(Values? value) => GroupVersion(stamp: stamp, seen: seen, value: value, hash: hash);

  GroupVersion withHash(String? hash) => GroupVersion(stamp: stamp, seen: seen, value: value, hash: hash);

  GroupVersion clampedTo(DateTime ceiling) =>
      GroupVersion(stamp: stamp.clampedTo(ceiling), seen: seen.clampedTo(ceiling), value: value, hash: hash);
}

/// "This item is gone": deleted by the patient, or withdrawn from a kind
/// (the other phone keeps its copy). [seen]: the edits it knew of. A random id
/// and stamps, no health data.
@immutable
class RemovalMark {
  const RemovalMark({required this.stamp, this.seen = SeenStamps.none});

  final SyncStamp stamp;
  final SeenStamps seen;

  RemovalMark clampedTo(DateTime ceiling) =>
      RemovalMark(stamp: stamp.clampedTo(ceiling), seen: seen.clampedTo(ceiling));

  static RemovalMark? later(RemovalMark? a, RemovalMark? b) => switch ((a, b)) {
        (final a?, final b?) => RemovalMark(stamp: a.stamp >= b.stamp ? a.stamp : b.stamp, seen: a.seen.union(b.seen)),
        _ => a ?? b,
      };
}

/// Everything known about one item in one kind.
@immutable
class ItemState {
  const ItemState({
    this.groups = const {},
    this.deleted,
    this.withdrawn,
    this.added = const {},
    this.carried = const {},
    this.unknown = const {},
  });

  /// Reads [toJson]. Throws [FormatException] when it is not one.
  factory ItemState.fromJson(Object? json) {
    if (json is! Map<String, Object?>) throw const FormatException('malformed item');
    return ItemState(
      groups: _map(json[_groups]).map(
        (name, versions) => MapEntry(name, _list(versions).map(_versionFromJson).toList()),
      ),
      deleted: _markFromJson(json[_deleted]),
      withdrawn: _markFromJson(json[_withdrawn]),
      added: _map(json[_added]).map((id, row) => MapEntry(id, _map(row))),
      carried: _map(json[_carried]),
      unknown: Map.fromEntries(json.entries.where((e) => !_known.contains(e.key))),
    );
  }

  static const _groups = 'g';
  static const _deleted = 'd';
  static const _withdrawn = 'w';
  static const _added = 'a';
  static const String _carried = carriedKey;

  /// Where [toJson] puts [carried].
  static const carriedKey = 'c';
  static const Set<String> _known = {_groups, _deleted, _withdrawn, _added, _carried};

  /// The versions of each group: one, or several that did not know of each
  /// other and wait for the patient's answer.
  final Map<String, List<GroupVersion>> groups;
  final RemovalMark? deleted;
  final RemovalMark? withdrawn;

  /// "Added by…" rows by id: only ever added to.
  final Map<String, Values> added;

  /// The least of the parent row (see `SyncEntity.carried`). Not merged and
  /// not a change by itself.
  final Values carried;

  /// What a newer app version wrote and this one does not know: passed on.
  final Values unknown;

  bool get hasContent => groups.isNotEmpty;

  /// Whether the item left this kind with all that is known of it here. An
  /// edit made since, by a phone that does not sync the new kind, has still to
  /// go along.
  bool get isWithdrawn => switch (withdrawn) {
        final mark? => groupStamps.every(mark.seen.has),
        null => false,
      };

  Iterable<SyncStamp> get groupStamps => groups.values.expand((v) => v).map((v) => v.stamp);

  /// Every stamp here, with everything their authors had seen.
  SeenStamps get allSeen => groups.values.expand((v) => v).fold(
        SeenStamps.of(
          [...groupStamps, ...?_stamps(deleted), ...?_stamps(withdrawn)],
        ),
        (seen, v) => seen.union(v.seen),
      );

  static Iterable<SyncStamp>? _stamps(RemovalMark? mark) => mark == null ? null : [mark.stamp, ...mark.seen.stamps];

  ItemState copyWith({Map<String, List<GroupVersion>>? groups, Map<String, Values>? added, Values? carried}) =>
      ItemState(
        groups: groups ?? this.groups,
        deleted: deleted,
        withdrawn: withdrawn,
        added: added ?? this.added,
        carried: carried ?? this.carried,
        unknown: unknown,
      );

  ItemState clampedTo(DateTime ceiling) => ItemState(
        groups: groups.map((k, v) => MapEntry(k, v.map((g) => g.clampedTo(ceiling)).toList())),
        deleted: deleted?.clampedTo(ceiling),
        withdrawn: withdrawn?.clampedTo(ceiling),
        added: added,
        carried: carried,
        unknown: unknown,
      );

  /// The form sent when [forCloud], else the one kept in the database (with
  /// hashes, and with no value where the row holds it).
  Map<String, Object?> toJson({required bool forCloud}) => {
        if (groups.isNotEmpty)
          _groups: groups.map(
            (name, versions) => MapEntry(name, versions.map((v) => _versionToJson(v, forCloud: forCloud)).toList()),
          ),
        if (deleted case final mark?) _deleted: _markToJson(mark),
        if (withdrawn case final mark?) _withdrawn: _markToJson(mark),
        if (added.isNotEmpty) _added: added,
        if (carried.isNotEmpty) _carried: carried,
        ...unknown,
      };

  static Map<String, Object?> _versionToJson(GroupVersion v, {required bool forCloud}) => {
        's': v.stamp.encode(),
        if (v.seen.stamps.isNotEmpty) 'n': _seenToJson(v.seen),
        if (v.value != null) 'v': v.value,
        if (!forCloud && v.hash != null) 'h': v.hash,
      };

  static GroupVersion _versionFromJson(Object? json) {
    final map = _map(json);
    return GroupVersion(
      stamp: SyncStamp.parse(_text(map['s'])),
      seen: _seenFromJson(map['n']),
      value: map.containsKey('v') ? _map(map['v']) : null,
      hash: map['h'] as String?,
    );
  }

  static Map<String, Object?> _markToJson(RemovalMark m) => {
        's': m.stamp.encode(),
        if (m.seen.stamps.isNotEmpty) 'n': _seenToJson(m.seen),
      };

  static RemovalMark? _markFromJson(Object? json) => json == null
      ? null
      : RemovalMark(stamp: SyncStamp.parse(_text(_map(json)['s'])), seen: _seenFromJson(_map(json)['n']));

  static List<String> _seenToJson(SeenStamps seen) => seen.stamps.map((s) => s.encode()).toList()..sort();

  static SeenStamps _seenFromJson(Object? json) =>
      json == null ? SeenStamps.none : SeenStamps.of(_list(json).map((s) => SyncStamp.parse(_text(s))));

  static Map<String, Object?> _map(Object? json) => switch (json) {
        null => const {},
        final Map<String, Object?> m => m,
        _ => throw const FormatException('malformed item'),
      };

  static List<Object?> _list(Object? json) =>
      json is List<Object?> ? json : throw const FormatException('malformed item');

  static String _text(Object? json) => json is String ? json : throw const FormatException('malformed item');
}
