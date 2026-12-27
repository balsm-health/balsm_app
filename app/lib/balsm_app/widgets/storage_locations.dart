import 'package:account/account.dart' show BackupSyncedCategory;
import 'package:core/core.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../app_state.dart';
import '../flags.dart';
import '../i18n/strings.i69n.dart';
import '../storage_target.dart';
import 'badges.dart';

/// Whether this device's journal is in the backup cloud, or on its way there:
/// what every "Device + iCloud" and "What's backed up here" says. Whether the copy
/// there is current is the pill's question (`dataLocFor`), not this one.
///
/// - Backup stopped here ([backupStopsHere]): no.
/// - Nothing in the way (idle, syncing, synced): yes.
/// - Held up for now (offline, an error, the cloud full, a password or space
///   needed): only if an earlier backup got there. That copy is still in the
///   cloud, so it is not said to be gone; with none ever made, nothing is
///   there to claim.
bool backupReachesCloud(PatientAppState s, SyncStatus status) =>
    s.backup.active &&
    !backupStopsHere(status) &&
    switch (status.state) {
      SyncState.idle || SyncState.syncing || SyncState.synced => true,
      SyncState.offline ||
      SyncState.error ||
      SyncState.quotaFull ||
      SyncState.needsPassword ||
      SyncState.lowSpace =>
        status.lastSyncedAt != null,
      SyncState.paused || SyncState.ownedElsewhere => false,
    };

/// Whether this device does not back up at all until the patient acts: paused
/// (e.g. after a reinstall, so an older copy in the cloud is not replaced),
/// another device now writes the backup (this one stopped, so one backup does
/// not overwrite the other), or signed out of the cloud's account. Nothing of
/// this device's reaches the cloud meanwhile, so no screen may say it does.
bool backupStopsHere(SyncStatus status) =>
    status.state == SyncState.paused || status.state == SyncState.ownedElsewhere || BackupService.signedOut(status);

/// Where a screen's data is kept (`backup.jsx` bkLocState): in the backup,
/// waiting for the next one, or only on this phone.
enum DataLoc { backed, pending, phone }

/// What is true now, for the whole journal (it is backed up together, so
/// every category reads the same): only on this device while backup is off or
/// stops here ([backupStopsHere]: paused, taken over by another device, or
/// signed out; no backup will run from here, so "in the next backup" would be
/// false);
/// backed up while the last backup is current or a run is in flight; else
/// waiting for the next backup (never backed up, overdue, or a backup that
/// needs the user).
DataLoc dataLocFor(PatientAppState s, SyncStatus status) {
  if (!s.backup.active || backupStopsHere(status)) return DataLoc.phone;
  final current = status.state == SyncState.syncing ||
      ((status.state == SyncState.synced || status.state == SyncState.idle) &&
          status.lastSyncedAt != null &&
          !status.stale);
  return current ? DataLoc.backed : DataLoc.pending;
}

/// Whether a finished, current backup of this device is in the cloud, so a
/// screen may say "backup in iCloud". The very first run is [DataLoc.backed]
/// while it is in flight, but nothing is there yet.
bool hasCurrentBackup(PatientAppState s, SyncStatus status) =>
    status.lastSyncedAt != null && dataLocFor(s, status) == DataLoc.backed;

/// Where a category's data is: the active backup target while backup reaches
/// it ([backupReachesCloud]; the same for every category: the whole journal
/// goes together), plus Balsm Cloud for the care team while its mirror is on.
/// A list because the pill, the summary line and the stacked icons all read
/// from it.
List<StorageTarget> syncTargetsFor(DataScope category, PatientAppState s, SyncStatus status) => [
      if (backupReachesCloud(s, status)) storageTargetFor(s.backup.target),
      if (category == DataCategory.care && careSyncsToCloud(s)) StorageTarget.balsmCloud,
    ];

