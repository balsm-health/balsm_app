import 'package:core/own_sync.dart';
import 'package:flutter/foundation.dart';

import '../storage_target.dart';
import 'own_sync.dart';
import 'own_sync_move.dart';

/// What the choices say for the people picked in "Profiles and data".
@immutable
class OwnSyncChoices {
  const OwnSyncChoices(this.sync, {this.profiles = const {}, this.waiting = const {}});

  final OwnSync sync;

  /// Their ids in the cloud. Empty: "All profiles".
  final Set<String> profiles;

  /// Those of [profiles] who have to agree first. What the others have is not
  /// "mixed", nor theirs an own choice, because of them.
  final Set<String> waiting;

  /// The [profiles] the choices speak for: without [waiting], unless nobody
  /// else is picked.
  Set<String> get settled => switch (profiles.difference(waiting)) {
        final others when others.isEmpty => profiles,
        final others => others,
      };

  /// Those who will sync any of [kinds] once they agree.
  Set<String> waitingFor(Iterable<SyncKind> kinds) => profiles.intersection(waiting).where((p) {
        return _policies.values.any(
          (policy) => kinds.any((k) => policy.own[p]?[k.name]?.choice?.isOn ?? _isDefault(policy, k)),
        );
      }).toSet();

  Map<StorageTarget, SyncPolicy> get _policies => {
        for (final MapEntry(key: target, value: cloud) in sync.clouds.entries)
          if (cloud.policy case final policy?) target: policy,
      };

  static bool _isDefault(SyncPolicy policy, SyncKind kind) => policy.defaults[kind.name]?.isOn ?? false;

  /// Whether [kind] syncs to [cloud]: for all of them, none, or some.
  SyncSelection inCloud(StorageTarget cloud, SyncKind kind) {
    final policy = _policies[cloud];
    if (policy == null) return SyncSelection.off;
    if (profiles.isNotEmpty) {
      final staying = settled.where((p) => _movesOf(cloud, kind, p).isEmpty).toSet();
      final left = staying.isEmpty ? SyncSelection.off : policy.selection(staying, kind);
      return left == SyncSelection.on && staying.length < settled.length ? SyncSelection.mixed : left;
    }
    if (_movesOf(cloud, kind, null).isNotEmpty) return SyncSelection.off;
    return _isDefault(policy, kind) ? SyncSelection.on : SyncSelection.off;
  }

  /// The cloud [kind] is on its way to from [cloud], for any of them; [cloud]
  /// has it until then. Null when it is not moving.
  StorageTarget? movingTo(StorageTarget cloud, SyncKind kind) =>
      (profiles.isEmpty ? const <String?>{null} : <String?>{...profiles})
          .expand((p) => _movesOf(cloud, kind, p))
          .expand((m) => m.to.keys)
          .firstOrNull;

  /// The moves that take [kind] off [cloud] for [profile]; null: "All
  /// profiles", which whoever has no own choice goes along with.
  Iterable<OwnSyncMove> _movesOf(StorageTarget cloud, SyncKind kind, String? profile) =>
      sync.moves.where((m) => m.takes(kind, cloud)).where(
            (m) => m.profiles.isEmpty
                ? profile == null || !(_policies[cloud]?.hasOwnChoice(profile, kind) ?? false)
                : m.profiles.contains(profile),
          );

  /// The only profiles for which any of [kinds] syncs, when "All profiles" is
  /// picked and has none of them on. Empty otherwise.
  Set<String> onlyFor(Iterable<SyncKind> kinds) {
    final isForAll = _policies.values.any((policy) => kinds.any((kind) => _isDefault(policy, kind)));
    if (profiles.isNotEmpty || isForAll) return const {};
    return _policies.values
        .expand((policy) => policy.scopes)
        .where((scope) => kinds.any((kind) => kind.name == scope.kind))
        .map((scope) => scope.profile)
        .toSet();
  }

  /// The clouds that have all of [kinds] for every one of them, also while it
  /// is on its way from there to another.
  Set<StorageTarget> placesOf(Iterable<SyncKind> kinds) => _policies.keys
      .where((c) => kinds.every((k) => inCloud(c, k) == SyncSelection.on || movingTo(c, k) != null))
      .toSet();

  /// The same, without what waits: while all of them still have to agree,
  /// nothing of theirs is in any cloud.
  Set<StorageTarget> syncingPlaces(Iterable<SyncKind> kinds) =>
      profiles.isNotEmpty && waitingFor(kinds).length == profiles.length ? const {} : placesOf(kinds);

