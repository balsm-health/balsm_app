import '../flags/feature_flags.dart';

/// Sync of the chosen kinds of data to the patient's own iCloud or Google
/// Drive. Off by default. Not Balsm Cloud: the `sync` and `sync_*` flags are
/// about that, and stay unused.
const kOwnCloudSyncFlag = FeatureFlag(
  'own_cloud_sync',
  fallback: false,
  label: 'Own-cloud sync',
  description: "Sync to the patient's own iCloud or Google Drive. Needs Cloud backup.",
);

/// Whether own-cloud sync may run: its flag is on and cloud backup is allowed
/// here ([cloudBackupAllowed], which is false on the web).
bool ownCloudSyncAllowed(FeatureFlags flags, {required bool cloudBackupAllowed}) =>
    cloudBackupAllowed && flags.isOn(kOwnCloudSyncFlag);