/// The kinds of data that sync to the backup cloud [target] now, for that
/// cloud's "What's backed up here" and its row in "Your clouds" (the account module's
/// `BackupCloudSlots.syncing`). Every kind while it holds the backup (the
/// whole journal goes together), none otherwise ([backupReachesCloud]), and
/// [alsoSynced]: what own-cloud sync keeps there.
List<BackupSyncedCategory> syncedTo(
  BackupTarget target,
  PatientAppState s,
  SyncStatus status, {
  Set<DataCategory> alsoSynced = const {},
}) {
  final cloud = storageTargetFor(target);
  return DataCategory.values
      .where((c) => alsoSynced.contains(c) || syncTargetsFor(c, s, status).contains(cloud))
      .map((c) => (id: c.id, icon: categoryIcon(c), label: c.label(s.strings.storage)))
      .toList();
}

/// Whether the care team is being mirrored to Balsm Cloud: the sync flags are
/// on, the account has a server side at all, and the patient has not switched
/// the mirror off.
bool careSyncsToCloud(PatientAppState s) =>
    cloudSyncOn(DataCategory.care, s.flags) && s.accountMode == AccountMode.online && s.careCloudSync;

/// Whether anything can sync to Balsm Cloud on this account (the care team's
/// mirror: its sync flags are on and the account has a server side), for the
/// Balsm Cloud row's "sync available". Whether the patient left it on is
/// [careSyncsToCloud].
bool balsmCloudSyncAvailable(PatientAppState s) =>
    cloudSyncOn(DataCategory.care, s.flags) && s.accountMode == AccountMode.online;

/// "This device only" / "Device + iCloud" / "Device + 2 clouds".
String locSummary(StorageStrings s, List<StorageTarget> targets) => switch (targets.length) {
      0 => s.store_device_only_sum,
      1 => s.store_device_plus(targets.first.label(s)),
      _ => s.store_device_plus_n(targets.length),
    };

/// The summary line of a kind of data: "Device · backup in iCloud" while a
/// current backup is there ([hasCurrentBackup]), else [locSummary].
String locationSummary(DataScope category, PatientAppState s, SyncStatus status) {
  final st = s.strings.storage;
  final targets = syncTargetsFor(category, s, status);
  return switch (targets) {
    [final only] when only.toBackupTarget() != null && hasCurrentBackup(s, status) =>
      st.store_device_backup_in(only.label(st)),
    _ => locSummary(st, targets),
  };
}

/// Glyph per data category, matching `DATA_CATS`.
IconData categoryIcon(DataScope c) => switch (c) {
      DataCategory.labs => LucideIcons.flaskConical,
      DataCategory.scans => LucideIcons.scanLine,
      DataCategory.reports => LucideIcons.fileText,
      // The plain `receipt` glyph has a dollar sign on it.
      DataCategory.rx => LucideIcons.receiptText,
      DataCategory.meds => LucideIcons.pill,
      DataCategory.checkins || DataGroup.symptoms => LucideIcons.clipboardCheck,
      DataCategory.vitals => LucideIcons.heartPulse,
      DataCategory.medical => LucideIcons.clipboardList,
      DataCategory.care => LucideIcons.users,
      DataCategory.appts => LucideIcons.calendar,
      DataGroup.records => LucideIcons.folder,
    };

/// Overlapping location glyphs: the device, then each cloud the category syncs
/// to (`LocIcons` in `storage.jsx`).
class LocIcons extends StatelessWidget {
  const LocIcons({required this.targets, super.key, this.size = 22});
  final List<StorageTarget> targets;
  final double size;

  @override
  Widget build(BuildContext context) {
    final all = [StorageTarget.local, ...targets];
    return ExcludeSemantics(
      child: SizedBox(
        width: size + (all.length - 1) * (size - 6),
        height: size,
        child: Stack(
          children: [
            ...List.generate(
              all.length,
              (i) => PositionedDirectional(
                // Stacked start-to-end, so the order survives in Arabic.
                start: i * (size - 6),
                child: Container(
                  width: size,
                  height: size,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: storageCfg(all[i]).bg,
                    shape: BoxShape.circle,
                    border: Border.all(color: AppColors.white, width: 1.5),
                  ),
                  child: StorageIcon(all[i], size: size * 0.55, color: storageCfg(all[i]).color),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
