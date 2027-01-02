import 'package:core/own_sync.dart';
import 'package:flutter/foundation.dart';

import '../storage_target.dart';
import 'own_sync_move.dart';

/// A synced copy and the provider's account it is in; null for one made before
/// that was kept.
typedef OwnSyncCopy = ({StorageTarget cloud, String setId, String? account});

/// The kinds of data that sync in this version of the app. It grows by phase
/// (`docs/superpowers/plans/2026-12-27-own-cloud-sync.md`); a kind that is not
/// here has no screen in the app, so there is nothing of it to sync.
const Set<SyncKind> kOwnSyncKinds = {
  SyncKind.vitals,
  SyncKind.checkins,
  SyncKind.medical,
  SyncKind.care,
  SyncKind.labs,
  SyncKind.scans,
  SyncKind.reports,
  SyncKind.rx,
  SyncKind.meds,
};

/// The clouds this phone can sync to: iCloud is there only on an iPhone.
Set<StorageTarget> get ownSyncClouds => {
      if (defaultTargetPlatform == TargetPlatform.iOS) StorageTarget.icloud,
      StorageTarget.gdrive,
    };

extension OwnSyncCategory on DataCategory {
  SyncKind get syncKind => SyncKind.values.byName(name);

  bool get canOwnSync => kOwnSyncKinds.contains(syncKind);
}

extension OwnSyncStanding on OwnSyncState {
  /// Nothing syncs until something is done about it, or not for now.
  bool get isHeldUp => stopsCloud || const {OwnSyncState.pausedDeletions, OwnSyncState.failed}.contains(this);

  /// Whether it holds up all of a cloud, also what is not chosen there yet.
  bool get stopsCloud => const {
        OwnSyncState.needsPassword,
        OwnSyncState.appTooOld,
        OwnSyncState.copyGone,
        OwnSyncState.pausedAccount,
        OwnSyncState.signedOut,
        OwnSyncState.otherAccount,
        OwnSyncState.notFoundHere,
        OwnSyncState.notAnswering,
        OwnSyncState.cloudFull,
        OwnSyncState.phoneFull,
      }.contains(this);
}

/// One of the patient's clouds that this phone syncs with.
@immutable
class OwnSyncCloud {
  const OwnSyncCloud({required this.setId, this.policy, this.result, this.syncedAt, this.isDue = false});

  final String setId;

  /// The choices there; null until they were read once.
  final SyncPolicy? policy;

  /// How the last run ended; null before the first one since the app opened.
  final SyncRunResult? result;

  /// When all of it was last the same here and there.
  final DateTime? syncedAt;

  /// The choices were changed since then.
  final bool isDue;

  /// How the kinds stand that [isMine] picks, by kind and by the profile's id
  /// in the cloud: what most needs attention among them.
  OwnSyncState stateOf(
    bool Function(String kind, String profile) isMine, {
    required bool isRunning,
    required bool hasChanges,
  }) {
    final chosen = (policy?.scopes ?? const <SyncScope>{})
        .where((s) => kOwnSyncKinds.any((k) => k.name == s.kind) && isMine(s.kind, s.profile));
    final said = (result?.scopes ?? const <ScopeStatus>[]).where((s) => isMine(s.kind, s.profile));
    final leaving = said
        .where((s) => !chosen.any((c) => c.kind == s.kind && c.profile == s.profile))
        .map((s) => s.state)
        .where((s) => s == OwnSyncState.waitingToRemove || s == OwnSyncState.turnedOffElsewhere);
    OwnSyncState now(SyncScope scope) {
      final last = result == null
          ? (syncedAt == null ? OwnSyncState.notSyncedYet : OwnSyncState.synced)
          : said.where((s) => s.kind == scope.kind && s.profile == scope.profile).firstOrNull?.state ??
              // What stops a whole cloud is not said of each kind.
              (result!.state.index < OwnSyncState.someNotStored.index ? result!.state : OwnSyncState.notSyncedYet);
      return switch (last) {
        OwnSyncState.filesUploading ||
        OwnSyncState.filesNotHere ||
        OwnSyncState.synced when isDue || hasChanges =>
          OwnSyncState.notSyncedYet,
        _ => last,
      };
    }

    final all = [...leaving, ...chosen.map(isRunning ? (_) => OwnSyncState.syncing : now)];
    return all.isEmpty ? OwnSyncState.off : mostUrgent(all);
  }

