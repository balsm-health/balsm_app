import 'package:core/core.dart';
import 'package:material_ui/material_ui.dart';

import '../backup_actions.dart' show backupTargetName;
import '../backup_format.dart';
import '../i18n/i18n.dart';
import 'backup_ui.dart';

/// The one thing the status card offers for its state.
enum BackupStatusAction {
  turnOn,
  backUpNow,

  /// Turn on "Back up over mobile data" and run the waiting backup.
  allowMobileData,
  connectDrive,
  addPassword,
  backUpSeparately,
  seeSpace,
  restore,

  /// Replace the paused backup with this phone's data (asks first).
  replacePaused,

  /// Move the backup to the other cloud (`bkStatus` 'other' cta2).
  useAnotherAccount,
}

/// What the status card shows (`backup.jsx` bkStatus): tone, icon, title,
/// body, at most one action and, where there is another way out (a paused
/// backup, a phone that lost the backup to another one), a second.
class BackupStatusView {
  const BackupStatusView({
    required this.kind,
    required this.tone,
    required this.icon,
    required this.title,
    required this.body,
    this.running = false,
    this.progress,
    this.action,
    this.actionLabel,
    this.secondAction,
    this.secondActionLabel,
  });

  /// The design's state name (`off`, `running`, `ok`, `never`, `stale`,
  /// `offline`, `error`, `drive` (signed out of Google Drive), `signedout`
  /// (signed out of iCloud), `full`, `lowphone`, `needpw`, `paused`,
  /// `other`), for tests and for the screen's Back up now button.
  final String kind;
  final BackupTone tone;
  final IconData icon;
  final String title;
  final String body;

  /// A run is in flight: the icon turns and a progress bar shows.
  final bool running;

  /// 0…1 when the run's size is known; null for an indeterminate bar.
  final double? progress;
  final BackupStatusAction? action;
  final String? actionLabel;

  /// A quieter second button under [action].
  final BackupStatusAction? secondAction;
  final String? secondActionLabel;
}

