import 'dart:async';

import 'package:core/core.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../backup_actions.dart';
import '../backup_format.dart';
import '../i18n/i18n.dart';
import 'backup_ui.dart';

/// What the card is doing now, apart from the recorded check: [nothing] is
/// a check that found no backup of this phone to open.
enum _Run { idle, checking, failed, nothing }

/// The card's own view state: a check in flight or one that could not be
/// made, and whether this card made the last check (so it says "just now").
typedef _HealthUi = ({_Run run, bool checkedNow});

/// "Your backup can be restored" (`backup.jsx` BkHealth, frames 4.1–4.3), on
/// the cloud that holds the backup: the last check that the backup opens
/// ([backupHealthCheckProvider]), Check now ([BackupService.checkHealth]),
/// and Back up now when the last check found a problem.
///
/// A check that cannot be made (offline, cloud unavailable) keeps the last
/// result and says only that it could not check; the error is never shown.
///
/// Never a silent no-op: while backups are paused, while another phone writes
/// the backup, or before this phone has made a backup (and none was checked),
/// there is nothing of this phone's to check, so the card says why and offers
/// no Check now. A Check now that finds no backup says so too.
class BackupHealthCard extends ConsumerStatefulWidget {
  const BackupHealthCard({required this.m, super.key});

  final Messages m;

  @override
  ConsumerState<BackupHealthCard> createState() => _BackupHealthCardState();
}

class _BackupHealthCardState extends ConsumerState<BackupHealthCard> {
  // Not setState: view state lives in a listenable (CODING_STANDARDS §7).
  final _ui = ValueNotifier<_HealthUi>((run: _Run.idle, checkedNow: false));

  @override
  void dispose() {
    _ui.dispose();
    super.dispose();
  }

  Future<void> _check() async {
    if (_ui.value.run == _Run.checking) return;
    final service = ref.read(backupServiceProvider);
    _ui.value = (run: _Run.checking, checkedNow: _ui.value.checkedNow);
    try {
      final check = await service.checkHealth();
      if (!mounted) return;
      ref.invalidate(backupHealthCheckProvider);
      _ui.value =
          check == null ? (run: _Run.nothing, checkedNow: _ui.value.checkedNow) : (run: _Run.idle, checkedNow: true);
    } on Object {
      if (!mounted) return;
      _ui.value = (run: _Run.failed, checkedNow: _ui.value.checkedNow);
    }
  }

  /// "Back up now" after a failed check: a fresh copy, then a new check so
  /// the card says what the new copy is like.
  Future<void> _backUpNow() async {
    await BackupActions(context, ref, widget.m).backUpNow();
    if (mounted) await _check();
  }

  @override
  Widget build(BuildContext context) {
    final m = widget.m;
    final last = ref.watch(backupHealthCheckProvider).value;
    final (state, backedUp) = ref.watch(syncStatusProvider.select((s) => (s.state, s.lastSyncedAt != null)));
    // Why there is nothing of this phone's to check, or null when there is.
    final nothingWhy = switch (state) {
      SyncState.paused => m.healthNothingPaused,
      // Another phone writes the backup now: it is not this phone's to check.
      SyncState.ownedElsewhere => m.healthNothingOther,
      _ when !backedUp && last == null => m.healthNothingYet,
      _ => null,
    };
    return ValueListenableBuilder<_HealthUi>(
      valueListenable: _ui,
      builder: (context, ui, _) {
        final checking = ui.run == _Run.checking;
        // Nothing of this phone's to check: say why, offer no Check now.
        final idleWhy = checking ? null : nothingWhy;
        final bad = !checking && idleWhy == null && last != null && !last.restorable;
        final (IconData icon, BackupTone tone) = switch (last) {
          _ when checking => (LucideIcons.loaderCircle, BackupTone.accent),
          _ when idleWhy != null => (LucideIcons.shieldQuestionMark, BackupTone.neutral),
          _ when bad => (LucideIcons.shieldAlert, BackupTone.danger),
          null => (LucideIcons.shieldQuestionMark, BackupTone.neutral),
          _ => (LucideIcons.shieldCheck, BackupTone.ok),
        };
        final (String title, String body) = switch (last) {
          _ when checking => (m.healthCheckingTitle, m.healthCheckingBody),
          _ when idleWhy != null => (m.healthNeverTitle, idleWhy),
          // A Check now that found no backup of this phone says so.
          null when ui.run == _Run.nothing => (m.healthNeverTitle, m.healthNothingYet),
          null => (m.healthNeverTitle, m.healthNeverBody),
          final l when bad => (m.healthBadTitle, m.healthBadBody(formatBackupDay(m, l.at))),
          final l => (m.healthOkTitle, ui.checkedNow ? m.healthOkNow : m.healthOkOn(formatBackupDay(m, l.at))),
        };
        return Semantics(
          identifier: 'backup.health',
          container: true,
          liveRegion: true,
          child: Container(
            padding: const EdgeInsetsDirectional.all(14),
            decoration: BoxDecoration(
              color: AppColors.surface,
              borderRadius: BorderRadius.circular(AppRadii.lg),
              border: Border.all(color: AppColors.border),
            ),
            child: Row(
              children: [
                ExcludeSemantics(
                  child: Container(
                    width: 38,
                    height: 38,
                    decoration: BoxDecoration(
                      color: tone.background,
                      borderRadius: BorderRadius.circular(AppRadii.control),
                    ),
                    child: Icon(icon, size: 19, color: tone.ink),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        title,
                        style: const TextStyle(
                          fontSize: FontSizes.bodySm,
                          fontWeight: FontWeight.w600,
                          color: AppColors.textPrimary,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        body,
                        style: const TextStyle(fontSize: FontSizes.meta, height: 1.45, color: AppColors.textTertiary),
                      ),
                      if (ui.run == _Run.failed) ...[
                        const SizedBox(height: 4),
                        Text(
                          m.healthCouldNotCheck,
                          style: const TextStyle(fontSize: FontSizes.meta, height: 1.45, color: AppColors.warningInk),
                        ),
                      ],
                      // A Check now that found no backup, under an earlier
                      // result (with none, the body already says it).
                      if (ui.run == _Run.nothing && last != null && idleWhy == null) ...[
                        const SizedBox(height: 4),
                        Text(
                          m.healthNothingYet,
                          style: const TextStyle(fontSize: FontSizes.meta, height: 1.45, color: AppColors.warningInk),
                        ),
                      ],
                    ],
                  ),
                ),
                if (!checking && idleWhy == null) ...[
                  const SizedBox(width: 10),
                  if (bad)
                    Semantics(
                      identifier: 'backup.healthBackUpNow',
                      container: true,
                      child: PButton(m.backupNow, size: BtnSize.sm, onTap: () => unawaited(_backUpNow())),
                    )
                  else
                    Semantics(
                      identifier: 'backup.healthCheck',
                      container: true,
                      child: PButton(
                        m.healthCheckNow,
                        size: BtnSize.sm,
                        variant: BtnVariant.soft,
                        onTap: () => unawaited(_check()),
                      ),
                    ),
                ],
              ],
            ),
          ),
        );
      },
    );
  }
}
