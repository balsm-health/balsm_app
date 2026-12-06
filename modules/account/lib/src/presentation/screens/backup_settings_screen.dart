import 'dart:async';

import 'package:core/core.dart';
import 'package:flutter/foundation.dart' show TargetPlatform, defaultTargetPlatform;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../backup_actions.dart';
import '../backup_format.dart';
import '../backup_storage_slot.dart';
import '../i18n/i18n.dart';
import '../widgets/backup_status_card.dart';
import '../widgets/backup_ui.dart';

/// "Storage & sync" (`backup.jsx` BkSettings): the cloud backup's status and
/// Back up now, where it is saved (and moving it, on iPhone), when it runs,
/// its password, the app's storage section ([backupStorageSectionProvider]),
/// restoring, and stopping or deleting it.
///
/// "Restore from a backup" (or "Finish restore", for a restore cut short)
/// opens the app's restore flow, which asks before replacing this phone's
/// data. Status copy is localized per state; the status message (an error
/// class) is never shown. With the feature flag off, backup cannot be turned
/// on and the screen only offers to restore a backup kept in the cloud.
class BackupSettingsScreen extends ConsumerStatefulWidget {
  const BackupSettingsScreen({super.key});

  @override
  ConsumerState<BackupSettingsScreen> createState() => _BackupSettingsScreenState();
}

/// A restore cut short on this phone; false when unknown.
final FutureProvider<bool> _incompleteRestore = FutureProvider.autoDispose<bool>((ref) async {
  try {
    return await ref.watch(restoreEngineProvider).incompleteRestore() != null;
  } on Object {
    return false;
  }
});

/// The backup's size in the cloud, and Google Drive's space when Drive is
/// full; both only refine the status card's copy. Refreshed when the target
/// or the last run changes. Never fails: unknown is null.
final FutureProvider<({int? bytes, CloudQuota? quota})> _backupSpace =
    FutureProvider.autoDispose<({int? bytes, CloudQuota? quota})>((ref) async {
  final (active, target) = ref.watch(backupPrefsProvider.select((p) => (p.active, p.target)));
  final (state, _) = ref.watch(syncStatusProvider.select((s) => (s.state, s.lastSyncedAt)));
  if (!active) return (bytes: null, quota: null);
  final service = ref.watch(backupServiceProvider);
  Future<T?> quiet<T>(Future<T?> Function() read) async {
    try {
      return await read();
    } on Object {
      return null;
    }
  }

  final bytes = await quiet(service.lastBackupBytes);
  final quota = state == SyncState.quotaFull && target == BackupTarget.drive ? await quiet(service.quota) : null;
  return (bytes: bytes, quota: quota);
});

class _BackupSettingsScreenState extends ConsumerState<BackupSettingsScreen> {
  /// The app's storage section, which "See what's using space" scrolls to.
  final GlobalKey _storageKey = GlobalKey();

  void _showStorage() {
    final target = _storageKey.currentContext;
    if (target != null) Scrollable.ensureVisible(target, duration: Motion.slow, curve: Motion.easeOut);
  }

