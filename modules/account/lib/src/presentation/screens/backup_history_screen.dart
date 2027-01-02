import 'dart:async';

import 'package:core/core.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show FutureProviderFamily;
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../backup_actions.dart';
import '../backup_format.dart';
import '../backup_storage_slot.dart';
import '../i18n/i18n.dart';
import '../widgets/backup_ui.dart';
import 'backup_cloud_screen.dart' show BackupBadge;

/// Opens "Backup history" over the cloud's screen (route `backup/history`).
/// [cloud]: the second backup's, instead of the main one's.
Future<void> openBackupHistory(BuildContext context, {BackupTarget? cloud}) => Navigator.of(context).push<void>(
      MaterialPageRoute<void>(
        settings: const RouteSettings(name: 'backup/history'),
        builder: (_) => BackupHistoryScreen(cloud: cloud),
      ),
    );

/// The copies in the backup's history, newest first; read each time the
/// screen opens.
final FutureProviderFamily<List<BackupVersion>, BackupTarget?> _historyOf =
    FutureProvider.autoDispose.family<List<BackupVersion>, BackupTarget?>(
  (ref, cloud) => ref.watch(backupServiceProvider).history(target: cloud),
);

/// Days of history listed under "Last 7 days" (calendar days, today
/// included, as the backup keeps them).
const _kDailyDays = 7;

/// "Backup history" (`backup.jsx` BkHistory, frames 4.4–4.5): the copies the
/// backup keeps, the last 7 days and then weekly. The newest is marked
/// "Latest" and is what a plain restore brings back; an older one opens
/// "Restore the copy from `<date>`?", whose Continue is the app's restore
/// flow ([BackupCloudSlots.restoreVersion]). Without that flow the copies are
/// only listed.
class BackupHistoryScreen extends ConsumerWidget {
  const BackupHistoryScreen({super.key, this.now, this.cloud});

  final BackupTarget? cloud;

  /// The clock, for tests.
  final DateTime? now;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final m = ref.watch(accountStringsProvider);
    final prefs = ref.watch(backupPrefsProvider);
    final restore = ref.watch(backupCloudSlotsProvider).restoreVersion;
    final copies = _historyOf(cloud);
    final history = ref.watch(copies);

    Future<void> pick(BackupVersion v) async {
      final at = v.createdAt;
      final ok = await showAppSheet<bool>(
        context,
        name: 'backup/history_restore',
        builder: (ctx) => BackupSheetFrame(
          title: m.historyRestoreTitle(at == null ? m.historyEarlier : formatBackupDay(m, at, now: now)),
          closeLabel: m.close,
          children: [
            Padding(
              padding: const EdgeInsetsDirectional.only(bottom: 12),
              child: Text(
                m.historyRestoreBody,
                style: const TextStyle(fontSize: FontSizes.bodySm, height: 1.55, color: AppColors.textPrimary),
              ),
            ),
            BackupNote(icon: LucideIcons.shieldCheck, tone: BackupTone.ok, body: m.historyRestoreNote),
            const SizedBox(height: 16),
            Semantics(
              identifier: 'backup.historyRestore',
              container: true,
              child: PButton(m.historyContinue, block: true, onTap: () => Navigator.pop(ctx, true)),
            ),
            const SizedBox(height: 8),
            Semantics(
              identifier: 'backup.historyCancel',
              container: true,
              child: PButton(m.cancel, block: true, variant: BtnVariant.ghost, onTap: () => Navigator.pop(ctx)),
            ),
          ],
        ),
      );
      if (ok != true || !context.mounted || restore == null) return;
      await restore(context, ref, v);
    }

    return Scaffold(
      backgroundColor: AppColors.cream50,
      body: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            BalsmAppBar.withBack(title: m.historyTitle, onBack: () => Navigator.maybePop(context)),
            Expanded(
              child: switch (history) {
                AsyncData(:final value) => _HistoryList(
                    m: m,
                    where: backupTargetName(m, cloud ?? prefs.target),
                    versions: value,
                    now: now ?? DateTime.now(),
                    onPick: restore == null ? null : (v) => unawaited(pick(v)),
                  ),
                AsyncError(:final error) => _HistoryError(
                    m: m,
                    target: prefs.target,
                    error: error,
                    neverBackedUp: ref.watch(syncStatusProvider.select((s) => s.lastSyncedAt == null)),
                    onRetry: () => ref.invalidate(copies),
                    onConnectDrive: () async {
                      await BackupActions(context, ref, m).connectDrive();
                      ref.invalidate(copies);
                    },
                  ),
                _ => const Center(child: CircularProgressIndicator()),
              },
            ),
          ],
        ),
      ),
    );
  }
}

class _HistoryList extends StatelessWidget {
  const _HistoryList({
    required this.m,
    required this.where,
    required this.versions,
    required this.now,
    required this.onPick,
  });

