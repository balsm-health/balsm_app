import 'dart:async';

import 'package:core/core.dart';
import 'package:flutter/foundation.dart' show TargetPlatform, defaultTargetPlatform;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../backup_actions.dart';
import '../backup_cloud.dart';
import '../backup_format.dart';
import '../backup_storage_slot.dart';
import '../i18n/i18n.dart';
import '../widgets/backup_key_widgets.dart';
import '../widgets/backup_status_card.dart';
import '../widgets/backup_status_section.dart';
import '../widgets/backup_ui.dart';
import 'backup_cloud_screen.dart';

/// "Storage & sync" (`backup.jsx` BkSettings, frame 2.1 "Clouds are rows you
/// open"): the cloud backup's status and Back up now, "Your backup needs a
/// lock" while the phone's key does not sync on an iPhone ([BackupKeyCard]),
/// "Your clouds" (one row
/// per cloud, each opening its own [BackupCloudScreen]), the app's storage
/// section ([backupStorageSectionProvider]: what is backed up and the space
/// on this phone) and restoring.
///
/// Where the backup is saved, moving it, when it runs, its password, its
/// space in the cloud and stopping or deleting it are on the cloud's own
/// screen.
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
            // `.round-btn` back (frame 2.1); the hub is always pushed over Profile.
            BalsmAppBar.withBack(title: m.backupTitle, onBack: () => Navigator.maybePop(context)),
            Expanded(
              child: ListView(
                padding: const EdgeInsetsDirectional.fromSTEB(20, 0, 20, 32),
                children: [
                  if (!prefs.featureOn)
                    _Unavailable(m: m, prefs: prefs)
                  else ...[
                    BackupStatusSection(
                      m: m,
                      prefs: prefs,
                      title: m.secCloudBackup,
                      hub: true,
                      onShowSpace: storage == null ? null : _showStorage,
                    ),
                    BackupKeyCard(m: m, prefs: prefs),
                    _CloudList(m: m, prefs: prefs),
                    if (storage != null) KeyedSubtree(key: _storageKey, child: Builder(builder: storage)),
                  ],
                  // Off with a kept backup, its own "Restore" row already
                  // offers this.
                  if (finish || (prefs.featureOn && !(!prefs.enabled && prefs.hasKeptBackup)))
                    _RestoreSection(m: m, finish: finish),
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
          BackupSectionHeader(icon: LucideIcons.cloudUpload, title: m.secCloudBackup),
          BackupNote(body: m.backupUnavailable),
          if (prefs.hasKeptBackup) ...[
            const SizedBox(height: 10),
            BackupRowCard(
              rows: [
                BackupRowData(
                  id: 'backup.keptRestore',
                  icon: LucideIcons.cloudDownload,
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
                  icon: LucideIcons.cloudDownload,
                  label: m.restoreFromDrive,
                  onTap: () => openBackupRestore(context),
                ),
              ],
            ),
          ],
        ],
      );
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
          BackupSectionHeader(icon: LucideIcons.rotateCcw, title: m.secRestore),
          BackupRowCard(
            rows: [
              BackupRowData(
                id: finish ? 'restore.finish' : 'restore.open',
                icon: LucideIcons.cloudDownload,
                label: finish ? m.finishRestore : m.restoreTitle,
                sublabel: finish ? m.finishRestoreSub : m.restoreSub,
                // The whole card is the button; the design draws no chevron.
                chevron: false,
                onTap: () => openBackupRestore(context),
              ),
            ],
          ),
        ],
      );
}

/// "Your clouds" (`BkCloudList`) and its hint: one row per cloud this phone
/// can use, with a "Backup" badge on the one that holds the backup, what is
/// there (the backup, how many kinds of data sync to it) or whether it is
/// connected, and a chevron into its own screen.
class _CloudList extends ConsumerWidget {
  const _CloudList({required this.m, required this.prefs});

  final Messages m;
  final BackupPrefs prefs;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final status = ref.watch(syncStatusProvider);
    final progress = ref.watch(backupProgressProvider);
    final space = ref.watch(backupSpaceProvider).value;
    final slots = ref.watch(backupCloudSlotsProvider);
    final balsmSync = slots.balsmCloudSync;
    final mainView = backupStatusView(
      m,
      enabled: prefs.enabled,
      status: status,
      target: prefs.target,
      progress: progress,
      backupBytes: space?.bytes,
      quota: space?.quota,
    );
    final secondStatus = ref.watch(secondBackupStatusProvider);
    final secondView = backupStatusView(m, enabled: true, status: secondStatus, target: prefs.second ?? prefs.target);
    final clouds = BackupCloud.forThisPhone();

