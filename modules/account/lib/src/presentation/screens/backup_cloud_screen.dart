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
import '../widgets/backup_health_card.dart';
import '../widgets/backup_key_widgets.dart';
import '../widgets/backup_status_section.dart';
import '../widgets/backup_ui.dart';
import 'backup_history_screen.dart';

/// Opens [cloud]'s own screen over Storage & sync (route `backup/cloud`);
/// Back returns to Storage & sync.
Future<void> openBackupCloud(BuildContext context, BackupCloud cloud) => Navigator.of(context).push<void>(
      MaterialPageRoute<void>(
        settings: const RouteSettings(name: 'backup/cloud'),
        builder: (_) => BackupCloudScreen(cloud: cloud),
      ),
    );

/// One cloud's own screen (`backup.jsx` BkSettings `view=<cloud>`, frames
/// 2.2–2.4): whether it is connected and the way out, then
///
/// * for the cloud that holds the backup ("Backup here"): the status card,
///   Back up now, the weekly check that it can be restored
///   ([BackupHealthCard]), its history ([BackupHistoryScreen]) and what is in
///   it, how often it runs and the mobile-data switch, the password and the
///   backup or recovery key ([BackupKeyRows]), its space in the cloud
///   ([BackupCloudSlots.space]) and Stop or delete;
/// * for another cloud: moving the backup there, or backing up to it while
///   backup is off ([BackupCloudSlots.startBackup], the one-time ask with this
///   cloud picked);
/// * for Balsm Cloud: only that backing up there is coming soon. It has no
///   backup and nothing here claims it holds or syncs anything.
///
/// Then "Syncing here": the kinds of data that really sync to it now
/// ([BackupCloudSlots.syncing]).
///
/// A cloud is connected while it holds the backup: the backup is the only
/// thing this phone sends to iCloud or Google Drive, so Disconnect stops it
/// ([BackupActions.disconnect], which keeps the last backup there) and
/// Connect moves the backup there or starts one.
class BackupCloudScreen extends ConsumerWidget {
  const BackupCloudScreen({required this.cloud, super.key});

  final BackupCloud cloud;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final prefs = ref.watch(backupPrefsProvider);
    final m = ref.watch(accountStringsProvider);
    final slots = ref.watch(backupCloudSlotsProvider);
    final target = cloud.target;
    final holds = target != null && prefs.enabled && prefs.target == target;

    /// Connect, "Move your backup here" and "Back up to <cloud>": moves the
    /// backup here while it is on elsewhere, else starts one here.
    Future<void> bringHere() async {
      if (target == null || holds) return;
      final actions = BackupActions(context, ref, m);
      if (prefs.enabled) return actions.switchTarget(target);
      final start = slots.startBackup;
      if (start != null) return start(context, ref, target);
      await actions.turnOn(target);
    }

    Future<void> disconnect() async {
      final done = await BackupActions(context, ref, m).disconnect();
      if (done && context.mounted) await Navigator.maybePop(context);
    }

