import 'dart:async';

import 'package:core/core.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../../application/use_cases/record_dose_outcome_use_case.dart';
import '../../domain/entities/dose_event.dart';
import '../i18n/i18n.dart';
import '../providers.dart';
import '../widgets/dedup_banner.dart';

/// Today's scheduled doses sorted by time, each with take / skip / snooze
/// actions and a missed-dose banner. Route name `meds.today`.
///
/// Supports `?highlightDoseId=` (T035bm consumer side): when provided, the
/// matching dose slot is scrolled into view and briefly highlighted. The id
/// matches [TodayDose.slotId].
class TodayScreen extends ConsumerStatefulWidget {
  const TodayScreen({super.key, this.highlightDoseId});

  /// Slot id to scroll to + highlight, from a notification tap deep-link.
  final String? highlightDoseId;

  @override
  ConsumerState<TodayScreen> createState() => _TodayScreenState();
}

class _TodayScreenState extends ConsumerState<TodayScreen> {
  final _scrollController = ScrollController();
  final _itemKeys = <String, GlobalKey>{};
  String? _highlighted;

  @override
  void initState() {
    super.initState();
    _highlighted = widget.highlightDoseId;
  }

  @override
  void dispose() {
    _scrollController.dispose();
    super.dispose();
  }

  void _scrollToHighlight() {
    final id = _highlighted;
    if (id == null) return;
    // Looked up after the frame: on the first build the rows do not exist yet.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final ctx = _itemKeys[id]?.currentContext;
      if (ctx == null) return;
      Scrollable.ensureVisible(
        ctx,
        duration: Motion.transition,
        alignment: 0.2,
      );
      // Clear highlight after a moment so it acts as a transient cue.
      Future.delayed(const Duration(seconds: 3), () {
        if (mounted) setState(() => _highlighted = null);
      });
    });
  }

  @override
  Widget build(BuildContext context) {
    final dosesAsync = ref.watch(todayDosesProvider);
    final m = ref.watch(medicationsStringsProvider);

    return Scaffold(
      backgroundColor: AppColors.cream50,
      appBar: AppBar(
        title: Text(m.today.title),
        backgroundColor: AppColors.surface,
        elevation: 0,
        actions: const [
          Padding(
            padding: EdgeInsetsDirectional.only(end: 16),
            child: Center(child: SyncStatusBadge()),
          ),
        ],
      ),
      body: dosesAsync.when(
        loading: () => const BalsmLoadingIndicator(),
        error: (e, _) => BalsmErrorBanner(
          message: m.todayLoadError,
          onRetry: () => ref.invalidate(todayDosesProvider),
        ),
        data: (doses) {
          final hasMissed = doses.any((d) => d.event?.outcome == DoseOutcome.missed);
          // Schedule a scroll-to-highlight once the list is laid out.
          if (_highlighted != null) _scrollToHighlight();

          return RefreshIndicator(
            onRefresh: () async => ref.invalidate(todayDosesProvider),
            // Every row is built (a day's doses are few), so a deep-linked one
            // far down can be scrolled to; a short list can still be pulled.
            child: SingleChildScrollView(
              controller: _scrollController,
              physics: const AlwaysScrollableScrollPhysics(),
              padding: const EdgeInsets.symmetric(vertical: 8),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const DedupBanner(),
                  if (hasMissed) const _MissedBanner(),
                  if (doses.isEmpty)
                    Padding(
                      padding: const EdgeInsets.all(32),
                      child: Center(
                        child: Text(
                          m.todayEmpty,
                          style: TextStyle(color: ContrastPalette.of(context).textTertiary),
                        ),
                      ),
                    ),
                  ...doses.map((d) {
                    final key = _itemKeys.putIfAbsent(d.slotId, GlobalKey.new);
                    return Container(
                      key: key,
                      child: _DoseTile(
                        dose: d,
                        highlighted: _highlighted == d.slotId,
                        onTake: () => _record(d, DoseOutcome.taken),
                        onSkip: () => _record(d, DoseOutcome.skipped),
                        onSnooze: () => _record(
                          d,
                          DoseOutcome.snoozed,
                          snoozeUntil: DateTime.now().add(const Duration(minutes: 30)),
                        ),
                      ),
                    );
                  }),
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  Future<void> _record(
    TodayDose dose,
    DoseOutcome outcome, {
    DateTime? snoozeUntil,
  }) async {
    try {
      await ref.read(recordDoseOutcomeUseCaseProvider).call(
            medication: dose.medication,
            scheduledAt: dose.scheduledAt,
            outcome: outcome,
            snoozeUntil: snoozeUntil,
            seen: dose.log.standing,
          );
      ref.invalidate(todayDosesProvider);
      if (!mounted) return;
      // The row's buttons turn into a pill silently; say what was logged.
      final m = ref.read(medicationsStringsProvider);
      unawaited(
        SemanticsService.sendAnnouncement(
          View.of(context),
          '${dose.medication.name}, ${_DoseTile._label(m, outcome)}',
          Directionality.of(context),
        ),
      );
    } on Object catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(ref.read(medicationsStringsProvider).recordError)),
      );
    }
  }
}

class _DoseTile extends ConsumerWidget {
  const _DoseTile({
    required this.dose,
    required this.highlighted,
    required this.onTake,
    required this.onSkip,
    required this.onSnooze,
  });

  final TodayDose dose;
  final bool highlighted;
  final VoidCallback onTake;
  final VoidCallback onSkip;
  final VoidCallback onSnooze;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final m = ref.watch(medicationsStringsProvider);
    final med = dose.medication;
    final time = DateFormat('HH:mm').format(dose.scheduledAt);
    final outcome = dose.event?.outcome;
    // The row is read as one stop with its state in words — the pill's colour
    // and the violet tone say nothing to a screen reader. Take, skip and
    // snooze stay their own labelled buttons.
    final spoken = [
      med.name,
      if (med.doseAmount case final amount? when amount.isNotEmpty) amount,
      time,
      if (outcome == null) m.due else _label(m, outcome),
      if (med.isControlled) m.controlled,
    ].join(', ');

    return AnimatedContainer(
      duration: Motion.transition,
      margin: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
      decoration: BoxDecoration(
        color: highlighted ? AppColors.hueBlue50 : Colors.transparent,
        borderRadius: BorderRadius.circular(AppRadii.lg),
        border: highlighted ? Border.all(color: AppColors.hueBlue) : null,
      ),
      child: Row(
        children: [
          Expanded(
            child: Semantics(
              container: true,
              label: spoken,
              excludeSemantics: true,
              child: BalsmMedRow(
                name: med.name,
                dose: [
                  if (med.doseAmount case final amount? when amount.isNotEmpty) amount,
                  time,
                ].map((part) => isolated(part, Directionality.of(context))).join(' · '),
                tone: med.isControlled ? BalsmMedTone.controlled : BalsmMedTone.info,
                showDivider: false,
                trailing: dose.isPending
                    ? null
                    : BalsmPill(
                        label: _label(m, outcome!),
                        variant: _variant(outcome),
                        showDot: true,
                      ),
              ),
            ),
          ),
          if (dose.isPending) _Actions(onTake: onTake, onSkip: onSkip, onSnooze: onSnooze),
        ],
      ),
    );
  }

  static String _label(Messages m, DoseOutcome o) => switch (o) {
        DoseOutcome.taken => m.outcome.taken,
        DoseOutcome.skipped => m.outcome.skipped,
        DoseOutcome.missed => m.outcome.missed,
        DoseOutcome.snoozed => m.outcome.snoozed,
        DoseOutcome.correction => m.outcome.corrected,
      };

  static BalsmPillVariant _variant(DoseOutcome o) => switch (o) {
        DoseOutcome.taken => BalsmPillVariant.success,
        DoseOutcome.skipped => BalsmPillVariant.neutral,
        DoseOutcome.missed => BalsmPillVariant.danger,
        DoseOutcome.snoozed => BalsmPillVariant.warn,
        DoseOutcome.correction => BalsmPillVariant.info,
      };
}

class _Actions extends ConsumerWidget {
  const _Actions({
    required this.onTake,
    required this.onSkip,
    required this.onSnooze,
  });
  final VoidCallback onTake;
  final VoidCallback onSkip;
  final VoidCallback onSnooze;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final m = ref.watch(medicationsStringsProvider);
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        IconButton(
          onPressed: onSnooze,
          icon: const Icon(Icons.snooze, color: AppColors.warning),
          tooltip: m.snooze,
        ),
        IconButton(
          onPressed: onSkip,
          icon: const Icon(Icons.close, color: AppColors.ink500),
          tooltip: m.skip,
        ),
        IconButton(
          onPressed: onTake,
          icon: const Icon(Icons.check_circle, color: AppColors.hueMint),
          tooltip: m.take,
        ),
      ],
    );
  }
}

class _MissedBanner extends ConsumerWidget {
  const _MissedBanner();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final m = ref.watch(medicationsStringsProvider);
    return Container(
      margin: const EdgeInsetsDirectional.fromSTEB(16, 8, 16, 0),
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      decoration: BoxDecoration(
        color: AppColors.dangerBackground,
        borderRadius: BorderRadius.circular(AppRadii.control),
        border: Border.all(color: AppColors.danger),
      ),
      child: Row(
        children: [
          const Icon(Icons.error_outline, color: AppColors.danger, size: 20),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              m.missedBanner,
              style: const TextStyle(fontSize: FontSizes.bodySm, height: 1.4),
            ),
          ),
        ],
      ),
    );
  }
}