  @override
  Widget build(BuildContext context) {
    final prefs = ref.watch(backupPrefsProvider);
    final m = ref.watch(accountStringsProvider);
    final storage = ref.watch(backupStorageSectionProvider);
    final finish = ref.watch(_incompleteRestore).value ?? false;

    return Scaffold(
      backgroundColor: AppColors.cream50,
      body: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            BalsmAppBar(title: m.backupTitle),
            Expanded(
              child: ListView(
                padding: const EdgeInsetsDirectional.fromSTEB(20, 0, 20, 32),
                children: [
                  if (!prefs.featureOn)
                    _Unavailable(m: m, prefs: prefs)
                  else ...[
                    _CloudBackupSection(m: m, prefs: prefs, canShowSpace: storage != null, onShowSpace: _showStorage),
                    if (prefs.enabled) _BackupOptions(m: m, prefs: prefs),
                    if (storage != null) KeyedSubtree(key: _storageKey, child: Builder(builder: storage)),
                  ],
                  // Off with a kept backup, its own "Restore" row already
                  // offers this.
                  if (finish || (prefs.featureOn && !(!prefs.enabled && prefs.hasKeptBackup)))
                    _RestoreSection(m: m, finish: finish),
                  if (prefs.featureOn && prefs.enabled) _StopSection(m: m, prefs: prefs),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Flag off: nothing can be turned on, but a backup kept in the cloud can
/// still be restored. On Android a backup in Google Drive cannot be seen
/// without asking the user to sign in, so "Restore from Google Drive" is
/// always offered (the flow asks for the account): turning the flag off
/// never strands a backup.
class _Unavailable extends StatelessWidget {
  const _Unavailable({required this.m, required this.prefs});

  final Messages m;
  final BackupPrefs prefs;

  @override
  Widget build(BuildContext context) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          BackupSectionHeader(icon: Icons.cloud_upload_outlined, title: m.secCloudBackup),
          BackupNote(body: m.backupUnavailable),
          if (prefs.hasKeptBackup) ...[
            const SizedBox(height: 10),
            BackupRowCard(
              rows: [
                BackupRowData(
                  id: 'backup.keptRestore',
                  icon: Icons.cloud_download_outlined,
                  label: m.backupKept(backupTargetName(m, prefs.target)),
                  trailing: Text(m.backupRestore),
                  onTap: () => openBackupRestore(context),
                ),
              ],
            ),
          ] else if (defaultTargetPlatform == TargetPlatform.android) ...[
            const SizedBox(height: 10),
            BackupRowCard(
              rows: [
                BackupRowData(
                  id: 'restore.fromDrive',
                  icon: Icons.cloud_download_outlined,
                  label: m.restoreFromDrive,
                  onTap: () => openBackupRestore(context),
                ),
              ],
            ),
          ],
        ],
      );
}

/// "Cloud backup": the status card, Back up now, and what protects the copy.
class _CloudBackupSection extends ConsumerWidget {
  const _CloudBackupSection({
    required this.m,
    required this.prefs,
    required this.canShowSpace,
    required this.onShowSpace,
  });

  final Messages m;
  final BackupPrefs prefs;
  final bool canShowSpace;
  final VoidCallback onShowSpace;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final on = prefs.enabled;
    final iosIcloud = defaultTargetPlatform == TargetPlatform.iOS && prefs.target == BackupTarget.icloud;
    final status = ref.watch(syncStatusProvider);
    final progress = ref.watch(backupProgressProvider);
    final space = ref.watch(_backupSpace).value;
    final actions = BackupActions(context, ref, m);
    final view = backupStatusView(
      m,
      enabled: on,
      status: status,
      target: prefs.target,
      progress: progress,
      backupBytes: space?.bytes,
      quota: space?.quota,
      canShowSpace: canShowSpace,
    );
    final running = view.kind == 'running';
    final showBanner = on && iosIcloud && !prefs.passwordSet && !prefs.passwordBannerDismissed;

    void act(BackupStatusAction a) => unawaited(
          switch (a) {
            BackupStatusAction.turnOn => actions.turnOn(prefs.target),
            BackupStatusAction.backUpNow => actions.backUpNow(),
            BackupStatusAction.connectDrive => actions.connectDrive(),
            BackupStatusAction.addPassword => actions.setPassword(remove: false),
            BackupStatusAction.backUpSeparately => actions.backUpSeparately(),
            BackupStatusAction.seeSpace => Future.sync(onShowSpace),
            BackupStatusAction.restore => Future.sync(() => openBackupRestore(context)),
          },
        );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        BackupSectionHeader(icon: Icons.cloud_upload_outlined, title: m.secCloudBackup),
        // "Not now" on the one-time prompt: a quiet reminder while backup is off.
        if (!on && prefs.consentDeclined) ...[BackupNote(body: m.consentDeclinedNote), const SizedBox(height: 10)],
        if (showBanner) ...[
          _PasswordBanner(
            m: m,
            onAdd: () => actions.setPassword(remove: false),
            onDismiss: prefs.dismissPasswordBanner,
          ),
          const SizedBox(height: 10),
        ],
        BackupStatusCard(view: view, onAction: act),
        if (view.kind == 'ok' || running) ...[
          const SizedBox(height: 10),
          Semantics(
            identifier: 'backup.backUpNow',
            container: true,
            child: PButton(
              running ? m.backingUp : m.backupNow,
              block: true,
              variant: BtnVariant.secondary,
              icon: Icons.sync,
              loading: running,
              onTap: actions.backUpNow,
            ),
          ),
        ],
        if (on) ...[
          const SizedBox(height: 10),
          BackupNote(
            icon: Icons.lock_outline,
            tone: BackupTone.ok,
            title: m.privacyTitle,
            body: iosIcloud && !prefs.passwordSet ? m.privacyKeychain : m.privacyPassword,
          ),
        ],
        if (!on && prefs.hasKeptBackup) ...[
          const SizedBox(height: 10),
          BackupRowCard(
            rows: [
              BackupRowData(
                id: 'backup.keptRestore',
                icon: Icons.cloud_download_outlined,
                label: m.backupKept(backupTargetName(m, prefs.target)),
                trailing: Text(m.backupRestore),
                onTap: () => openBackupRestore(context),
              ),
            ],
          ),
        ],
      ],
    );
  }
}

/// While backup is on: where it's saved, when it runs, and its password.
class _BackupOptions extends ConsumerWidget {
  const _BackupOptions({required this.m, required this.prefs});

