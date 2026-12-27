import 'package:account/account.dart' show accountMessagesOf, formatBackupDate;
import 'package:core/core.dart';
import 'package:core/own_sync.dart';

import '../../app_state.dart';
import '../../storage_target.dart';
import '../../widgets/storage_locations.dart';
import '../own_sync.dart';
import '../own_sync_choices.dart';
import '../own_sync_runner.dart';

/// Own-cloud sync in words: where a kind is, how it stands, what went wrong.
extension OwnSyncWords on PatientAppState {
  String cloudName(StorageTarget cloud) => cloud.label(strings.storage);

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

  /// The day of [at], for a copy found in a cloud.
  String syncDay(DateTime at) => formatBackupDate(accountMessagesOf(lang.value), at);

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
      OwnSyncState.needsAgreement => t.st_agreement,
      OwnSyncState.cloudFull => t.st_full(where),
      OwnSyncState.failed => since(t.st_failed),
      OwnSyncState.waitingToRemove => t.st_removing(where),
      OwnSyncState.offline => since(t.st_offline),
      OwnSyncState.waitingForWifi => since(t.st_wifi),
      OwnSyncState.turnedOffElsewhere => t.st_elsewhere,
      OwnSyncState.notSyncedYet => t.st_not_yet,
      OwnSyncState.syncing => progress == null ? t.st_syncing : t.st_syncing_n(progress.done, progress.total),
      OwnSyncState.filesUploading => t.st_files,
      OwnSyncState.synced => syncedAt == null ? t.st_synced_plain : t.st_synced(syncAgo(syncedAt)),
    };
  }

  /// How [kinds] stand for [profiles] (ids in the cloud; empty: everyone).
  String? kindStateLine(OwnSync sync, Iterable<DataCategory> kinds, [Set<String> profiles = const {}]) {
    final all = kinds.map((k) => sync.stateOf(k.syncKind, profiles));
    if (all.isEmpty) return null;
    final worst = all.reduce((a, b) => a.state.index <= b.state.index ? a : b);
    return syncStateLine(worst.state, cloud: worst.cloud, syncedAt: sync.clouds[worst.cloud]?.syncedAt);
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

  /// The line under a kind in the list, for the people [choices] is about.
  String kindLine(DataCategory kind, SyncStatus backup, OwnSyncChoices choices, {required String names}) {
    final t = strings.own_sync;
    if (kind == DataCategory.appts) return '${locationSummary(kind, this, backup)} · ${t.kind_nothing}';
    if (!kind.canOwnSync) return '${locationSummary(kind, this, backup)} · ${t.kind_not_yet}';
    final state = kindStateLine(choices.sync, [kind], choices.profiles);
    return [
      if (choices.isMixed(kind.syncKind))
        t.not_same(names)
      else
        placesLine(kind, backup, choices.cloudsOf(kind.syncKind)),
      if (state != null) state,
    ].join(' · ');
  }

  /// The kinds of which anything syncs, by name.
  String syncedKindNames(OwnSync sync) => DataCategory.values
      .where((k) => k.canOwnSync && sync.stateOf(k.syncKind).state != OwnSyncState.off)
      .map((k) => k.label(strings.storage))
      .join(strings.own_sync.comma);

  /// What went wrong while working with [cloud].
  String cloudError(Object error, StorageTarget cloud) {
    final t = strings.own_sync;
    return switch (error) {
      SyncOfflineException() => t.er_offline,
      SyncSignedOutException() => t.er_signed_out(cloudName(cloud)),
      SyncOtherAccountException() => t.er_other_account(cloudName(cloud)),
      SyncStoreFullException() => t.er_full(cloudName(cloud)),
      OwnSyncBusyException() => t.er_busy,
      _ => t.er_failed(cloudName(cloud)),
    };
  }
}