  /// The clouds [kind] syncs to for every one of them.
  Set<StorageTarget> cloudsOf(SyncKind kind) =>
      _policies.keys.where((cloud) => inCloud(cloud, kind) == SyncSelection.on).toSet();

  /// What ticking [clouds] means for [kind], which is in one cloud at a time:
  /// it goes to the one that is ticked and leaves the others. Chosen together
  /// with other kinds (not [isAlone]) it stays where it is, unless that cloud
  /// is turned off.
  Map<StorageTarget, bool> inOneCloud(Map<StorageTarget, bool> clouds, SyncKind kind, {required bool isAlone}) {
    final on = clouds.keys.where((c) => clouds[c]!).toList();
    if (on.isEmpty) return clouds;
    final has = _policies.keys.where((c) => inCloud(c, kind) != SyncSelection.off || movingTo(c, kind) != null);
    final stays = _policies.keys
        .where((c) => inCloud(c, kind) == SyncSelection.on)
        .where((c) => clouds[c] ?? !isAlone)
        .firstOrNull;
    final one = isAlone ? on.last : stays ?? on.first;
    return {
      for (final cloud in {...has, ...clouds.keys})
        if (cloud != one) cloud: false,
      one: true,
    };
  }

  /// The clouds that get a copy of basic info with the records: all that
  /// records sync with, except the home cloud.
  Set<StorageTarget> get homeCopies {
    bool has(StorageTarget cloud, SyncKind kind) => inCloud(cloud, kind) != SyncSelection.off;
    return _policies.keys
        .where((c) => kOwnSyncKinds.any((k) => !k.isInOneCloud && has(c, k)))
        .where((c) => !kOwnSyncKinds.any((k) => k.isInOneCloud && has(c, k)))
        .toSet();
  }

  bool isMixed(SyncKind kind) => _policies.keys.any((cloud) => inCloud(cloud, kind) == SyncSelection.mixed);

  /// Whether one of them does not follow "All profiles" for [kind].
  bool isOwn(SyncKind kind) => profiles.any(
        (p) => _policies.values.any(
          (policy) => waiting.contains(p) ? policy.hasOwnChoice(p, kind) : _isOwn(policy, p, kind),
        ),
      );

  static bool _isOwn(SyncPolicy policy, String profile, SyncKind kind) =>
      policy.hasOwnChoice(profile, kind) || (!policy.takesPart(profile) && _isDefault(policy, kind));

  /// Whether [profile] has an own choice for anything.
  static bool hasOwn(OwnSync sync, String profile) => kOwnSyncKinds
      .where((kind) => !kind.isInOneCloud)
      .any((kind) => OwnSyncChoices(sync, profiles: {profile}).isOwn(kind));

  /// "Add new profiles automatically": as the clouds have it, or for when
  /// sync is set up.
  bool get addsNewProfiles =>
      _policies.isEmpty ? sync.addsNewProfiles : _policies.values.every((policy) => policy.addsNewProfiles);
}

/// Where [kind], which is in one cloud at a time, is on in more than one of
/// [policies]: the one chosen last keeps it. Empty when all is well.
Iterable<({SyncKind kind, Set<String> profiles, Set<StorageTarget> from, StorageTarget to})> movesToOneCloud(
  Map<StorageTarget, SyncPolicy?> policies,
  SyncKind kind,
) {
  final known = {
    for (final MapEntry(key: cloud, value: policy) in policies.entries)
      if (policy != null) cloud: policy,
  };
  final withOwn = known.values
      .expand((p) => p.own.entries.where((e) => e.value[kind.name]?.choice != null).map((e) => e.key))
      .toSet()
      .where((p) => known.values.where((policy) => policy.isOn(p, kind)).length > 1);
  SyncChoice? choiceIn(StorageTarget cloud, String? profile) =>
      known[cloud]!.own[profile]?[kind.name]?.choice ?? known[cloud]!.defaults[kind.name];
  return <String?>[null, ...withOwn]
      .map((profile) {
        final on = known.keys.where((c) => choiceIn(c, profile)?.isOn ?? false).toList()
          ..sort((a, b) {
            final byTime = choiceIn(b, profile)!.at.encode().compareTo(choiceIn(a, profile)!.at.encode());
            return byTime != 0 ? byTime : a.id.compareTo(b.id);
          });
        return (profile: profile, on: on);
      })
      .where((c) => c.on.length > 1)
      .map(
        (c) => (kind: kind, profiles: {if (c.profile case final p?) p}, from: c.on.skip(1).toSet(), to: c.on.first),
      );
}

