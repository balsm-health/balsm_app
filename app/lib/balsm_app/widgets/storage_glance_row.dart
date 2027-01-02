import 'package:core/core.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../app_state.dart';
import '../kit.dart';
import '../own_sync/own_sync_controller.dart';
import '../own_sync/ui/own_sync_words.dart';
import '../storage_target.dart';
import 'storage_locations.dart';

enum _Tone { good, busy, off, warning, danger }

/// Profile's "Storage & cloud": how the backup stands in one short line, and
/// the clouds in use as small icons (`home-base-mc.jsx` ProfileScreen).
class StorageGlanceRow extends ConsumerWidget {
  const StorageGlanceRow({required this.onTap, super.key});
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = AppScope.of(context);
    final t = s.strings.own_sync;
    final status = ref.watch(syncStatusProvider);
    final progress = ref.watch(backupProgressProvider);
    final isOn = s.backup.active;
    final clouds = {
      ...s.ownClouds(ref.watch(ownSyncProvider)),
      if (s.backup.second case final second? when isOn) storageTargetFor(second),
    };
    final share = isOn && progress != null && progress.filesTotal > 0
        ? (progress.filesDone / progress.filesTotal).clamp(0.0, 1.0)
        : null;
    final isRunning = isOn && (share != null || status.state == SyncState.syncing);
    final (tone, line) = switch (null) {
      _ when !isOn => (_Tone.off, clouds.isEmpty ? t.gl_off : t.gl_off_synced),
      _ when share != null => (_Tone.busy, t.gl_running_n((share * 100).floor())),
      _ => _standing(s, status),
    };
    final (background, color, icon) = switch (tone) {
      _Tone.good => (AppColors.successBackground, AppColors.onSuccessBackground, LucideIcons.cloud),
      _Tone.busy => (s.accent.bg, s.accent.d, LucideIcons.refreshCw),
      _Tone.off => (AppColors.ink50, AppColors.textSecondary, LucideIcons.cloudOff),
      _Tone.warning => (AppColors.warningBackground, AppColors.onWarningBackground, LucideIcons.cloudAlert),
      _Tone.danger => (AppColors.dangerBackground, AppColors.onDangerBackground, LucideIcons.cloudAlert),
    };
    final isLoud = tone == _Tone.warning || tone == _Tone.danger;
    final title = s.strings.storage.storage;
    final isLarge = BalsmWindow.isLargeText(context);
    final end = isOn
        ? LocIcons(targets: clouds.toList())
        : PButton(
            t.gl_turn_on,
            size: BtnSize.sm,
            variant: BtnVariant.secondary,
            accent: s.accent,
            ar: s.rtl,
            onTap: onTap,
          );
    return Semantics(
      identifier: 'profile.storage',
      container: true,
      button: true,
      label: [title, line, if (s.cloudNames(clouds) case final names?) names].join(', '),
      onTap: onTap,
      excludeSemantics: true,
      child: PressHighlight(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsetsDirectional.symmetric(horizontal: 18, vertical: 15),
          child: Row(
            children: [
              Container(
                width: 34,
                height: 34,
                alignment: Alignment.center,
                decoration: BoxDecoration(color: background, borderRadius: BorderRadius.circular(AppRadii.sm)),
                child: _Turning(isOn: isRunning, child: Icon(icon, size: 19, color: color)),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: Typo.body(ar: s.rtl).copyWith(fontWeight: FontWeight.w500, color: AppColors.textPrimary),
                    ),
                    const SizedBox(height: 1),
                    Text(
                      line,
                      maxLines: isLarge ? null : 1,
                      overflow: isLarge ? null : TextOverflow.ellipsis,
                      style: isLoud
                          ? Typo.metaOf(context, ar: s.rtl).copyWith(fontWeight: FontWeight.w600, color: color)
                          : Typo.metaOf(context, ar: s.rtl),
                    ),
                    if (isRunning && share != null)
                      Padding(
                        padding: const EdgeInsetsDirectional.only(top: 6),
                        child: LinearProgressIndicator(
                          value: share,
                          minHeight: 3,
                          borderRadius: BorderRadius.circular(3),
                          color: s.accent.main,
                          backgroundColor: AppColors.ink100,
                        ),
                      ),
                    if (isLarge) Padding(padding: const EdgeInsetsDirectional.only(top: 6), child: end),
                  ],
                ),
              ),
              if (!isLarge) ...[const SizedBox(width: 8), end, const SizedBox(width: 8)],
              Chevron(rtl: s.rtl),
            ],
          ),
        ),
      ),
    );
  }

  /// How a backup that is on stands, in few words.
  static (_Tone, String) _standing(PatientAppState s, SyncStatus status) {
    final t = s.strings.own_sync;
    return switch (status.state) {
      SyncState.syncing => (_Tone.busy, t.gl_running),
      SyncState.offline when status.message == BackupService.waitingForWifi => (_Tone.warning, t.gl_wifi),
      SyncState.offline => (_Tone.warning, t.gl_offline),
      SyncState.paused => (_Tone.warning, t.gl_paused),
      SyncState.lowSpace => (_Tone.warning, t.gl_low),
      SyncState.quotaFull => (_Tone.danger, t.gl_full),
      SyncState.needsPassword => (_Tone.danger, t.gl_password),
      SyncState.error when BackupService.signedOut(status) => (_Tone.danger, t.gl_signed_out),
      SyncState.error || SyncState.ownedElsewhere => (_Tone.danger, t.gl_attention),
      SyncState.idle || SyncState.synced => switch (status.lastSyncedAt) {
          null => (_Tone.warning, t.gl_never),
          final at when status.stale => (_Tone.warning, t.gl_stale(DateTime.now().difference(at).inDays)),
          final at => (_Tone.good, t.gl_ok(s.syncAgo(at))),
        },
    };
  }
}

/// Turns [child] the way its arrows point while [isOn], unless the device asks
/// for less motion.
class _Turning extends StatefulWidget {
  const _Turning({required this.isOn, required this.child});
  final bool isOn;
  final Widget child;

  @override
  State<_Turning> createState() => _TurningState();
}

class _TurningState extends State<_Turning> with SingleTickerProviderStateMixin {
  late final AnimationController _turn = AnimationController(vsync: this, duration: const Duration(milliseconds: 1200));

  void _follow() {
    if (widget.isOn && !MediaQuery.disableAnimationsOf(context)) {
      if (!_turn.isAnimating) _turn.repeat();
    } else {
      _turn.value = 0;
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _follow();
  }

  @override
  void didUpdateWidget(_Turning old) {
    super.didUpdateWidget(old);
    _follow();
  }

  @override
  void dispose() {
    _turn.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => RotationTransition(turns: _turn, child: widget.child);
}
