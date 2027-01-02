import 'package:account/account.dart' show BackupCloudIcon, accountMessagesOf, formatBackupBytes, isolateBackupToken;
import 'package:core/core.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../app_state.dart';
import '../backup/app_backup_prefs.dart';
import '../prefs.dart';
import '../widgets/backup_step.dart' show backupCloudName, backupWhen;

// ── What "Account on this device" finds by itself ───────────────────────────

/// What a quiet look for a backup found while the device-only setup
/// ("Account on this device") opens (`backup.jsx` BkDeviceEntry).
sealed class DeviceOnlyDetection {
  const DeviceOnlyDetection();
}

/// Nothing there to offer: no backup in this iPhone's iCloud, no iCloud
/// account, or a phone that cannot look by itself (Android, whose Google
/// Drive needs the patient's OK first).
class NoBackupDetected extends DeviceOnlyDetection {
  const NoBackupDetected();
}

/// The look could not finish (offline, slow, an error): not "no backup".
/// On iPhone the setup's link then lets the patient pick the cloud.
class DetectionUnavailable extends DeviceOnlyDetection {
  const DetectionUnavailable();
}

/// iPhone: backups in this Apple account's iCloud, newest first.
class ICloudBackupsDetected extends DeviceOnlyDetection {
  const ICloudBackupsDetected(this.found);
  final List<BackupCandidate> found;
}

/// Looks for a backup without asking the patient anything. May throw or
/// hang: [detectDeviceOnlyBackup] bounds it.
typedef DeviceOnlyBackupDetector = Future<DeviceOnlyDetection> Function();

/// The port the device-only setup detects through; overridden in tests.
///
/// - iPhone: lists Balsm backups in the private CloudKit database of the
///   phone's iCloud account (no prompt; no iCloud account reads as none).
/// - Android: nothing is looked at. Google Drive needs the patient's OK
///   before Balsm may look in it, so the setup's "Restore from a backup"
///   link is the way in (the design's R1 rule).
final deviceOnlyBackupDetectorProvider = Provider<DeviceOnlyBackupDetector>(
  (ref) => () async {
    if (defaultTargetPlatform != TargetPlatform.iOS) return const NoBackupDetected();
    try {
      final found = await ref.read(restoreEngineForProvider)(BackupTarget.icloud).discover();
      return found.isEmpty ? const NoBackupDetected() : ICloudBackupsDetected(found);
    } on BackupUnavailableException {
      // No iCloud account on this iPhone: nothing in iCloud to restore.
      return const NoBackupDetected();
    }
  },
);

/// How long the quiet look may take before it is given up.
const kDeviceOnlyDetectTimeout = Duration(seconds: 5);

/// Runs [detect], bounded by [kDeviceOnlyDetectTimeout]. Never throws: a
/// timeout or error is [DetectionUnavailable].
Future<DeviceOnlyDetection> detectDeviceOnlyBackup(DeviceOnlyBackupDetector detect) async {
  try {
    return await detect().timeout(kDeviceOnlyDetectTimeout);
  } on Object {
    return const DetectionUnavailable();
  }
}

/// Whether the device-only setup shows "Restore from a backup", the way to
/// a backup the quiet look cannot see (Google Drive; on Android, every
/// backup). With the `cloud_backup` flag off it is kept where the old rule
/// offered a restore without a search: Android, whose Drive cannot be
/// searched without asking, so turning the flag off never strands a backup.
/// An iPhone with the flag off has had iCloud looked at already.
bool deviceOnlyRestoreLinkShown(AppBackupPrefs prefs) =>
    prefs.featureOn || PatientAppPrefs.defaultBackupTarget() == BackupTarget.drive;

/// The cloud the setup's link opens the restore on: Google Drive, which the
/// quiet look never sees. Null (iPhone, iCloud could not be looked at): the
/// restore asks where to look, so iCloud stays reachable.
BackupTarget? deviceOnlyLinkTarget(DeviceOnlyDetection? detection) =>
    defaultTargetPlatform == TargetPlatform.iOS && detection is DetectionUnavailable ? null : BackupTarget.drive;

// ── The card above the form ────────────────────────────────────────────────

/// `BkDeviceFoundCard`: the newest backup found in iCloud, above the
/// device-only form (`deviceOnly.found`), with "Restore my journal"
/// (`deviceOnly.found.restore`). Whose it is shows only once it is unlocked.
class DeviceOnlyFoundCard extends StatelessWidget {
  const DeviceOnlyFoundCard({required this.s, required this.newest, required this.onRestore, super.key});

  final PatientAppState s;
  final BackupCandidate newest;
  final VoidCallback? onRestore;

  @override
  Widget build(BuildContext context) {
    final r = s.strings.restore;
    final h = newest.header;
    final size = formatBackupBytes(h.sizeBytes, m: accountMessagesOf(s.lang.value));
    final from = r.detect_card_from(
      h.deviceModel.isEmpty ? backupCloudName(s, BackupTarget.icloud) : isolateBackupToken(h.deviceModel),
      backupWhen(s, h.createdAt),
    );
    final line = [r.search_in(backupCloudName(s, BackupTarget.icloud)), from, if (size.isNotEmpty) size].join(' · ');
    return Semantics(
      identifier: 'deviceOnly.found',
      container: true,
      liveRegion: true,
      child: Container(
        margin: const EdgeInsetsDirectional.only(bottom: 18),
        padding: const EdgeInsetsDirectional.all(14),
        decoration: BoxDecoration(
          color: AppColors.surface,
          borderRadius: BorderRadius.circular(AppRadii.lg),
          border: Border.all(color: s.accent.bg),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: 12,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              spacing: 12,
              children: [
                const BackupCloudIcon(target: BackupTarget.icloud, size: 40),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    spacing: 2,
                    children: [
                      Text(
                        r.detect_card_title,
                        style: Typo.body(ar: s.rtl).copyWith(fontWeight: FontWeight.w700, color: AppColors.textPrimary),
                      ),
                      Text(line, style: Typo.bodySm(ar: s.rtl).copyWith(color: AppColors.textSecondary)),
                    ],
                  ),
                ),
              ],
            ),
            Semantics(
              identifier: 'deviceOnly.found.restore',
              container: true,
              child: PButton(
                r.detect_card_restore,
                icon: LucideIcons.cloudDownload,
                block: true,
                accent: s.accent,
                ar: s.rtl,
                onTap: onRestore,
              ),
            ),
            Text(r.detect_card_note, style: Typo.meta(ar: s.rtl)),
          ],
        ),
      ),
    );
  }
}