    ({String text, bool alert}) line(BackupCloud c) {
      final target = c.target;
      final isSecond = target != null && prefs.second == target;
      final holds = target != null && prefs.targets.contains(target);
      final view = isSecond ? secondView : mainView;
      final at = (isSecond ? secondStatus : status).lastSyncedAt;
      // "Syncs 3 categories", as beside a backup; without any, that it is linked.
      final synced = target == null
          ? null
          : slots.syncLine?.call(context, ref, target, hasBackup: true) ??
              slots.syncLine?.call(context, ref, target, hasBackup: holds);
      final parts = [
        if (holds && view.kind == 'ok')
          [
            m.cloudRowBackup,
            if (!isSecond) formatBackupBytes(space?.bytes, m: m),
            if (at != null) formatBackupDate(m, at),
          ].where((p) => p.isNotEmpty).join(' · ')
        else if (holds)
          view.title,
        if (synced != null) synced,
      ];
      final fallback = switch (c) {
        _ when holds => m.cloudConnected,
        BackupCloud.balsmCloud => (balsmSync?.call(context) ?? false) ? m.cloudBalsmSoonSync : m.cloudBalsmSoon,
        _ => m.cloudNotConnected,
      };
      return (
        text: parts.isEmpty ? fallback : parts.join(' · '),
        alert: holds && view.kind != 'ok' && view.kind != 'running',
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        BackupSectionHeader(icon: LucideIcons.cloud, title: m.secClouds),
        Container(
          decoration: BoxDecoration(
            color: AppColors.surface,
            borderRadius: BorderRadius.circular(AppRadii.lg),
            border: Border.all(color: AppColors.border),
          ),
          clipBehavior: Clip.antiAlias,
          child: Column(
            children: clouds.indexed.map((e) {
              final c = e.$2;
              final l = line(c);
              final holds = c.target != null && prefs.targets.contains(c.target);
              return _CloudRow(
                m: m,
                cloud: c,
                holds: holds,
                subtitle: l.text,
                alert: l.alert,
                first: e.$1 == 0,
                onTap: () => unawaited(openBackupCloud(context, c)),
              );
            }).toList(),
          ),
        ),
        Padding(
          padding: const EdgeInsetsDirectional.fromSTEB(4, 8, 4, 0),
          child: Text(
            m.cloudsHint,
            style: const TextStyle(fontSize: FontSizes.meta, height: 1.5, color: AppColors.textTertiary),
          ),
        ),
      ],
    );
  }
}

/// One cloud in "Your clouds": its mark, name, the "Backup" badge, the line
/// under it and a chevron.
class _CloudRow extends StatelessWidget {
  const _CloudRow({
    required this.m,
    required this.cloud,
    required this.holds,
    required this.subtitle,
    required this.alert,
    required this.first,
    required this.onTap,
  });

  final Messages m;
  final BackupCloud cloud;
  final bool holds;
  final String subtitle;
  final bool alert;
  final bool first;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final name = backupCloudName(m, cloud);
    return Semantics(
      identifier: 'backup.cloud.${cloud.id}',
      container: true,
      button: true,
      label: [name, if (holds) m.cloudBadge, subtitle].join(', '),
      // The excluded InkWell's tap goes with it; the node carries its own.
      onTap: onTap,
      excludeSemantics: true,
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: onTap,
          child: Container(
            padding: const EdgeInsetsDirectional.fromSTEB(16, 14, 16, 14),
            decoration: BoxDecoration(
              border: first ? null : const Border(top: BorderSide(color: AppColors.ink100)),
            ),
            child: Row(
              children: [
                BackupCloudMark(cloud: cloud, size: 38),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Wrap(
                        spacing: 8,
                        runSpacing: 4,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          Text(
                            name,
                            style: const TextStyle(
                              fontSize: FontSizes.body,
                              fontWeight: FontWeight.w600,
                              color: AppColors.textPrimary,
                            ),
                          ),
                          if (holds) BackupBadge(text: m.cloudBadge),
                        ],
                      ),
                      const SizedBox(height: 2),
                      Text(
                        subtitle,
                        style: TextStyle(
                          fontSize: FontSizes.meta,
                          height: 1.45,
                          color: alert ? AppColors.danger : AppColors.textTertiary,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                const BackupChevron(),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