  static OwnSyncState mostUrgent(Iterable<OwnSyncState> all) => all.reduce((a, b) => a.index <= b.index ? a : b);

  OwnSyncCloud withResult(SyncRunResult result) =>
      OwnSyncCloud(setId: setId, policy: policy, result: result, syncedAt: syncedAt, isDue: isDue);
}

/// Sync to the patient's own clouds, as the screens show it. Holds choices,
/// states and counts; what an item says is only in [reviews] and [setAside].
@immutable
class OwnSync {
  const OwnSync({
    this.isAllowed = false,
    this.isReady = false,
    this.clouds = const {},
    this.profileIds = const {},
    this.agreements = const {},
    this.paused = const [],
    this.reviews = const [],
    this.setAside = const [],
    this.unknownProfiles = const [],
    this.owed = const {},
    this.leftBehind = const [],
    this.mayDelete = const {},
    this.moves = const [],
    this.addsNewProfiles = true,
    this.hasStopped = false,
    this.hasChanges = false,
    this.isStopped = false,
    this.runningIn,
    this.progress,
  });

  /// The `own_cloud_sync` flag, and cloud backup being possible here. Off, a
  /// copy made before can still be deleted.
  final bool isAllowed;

  /// Whether what is stored was read.
  final bool isReady;
  final Map<StorageTarget, OwnSyncCloud> clouds;

  /// The profiles of this phone: id here to id in the cloud.
  final Map<String, String> profileIds;

  /// Who agreed to syncing, by the id here (`SyncPolicy.selfProfile`: the
  /// patient).
  final Map<String, DateTime> agreements;

  /// Kinds that wait for "Were these deleted on purpose?".
  final List<({String kind, String profile, int missing})> paused;

  /// "Changed on two phones".
  final List<SyncReview> reviews;

  /// What arrived and is not in the app.
  final List<SetAsideItem> setAside;

  /// Family members in the cloud that may be ones this phone has.
  final List<UnknownProfile> unknownProfiles;

  /// The clouds with a copy that is still to be deleted: they could not be
  /// reached yet.
  final Set<StorageTarget> owed;

  /// Copies that an earlier installation of Balsm was to delete. Whether they
  /// may go is for the patient to say.
  final List<OwnSyncCopy> leftBehind;

  /// The ids of those in [leftBehind] that are not the only good copy as far
  /// as the patient can tell: they joined one, or looked into this one.
  final Set<String> mayDelete;

  /// Kinds on their way to another cloud: the former one keeps its copy until
  /// the new one has all of it.
  final List<OwnSyncMove> moves;

  /// "Add new profiles automatically", as last chosen on this phone: for
  /// when sync is set up.
  final bool addsNewProfiles;

  /// Sync was on here before and was stopped.
  final bool hasStopped;

  /// Something was changed here since the last run.
  final bool hasChanges;

  /// The patient stopped the work under way.
  final bool isStopped;

  /// The cloud that is being worked with just now.
  final StorageTarget? runningIn;
  final SyncProgress? progress;

  bool get isOn => clouds.isNotEmpty;

  /// Whether this phone can sync, or be set up to sync, with [cloud].
  bool offers(StorageTarget cloud) => isAllowed && isReady && ownSyncClouds.contains(cloud);

  /// How [kind] stands for [profiles] (ids in the cloud; empty means
  /// everyone), and in which cloud.
  ({OwnSyncState state, StorageTarget? cloud}) stateOf(SyncKind kind, [Set<String> profiles = const {}]) =>
      profiles.isEmpty
          ? _worstOfAll((k) => k == kind.name, clouds.keys)
          : _worst((k, p) => k == kind.name && profiles.contains(p), clouds.keys);

  /// How [cloud] stands as a whole. What stops everything there counts even
  /// while nothing is chosen.
  OwnSyncState cloudState(StorageTarget cloud) {
    final chosen = _worstOfAll((_) => true, [cloud]).state;
    final said = clouds[cloud]?.result?.state;
    return said != null && said != OwnSyncState.needsAgreement && said.index <= OwnSyncState.failed.index
        ? OwnSyncCloud.mostUrgent([chosen, said])
        : chosen;
  }

