import 'package:core/core.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../../domain/entities/dose_event.dart';
import '../../domain/value_objects/ids.dart';
import '../i18n/i18n.dart';
import '../providers.dart';

/// Timeline of a medication's dose history, colored by outcome:
/// taken = mint, skipped = neutral, missed = danger, snoozed = amber,
/// correction = info.
class DoseHistoryScreen extends ConsumerWidget {
  const DoseHistoryScreen({required this.medicationId, super.key});

  final MedicationId medicationId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final historyAsync = ref.watch(doseHistoryProvider(medicationId));
    final m = ref.watch(medicationsStringsProvider);

    return Scaffold(
      backgroundColor: AppColors.cream50,
      appBar: AppBar(
        title: Text(m.historyTitle),
        backgroundColor: AppColors.surface,
        elevation: 0,
      ),
      body: historyAsync.when(
        loading: () => const BalsmLoadingIndicator(),
        error: (e, _) => BalsmErrorBanner(
          message: m.historyLoadError,
          onRetry: () => ref.invalidate(doseHistoryProvider(medicationId)),
        ),
        data: (events) {
          if (events.isEmpty) {
            return Center(
              child: Padding(
                padding: const EdgeInsets.all(32),
                child: Text(
                  m.historyEmpty,
                  style: TextStyle(color: ContrastPalette.of(context).textTertiary),
                ),
              ),
            );
          }
          final isSynced = ref.watch(syncedDoseRulesProvider);
          final answered = events.map((e) => e.parentEventId).nonNulls.toSet();
          return ListView.builder(
            padding: const EdgeInsets.all(16),
            itemCount: events.length,
            itemBuilder: (_, i) => _TimelineTile(
              event: events[i],
              isFirst: i == 0,
              isLast: i == events.length - 1,
              isAnswered: isSynced && answered.contains(events[i].id),
              isDetailed: isSynced,
            ),
          );
        },
      ),
    );
  }
}

class _TimelineTile extends ConsumerWidget {
  const _TimelineTile({
    required this.event,
    required this.isFirst,
    required this.isLast,
    required this.isAnswered,
    required this.isDetailed,
  });

  final DoseEvent event;
  final bool isFirst;
  final bool isLast;

  /// Whether a later entry, or an undo, counts instead of it.
  final bool isAnswered;

  /// Whether it says when, and with what name and amount, it was logged, and
  /// calls an undo by its name.
  final bool isDetailed;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final m = ref.watch(medicationsStringsProvider);
    final color = _outcomeColor(event.outcome);
    // One stop per event: the outcome in words, its time and day; the
    // coloured dot and line are decoration.
    return MergeSemantics(
      child: IntrinsicHeight(
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            ExcludeSemantics(
              child: SizedBox(
                width: 24,
                child: Column(
                  children: [
                    Expanded(
                      child: Container(
                        width: 2,
                        color: isFirst ? Colors.transparent : AppColors.ink200,
                      ),
                    ),
                    Container(
                      width: 14,
                      height: 14,
                      decoration: BoxDecoration(color: color, shape: BoxShape.circle),
                    ),
                    Expanded(
                      child: Container(
                        width: 2,
                        color: isLast ? Colors.transparent : AppColors.ink200,
                      ),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 10),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Wrap(
                      spacing: 8,
                      runSpacing: 4,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        BalsmPill(
                          label: isDetailed && event.outcome == DoseOutcome.correction
                              ? m.outcome.undone
                              : _outcomeLabel(m, event.outcome),
                          variant: _outcomeVariant(event.outcome),
                          showDot: true,
                        ),
                        Text(
                          DateFormat('HH:mm').format(event.scheduledAt),
                          style: const TextStyle(
                            fontWeight: FontWeight.w600,
                            color: AppColors.textPrimary,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 4),
                    Text(
                      DateFormat('EEE, d MMM yyyy').format(event.scheduledAt),
                      style: TextStyle(fontSize: FontSizes.bodySm, color: ContrastPalette.of(context).textTertiary),
                    ),
                    // One dose can have two entries: when each was made, and the
                    // name and the amount in the plan of that day.
                    if (isDetailed)
                      Text(
                        [
                          m.loggedAt(DateFormat('HH:mm').format(event.recordedAt)),
                          if (event.loggedName case final name?) name,
                          if (event.loggedDose case final dose? when dose.isNotEmpty) dose,
                        ].map((part) => isolated(part, Directionality.of(context))).join(' · '),
                        style: TextStyle(fontSize: FontSizes.meta, color: ContrastPalette.of(context).textTertiary),
                      ),
                    if (event.outcome == DoseOutcome.snoozed && event.snoozeUntil != null)
                      Text(
                        m.snoozedUntil(DateFormat('HH:mm').format(event.snoozeUntil!)),
                        style: TextStyle(fontSize: FontSizes.meta, color: ContrastPalette.of(context).textTertiary),
                      ),
                    if (isAnswered)
                      Text(
                        m.noLongerCounts,
                        style: TextStyle(fontSize: FontSizes.meta, color: ContrastPalette.of(context).textTertiary),
                      ),
                    if (event.parentEventId != null && !(isDetailed && event.outcome == DoseOutcome.correction))
                      Text(
                        m.correction,
                        style: TextStyle(fontSize: FontSizes.meta, color: ContrastPalette.of(context).textTertiary),
                      ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

Color _outcomeColor(DoseOutcome o) => switch (o) {
      DoseOutcome.taken => AppColors.hueMint,
      DoseOutcome.skipped => AppColors.ink400,
      DoseOutcome.missed => AppColors.danger,
      DoseOutcome.snoozed => AppColors.warning,
      DoseOutcome.correction => AppColors.hueBlue,
    };

BalsmPillVariant _outcomeVariant(DoseOutcome o) => switch (o) {
      DoseOutcome.taken => BalsmPillVariant.success,
      DoseOutcome.skipped => BalsmPillVariant.neutral,
      DoseOutcome.missed => BalsmPillVariant.danger,
      DoseOutcome.snoozed => BalsmPillVariant.warn,
      DoseOutcome.correction => BalsmPillVariant.info,
    };

String _outcomeLabel(Messages m, DoseOutcome o) => switch (o) {
      DoseOutcome.taken => m.outcome.taken,
      DoseOutcome.skipped => m.outcome.skipped,
      DoseOutcome.missed => m.outcome.missed,
      DoseOutcome.snoozed => m.outcome.snoozed,
      DoseOutcome.correction => m.outcome.corrected,
    };
