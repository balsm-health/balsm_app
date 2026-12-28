import 'dart:async';

import 'package:core/core.dart';
import 'package:core/own_sync.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../app_state.dart';
import '../own_sync_controller.dart';
import 'own_sync_now.dart';

/// What sync is doing now, how far it is, and Stop; after a stop, Carry on.
/// Empty when nothing runs.
class OwnSyncProgressCard extends ConsumerWidget {
  const OwnSyncProgressCard({required this.s, super.key});
  final PatientAppState s;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final (running, progress, isStopped, isOn) =
        ref.watch(ownSyncProvider.select((v) => (v.runningIn, v.progress, v.isStopped, v.isOn)));
    if (running == null && !(isStopped && isOn)) return const SizedBox.shrink();
    final t = s.strings.own_sync;
    final controller = ref.read(ownSyncProvider.notifier);
    final step = switch (progress?.step) {
      SyncStep.looking => t.pr_looking,
      SyncStep.reading => t.pr_reading,
      SyncStep.adding => t.pr_adding,
      SyncStep.sending => t.pr_sending,
      SyncStep.sendingFiles => t.pr_files_up,
      SyncStep.fetchingFiles => t.pr_files_down,
      null => t.st_syncing,
    };
    final total = progress?.total ?? 0;
    final count = total == 0 ? null : t.pr_count(progress!.done, total);
    return Container(
      margin: const EdgeInsetsDirectional.only(top: 14),
      padding: const EdgeInsetsDirectional.fromSTEB(14, 10, 10, 10),
      decoration: BoxDecoration(color: s.accent.bg, borderRadius: BorderRadius.circular(AppRadii.lg)),
      child: Row(
        children: [
          Expanded(
            child: running == null
                ? LiveMessage(
                    message: t.pr_stopped,
                    child: Text(t.pr_stopped, style: Typo.bodySm(ar: s.rtl).copyWith(color: AppColors.textPrimary)),
                  )
                : Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      // The step is spoken when it changes, the count is not:
                      // it would never stop talking.
                      LiveMessage(
                        message: step,
                        child: Semantics(
                          value: count,
                          child: Text(
                            step,
                            style: Typo.bodySm(ar: s.rtl)
                                .copyWith(fontWeight: FontWeight.w600, color: AppColors.textPrimary),
                          ),
                        ),
                      ),
                      const SizedBox(height: 8),
                      ExcludeSemantics(
                        child: LinearProgressIndicator(
                          value: total == 0 ? null : progress!.done / total,
                          minHeight: 6,
                          color: s.accent.main,
                          backgroundColor: AppColors.white,
                          borderRadius: BorderRadius.circular(AppRadii.pill),
                        ),
                      ),
                      const SizedBox(height: 6),
                      ExcludeSemantics(
                        child: Text(count ?? '', style: Typo.meta(ar: s.rtl).copyWith(color: AppColors.textSecondary)),
                      ),
                      Text(t.pr_use, style: Typo.meta(ar: s.rtl).copyWith(color: AppColors.textSecondary)),
                    ],
                  ),
          ),
          const SizedBox(width: 10),
          Semantics(
            identifier: running == null ? 'ownSync.carryOn' : 'ownSync.stop',
            container: true,
            button: true,
            label: running == null ? t.pr_go_on : t.pr_stop_a11y,
            onTap: running == null ? () => unawaited(syncNowAsking(context, ref, s)) : controller.stop,
            excludeSemantics: true,
            child: PButton(
              running == null ? t.pr_go_on : t.pr_stop,
              variant: BtnVariant.secondary,
              accent: s.accent,
              ar: s.rtl,
              onTap: running == null ? () => unawaited(syncNowAsking(context, ref, s)) : controller.stop,
            ),
          ),
        ],
      ),
    );
  }
}