extension OwnSyncUse on OwnSync {
  /// The kinds of which [cloud] has, or is still losing, anything.
  Set<DataCategory> kindsIn(StorageTarget cloud) => !isAllowed
      ? const {}
      : DataCategory.values.where((k) => k.canOwnSync).where((k) => _uses(clouds[cloud], k.syncKind)).toSet();

  static bool _uses(OwnSyncCloud? cloud, SyncKind kind) =>
      cloud != null && cloud.stateOf((k, _) => k == kind.name, isRunning: false, hasChanges: false) != OwnSyncState.off;
}

/// The changes "Profiles and data" makes to one cloud's choices.
extension OwnSyncEdits on SyncPolicy {
  /// [kinds] on or off, for [profiles] or, when that is empty, for everyone
  /// who has no own choice. Nothing is turned on for someone who is not among
  /// [mayTakePart], and turning a kind off brings nobody in.
  SyncPolicy choosing(
    PolicyEdits edits, {
    required Iterable<SyncKind> kinds,
    required Iterable<String> profiles,
    required Set<String> mayTakePart,
    required bool isOn,
  }) {
    if (profiles.isEmpty) return kinds.fold(this, (all, kind) => edits.all(all, kind, isOn: isOn));
    return profiles.where((p) => isOn ? mayTakePart.contains(p) : takesPart(p)).fold(
          this,
          (all, profile) => kinds.fold(
            all._takingPart(edits, profile),
            (all, kind) => edits.own(all, profile, kind, isOn: isOn),
          ),
        );
  }

  /// [kind] is for the whole account: nobody who takes part has a choice of
  /// their own.
  SyncPolicy withoutOwnChoices(PolicyEdits edits, SyncKind kind) => own.keys
      .where((profile) => takesPart(profile) && hasOwnChoice(profile, kind))
      .fold(this, (all, profile) => edits.same(all, profile, kind));

  /// "Use the same as all profiles", for those among [mayTakePart].
  SyncPolicy followingAll(
    PolicyEdits edits, {
    required Iterable<SyncKind> kinds,
    required Iterable<String> profiles,
    required Set<String> mayTakePart,
  }) =>
      profiles.where(mayTakePart.contains).fold(
            this,
            (all, profile) => kinds.fold(
              all._takingPart(edits, profile),
              (all, kind) => edits.same(all, profile, kind),
            ),
          );

  /// A profile that did not sync takes part from here on, but only with what
  /// is chosen for it: what everyone else syncs does not come along unasked.
  SyncPolicy _takingPart(PolicyEdits edits, String profile) {
    if (takesPart(profile)) return this;
    return SyncKind.choices
        // The home cloud is for the whole account.
        .where((kind) => !kind.isInOneCloud && !hasOwnChoice(profile, kind))
        .where((kind) => defaults[kind.name]?.isOn ?? false)
        .fold(edits.member(this, profile, isOn: true), (all, kind) => edits.own(all, profile, kind, isOn: false));
  }

  /// The first choices in a new copy: these people take part, and so does
  /// anyone added later when [addsNew].
  SyncPolicy withPeople(PolicyEdits edits, Iterable<String> profiles, {required bool addsNew}) => profiles.fold(
        edits.newProfiles(this, isOn: addsNew),
        (all, profile) => edits.member(all, profile, isOn: true),
      );

  /// What [former], another copy's list, had chosen, for a copy made anew.
  SyncPolicy like(SyncPolicy former, PolicyEdits edits) {
    final people = former.members.entries.fold(
      edits.newProfiles(this, isOn: former.addsNewProfiles),
      (all, m) => edits.member(all, m.key, isOn: m.value.isOn),
    );
    final shared = SyncKind.choices
        .where((kind) => former.defaults[kind.name]?.isOn ?? false)
        .fold(people, (all, kind) => edits.all(all, kind, isOn: true));
    return former.own.entries.fold(
      shared,
      (all, person) => SyncKind.choices.where((kind) => former.hasOwnChoice(person.key, kind)).fold(
            all,
            (all, kind) => edits.own(
              all,
              person.key,
              kind,
              isOn: person.value[kind.name]!.choice!.isOn,
            ),
          ),
    );
  }
}
