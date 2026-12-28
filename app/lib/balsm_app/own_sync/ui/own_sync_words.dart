import 'package:account/account.dart' show accountMessagesOf, formatBackupDay;
import 'package:core/core.dart';
import 'package:core/own_sync.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app_state.dart';
import '../../storage_target.dart';
import '../../widgets/storage_locations.dart';
import '../own_sync.dart';
import '../own_sync_choices.dart';
import '../own_sync_controller.dart';
import '../own_sync_runner.dart';
import 'own_sync_people.dart';

/// Own-cloud sync in words: where a kind is, how it stands, what went wrong.
extension OwnSyncWords on PatientAppState {
  String cloudName(StorageTarget cloud) => cloud.label(strings.storage);

  /// "Google Drive and iCloud"; null for none.
  String? cloudNames(Set<StorageTarget> clouds) =>
      clouds.isEmpty ? null : clouds.map(cloudName).reduce((all, name) => strings.own_sync.and(all, name));

  /// "5 min ago".
  String syncAgo(DateTime at, {DateTime? now}) {
    final t = strings.own_sync;
    final since = (now ?? DateTime.now()).difference(at);
    return switch (since) {
      Duration(inMinutes: < 1) => t.ago_now,
      Duration(inHours: < 1) => t.ago_min(since.inMinutes),
      Duration(inDays: < 1) => t.ago_hours(since.inHours),
      _ => t.ago_days(since.inDays),
    };
  }

  /// The day of [at] with its year: "May 3, 2026".
  String syncDay(DateTime at) => formatBackupDay(accountMessagesOf(lang.value), at, now: DateTime(0));

  /// What the kind called [kind] in a synced copy is called here.
  String syncKindName(String kind) =>
      DataCategory.values.where((c) => c.name == kind).firstOrNull?.label(strings.storage) ??
      strings.storage.store_all_data;

  /// The patient's own clouds that a backup or sync is on in.
  Set<StorageTarget> ownClouds(OwnSync sync) => {
        if (backup.active) storageTargetFor(backup.target),
        if (sync.isAllowed) ...sync.clouds.keys,
      };

  /// How something stands, naming [cloud]; null when it is not synced.
  String? syncStateLine(
    OwnSyncState state, {
    StorageTarget? cloud,
    DateTime? syncedAt,
    SyncProgress? progress,
  }) {
    final t = strings.own_sync;
    final where = cloud == null ? '' : cloudName(cloud);
    String since(String line) => syncedAt == null ? line : '$line · ${t.st_last(syncAgo(syncedAt))}';
    return switch (state) {
      OwnSyncState.off => null,
      OwnSyncState.needsPassword => t.st_password,
      OwnSyncState.appTooOld => t.st_too_old,
      OwnSyncState.copyGone => t.st_gone,
      OwnSyncState.pausedDeletions => t.st_paused,
      OwnSyncState.pausedAccount => t.st_account,
      OwnSyncState.signedOut => t.st_signed_out(where),
      OwnSyncState.otherAccount => t.st_other_account(where),
      OwnSyncState.notFoundHere => t.st_not_found(where),
      OwnSyncState.notAnswering => since(t.st_not_answering(where)),
      OwnSyncState.needsAgreement => t.st_agreement,
      OwnSyncState.cloudFull => t.st_full(where),
      OwnSyncState.phoneFull => t.st_phone_full,
      OwnSyncState.failed => since(t.st_failed),
      OwnSyncState.waitingToRemove => t.st_removing(where),
      OwnSyncState.offline => since(t.st_offline),
      OwnSyncState.waitingForWifi => since(t.st_wifi),
      OwnSyncState.turnedOffElsewhere => t.st_elsewhere,
      OwnSyncState.someNotStored => t.st_not_stored,
      OwnSyncState.notSyncedYet => t.st_not_yet,
      OwnSyncState.syncing => progress == null ? t.st_syncing : t.st_syncing_n(progress.done, progress.total),
      OwnSyncState.filesUploading => t.st_files,
      OwnSyncState.filesNotHere => t.st_files_away,
      OwnSyncState.synced => syncedAt == null ? t.st_synced_plain : t.st_synced(syncAgo(syncedAt)),
    };
  }

