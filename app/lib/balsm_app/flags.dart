import 'package:core/core.dart';
import 'package:core/own_sync.dart' show kOwnCloudSyncFlag, ownCloudSyncAllowed;
import 'package:flutter/foundation.dart' show kIsWeb;

import 'storage_target.dart';

/// Every feature flag this app reads.
///
/// To put a new feature behind a flag: add a `const` here, add it to [all], and
/// ask `flags.isOn(AppFlags.yours)`. Create a flag with the same key in
/// whichever tool serves flags to switch it remotely; until then it sits at its
/// fallback. See `docs/feature-flags.md`.
abstract final class AppFlags {
  /// Master switch for sending patient data to Balsm Cloud. Off stops every
  /// type at once, whatever its own flag says.
  static const sync = FeatureFlag(
    'sync',
    fallback: false,
    label: 'Cloud sync',
    description: 'Master switch. Off stops every type below.',
  );

  static const _syncRecords = FeatureFlag('sync_records', fallback: false, label: 'Sync: records');

  /// One switch per kind of data, so sync can be opened — and closed again —
  /// a type at a time. A type syncs only with [sync] on as well, and only if
  /// the app has a sync engine for it ([DataCategorySync.hasSyncEngine]).
  static const _syncTypes = <DataCategory, FeatureFlag>{
    // Lab tests, scans and reports share the key that has always meant
    // medical records.
    DataCategory.labs: _syncRecords,
    DataCategory.scans: _syncRecords,
    DataCategory.reports: _syncRecords,
    DataCategory.rx: FeatureFlag('sync_rx', fallback: false, label: 'Sync: prescriptions'),
    DataCategory.meds: FeatureFlag('sync_meds', fallback: false, label: 'Sync: medications'),
    DataCategory.checkins: FeatureFlag('sync_checkins', fallback: false, label: 'Sync: check-ins'),
    DataCategory.vitals: FeatureFlag('sync_vitals', fallback: false, label: 'Sync: vitals'),
    DataCategory.medical: FeatureFlag('sync_medical', fallback: false, label: 'Sync: medical profile'),
    DataCategory.care: FeatureFlag('sync_care', fallback: false, label: 'Sync: care team'),
    DataCategory.appts: FeatureFlag('sync_appts', fallback: false, label: 'Sync: appointments'),
  };

  static FeatureFlag syncFor(DataCategory category) => _syncTypes[category]!;

  /// The "Beta" ribbon across the corner of every screen. On until the app is
  /// declared stable, then switched off remotely — no release needed.
  static const betaBanner = FeatureFlag(
    'beta_banner',
    fallback: true,
    label: 'Beta ribbon',
    description: 'Corner ribbon marking this release as a beta.',
  );

  /// Mother & Child (P003b): family member profiles on this device, the
  /// people picker that re-points the whole app to one of them, and their
  /// emergency cards. Off keeps today's single-profile app, including the
  /// session-only account switcher.
  static const motherChild = FeatureFlag(
    'mother_child',
    fallback: false,
    label: 'Mother & Child',
    description:
        'Family profiles, the people picker, per-member emergency cards, child vaccinations and growth, and pregnancy tracking.',
  );

  /// Dev builds only: "Delete now (dev)" on the deletion confirm screen erases
  /// the account at once (the server must also allow it). Never shown in
  /// staging or prod builds, whatever this flag says.
  static const accountDeleteNow = FeatureFlag(
    'account_delete_now',
    fallback: false,
    label: 'Delete account now (dev)',
  );

  /// Family links (P003b, Identity & Access): add someone with their own
  /// Balsm account by scanning their profile QR, approve or decline incoming
  /// requests, and share a sealed emergency card per link. Off by default — it
  /// sends data to the server. Only takes effect with [motherChild] on too:
  /// its screens are the Mother & Child ones ([familyLinkOn]).
  static const familyLink = FeatureFlag(
    'family_link',
    fallback: false,
    label: 'Family links',
    description:
        'Link Balsm accounts by profile QR; approve requests; share a sealed emergency card. Needs Mother & Child.',
  );

  /// Maintenance mode: the app reads Balsm's maintenance flag (an anonymous,
  /// PHI-free GET) and, while a super admin has set it, shows the read-only
  /// strip or the full-screen page and pauses writes. On by default — it only
  /// reads. Switch off if the check itself misbehaves.
  static const maintenance = FeatureFlag(
    'maintenance',
    fallback: true,
    label: 'Maintenance mode',
    description: 'Honour the server maintenance flag: read-only strip, paused actions, full-screen block.',
  );

