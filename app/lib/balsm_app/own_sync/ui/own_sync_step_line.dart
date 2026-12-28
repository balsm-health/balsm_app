import 'package:core/core.dart';
import 'package:core/own_sync.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../app_state.dart';
import '../own_sync_controller.dart';

/// What sync is doing now and how far it is, in words. Only where the patient
/// is asked to wait: everywhere else it runs unseen, as designed.
class OwnSyncStepLine extends ConsumerWidget {
  const OwnSyncStepLine({required this.s, super.key});
  final PatientAppState s;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final progress = ref.watch(ownSyncProvider.select((v) => v.progress));
    final t = s.strings.own_sync;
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
    // The step is spoken when it changes, the count is not: it would never
    // stop talking.
    return LiveMessage(
      message: step,
      child: Semantics(
        label: step,
        value: count,
        excludeSemantics: true,
        child: Text(
          [step, count].nonNulls.join(' · '),
          style: Typo.bodySm(ar: s.rtl).copyWith(fontWeight: FontWeight.w600, color: AppColors.textPrimary),
        ),
      ),
    );
  }
}
