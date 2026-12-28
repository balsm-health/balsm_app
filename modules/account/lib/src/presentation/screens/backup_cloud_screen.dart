import 'dart:async';

import 'package:core/core.dart';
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
///   phone's key, password and recovery key ([BackupLockSection]), its space in the cloud
///   ([BackupCloudSlots.space]) and Stop or delete;
/// * for another cloud: moving the backup there, or backing up to it while
///   backup is off ([BackupCloudSlots.startBackup], the one-time ask with this
///   cloud picked);
/// * for Balsm Cloud: only that backing up there is coming soon. It has no
///   backup and nothing here claims it holds or syncs anything.
///
/// Then its own sync ([BackupCloudSlots.profilesData]) and "Syncing
/// here": the kinds of data that really sync to it now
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
    final isSecond = target != null && prefs.second == target;
    final holds = target != null && prefs.enabled && (prefs.target == target || isSecond);
    final synced = target == null ? null : slots.syncLine?.call(context, ref, target, hasBackup: false);
    final offersSync = target != null && (slots.offersSync?.call(ref, target) ?? false);
    final syncs = synced != null || offersSync;
    final signedOut = holds &&
        ref.watch((isSecond ? secondBackupStatusProvider : syncStatusProvider).select(BackupService.signedOut));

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

    /// One way out for all that is here, as designed: the backup's question
    /// says that sync stops too.
    Future<void> disconnect() async {
      final actions = BackupActions(context, ref, m);
      final syncs = synced != null;
      if (holds && !await (isSecond ? actions.stopSecond(stopsSync: syncs) : actions.disconnect())) return;
      if (!context.mounted) return;
      final done = !syncs || (await slots.disconnectSync?.call(context, ref, target!, isAgreed: holds) ?? true);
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
                    trouble: target == null ? null : slots.syncTrouble?.call(context, ref, target),
                    link: switch (holds) {
                      true when signedOut => _CloudLink.signedOut,
                      true => _CloudLink.connected,
                      false => synced == null ? _CloudLink.none : _CloudLink.connected,
                    },
                    onConnect: () => unawaited(
                      offersSync && slots.connectSync != null ? slots.connectSync!(context, target) : bringHere(),
                    ),
                    onDisconnect: () => unawaited(disconnect()),
                  ),
                  if (holds) ...[
                    BackupStatusSection(m: m, prefs: prefs, title: m.secBackupHere, isSecond: isSecond),
                    // The weekly check is of the main backup.
                    if (!isSecond) ...[const SizedBox(height: 10), BackupHealthCard(m: m)],
                    _YourBackup(m: m, cloud: isSecond ? target : null),
                    _BackupOptions(m: m, prefs: prefs),
                    if (slots.space case final space?) Builder(builder: (context) => space(context, target)),
                    if (isSecond) _StopHere(m: m, prefs: prefs) else _StopSection(m: m, prefs: prefs),
                  ] else
                    _NotBackup(
                      m: m,
                      cloud: cloud,
                      prefs: prefs,
                      onBringHere: () => unawaited(bringHere()),
                      onAlso:
                          target == null ? null : () => unawaited(BackupActions(context, ref, m).alsoBackUpTo(target)),
                    ),
                  if (slots.profilesData case final data?) Builder(builder: (context) => data(context, target)),
                  if (target != null)
                    if (slots.syncing case final syncing?)
                      _SyncingHere(
                        m: m,
                        // With sync, what syncs; what the backup holds is said by it.
                        items: syncing(context, ref, target)
                            .where((c) => !syncs || slots.syncedKindLine?.call(context, ref, target, c.id) != null)
                            .toList(),
                        syncs: syncs,
                        lineOf: (id) => slots.syncedKindLine?.call(context, ref, target, id),
                      ),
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

/// Whether this device is linked to the cloud: not at all, holding the backup,
/// or holding it while signed out of the account ([BackupService.signedOut]).
enum _CloudLink { none, connected, signedOut }

/// `BkCloudHead`: the cloud's mark, whether it is connected, and Disconnect
/// or Connect. Signed out of the account it says so, and the same button turns
/// backup off (there is nothing to disconnect from). Balsm Cloud says "Coming soon" and offers neither. The account
/// the cloud is connected as is not shown: the backup service does not expose
/// it.
class _CloudHead extends StatelessWidget {
  const _CloudHead({
    required this.m,
    required this.cloud,
    required this.link,
    required this.trouble,
    required this.onConnect,
    required this.onDisconnect,
  });

  final Messages m;
  final BackupCloud cloud;
  final _CloudLink link;

  /// Why nothing syncs there although it should: not called connected then.
  final String? trouble;
  final VoidCallback onConnect;
  final VoidCallback onDisconnect;