  /// How [kinds] stand for the people [choices] is about. When only some of
  /// it syncs, it says which kinds, or which of [everyone].
  String? kindStateLine(
    OwnSyncChoices choices,
    Iterable<DataCategory> kinds, {
    required Iterable<OwnSyncPerson> everyone,
  }) {
    final t = strings.own_sync;
    final sync = choices.sync;
    final all = kinds
        .map((k) => (kind: k, now: sync.stateOf(k.syncKind, choices.settled)))
        .where((k) => k.now.state != OwnSyncState.off);
    final waiting = choices.waitingFor(kinds.map((k) => k.syncKind));
    if (waiting.isNotEmpty) {
      final names = everyone.where((p) => waiting.contains(p.cloudId));
      final others = OwnSyncChoices(sync, profiles: choices.profiles.difference(waiting));
      if (others.profiles.isEmpty) {
        return names.length < 3 ? t.st_once(names.names(this), names.length) : t.st_once_n(names.length);
      }
      return [
        kindStateLine(others, kinds, everyone: everyone),
        if (names.length < 3) t.st_waits(names.names(this)) else t.st_waits_n(names.length),
      ].nonNulls.join(' · ');
    }
    if (all.isEmpty) return null;
    final worst = all.map((k) => k.now).reduce((a, b) => a.state.index <= b.state.index ? a : b);
    final line = syncStateLine(worst.state, cloud: worst.cloud, syncedAt: sync.clouds[worst.cloud]?.syncedAt)!;
    if (all.length < kinds.length) {
      return t.st_only(all.map((k) => k.kind.label(strings.storage)).join(t.comma), line);
    }
    final only = choices.onlyFor(all.map((k) => k.kind.syncKind));
    if (only.isEmpty) return line;
    final names = everyone.where((p) => only.contains(p.cloudId));
    return names.length == only.length && names.length < 3
        ? t.st_only(names.names(this), line)
        : t.st_only_n(only.length, line);
  }

  /// Where data that syncs to [clouds] is: "Device · backup and sync in
  /// Google Drive". Says a backup is there only when a current one is.
  String placesLine(DataScope scope, SyncStatus backup, Set<StorageTarget> clouds) {
    if (clouds.isEmpty) return locationSummary(scope, this, backup);
    final t = strings.own_sync;
    if (!hasCurrentBackup(this, backup)) return locSummary(strings.storage, clouds.toList());
    final home = storageTargetFor(this.backup.target);
    final others = clouds.where((c) => c != home);
    if (others.isEmpty) return t.sum_both(cloudName(home));
    return t.sum_apart(
      cloudName(home),
      clouds.length == 1 ? cloudName(clouds.single) : t.clouds(clouds.length),
    );
  }

  /// How [kind] is kept, in short: "Backup · Synced 5 min ago". Names no
  /// place, the icons beside it show those; [kindLine] is what is spoken.
  /// [state] is its [kindStateLine].
  String kindStatus(DataCategory kind, SyncStatus backup, String? state, {required bool isSyncing}) {
    final t = strings.own_sync;
    final hasBackup = hasCurrentBackup(this, backup) && syncTargetsFor(kind, this, backup).isNotEmpty;
    if (state == null && !hasBackup) return t.ks_none;
    return [
      if (hasBackup) t.ks_backup else if (!isSyncing) t.ks_no_backup,
      if (state != null) state,
    ].join(' · ');
  }