  final Messages m;
  final String where;
  final List<BackupVersion> versions;
  final DateTime now;

  /// Null: copies cannot be picked (no restore flow).
  final ValueChanged<BackupVersion>? onPick;

  /// Within the last [_kDailyDays] calendar days; an undated copy is older.
  bool _recent(BackupVersion v) {
    final at = v.createdAt?.toLocal();
    if (at == null) return false;
    final today = now.toLocal();
    final days =
        DateTime.utc(today.year, today.month, today.day).difference(DateTime.utc(at.year, at.month, at.day)).inDays;
    return days < _kDailyDays;
  }

  BackupRowData _row(BackupVersion v) {
    final at = v.createdAt;
    final size = formatBackupBytes(v.sizeBytes, m: m);
    final device = v.deviceModel?.trim() ?? '';
    final line = device.isEmpty ? size : m.historyFrom(size, isolateBackupToken(device));
    final pick = onPick;
    return BackupRowData(
      id: 'backup.history.version.${v.generation}',
      icon: v.latest ? LucideIcons.cloud : LucideIcons.history,
      label: at == null ? m.historyEarlier : formatBackupDate(m, at, now: now),
      sublabel: [line, if (v.beforeRestore) m.historyBeforeRestore].where((p) => p.isNotEmpty).join('\n'),
      trailing: v.latest ? BackupBadge(text: m.historyLatest) : null,
      onTap: v.latest || pick == null ? null : () => pick(v),
    );
  }

  @override
  Widget build(BuildContext context) {
    final days = versions.where(_recent).toList();
    final weeks = versions.where((v) => !_recent(v)).toList();
    return ListView(
      padding: const EdgeInsetsDirectional.fromSTEB(20, 4, 20, 32),
      children: [
        BackupNote(body: m.historyNote(where)),
        if (versions.isEmpty) ...[
          const SizedBox(height: 16),
          BackupNote(icon: LucideIcons.history, body: m.historyEmpty),
        ],
        if (days.isNotEmpty) ...[
          BackupSectionHeader(icon: LucideIcons.calendarDays, title: m.historyDays),
          BackupRowCard(rows: days.map(_row).toList()),
        ],
        if (weeks.isNotEmpty) ...[
          BackupSectionHeader(icon: LucideIcons.calendarRange, title: m.historyWeekly),
          BackupRowCard(rows: weeks.map(_row).toList()),
        ],
        const SizedBox(height: 18),
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            const ExcludeSemantics(child: Icon(LucideIcons.shieldCheck, size: 14, color: AppColors.textTertiary)),
            const SizedBox(width: 6),
            Flexible(
              child: Text(
                m.historyFooter,
                textAlign: TextAlign.center,
                style: const TextStyle(fontSize: FontSizes.meta, color: AppColors.textTertiary),
              ),
            ),
          ],
        ),
      ],
    );
  }
}

/// Why the history cannot be shown, in words: signed out of the cloud, no
/// connection, or simply that it did not load; and the way on.
class _HistoryError extends StatelessWidget {
  const _HistoryError({
    required this.m,
    required this.target,
    required this.error,
    required this.neverBackedUp,
    required this.onRetry,
    required this.onConnectDrive,
  });

  final Messages m;
  final BackupTarget target;

  /// Only its kind is read; its text is never shown.
  final Object error;
  final bool neverBackedUp;
  final VoidCallback onRetry;
  final Future<void> Function() onConnectDrive;

  @override
  Widget build(BuildContext context) {
    final where = backupTargetName(m, target);
    final drive = target == BackupTarget.drive;
    final signedOut = error is BackupUnavailableException;
    final (String? title, String body) = switch (error) {
      BackupUnavailableException() when drive => (m.stDriveTitle(where), m.stDriveBody(where)),
      BackupUnavailableException() => (
          m.stIcloudOutTitle,
          neverBackedUp ? m.stIcloudOutNeverBody : m.stIcloudOutBody,
        ),
      _ when BackupService.isNetworkError(error) => (null, m.historyError),
      _ => (null, m.historyFailed),
    };
    return ListView(
      padding: const EdgeInsetsDirectional.fromSTEB(20, 4, 20, 32),
      children: [
        BackupNote(
          icon: signedOut ? LucideIcons.userRoundX : LucideIcons.cloudOff,
          tone: BackupTone.warn,
          title: title,
          body: body,
        ),
        const SizedBox(height: 12),
        if (signedOut && drive)
          Semantics(
            identifier: 'backup.historyConnectDrive',
            container: true,
            child: PButton(m.signInGoogle, block: true, onTap: () => unawaited(onConnectDrive())),
          )
        else
          Semantics(
            identifier: 'backup.historyRetry',
            container: true,
            child: PButton(m.tryAgain, block: true, variant: BtnVariant.secondary, onTap: onRetry),
          ),
      ],
    );
  }
}