    return Scaffold(
      backgroundColor: AppColors.cream50,
      body: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            BalsmAppBar.withBack(title: backupCloudName(m, cloud), onBack: () => Navigator.maybePop(context)),
            Expanded(
              child: ListView(
                padding: const EdgeInsetsDirectional.fromSTEB(20, 4, 20, 32),
                children: [
                  _CloudHead(
                    m: m,
                    cloud: cloud,
                    connected: holds,
                    onConnect: () => unawaited(bringHere()),
                    onDisconnect: () => unawaited(disconnect()),
                  ),
                  if (holds) ...[
                    BackupStatusSection(m: m, prefs: prefs, title: m.secBackupHere),
                    const SizedBox(height: 10),
                    BackupHealthCard(m: m),
                    _YourBackup(m: m),
                    _BackupOptions(m: m, prefs: prefs),
                    if (slots.space case final space?) Builder(builder: (context) => space(context, target)),
                    _StopSection(m: m, prefs: prefs),
                  ] else
                    _NotBackup(m: m, cloud: cloud, prefs: prefs, onBringHere: () => unawaited(bringHere())),
                  if (target != null)
                    if (slots.syncing case final syncing?) _SyncingHere(m: m, items: syncing(context, target)),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// `BkCloudIcon` for any cloud in "Your clouds", Balsm Cloud included (the
/// Balsm mark on its aqua tile).
class BackupCloudMark extends StatelessWidget {
  const BackupCloudMark({required this.cloud, super.key, this.size = 42});

  final BackupCloud cloud;
  final double size;

  @override
  Widget build(BuildContext context) => switch (cloud.target) {
        final t? => BackupCloudIcon(target: t, size: size),
        null => BackupBalsmCloudIcon(size: size),
      };
}

/// A small label next to a name (`.b-badge`, 12/600, padding 3×10): "Backup"
/// on the app accent's wash, [muted] ("Coming soon") with no fill, or in a
/// [tone] ("Needed" on the warning wash).
class BackupBadge extends StatelessWidget {
  const BackupBadge({required this.text, super.key, this.muted = false, this.tone});

  final String text;

  /// The plain `.b-badge`: no fill, secondary text.
  final bool muted;

  /// A tone's wash and ink instead of the app accent's.
  final BackupTone? tone;

  @override
  Widget build(BuildContext context) {
    final accent = AccentScope.of(context);
    return Container(
      padding: const EdgeInsetsDirectional.fromSTEB(10, 3, 10, 3),
      decoration: BoxDecoration(
        color: muted ? null : tone?.background ?? accent.bg,
        borderRadius: BorderRadius.circular(AppRadii.pill),
      ),
      child: Text(
        text,
        style: TextStyle(
          fontSize: FontSizes.meta,
          fontWeight: FontWeight.w600,
          height: 1.4,
          color: muted ? AppColors.textSecondary : tone?.ink ?? accent.d,
        ),
      ),
    );
  }
}

/// `BkCloudHead`: the cloud's mark, whether it is connected, and Disconnect
/// or Connect. Balsm Cloud says "Coming soon" and offers neither. The account
/// the cloud is connected as is not shown: the backup service does not expose
/// it.
class _CloudHead extends StatelessWidget {
  const _CloudHead({
    required this.m,
    required this.cloud,
    required this.connected,
    required this.onConnect,
    required this.onDisconnect,
  });

  final Messages m;
  final BackupCloud cloud;
  final bool connected;
  final VoidCallback onConnect;
  final VoidCallback onDisconnect;

  @override
  Widget build(BuildContext context) {
    final soon = cloud.target == null;
    return Container(
      padding: const EdgeInsetsDirectional.all(16),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(AppRadii.lg),
        border: Border.all(color: AppColors.border),
      ),
      child: Row(
        children: [
          BackupCloudMark(cloud: cloud, size: 44),
          const SizedBox(width: 14),
          Expanded(
            child: Text(
              connected ? m.cloudConnected : m.cloudNotConnected,
              style: const TextStyle(
                fontSize: FontSizes.body,
                fontWeight: FontWeight.w700,
                color: AppColors.textPrimary,
              ),
            ),
          ),
          const SizedBox(width: 8),
          if (soon)
            BackupBadge(text: m.comingSoon, muted: true)
          else if (connected)
            Semantics(
              identifier: 'backup.cloudDisconnect',
              container: true,
              child: PButton(
                m.cloudDisconnect,
                size: BtnSize.md,
                variant: BtnVariant.secondary,
                color: AppColors.danger,
                onTap: onDisconnect,
              ),
            )
          else
            Semantics(
              identifier: 'backup.cloudConnect',
              container: true,
              child: PButton(m.cloudConnect, size: BtnSize.md, variant: BtnVariant.soft, onTap: onConnect),
            ),
        ],
      ),
    );
  }
}

/// `BkCloudNotBackup`: a cloud that does not hold the backup. Moving the
/// backup here while it is on elsewhere (one place at a time), else backing
/// up to it; Balsm Cloud only says that is coming soon.
class _NotBackup extends StatelessWidget {
  const _NotBackup({required this.m, required this.cloud, required this.prefs, required this.onBringHere});

  final Messages m;
  final BackupCloud cloud;
  final BackupPrefs prefs;
  final VoidCallback onBringHere;

  @override
  Widget build(BuildContext context) {
    final name = backupCloudName(m, cloud);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        BackupSectionHeader(icon: LucideIcons.cloudUpload, title: m.secBackup),
        if (cloud.target == null)
          BackupNote(icon: LucideIcons.clock, body: m.balsmSoonNote)
        else
          BackupRowCard(
            rows: [
              if (prefs.enabled)
                BackupRowData(
                  id: 'backup.move',
                  icon: LucideIcons.arrowLeftRight,
                  label: m.moveHere,
                  sublabel: m.moveHereSub(backupTargetName(m, prefs.target)),
                  onTap: onBringHere,
                )
              else
                BackupRowData(
                  id: 'backup.backUpHere',
                  icon: LucideIcons.cloudUpload,
                  label: m.backUpTo(name),
                  sublabel: m.backUpToSub,
                  onTap: onBringHere,
                ),
            ],
          ),
      ],
    );
  }
}

/// "Your backup" on the cloud that holds it: its history
/// ([BackupHistoryScreen]) and what is in it ([BackupActions.showWhatsIn]).
class _YourBackup extends ConsumerWidget {
  const _YourBackup({required this.m});

  final Messages m;

  @override
  Widget build(BuildContext context, WidgetRef ref) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          BackupSectionHeader(icon: LucideIcons.history, title: m.secYourBackup),
          BackupRowCard(
            rows: [
              BackupRowData(
                id: 'backup.history',
                icon: LucideIcons.history,
                label: m.historyTitle,
                sublabel: m.historyRowSub,
                onTap: () => unawaited(openBackupHistory(context)),
              ),
              BackupRowData(
                id: 'backup.whatsIn',
                icon: LucideIcons.packageOpen,
                label: m.whatsInTitle,
                sublabel: m.whatsInSub,
                onTap: () => unawaited(BackupActions(context, ref, m).showWhatsIn()),
              ),
            ],
          ),
        ],
      );
}