  /// What a screen reader says about a kind in the list, for the people
  /// [choices] is about: the places too, which the icons only show.
  String kindLine(
    DataCategory kind,
    SyncStatus backup,
    OwnSyncChoices choices, {
    required String names,
    required Iterable<OwnSyncPerson> everyone,
  }) {
    final t = strings.own_sync;
    if (!kind.canOwnSync) return '${locationSummary(kind, this, backup)} · ${t.kind_nothing}';
    final state = kindStateLine(choices, [kind], everyone: everyone);
    return [
      if (choices.isMixed(kind.syncKind))
        t.not_same(names)
      else
        placesLine(kind, backup, choices.syncingPlaces([kind.syncKind])),
      if (state != null) state,
    ].join(' · ');
  }

  /// What syncs with [cloud]; null when sync is not on there.
  String? cloudSyncLine(OwnSync sync, StorageTarget cloud, {required bool hasBackup}) {
    if (!sync.isAllowed || !sync.clouds.containsKey(cloud)) return null;
    final t = strings.own_sync;
    final state = sync.cloudState(cloud);
    // Not called connected while nothing gets there.
    if (state.isHeldUp) return syncStateLine(state, cloud: cloud, syncedAt: sync.clouds[cloud]?.syncedAt);
    final kinds = sync.kindsIn(cloud).length;
    if (kinds == 0) return hasBackup ? null : t.cl_connected_none;
    return hasBackup ? t.cl_syncs_n(kinds) : t.cl_connected_n(kinds);
  }

  /// What syncs with [cloud], and how it stands; null when sync is not on
  /// there.
  String? cloudLine(OwnSync sync, StorageTarget cloud) {
    final line = cloudSyncLine(sync, cloud, hasBackup: false);
    final state = sync.cloudState(cloud);
    if (line == null || state.isHeldUp) return line;
    final how = syncStateLine(
      state,
      cloud: cloud,
      syncedAt: sync.clouds[cloud]?.syncedAt,
      progress: sync.progress,
    );
    return [line, how].nonNulls.join(' · ');
  }

  /// How the kind of data [id] stands in [cloud], on the cloud's own page, with the backup
  /// when that is there too; null when it does not sync there.
  String? syncedKindLine(WidgetRef ref, StorageTarget cloud, String id) {
    final sync = ref.watch(ownSyncProvider);
    final kind = sync.kindsIn(cloud).where((k) => k.id == id).firstOrNull;
    if (kind == null) return null;
    if (!sync.cloudState(cloud).isHeldUp && !sync.stateOf(kind.syncKind).state.isHeldUp) {
      return accountMessagesOf(lang.value).kindSyncing;
    }
    return kindStateLine(OwnSyncChoices(sync), [kind], everyone: ref.watch(ownSyncPeopleProvider));
  }

  /// Why nothing gets to [cloud]; null while it syncs, or is not to.
  String? cloudSyncTrouble(OwnSync sync, StorageTarget cloud) =>
      sync.cloudState(cloud).isHeldUp ? cloudSyncLine(sync, cloud, hasBackup: false) : null;

  /// The kinds of which anything syncs, by name.
  String syncedKindNames(OwnSync sync) => DataCategory.values
      .where((k) => k.canOwnSync && sync.stateOf(k.syncKind).state != OwnSyncState.off)
      .map((k) => k.label(strings.storage))
      .join(strings.own_sync.comma);

  /// What went wrong while working with [cloud]; null when it was with none
  /// of them alone.
  String cloudError(Object error, StorageTarget? cloud) {
    final t = strings.own_sync;
    if (error is SyncOfflineException) return t.er_offline;
    if (error is OwnSyncBusyException) return t.er_busy;
    if (cloud == null) return t.er_failed_plain;
    return switch (error) {
      // On an iPhone that is done in its Settings.
      SyncSignedOutException() when cloud == StorageTarget.icloud => t.er_icloud_out,
      SyncSignedOutException() => t.er_signed_out(cloudName(cloud)),
      SyncNotAnsweringException() when cloud == StorageTarget.icloud => t.er_icloud_silent,
      SyncOtherAccountException() => t.er_other_account(cloudName(cloud)),
      SyncStoreFullException() => t.er_full(cloudName(cloud)),
      _ => t.er_failed(cloudName(cloud)),
    };
  }
}