  /// Rollout brake for Sign in with Apple (iOS only) on Welcome, the email
  /// screen and Account details. The server's switch (`GET /auth/providers`)
  /// decides whether it shows; this flag explicitly off hides it on the next
  /// flag refresh, with no release. Unreadable (analytics opted out, flags not
  /// loaded) does not hide it. Against a server older than that route the flag
  /// alone decides and must be on. See `offeredSocialProviders`.
  static const signInApple = FeatureFlag(
    'sign_in_apple',
    fallback: false,
    label: 'Sign in with Apple',
    description: 'Off hides Sign in with Apple (iOS) even when the server offers it.',
  );

  /// Rollout brake for Sign in with Google (Android, iOS), as
  /// [signInApple]. Also needs the Google client ids in the build's env, and on
  /// iOS shows only alongside Apple (App Review 4.8).
  static const signInGoogle = FeatureFlag(
    'sign_in_google',
    fallback: false,
    label: 'Sign in with Google',
    description: 'Off hides Sign in with Google even when the server offers it. Needs the Google client ids.',
  );

  /// End-to-end encrypted backup of the whole phone to the user's own iCloud
  /// or Google Drive. Off stops new backups and hides the backup UI; an
  /// existing cloud backup is never deleted and stays restorable.
  static const cloudBackup = FeatureFlag(
    'cloud_backup',
    fallback: false,
    label: 'Cloud backup',
  );

  /// Sync of the chosen kinds of data between the patient's own phones,
  /// through their own Google Drive or iCloud. Off by default; takes
  /// effect only with [cloudBackup] on too ([ownSyncOn]). Off stops all sync
  /// and hides it; what is in the patient's cloud stays, and can be deleted.
  static const FeatureFlag ownCloudSync = kOwnCloudSyncFlag;

  /// iCloud's silent message that another phone sent something. Needs the Push
  /// Notifications capability, which the app does not have: without it, turning
  /// this on does nothing. Takes effect only with [ownCloudSync] on too.
  static const ownCloudSyncPush = FeatureFlag(
    'own_cloud_sync_push',
    fallback: false,
    label: 'Own-cloud sync: iCloud push',
    description: 'Silent push from iCloud when another phone synced. Needs the push capability.',
  );

  static final all = <FeatureFlag>[
    sync,
    // A set: labs, scans and reports share one flag.
    ...{..._syncTypes.values},
    betaBanner,
    motherChild,
    familyLink,
    accountDeleteNow,
    maintenance,
    signInApple,
    signInGoogle,
    cloudBackup,
    ownCloudSync,
    ownCloudSyncPush,
  ];
}

/// Whether cloud backup is allowed here and now: the flag is on and the
/// platform has a file system (not web). The one source for the backup UI,
/// target availability and the backup settings the service reads.
bool cloudBackupAllowed(FeatureFlags flags) => !kIsWeb && flags.isOn(AppFlags.cloudBackup);

/// Whether the patient's own-cloud sync is offered here and now.
bool ownSyncOn(FeatureFlags flags) => ownCloudSyncAllowed(flags, cloudBackupAllowed: cloudBackupAllowed(flags));

extension DataCategorySync on DataCategory {
  /// Whether this type may be sent to Balsm Cloud at all. None is: Balsm Cloud
  /// is not open yet, and every type, the care team included, is kept on the
  /// device and in the patient's own iCloud or Google Drive backup. A flag
  /// turned on changes nothing, and must never make a screen claim a copy
  /// there. The care team's engine (`CareTeamSyncService`) stays, unused, for
  /// when it opens.
  bool get hasSyncEngine => false;
}

/// Whether [category] is being sent to Balsm Cloud in this build, on this
/// device, right now: there is an engine for it, and both the master flag and
/// the type's own flag are on.
bool cloudSyncOn(DataCategory category, FeatureFlags flags) =>
    category.hasSyncEngine && flags.isOn(AppFlags.sync) && flags.isOn(AppFlags.syncFor(category));

/// Whether family links are offered in this build, on this device, right now:
/// both its own flag and Mother & Child, whose screens carry it, are on.
bool familyLinkOn(FeatureFlags flags) => flags.isOn(AppFlags.motherChild) && flags.isOn(AppFlags.familyLink);
