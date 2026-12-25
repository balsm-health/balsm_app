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
/// what every "Device + iCloud" and "Syncing here" says. Whether the copy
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

/// Where a category's data is: the active backup target while backup reaches
/// it ([backupReachesCloud]; the same for every category: the whole journal
/// goes together), plus Balsm Cloud for the care team while its mirror is on.
/// A list because the pill, the summary line and the stacked icons all read
/// from it.
List<StorageTarget> syncTargetsFor(DataCategory category, PatientAppState s, SyncStatus status) => [
      if (backupReachesCloud(s, status)) storageTargetFor(s.backup.target),
      if (category == DataCategory.care && careSyncsToCloud(s)) StorageTarget.balsmCloud,
    ];

/// The kinds of data that sync to the backup cloud [target] now, for that
/// cloud's "Syncing here" and its row in "Your clouds" (the account module's
/// `BackupCloudSlots.syncing`). Every kind while it holds the backup (the
/// whole journal goes together), none otherwise ([backupReachesCloud]).
List<BackupSyncedCategory> syncedTo(BackupTarget target, PatientAppState s, SyncStatus status) {
  final cloud = storageTargetFor(target);
  return DataCategory.values
      .where((c) => syncTargetsFor(c, s, status).contains(cloud))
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

/// Glyph per data category, matching `DATA_CATS`.
IconData categoryIcon(DataCategory c) => switch (c) {
      DataCategory.records => LucideIcons.folder,
      DataCategory.rx => LucideIcons.fileText,
      DataCategory.meds => LucideIcons.pill,
      DataCategory.checkins => LucideIcons.clipboardCheck,
      DataCategory.symptoms => LucideIcons.activity,
      DataCategory.vitals => LucideIcons.heartPulse,
      DataCategory.medical => LucideIcons.clipboardList,
      DataCategory.care => LucideIcons.users,
      DataCategory.appts => LucideIcons.calendar,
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