  final Messages m;
  final BackupPrefs prefs;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final android = defaultTargetPlatform == TargetPlatform.android;
    final ios = defaultTargetPlatform == TargetPlatform.iOS;
    final target = prefs.target;
    final where = backupTargetName(m, target);
    final required = ref.watch(backupServiceProvider).passwordRequiredFor(target);
    final actions = BackupActions(context, ref, m);
    // One place at a time: iPhone can move between iCloud and Drive; Android
    // only has Drive.
    final other = ios ? (target == BackupTarget.icloud ? BackupTarget.drive : BackupTarget.icloud) : null;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        BackupSectionHeader(icon: Icons.cloud_outlined, title: m.secWhere),
        BackupRowCard(
          header: Padding(
            padding: const EdgeInsetsDirectional.fromSTEB(16, 14, 16, 14),
            child: Row(
              children: [
                BackupCloudIcon(target: target, size: 38),
                const SizedBox(width: 14),
                Expanded(
                  child: Text(
                    where,
                    style: const TextStyle(
                      fontSize: FontSizes.body,
                      fontWeight: FontWeight.w600,
                      color: AppColors.textPrimary,
                    ),
                  ),
                ),
              ],
            ),
          ),
          rows: [
            if (other != null)
              BackupRowData(
                id: 'backup.move',
                icon: Icons.swap_horiz,
                label: m.moveTo(backupTargetName(m, other)),
                sublabel: m.oneAtATime,
                onTap: () => unawaited(actions.switchTarget(other)),
              ),
          ],
        ),
        BackupSectionHeader(icon: Icons.event_repeat_outlined, title: m.secWhen),
        BackupRowCard(
          rows: [
            BackupRowData(
              id: 'backup.cellular',
              icon: Icons.network_cell,
              label: m.cellularTitle,
              sublabel: m.cellularSub(kWifiToken),
              trailing: Switch(value: prefs.cellular, onChanged: prefs.setCellular),
            ),
          ],
        ),
        BackupSectionHeader(icon: Icons.key_outlined, title: m.secPassword),
        BackupRowCard(
          rows: [
            if (prefs.passwordSet) ...[
              BackupRowData(
                id: 'backup.changePassword',
                icon: Icons.key_outlined,
                label: m.passwordChange,
                sublabel: m.passwordChangeSub,
                onTap: () => unawaited(actions.setPassword(remove: false)),
              ),
              // Only where the key also lives in the synced keychain: on
              // Android and with Drive the password is what protects the backup.
              if (!required)
                BackupRowData(
                  id: 'backup.removePassword',
                  icon: Icons.lock_open_outlined,
                  label: m.passwordRemove,
                  sublabel: m.passwordRemoveSub,
                  onTap: () => unawaited(actions.setPassword(remove: true)),
                ),
            ] else
              BackupRowData(
                id: 'backup.addPassword',
                icon: Icons.lock_outline,
                label: m.passwordAdd,
                sublabel: required ? m.passwordAddRequiredSub(where) : m.passwordAddSub,
                onTap: () => unawaited(actions.setPassword(remove: false)),
              ),
          ],
        ),
        if (required)
          Padding(
            padding: const EdgeInsetsDirectional.fromSTEB(4, 8, 4, 0),
            child: Text(
              android ? m.pwRequiredAndroid : m.pwRequiredDrive,
              style: const TextStyle(fontSize: FontSizes.meta, height: 1.5, color: AppColors.textTertiary),
            ),
          ),
      ],
    );
  }
}