  /// Whether "Sync now" could bring files that only [cloud] has. Not where the
  /// copy cannot be opened or reached at all.
  bool mayStillGetFiles(StorageTarget cloud) =>
      isAllowed &&
      !const {
        OwnSyncState.needsPassword,
        OwnSyncState.appTooOld,
        OwnSyncState.copyGone,
        OwnSyncState.signedOut,
        OwnSyncState.otherAccount,
        OwnSyncState.notFoundHere,
      }.contains(cloudState(cloud));

  /// What holds up [kinds] in [cloud] for [profiles] (empty: everyone), chosen
  /// there or not; null when nothing does.
  OwnSyncState? holdUpOf(StorageTarget cloud, Iterable<SyncKind> kinds, Set<String> profiles) {
    bool isMine(String kind) => kinds.any((k) => k.name == kind);
    final chosen =
        profiles.isEmpty ? _worstOfAll(isMine, [cloud]) : _worst((k, p) => isMine(k) && profiles.contains(p), [cloud]);
    final said = runningIn == cloud ? null : clouds[cloud]?.result?.state;
    return [chosen.state, if (said != null && said.stopsCloud) said]
        .where((s) => s.isHeldUp)
        .fold<OwnSyncState?>(null, (worst, s) => worst == null ? s : OwnSyncCloud.mostUrgent([worst, s]));
  }

  /// How everyone's data stands. Who still has to agree is said of them
  /// alone, and does not hide how the others stand.
  ({OwnSyncState state, StorageTarget? cloud}) _worstOfAll(
    bool Function(String kind) isMine,
    Iterable<StorageTarget> among,
  ) {
    final others = _worst((k, p) => isMine(k) && !_isWaiting(p), among);
    return others.state == OwnSyncState.off ? _worst((k, _) => isMine(k), among) : others;
  }

  bool _isWaiting(String profile) => clouds.values
      .expand((c) => c.result?.scopes ?? const <ScopeStatus>[])
      .any((s) => s.profile == profile && s.state == OwnSyncState.needsAgreement);

  ({OwnSyncState state, StorageTarget? cloud}) _worst(
    bool Function(String kind, String profile) isMine,
    Iterable<StorageTarget> among,
  ) =>
      among
          .where(clouds.containsKey)
          .map(
            (t) => (
              state: clouds[t]!.stateOf(isMine, isRunning: runningIn == t, hasChanges: hasChanges),
              cloud: t as StorageTarget?,
            ),
          )
          .fold(
        (state: OwnSyncState.off, cloud: null),
        (worst, next) => next.state.index < worst.state.index ? next : worst,
      );

  OwnSync copyWith({
    Map<StorageTarget, OwnSyncCloud>? clouds,
    bool? isAllowed,
    bool? hasChanges,
    bool? isStopped,
    List<OwnSyncMove>? moves,
  }) =>
      _with(clouds: clouds, isAllowed: isAllowed, hasChanges: hasChanges, isStopped: isStopped, moves: moves);

  /// The same, with [cloud] being worked with; null when that is over.
  OwnSync working(StorageTarget? cloud, [SyncProgress? progress]) => _with(running: (cloud: cloud, progress: progress));

  OwnSync _with({
    Map<StorageTarget, OwnSyncCloud>? clouds,
    bool? isAllowed,
    bool? hasChanges,
    bool? isStopped,
    List<OwnSyncMove>? moves,
    ({StorageTarget? cloud, SyncProgress? progress})? running,
  }) =>
      OwnSync(
        isAllowed: isAllowed ?? this.isAllowed,
        isReady: isReady,
        clouds: clouds ?? this.clouds,
        profileIds: profileIds,
        agreements: agreements,
        paused: paused,
        reviews: reviews,
        setAside: setAside,
        unknownProfiles: unknownProfiles,
        owed: owed,
        leftBehind: leftBehind,
        mayDelete: mayDelete,
        moves: moves ?? this.moves,
        addsNewProfiles: addsNewProfiles,
        hasStopped: hasStopped,
        hasChanges: hasChanges ?? this.hasChanges,
        isStopped: isStopped ?? this.isStopped,
        runningIn: running == null ? runningIn : running.cloud,
        progress: running == null ? progress : running.progress,
      );
}
