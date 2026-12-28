import 'package:core/core.dart' show BackupTarget, BackupVersion;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

/// Extension point of the "Storage & sync" screen (`BackupSettingsScreen`):
/// the storage section the design puts between "Your clouds" and "Restore"
/// ("What's backed up", then `backup.jsx` BkStorageOverview
/// part="phone": space on this phone by category). Those widgets live in the
/// app, which this module cannot import, so the app supplies them here.
///
/// Null (the default) draws nothing. The app overrides it in its root
/// `ProviderScope`:
///
/// ```dart
/// backupStorageSectionProvider.overrideWithValue((context) => const MyStorageSection()),
/// ```
///
/// The builder's widget is placed in the screen's scrolling list as is (full
/// width inside the 20 px page gutter); it brings its own section headers.
/// The status card's "See what's using space" (phone almost full) scrolls to
/// it, and is only offered when a builder is set.
final backupStorageSectionProvider = Provider<WidgetBuilder?>((ref) => null);

/// One kind of data that syncs to a cloud, for a cloud's "What's backed up here" list:
/// `id` is the category's stable key (`backup.syncing.<id>`), `label` is in
/// the app's language.
typedef BackupSyncedCategory = ({String id, IconData icon, String label});

/// The parts of a cloud's own screen (`backup.jsx` BkSettings `view=<cloud>`)
/// that only the app can draw, and the app's way to start a backup. Each is
/// optional: what is missing is left out.
class BackupCloudSlots {
  const BackupCloudSlots({
    this.space,
    this.profilesData,
    this.syncing,
    this.startBackup,
    this.balsmCloudSync,
    this.restoreVersion,
    this.offersSync,
    this.syncLine,
    this.syncTrouble,
    this.connectSync,
    this.disconnectSync,
    this.syncedKindLine,
  });

  /// Backup history's "Restore the copy from `<date>`?" Continue (`BkHistory`
  /// → `BkRestoreOnto`): the app's restore flow for this phone's own backup
  /// at [BackupVersion.generation], which asks Add what's missing or Replace
  /// before anything changes. Without it the history is listed but no copy
  /// can be picked.
  final Future<void> Function(BuildContext context, WidgetRef ref, BackupVersion version)? restoreVersion;

  /// "In `<cloud>`" for the cloud that holds the backup (`BkStorageOverview
  /// part="cloud"`): the backup's size and, for Google Drive, its real quota.
  /// It brings its own section header.
  final Widget Function(BuildContext context, BackupTarget target)? space;

  /// "Profiles and data": what the backup holds, on every cloud's screen,
  /// whether or not that cloud holds the backup. `target` is the screen's
  /// cloud, null for Balsm Cloud, so the row can name the cloud the backup is
  /// really in. It brings its own section header.
  final Widget Function(BuildContext context, BackupTarget? target)? profilesData;

  /// The kinds of data that really sync to `target` now (`BkCloudSync`):
  /// none while backups are paused. `ref` lets it watch the backup's status,
  /// so the list follows a pause or resume.
  final List<BackupSyncedCategory> Function(BuildContext context, WidgetRef ref, BackupTarget target)? syncing;

  /// Why nothing gets to `target` although it syncs there; null when it does.
  final String? Function(BuildContext context, WidgetRef ref, BackupTarget target)? syncTrouble;

  /// Connect on the screen of a cloud that nothing is kept in: sets up sync.
  final Future<void> Function(BuildContext context, BackupTarget target)? connectSync;

  /// Disconnect on the screen of a cloud that syncs. Returns whether sync
  /// ended there. `isAgreed`: the backup's own question already said so.
  final Future<bool> Function(BuildContext context, WidgetRef ref, BackupTarget target, {required bool isAgreed})?
      disconnectSync;

  /// "Back up to `<cloud>`" while backup is off: the app's one-time ask with
  /// `target` already picked (`BkFlow` pick0). Without it the module's own
  /// `BackupActions.turnOn` runs.
  final Future<void> Function(BuildContext context, WidgetRef ref, BackupTarget target)? startBackup;

  /// Whether anything can sync to Balsm Cloud on this account now (the care
  /// team's mirror), for its row's "Backup coming soon · sync available".
  /// Without it the row says only that backup is coming soon.
  final bool Function(BuildContext context)? balsmCloudSync;

  /// Whether `target` can be synced with too. Then a bare "Connect" would not
  /// say which of the two it starts, so its page has only the rows that do.
  final bool Function(WidgetRef ref, BackupTarget target)? offersSync;

  /// What syncs with `target` ("Connected · 2 categories"), for its row and
  /// its page; `hasBackup`: beside the backup's own line. Null when the phone
  /// does not sync there.
  final String? Function(BuildContext context, WidgetRef ref, BackupTarget target, {required bool hasBackup})? syncLine;

  /// How the kind of data `id` syncs to `target`; null when it does not.
  final String? Function(BuildContext context, WidgetRef ref, BackupTarget target, String id)? syncedKindLine;
}

/// The app fills this in its root `ProviderScope`; the default draws none of
/// the app's parts.
final backupCloudSlotsProvider = Provider<BackupCloudSlots>((ref) => const BackupCloudSlots());