/// "Restore": "Finish restore" for a restore cut short, else "Restore from a
/// backup". The flow itself asks before replacing data.
class _RestoreSection extends StatelessWidget {
  const _RestoreSection({required this.m, required this.finish});

  final Messages m;
  final bool finish;

  @override
  Widget build(BuildContext context) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          BackupSectionHeader(icon: Icons.settings_backup_restore, title: m.secRestore),
          BackupRowCard(
            rows: [
              BackupRowData(
                id: finish ? 'restore.finish' : 'restore.open',
                icon: Icons.cloud_download_outlined,
                label: finish ? m.finishRestore : m.restoreTitle,
                sublabel: finish ? m.finishRestoreSub : m.restoreSub,
                onTap: () => openBackupRestore(context),
              ),
            ],
          ),
        ],
      );
}

/// "Stop or delete", while backup is on.
class _StopSection extends ConsumerWidget {
  const _StopSection({required this.m, required this.prefs});

  final Messages m;
  final BackupPrefs prefs;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final actions = BackupActions(context, ref, m);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        BackupSectionHeader(icon: Icons.warning_amber_rounded, title: m.secStop),
        BackupRowCard(
          rows: [
            BackupRowData(
              id: 'backup.stop',
              icon: Icons.pause_circle_outline,
              label: m.stopConfirm,
              sublabel: m.stopRowSub,
              onTap: () => unawaited(actions.turnOff()),
            ),
            BackupRowData(
              id: 'backup.delete',
              icon: Icons.delete_outline,
              label: m.deleteBackup,
              sublabel: m.deleteRowSub(backupTargetName(m, prefs.target)),
              danger: true,
              onTap: () => unawaited(actions.deleteBackup()),
            ),
          ],
        ),
      ],
    );
  }
}

/// "Add a password so you can restore even if…": iPhone + iCloud keep the key
/// in the iCloud Keychain, which the user can lose access to.
class _PasswordBanner extends StatelessWidget {
  const _PasswordBanner({required this.m, required this.onAdd, required this.onDismiss});

  final Messages m;
  final VoidCallback onAdd;
  final VoidCallback onDismiss;

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsetsDirectional.fromSTEB(16, 14, 16, 8),
        decoration: BoxDecoration(
          color: AppColors.surface,
          borderRadius: BorderRadius.circular(AppRadii.lg),
          border: Border.all(color: AppColors.border),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              m.bannerPassword,
              style: const TextStyle(fontSize: FontSizes.bodySm, height: 1.5, color: AppColors.textPrimary),
            ),
            Row(
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                Semantics(
                  identifier: 'backup.bannerDismiss',
                  container: true,
                  child: TextButton(onPressed: onDismiss, child: Text(m.bannerDismiss)),
                ),
                Semantics(
                  identifier: 'backup.bannerAdd',
                  container: true,
                  child: TextButton(onPressed: onAdd, child: Text(m.bannerAdd)),
                ),
              ],
            ),
          ],
        ),
      );
}
