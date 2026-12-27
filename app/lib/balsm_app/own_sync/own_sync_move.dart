import 'dart:convert';

import 'package:core/core.dart';
import 'package:core/own_sync.dart';
import 'package:flutter/foundation.dart';

import '../storage_target.dart';

/// Kinds of data that go from one of the patient's clouds to another. They are
/// uploaded to the new one, that is checked, and only then are they taken off
/// the former one.
@immutable
class OwnSyncMove {
  const OwnSyncMove({required this.kinds, required this.profiles, required this.from, required this.to});

  factory OwnSyncMove.fromJson(Map<String, Object?> json) {
    Map<StorageTarget, String> copies(Object? saved) =>
        (saved! as Map<String, Object?>).map((id, set) => MapEntry(StorageTarget.tryFromId(id)!, set! as String));
    return OwnSyncMove(
      kinds: (json['kinds']! as List<Object?>).map((k) => SyncKind.values.byName(k! as String)).toSet(),
      profiles: (json['profiles']! as List<Object?>).cast<String>().toSet(),
      from: copies(json['from']),
      to: copies(json['to']),
    );
  }

  final Set<SyncKind> kinds;

  /// Their ids in the cloud. Empty: "All profiles".
  final Set<String> profiles;

  /// The clouds, each with the copy that was in use there.
  final Map<StorageTarget, String> from;
  final Map<StorageTarget, String> to;

  bool takes(SyncKind kind, StorageTarget cloud) => from.containsKey(cloud) && kinds.contains(kind);

  /// What is left of it once [chosen] was chosen again for [people] in
  /// [clouds]: the latest choice counts.
  Iterable<OwnSyncMove> except(Set<SyncKind> chosen, Set<String> people, Set<StorageTarget> clouds) {
    final shared = profiles.intersection(people);
    // "All profiles" and an own choice do not touch each other.
    if (profiles.isEmpty != people.isEmpty || (profiles.isNotEmpty && shared.isEmpty)) return [this];
    final others = profiles.difference(people);
    return [
      if (others.isNotEmpty) _copy(profiles: others),
      _copy(profiles: shared, kinds: kinds.difference(chosen)),
      _copy(
        profiles: shared,
        kinds: kinds.intersection(chosen),
        from: {...from}..removeWhere((cloud, _) => clouds.contains(cloud)),
      ),
    ].where((m) => m.kinds.isNotEmpty && m.from.isNotEmpty);
  }

  /// With the copy [former] replaced by [now], which has the same choices.
  OwnSyncMove renaming(String former, String now) {
    Map<StorageTarget, String> renamed(Map<StorageTarget, String> all) =>
        all.map((cloud, set) => MapEntry(cloud, set == former ? now : set));
    return _copy(from: renamed(from), to: renamed(to));
  }

  OwnSyncMove _copy({
    Set<SyncKind>? kinds,
    Set<String>? profiles,
    Map<StorageTarget, String>? from,
    Map<StorageTarget, String>? to,
  }) =>
      OwnSyncMove(
        kinds: kinds ?? this.kinds,
        profiles: profiles ?? this.profiles,
        from: from ?? this.from,
        to: to ?? this.to,
      );

  @override
  bool operator ==(Object other) =>
      other is OwnSyncMove &&
      setEquals(other.kinds, kinds) &&
      setEquals(other.profiles, profiles) &&
      mapEquals(other.from, from) &&
      mapEquals(other.to, to);

  @override
  int get hashCode => Object.hash(
        Object.hashAllUnordered(kinds),
        Object.hashAllUnordered(profiles),
        Object.hashAllUnordered(from.values),
        Object.hashAllUnordered(to.values),
      );

  Map<String, Object?> toJson() {
    Map<String, String> copies(Map<StorageTarget, String> all) => all.map((cloud, set) => MapEntry(cloud.id, set));
    return {
      'kinds': kinds.map((k) => k.name).toList(),
      'profiles': profiles.toList(),
      'from': copies(from),
      'to': copies(to),
    };
  }
}

/// Where unfinished moves are kept, so that one goes on after Balsm was
/// closed. In the secure storage, because they name kinds and profiles.
class OwnSyncMoves {
  const OwnSyncMoves(this._tokens, this._userId);

  final SecureStorageWrapper _tokens;
  final String _userId;

  String get _key => 'balsm.own_sync.moves.$_userId';

  Future<List<OwnSyncMove>> all() async => (jsonDecode(await _tokens.readToken(_key) ?? '[]') as List<Object?>)
      .map((m) => OwnSyncMove.fromJson(m! as Map<String, Object?>))
      .toList();

  Future<void> keep(Iterable<OwnSyncMove> moves) => moves.isEmpty
      ? _tokens.deleteToken(_key)
      : _tokens.writeToken(_key, jsonEncode(moves.map((m) => m.toJson()).toList()));
}