/// Maps where the backup stands to its card. Never shows
/// [SyncStatus.message] as copy: it is an error class, a byte count or the
/// other phone's model, each read only where it is that.
///
/// [backupBytes] is the backup's size in the cloud and [quota] Google Drive's
/// space; both are optional and only refine the copy. [canShowSpace] offers
/// "See what's using space" when the screen has a storage section.
/// [otherCloud] is the cloud the backup could move to instead (iPhone only:
/// iCloud or Google Drive); while another phone holds the backup the card
/// offers "Use another account" for it.
BackupStatusView backupStatusView(
  Messages m, {
  required bool enabled,
  required SyncStatus status,
  required BackupTarget target,
  BackupProgress? progress,
  int? backupBytes,
  CloudQuota? quota,
  bool canShowSpace = false,
  bool otherCloud = false,
  String? places,
  DateTime? now,
}) {
  // [places]: every cloud with a backup, said while all is well.
  final where = backupTargetName(m, target);
  final everywhere = places ?? where;
  if (!enabled) {
    return BackupStatusView(
      kind: 'off',
      tone: BackupTone.neutral,
      icon: Icons.cloud_off_outlined,
      title: m.stOffTitle,
      body: m.stOffBody,
      action: BackupStatusAction.turnOn,
      actionLabel: m.turnOn,
    );
  }
  if (progress != null && progress.filesTotal > 0) {
    final share = (progress.filesDone / progress.filesTotal).clamp(0.0, 1.0);
    return BackupStatusView(
      kind: 'running',
      tone: BackupTone.accent,
      icon: Icons.sync,
      title: m.stRunningPct(formatBackupCount(m, (share * 100).floor())),
      body: m.stRunningFiles(formatBackupCount(m, progress.filesDone), formatBackupCount(m, progress.filesTotal)),
      running: true,
      progress: share,
    );
  }
  final backUpNow = (action: BackupStatusAction.backUpNow, label: m.backupNow);
  switch (status.state) {
    case SyncState.syncing:
      return BackupStatusView(
        kind: 'running',
        tone: BackupTone.accent,
        icon: Icons.sync,
        title: m.statusSyncing,
        body: m.stRunningBody,
        running: true,
      );
    case SyncState.offline when status.message == BackupService.waitingForWifi:
      return BackupStatusView(
        kind: 'wifi',
        tone: BackupTone.neutral,
        icon: Icons.wifi_off,
        title: m.wifiOnlyTitle,
        body: m.wifiOnlyBody,
        action: BackupStatusAction.allowMobileData,
        actionLabel: m.cellularTitle,
      );
    case SyncState.offline:
      return BackupStatusView(
        kind: 'offline',
        tone: BackupTone.neutral,
        icon: Icons.wifi_off,
        title: m.stOfflineTitle,
        body: m.stOfflineBody,
        // The phone may be online with no change left to wait for.
        action: backUpNow.action,
        actionLabel: m.tryAgain,
      );
    case SyncState.error when BackupService.needsDriveConnect(status, target):
      return BackupStatusView(
        kind: 'drive',
        tone: BackupTone.warn,
        icon: Icons.person_off_outlined,
        title: m.stDriveTitle(where),
        body: m.stDriveBody(where),
        action: BackupStatusAction.connectDrive,
        actionLabel: m.signInGoogle,
      );
    // CloudKit's "no account": only the user can sign in again, in the
    // device's Settings, which Balsm cannot open at the iCloud page. Try again
    // is for after that.
    case SyncState.error when BackupService.signedOut(status):
      return BackupStatusView(
        kind: 'signedout',
        tone: BackupTone.warn,
        icon: Icons.person_off_outlined,
        title: m.stIcloudOutTitle,
        body: status.lastSyncedAt == null ? m.stIcloudOutNeverBody : m.stIcloudOutBody,
        action: backUpNow.action,
        actionLabel: m.tryAgain,
      );
    case SyncState.error:
      return BackupStatusView(
        kind: 'error',
        tone: BackupTone.warn,
        icon: Icons.error_outline,
        title: m.stErrorTitle,
        body: m.stErrorBody,
        action: backUpNow.action,
        actionLabel: backUpNow.label,
      );
    case SyncState.quotaFull:
      return BackupStatusView(
        kind: 'full',
        tone: BackupTone.danger,
        icon: Icons.storage,
        title: m.stFullTitle(where),
        body: _fullBody(m, target, where, backupBytes, quota),
        action: backUpNow.action,
        actionLabel: m.tryAgain,
      );
    case SyncState.ownedElsewhere:
      final device = status.message?.trim() ?? '';
      return BackupStatusView(
        kind: 'other',
        tone: BackupTone.danger,
        icon: Icons.phonelink_erase,
        title: m.stOtherTitle,
        body: device.isEmpty ? m.stOtherBody(where) : m.stOtherBodyNamed(isolateBackupToken(device), where),
        action: BackupStatusAction.backUpSeparately,
        actionLabel: m.backUpSeparately,
        secondAction: otherCloud ? BackupStatusAction.useAnotherAccount : null,
        secondActionLabel: otherCloud ? m.useAnotherAccount : null,
      );
    case SyncState.needsPassword:
      return BackupStatusView(
        kind: 'needpw',
        tone: BackupTone.warn,
        icon: Icons.key_outlined,
        title: m.stNeedPwTitle,
        body: m.stNeedPwBody(where),
        action: BackupStatusAction.addPassword,
        actionLabel: m.bannerAdd,
      );
    case SyncState.lowSpace:
      final size = formatBackupBytes(int.tryParse(status.message ?? ''), m: m);
      return BackupStatusView(
        kind: 'lowphone',
        tone: BackupTone.warn,
        icon: Icons.smartphone,
        title: m.stLowTitle,
        body: size.isEmpty ? m.stLowBodyUnknown : m.stLowBody(size),
        action: canShowSpace ? BackupStatusAction.seeSpace : null,
        actionLabel: canShowSpace ? m.seeSpace : null,
      );
    case SyncState.paused:
      return BackupStatusView(
        kind: 'paused',
        tone: BackupTone.neutral,
        icon: Icons.pause_circle_outline,
        title: m.stPausedTitle,
        body: m.stPausedBody(where),
        action: BackupStatusAction.restore,
        actionLabel: m.restoreTitle,
        secondAction: BackupStatusAction.replacePaused,
        secondActionLabel: m.stPausedReplace,
      );
    case SyncState.idle || SyncState.synced:
      final at = status.lastSyncedAt;
      if (at == null) {
        return BackupStatusView(
          kind: 'never',
          tone: BackupTone.neutral,
          icon: Icons.cloud_upload_outlined,
          title: m.statusNever,
          body: m.stNeverBody(where),
          action: backUpNow.action,
          actionLabel: backUpNow.label,
        );
      }
      final age = (now ?? DateTime.now()).difference(at);
      final days = age.inDays;
      if (age > SyncStatus.staleAfter) {
        final n = formatBackupCount(m, days);
        return BackupStatusView(
          kind: 'stale',
          tone: BackupTone.warn,
          icon: Icons.history,
          // Arabic counts 3–10 with a plural noun and 11+ with a singular one.
          title: days <= 10 ? m.stStaleTitleFew(n) : m.stStaleTitleMany(n),
          body: m.stStaleBody(where, formatBackupDay(m, at, now: now), kWifiToken),
          action: backUpNow.action,
          actionLabel: backUpNow.label,
        );
      }
      final when = formatBackupDate(m, at, now: now);
      final size = formatBackupBytes(backupBytes, m: m);
      return BackupStatusView(
        kind: 'ok',
        tone: BackupTone.ok,
        icon: Icons.check_circle_outline,
        title: m.stOkTitle,
        body: size.isEmpty ? m.stOkBody(when, everywhere) : m.stOkBodySize(when, everywhere, size),
      );
  }
}

/// Google Drive full: how much the backup needs against what is free, when
/// both are known; iCloud reports no numbers.
String _fullBody(Messages m, BackupTarget target, String where, int? bytes, CloudQuota? quota) {
  if (target == BackupTarget.icloud) return m.stFullIcloudBody(where);
  final limit = quota?.limitBytes;
  if (bytes == null || bytes <= 0 || quota == null || limit == null) return m.stFullBody(where);
  final free = limit - quota.usedBytes;
  final freeText = free > 0 ? formatBackupBytes(free, m: m) : m.sizeMb('0');
  return m.stFullDriveBody(formatBackupBytes(bytes, m: m), freeText);
}