  @override
  Widget build(BuildContext context) {
    final linked = link != _CloudLink.none;
    final name = Row(
      children: [
        BackupCloudMark(cloud: cloud, size: 44),
        const SizedBox(width: 14),
        Expanded(
          child: Text(
            switch (link) {
              _CloudLink.none => m.cloudNotConnected,
              _CloudLink.connected => trouble ?? m.cloudConnected,
              _CloudLink.signedOut => m.cloudSignedOut,
            },
            style: const TextStyle(
              fontSize: FontSizes.body,
              fontWeight: FontWeight.w700,
              color: AppColors.textPrimary,
            ),
          ),
        ),
      ],
    );
    // Beside the name as designed; under it at large text and for a longer
    // line, where there is no room for both.
    final large = BalsmWindow.isLargeText(context) || (linked && trouble != null);
    final action = cloud.target == null
        ? BackupBadge(text: m.comingSoon, muted: true)
        : Semantics(
            identifier: linked ? 'backup.cloudDisconnect' : 'backup.cloudConnect',
            container: true,
            child: PButton(
              switch (link) {
                _CloudLink.none => m.cloudConnect,
                _CloudLink.connected => m.cloudDisconnect,
                _CloudLink.signedOut => m.cloudTurnOff,
              },
              size: BtnSize.md,
              block: large,
              variant: linked ? BtnVariant.secondary : BtnVariant.soft,
              color: linked ? AppColors.danger : null,
              onTap: linked ? onDisconnect : onConnect,
            ),
          );
    return Container(
      padding: const EdgeInsetsDirectional.all(16),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(AppRadii.lg),
        border: Border.all(color: AppColors.border),
      ),
      child: large
          ? Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              spacing: 12,
              children: [name, action],
            )
          : Row(
              spacing: 8,
              children: [Expanded(child: name), action],
            ),
    );
  }
}

/// `BkCloudNotBackup`: a cloud that does not hold the backup. Moving the
/// backup here while it is on elsewhere (one place at a time), else backing
/// up to it; Balsm Cloud only says that is coming soon.
class _NotBackup extends StatelessWidget {
  const _NotBackup({
    required this.m,
    required this.cloud,
    required this.prefs,
    required this.onBringHere,
    required this.onAlso,
  });

  /// "Also back up here".
  final VoidCallback? onAlso;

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
              if (prefs.enabled) ...[
                BackupRowData(
                  id: 'backup.also',
                  icon: LucideIcons.copyPlus,
                  label: m.alsoHere,
                  sublabel: m.alsoHereSub(backupTargetName(m, prefs.target)),
                  onTap: onAlso,
                ),
                BackupRowData(
                  id: 'backup.move',
                  icon: LucideIcons.arrowLeftRight,
                  label: m.moveHere,
                  sublabel: m.moveHereSub(backupTargetName(m, prefs.target)),
                  onTap: onBringHere,
                ),
              ] else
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
  const _YourBackup({required this.m, this.cloud});

  final BackupTarget? cloud;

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
                onTap: () => unawaited(openBackupHistory(context, cloud: cloud)),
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
              trailing: BackupSwitch(label: m.cellularTitle, value: prefs.cellular, onChanged: actions.setMobileData),
            ),
          ],
        ),
        BackupLockSection(m: m, prefs: prefs),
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
              sublabel: m.deleteRowSub(actions.backupPlaces),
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
/// when nothing does. With sync, how each kind stands instead.
/// The second backup's way out: its copy goes, the backup stays.
class _StopHere extends ConsumerWidget {
  const _StopHere({required this.m, required this.prefs});

  final Messages m;
  final BackupPrefs prefs;

  @override
  Widget build(BuildContext context, WidgetRef ref) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          BackupSectionHeader(icon: LucideIcons.triangleAlert, title: m.secStopHere),
          BackupRowCard(
            rows: [
              BackupRowData(
                id: 'backup.stopHere',
                icon: LucideIcons.circlePause,
                label: m.stopHere,
                sublabel: m.stopHereSub(backupTargetName(m, prefs.target)),
                onTap: () => unawaited(BackupActions(context, ref, m).stopSecond()),
              ),
            ],
          ),
        ],
      );
}

class _SyncingHere extends StatelessWidget {
  const _SyncingHere({required this.m, required this.items, required this.syncs, required this.lineOf});

  final Messages m;
  final List<BackupSyncedCategory> items;
  final bool syncs;

  /// How a kind that syncs stands.
  final String? Function(String id) lineOf;

  @override
  Widget build(BuildContext context) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          BackupSectionHeader(icon: LucideIcons.refreshCw, title: syncs ? m.secSyncedHere : m.secSyncingHere),
          if (items.isEmpty)
            BackupNote(body: syncs ? m.syncedNone : m.syncingNone)
          else
            BackupRowCard(
              rows: items
                  .map(
                    (c) => BackupRowData(
                      id: 'backup.syncing.${c.id}',
                      icon: c.icon,
                      label: c.label,
                      sublabel: lineOf(c.id) ?? m.syncingRow,
                    ),
                  )
                  .toList(),
            ),
        ],
      );
}