/// On the cloud that holds the backup: when it runs ("Automatic backup" and
/// mobile data), its password and the backup or recovery key.
///
/// The design's "Remind me if a backup is overdue" switch is left out: the
/// app has no notifications to send that reminder with.
class _BackupOptions extends ConsumerWidget {
  const _BackupOptions({required this.m, required this.prefs});

  final Messages m;
  final BackupPrefs prefs;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final android = defaultTargetPlatform == TargetPlatform.android;
    final target = prefs.target;
    final where = backupTargetName(m, target);
    final required = ref.watch(backupServiceProvider).passwordRequiredFor(target);
    final actions = BackupActions(context, ref, m);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        BackupSectionHeader(icon: LucideIcons.calendarClock, title: m.secWhen),
        BackupRowCard(
          rows: [
            BackupRowData(
              id: 'backup.frequency',
              icon: LucideIcons.repeat,
              label: m.freqTitle,
              sublabel: backupFrequencyName(m, prefs.frequency),
              onTap: () => unawaited(actions.chooseFrequency()),
            ),
            BackupRowData(
              id: 'backup.cellular',
              // `SettingsToggleRow`: no tile, the switch at the end.
              icon: null,
              label: m.cellularTitle,
              sublabel: m.cellularSub(kWifiToken),
              trailing: BackupSwitch(value: prefs.cellular, onChanged: prefs.setCellular),
            ),
          ],
        ),
        BackupSectionHeader(icon: LucideIcons.keyRound, title: m.secPassword),
        BackupRowCard(
          rows: [
            if (prefs.passwordSet) ...[
              BackupRowData(
                id: 'backup.changePassword',
                icon: LucideIcons.keyRound,
                label: m.passwordChange,
                sublabel: m.passwordChangeSub,
                onTap: () => unawaited(actions.setPassword(remove: false)),
              ),
              // Only where the key also lives in the synced keychain: on
              // Android and with Drive the password is what protects the backup.
              if (!required)
                BackupRowData(
                  id: 'backup.removePassword',
                  icon: LucideIcons.lockOpen,
                  label: m.passwordRemove,
                  sublabel: m.passwordRemoveSub,
                  onTap: () => unawaited(actions.setPassword(remove: true)),
                ),
            ] else
              BackupRowData(
                id: 'backup.addPassword',
                icon: LucideIcons.lock,
                label: m.passwordAdd,
                sublabel: required ? m.passwordAddRequiredSub(where) : m.passwordAddSub,
                onTap: () => unawaited(actions.setPassword(remove: false)),
              ),
          ],
        ),
        BackupKeyRows(m: m),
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

/// "Stop or delete", on the cloud that holds the backup.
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
        BackupSectionHeader(icon: LucideIcons.triangleAlert, title: m.secStop),
        BackupRowCard(
          rows: [
            BackupRowData(
              id: 'backup.stop',
              icon: LucideIcons.circlePause,
              label: m.stopConfirm,
              sublabel: m.stopRowSub,
              onTap: () => unawaited(actions.turnOff()),
            ),
            BackupRowData(
              id: 'backup.delete',
              icon: LucideIcons.trash2,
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

/// `BkCloudSync`: what syncs to this cloud now, each "Syncing", or a note
/// when nothing does.
class _SyncingHere extends StatelessWidget {
  const _SyncingHere({required this.m, required this.items});

  final Messages m;
  final List<BackupSyncedCategory> items;

  @override
  Widget build(BuildContext context) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          BackupSectionHeader(icon: LucideIcons.refreshCw, title: m.secSyncingHere),
          if (items.isEmpty)
            BackupNote(body: m.syncingNone)
          else
            BackupRowCard(
              rows: items
                  .map(
                    (c) => BackupRowData(
                      id: 'backup.syncing.${c.id}',
                      icon: c.icon,
                      label: c.label,
                      sublabel: m.syncingRow,
                    ),
                  )
                  .toList(),
            ),
        ],
      );
}