/// `BkStatusCard`: the card at the top of "Cloud backup".
class BackupStatusCard extends StatelessWidget {
  const BackupStatusCard({required this.view, required this.onAction, super.key});

  final BackupStatusView view;
  final ValueChanged<BackupStatusAction> onAction;

  @override
  Widget build(BuildContext context) {
    final tone = view.tone;
    final action = view.action;
    final label = view.actionLabel;
    final second = view.secondAction;
    final secondLabel = view.secondActionLabel;
    // Warnings and failures lead with a filled button; calmer states a soft one.
    final strong = tone == BackupTone.danger || tone == BackupTone.warn;
    return Semantics(
      container: true,
      liveRegion: true,
      identifier: 'backup.status',
      child: Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: AppColors.surface,
          borderRadius: BorderRadius.circular(AppRadii.lg),
          border: Border.all(color: AppColors.border),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  width: 42,
                  height: 42,
                  decoration: BoxDecoration(
                    color: tone.background,
                    borderRadius: BorderRadius.circular(AppRadii.control),
                  ),
                  child: ExcludeSemantics(
                    child: _StatusIcon(icon: view.icon, color: tone.ink, spin: view.running),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        view.title,
                        style: const TextStyle(
                          fontSize: FontSizes.body,
                          fontWeight: FontWeight.w700,
                          color: AppColors.textPrimary,
                        ),
                      ),
                      const SizedBox(height: 3),
                      Text(
                        view.body,
                        style: const TextStyle(fontSize: FontSizes.bodySm, height: 1.5, color: AppColors.textSecondary),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            if (view.running) ...[
              const SizedBox(height: 12),
              ClipRRect(
                borderRadius: BorderRadius.circular(AppRadii.pill),
                child: LinearProgressIndicator(
                  value: view.progress,
                  minHeight: 6,
                  backgroundColor: AppColors.ink100,
                  color: AccentScope.of(context).main,
                ),
              ),
            ],
            if (action != null && label != null) ...[
              const SizedBox(height: 12),
              Semantics(
                identifier: _actionId(action),
                container: true,
                child: PButton(
                  label,
                  block: true,
                  variant: strong ? BtnVariant.primary : BtnVariant.soft,
                  onTap: () => onAction(action),
                ),
              ),
            ],
            if (second != null && secondLabel != null) ...[
              const SizedBox(height: 8),
              Semantics(
                identifier: _actionId(second),
                container: true,
                child: PButton(
                  secondLabel,
                  block: true,
                  variant: BtnVariant.secondary,
                  onTap: () => onAction(second),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  static String _actionId(BackupStatusAction a) => switch (a) {
        BackupStatusAction.backUpNow => 'backup.backUpNow',
        BackupStatusAction.allowMobileData => 'backup.allowMobileData',
        BackupStatusAction.turnOn => 'backup.turnOn',
        BackupStatusAction.connectDrive => 'backup.connectDrive',
        BackupStatusAction.addPassword => 'backup.status.addPassword',
        BackupStatusAction.backUpSeparately => 'backup.backUpSeparately',
        BackupStatusAction.seeSpace => 'backup.seeSpace',
        BackupStatusAction.restore => 'backup.status.restore',
        BackupStatusAction.replacePaused => 'backup.status.replacePaused',
        BackupStatusAction.useAnotherAccount => 'backup.useAnotherAccount',
      };
}

/// One turn of the running icon (`bkSpin 1.6s linear infinite`): a loop, not
/// a transition, so it has no place on the `Motion` scale.
const _kTurn = Duration(milliseconds: 1600);

/// The state's icon; turning while a run is in flight, unless the system
/// asks for reduced motion.
class _StatusIcon extends StatefulWidget {
  const _StatusIcon({required this.icon, required this.color, required this.spin});

  final IconData icon;
  final Color color;
  final bool spin;

  @override
  State<_StatusIcon> createState() => _StatusIconState();
}

class _StatusIconState extends State<_StatusIcon> with SingleTickerProviderStateMixin {
  late final AnimationController _turn = AnimationController(vsync: this, duration: _kTurn);

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _sync();
  }

  @override
  void didUpdateWidget(_StatusIcon oldWidget) {
    super.didUpdateWidget(oldWidget);
    _sync();
  }

  void _sync() {
    final spin = widget.spin && !MediaQuery.disableAnimationsOf(context);
    if (spin && !_turn.isAnimating) {
      _turn.repeat();
    } else if (!spin && _turn.isAnimating) {
      _turn
        ..stop()
        ..value = 0;
    }
  }

  @override
  void dispose() {
    _turn.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => RotationTransition(
        // The arrows of [Icons.sync] point counter-clockwise: it turns their way.
        turns: ReverseAnimation(_turn),
        child: Icon(widget.icon, size: 21, color: widget.color),
      );
}
