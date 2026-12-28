import 'dart:async';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:core/core.dart';
import 'package:family/family.dart';
import 'package:flutter/semantics.dart' show SemanticsService;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';
import 'package:medications/medications.dart';
import 'package:self_report/self_report.dart';

import '../app_state.dart';
import '../flags.dart';
import '../kit.dart';
import '../maintenance/maintenance_guard.dart';
import '../own_sync/own_sync_controller.dart';
import '../own_sync/ui/own_sync_dose_warning.dart';
import '../own_sync/ui/own_sync_texts.dart';
import '../responsive.dart';
import '../routes.dart';
import '../vault/vault_blob.dart';
import '../widgets/dose_words.dart';
import 'check_in_draft.dart';
import 'checkin_shared.dart';
import 'metric_log.dart';
import 'quick_log.dart' show MemberLogBanner;

export 'checkin_shared.dart'
    show CheckInSteps, MoodCell, genderForSex, moodColors, painInfo, symptomIcons, symptomLabel;

// The 30pt taken / not-taken check.
const _doseCheckRadius = 9.0;

/// Opens the full daily check-in flow (report.jsx ReportFlow).
///
/// `.flow` fills the app body on a phone. From the medium window class it
/// becomes a centred card — `min(640px, 100% − 48px)` by
/// `min(820px, 100% − 48px)`, radius-xl, over the same scrim the sheets use
/// (app.css `@container app (min-width: 600px)`). It is the one screen the
/// expanded-class containment leaves alone: `.app-main > .flow { border: 0 }`.
void openCheckin(BuildContext context) {
  if (maintenancePaused(context)) return;
  final s = AppScope.of(context);
  if (MediaQuery.sizeOf(context).width < BalsmWindow.mediumMin) {
    Navigator.of(context, rootNavigator: true).push(
      MaterialPageRoute<void>(
        settings: const RouteSettings(name: 'checkin'),
        fullscreenDialog: true,
        builder: (_) => Directionality(textDirection: s.dir, child: ReportFlow(s: s)),
      ),
    );
    return;
  }
  showDialog<void>(
    routeSettings: const RouteSettings(name: 'checkin'),
    context: context,
    barrierColor: AppColors.scrim, // rgba(20,32,43,0.38)
    builder: (ctx) {
      final window = MediaQuery.sizeOf(ctx);
      return Directionality(
        textDirection: s.dir,
        child: Center(
          child: ConstrainedBox(
            constraints: BoxConstraints(
              maxWidth: math.min(BalsmWindow.modalMaxWLg, window.width - 48),
              maxHeight: math.min(820, window.height - 48),
            ),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(AppRadii.xl),
              child: ReportFlow(s: s),
            ),
          ),
        ),
      );
    },
  );
}

/// Full daily check-in wizard, on the real self-report module. Pages come
/// from [trackedCheckInMetricsProvider] (catalog defaults until the patient
/// can pick metrics) plus a medications page when the profile has meds.
///
/// Every metric page is the same one-metric log template used by quick-log.
class ReportFlow extends ConsumerStatefulWidget {
  const ReportFlow({required this.s, super.key, @visibleForTesting this.debugShowSummary = false});
  final PatientAppState s;

  /// Opens straight on the closing summary, so tests can reach it without
  /// saving a check-in to the on-device store.
  final bool debugShowSummary;
  @override
  ConsumerState<ReportFlow> createState() => _ReportFlowState();
}

class _ReportFlowState extends ConsumerState<ReportFlow> {
  int step = 0;
  late bool submitted = widget.debugShowSummary;
  bool saving = false;

  /// This check-in's [checkInDraftProvider] key: every step's capture, the
  /// skipped steps and the medication marks live there.
  final Object _form = Object();

  CheckInDraft get _draft => ref.read(checkInDraftProvider(_form));
  CheckInDraftNotifier get _drafts => ref.read(checkInDraftProvider(_form).notifier);

  // Refreshed each build from the reactive providers.
  List<Medication> _meds = const [];
  List<String> _steps = const [];

  /// Medicines that were logged as taken before this check-in was stored.
  Set<MedicationId> _doneBefore = const {};

  /// The day the check-in is for.
  DateTime get _day => DateUtils.dateOnly(_draft.recordedAt(DateTime.now()));

  /// What was taken that day, as far as it was read.
  List<TakenDose> _takenOnDay() => ref.read(takenDosesProvider(_day)).value ?? const [];

  /// Steps marked "I didn't measure this today", from the draft.
  Set<String> _skipped = const {};

  PatientAppState get s => widget.s;

  /// The family member this check-in is for, or null for the account holder.
  /// Refreshed each build; the copy then names the member instead of "you".
  FamilyMember? _member;

  // ── Product analytics: positions and counts only, never metric ids ──
  // Read once up front: `ref` cannot be used in dispose, where an abandoned
  // check-in is reported.
  late final AnalyticsLogger _analytics;
  final DateTime _openedAt = DateTime.now();
  bool _startLogged = false;

  void _trackStep() =>
      _analytics.logEvent(ProductEvent.checkInStepViewed, props: {'step': step, 'count': _steps.length});

  @override
  void initState() {
    super.initState();
    _analytics = ref.read(analyticsLoggerProvider);
  }

  @override
  void dispose() {
    if (_startLogged && !submitted) {
      _analytics.logEvent(ProductEvent.checkInAbandoned, props: {'step': step, 'count': _steps.length});
    }
    super.dispose();
  }

  String get cur => (step >= 0 && step < _steps.length) ? _steps[step] : '';

  /// Measurements the patient may simply not have taken today. The design
  /// offers `SkipRow` under blood pressure and glucose; weight is the same
  /// class of reading.
  static final Set<CheckInMetric> _skippable = {
    CheckInMetric.bloodPressure,
    CheckInMetric.glucose,
    CheckInMetric.weight,
    CheckInMetric.spo2,
  };

  /// Anything already typed is discarded ([CheckInDraft.toggleSkip]).
  void _toggleSkip(String id) => _drafts.toggleSkip(id);

  void next() {
    if (step < _steps.length - 1) {
      setState(() => step++);
      _trackStep();
      _announceStep();
    } else {
      unawaited(_finish());
    }
  }

  void back() {
    if (step > 0) {
      setState(() => step--);
      _trackStep();
      _announceStep();
    } else if (_draft.hasInput) {
      unawaited(_confirmLeave());
    } else {
      Navigator.pop(context);
    }
  }

  /// Leaving with entries asks first, as quick log does: Back used to drop a
  /// half-done check-in without a word.
  Future<void> _confirmLeave() async {
    final c = s.strings.checkin;
    final leave = await showAppSheet<bool>(
      context,
      name: 'checkin/leave',
      textDirection: s.dir,
      builder: (ctx) => Container(
        decoration: const BoxDecoration(
          color: AppColors.white,
          borderRadius: BorderRadius.vertical(top: Radius.circular(AppRadii.xl)),
        ),
        padding: const EdgeInsetsDirectional.fromSTEB(20, 22, 20, 20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(c.ql_discard_title, style: Typo.subhead(ar: s.rtl).copyWith(fontWeight: FontWeight.w700)),
            const SizedBox(height: 6),
            Text(
              c.ql_discard_body,
              style: Typo.bodySm(ar: s.rtl).copyWith(color: ContrastPalette.of(context).textSecondary, height: 1.5),
            ),
            const SizedBox(height: 18),
            PButton(
              c.ql_discard,
              variant: BtnVariant.danger,
              large: true,
              block: true,
              ar: s.rtl,
              onTap: () => Navigator.pop(ctx, true),
            ),
            const SizedBox(height: 10),
            PButton(
              c.ql_keep_editing,
              variant: BtnVariant.secondary,
              large: true,
              block: true,
              ar: s.rtl,
              onTap: () => Navigator.pop(ctx, false),
            ),
          ],
        ),
      ),
    );
    if (leave == true && mounted) Navigator.pop(context);
  }

  /// The page swaps in place, so a screen reader hears nothing move: say where
  /// the patient now is and what the step asks.
  void _announceStep() {
    final id = cur;
    final metric = CheckInMetric.fromId(id);
    final question = id == kMedsCheckInStepId
        ? switch (_member) {
            final m? => s.strings.checkin.m_q_med_t(m.shortName),
            null => s.strings.checkin.q_med_t(s.gender),
          }
        : metric == null
            ? ''
            : _question(metric).$1;
    final where = s.strings.checkin.a11y_step('${step + 1}', '${_steps.length}', checkInStepLabel(s, id));
    _announce('$where. $question');
  }

  void _announce(String message) =>
      unawaited(SemanticsService.sendAnnouncement(View.of(context), message, Directionality.of(context)));

  void _onCapture(String id, MetricLogCapture capture, {required bool valid}) =>
      _drafts.capture(id, capture, valid: valid);

  /// Persists the check-in on-device and records med marks as real dose events.
  /// Never logs the captured PHI.
  Future<void> _finish() async {
    if (saving) return;
    final userId = ref.read(currentUserIdProvider);
    if (userId == null) return;
    // Read up front: once the profile resolves, the check-in is stored even if
    // the flow closes on the way, and a closed flow cannot reach for ref.
    final draft = _draft;
    final steps = _steps;
    final save = ref.read(saveCheckInUseCaseProvider);
    final recordDose = ref.read(recordDoseOutcomeUseCaseProvider);
    final meds = _meds;
    final isSynced = ref.read(syncedDoseRulesProvider);
    _doneBefore = isSynced ? _takenOnDay().map((d) => d.medication.id).toSet() : const {};
    setState(() => saving = true);
    // `canFinish` already gates this button on the reactive
    // currentProfileIdProvider, but that read is a snapshot of whatever
    // activeProfileProvider has resolved so far — await its future directly
    // rather than re-reading the snapshot, so a signed-in tap never drops
    // the check-in if the ensure-profile future is still in flight.
    final profileId = await ref.read(activeProfileProvider.future);
    if (!mounted) return;
    if (profileId == null) {
      setState(() => saving = false);
      return;
    }

    String? photoRecordId;
    if (draft.photo case final photo?) {
      photoRecordId = await persistPhotoRecord(
        ref,
        bytes: Uint8List.fromList(photo),
        title: AppScope.of(context).strings.settings.add_photo,
      );
    }

    final now = DateTime.now();
    await save.call(
      draft.toCheckIn(id: CheckInId.uuid(), profile: profileId, steps: steps, now: now, photoRecordId: photoRecordId),
    );

    for (final med in meds) {
      final outcome = draft.medMarks[med.id.value];
      if (outcome == null) continue;
      await recordDose.call(
        medication: med,
        // A check-in for another day, or an earlier hour, logs its doses then.
        scheduledAt: isSynced ? draft.recordedAt(now) : now,
        outcome: outcome,
      );
    }

    if (!mounted) return;
    ref
      ..invalidate(medicationListProvider)
      ..invalidate(todayDosesProvider)
      ..invalidate(takenDosesProvider);
    setState(() {
      saving = false;
      submitted = true;
    });
    _announce(
      switch (_member) {
        final m? => s.strings.checkin.m_saved_t(m.shortName),
        null => s.strings.common.saved_t,
      },
    );
    _analytics.logEvent(
      ProductEvent.checkInCompleted,
      props: {
        'count': _steps.length,
        'duration_ms': DateTime.now().difference(_openedAt).inMilliseconds,
      },
    );
  }

  void _close(AppTab tab) {
    Navigator.pop(context);
    s.setTab(tab);
  }

  @override
  Widget build(BuildContext context) {
    _member = s.flags.isOn(AppFlags.motherChild) ? ref.watch(activeFamilyMemberProvider) : null;
    // One that was stopped, here or on another phone, is not asked about.
    _meds = (ref.watch(medicationListProvider).value ?? const []).where((m) => !m.isExpired()).toList();
    _steps = fullCheckInSteps(
      tracked: ref.watch(trackedCheckInMetricsProvider),
      hasMeds: _meds.isNotEmpty,
    );
    if (_steps.isEmpty) {
      _steps = fullCheckInSteps(
        tracked: CheckInMetric.defaultFullCheckup,
        hasMeds: _meds.isNotEmpty,
      );
    }
    if (step >= _steps.length) step = _steps.isEmpty ? 0 : _steps.length - 1;
    if (!_startLogged && _steps.isNotEmpty) {
      _startLogged = true;
      _analytics.logEvent(ProductEvent.checkInStarted, props: {'count': _steps.length});
      _trackStep();
    }

    if (submitted) return _Summary(state: this, draft: ref.watch(checkInDraftProvider(_form)));

    // Only what this frame shows, so a keypress in a step does not rebuild the
    // wizard; the watch also keeps the draft alive while the check-in is open.
    final current = cur;
    final view = ref.watch(
      checkInDraftProvider(_form)
          .select((d) => (canNext: d.canAdvance(current), hasInput: d.hasInput, skipped: d.skipped)),
    );
    _skipped = view.skipped;
    final isLast = step == _steps.length - 1;
    final profileId = ref.watch(currentProfileIdProvider);
    final canFinish = profileId != null && !saving;
    final enabled = isLast ? (canFinish && view.canNext) : view.canNext;

    // Android Back behaves like the header button: a step back, and at the
    // first step a prompt when something was entered.
    return PopScope(
      canPop: step == 0 && !view.hasInput,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) back();
      },
      child: Scaffold(
        backgroundColor: AppColors.cream50,
        body: ContentColumn(
          maxWidth: 480,
          child: Column(
            children: [
              const PadTop(),
              Padding(
                padding: const EdgeInsetsDirectional.fromSTEB(16, 6, 16, 8),
                child: Row(
                  children: [
                    RoundBtn(
                      icon: step == 0 ? LucideIcons.x : backArrow(context),
                      semanticLabel: step == 0 ? s.strings.common.a11y_close : s.strings.common.a11y_back,
                      ghost: true,
                      onTap: back,
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Semantics(
                        header: true,
                        child: Text(
                          s.strings.checkin.full_checkin,
                          style: Typo.heading(ar: s.rtl).copyWith(fontSize: FontSizes.subhead),
                        ),
                      ),
                    ),
                    const SizedBox(width: 12),
                    // `.meta.num { min-width: 38px }` — a floor, not a cap. A fixed
                    // width wrapped "1 of 3" onto two lines. The steps row under it
                    // reads the same position, with the step's name, when it shows.
                    ExcludeSemantics(
                      excluding: _steps.length > 1,
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(minWidth: 38),
                        child: Text(
                          '${step + 1} ${s.strings.common.step_of} ${_steps.length}',
                          textAlign: TextAlign.center,
                          maxLines: 1,
                          softWrap: false,
                          style: Typo.num(size: FontSizes.meta, color: ContrastPalette.of(context).textTertiary),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              // The DS Steps row replaces the old single progress bar.
              if (_steps.length > 1)
                Padding(
                  padding: const EdgeInsetsDirectional.fromSTEB(20, 0, 20, 22),
                  child: CheckInSteps(s: s, steps: _steps, current: step),
                ),
              // Whose check-in this is — Quick log's "Logging for {name}" banner.
              if (_member case final m?)
                Padding(
                  padding: const EdgeInsetsDirectional.fromSTEB(24, 0, 24, 0),
                  child: MemberLogBanner(s: s, member: m),
                ),
              Expanded(
                child: IndexedStack(
                  index: _steps.isEmpty ? 0 : step,
                  children: [
                    ..._steps.map(
                      (id) => SingleChildScrollView(
                        key: ValueKey(id),
                        padding: const EdgeInsetsDirectional.fromSTEB(24, 8, 24, 16),
                        child: _stepBody(id),
                      ),
                    ),
                  ],
                ),
              ),
              Container(
                padding: const EdgeInsetsDirectional.fromSTEB(24, 14, 24, 38),
                // `.flow-foot` reaches solid cream by 30% and stays there, so the
                // button never floats over half-transparent content.
                decoration: const BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    stops: [0, 0.3],
                    colors: [AppColors.creamClear, AppColors.cream50],
                  ),
                ),
                child: Opacity(
                  opacity: enabled ? 1 : 0.4,
                  child: PButton(
                    isLast ? (saving ? '…' : s.strings.common.finish) : s.strings.common.continue_,
                    large: true,
                    block: true,
                    accent: s.accent,
                    ar: s.rtl,
                    onTap: enabled ? next : null,
                    blockedReason: enabled ? null : s.strings.checkin.continue_blocked(s.gender),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  /// The design's per-step question copy (`q-title` / `q-help` in report.jsx).
  /// Vitals the wizard can capture but the design never storyboarded fall back
  /// to the shared "Your vitals" heading rather than shipping an untitled page.
  (String, String) _question(CheckInMetric metric) {
    final c = s.strings.checkin;
    if (_member case final m?) {
      final n = m.shortName;
      return switch (metric) {
        CheckInMetric.mood => (c.m_q_mood_t(n), c.m_q_mood_h(s.gender, n)),
        CheckInMetric.bloodPressure => (c.m_q_bp_t(n), c.q_bp_h(s.gender)),
        CheckInMetric.glucose => (c.m_q_glu_t(n), c.m_q_glu_h(s.gender)),
        CheckInMetric.pain || CheckInMetric.symptoms => (c.m_q_sym_t(n), c.m_q_sym_h(s.gender, n)),
        _ => (c.m_q_vitals_t(n), c.q_vitals_h(s.gender)),
      };
    }
    return switch (metric) {
      CheckInMetric.mood => (c.q_mood_t(s.gender), c.q_mood_h(s.gender)),
      CheckInMetric.bloodPressure => (c.q_bp_t, c.q_bp_h(s.gender)),
      CheckInMetric.glucose => (c.q_glu_t, c.q_glu_h(s.gender)),
      CheckInMetric.pain || CheckInMetric.symptoms => (c.q_sym_t, c.q_sym_h(s.gender)),
      _ => (c.q_vitals_t, c.q_vitals_h(s.gender)),
    };
  }

  Widget _title(String t, String h) => Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Semantics(header: true, child: Text(t, style: Typo.title(ar: s.rtl).copyWith(fontSize: FontSizes.title))),
          const SizedBox(height: 6),
          Text(h, style: Typo.body(ar: s.rtl).copyWith(color: ContrastPalette.of(context).textTertiary)),
          const SizedBox(height: 24),
        ],
      );

  Widget _stepBody(String id) {
    if (id == kMedsCheckInStepId) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (_member case final m?)
            _title(s.strings.checkin.m_q_med_t(m.shortName), s.strings.checkin.m_q_med_h(s.gender, m.shortName))
          else
            _title(s.strings.checkin.q_med_t(s.gender), s.strings.checkin.q_med_h(s.gender)),
          OwnSyncDoseWarning(s: s, margin: const EdgeInsetsDirectional.only(bottom: 16)),
          ..._meds.map((m) => _MedCheck(s: s, form: _form, medication: m, day: _day)),
        ],
      );
    }
    final metric = CheckInMetric.fromId(id);
    if (metric == null) return const SizedBox.shrink();
    final head = _question(metric);
    final skippable = _skippable.contains(metric);
    final skipped = skippable && _skipped.contains(id);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _title(head.$1, head.$2),
        MetricLog(
          metric: metric,
          s: s,
          host: MetricLogHost.embedded,
          subject: switch (_member) { final member? => genderForSex(member.sex), _ => null },
          onChanged: (capture, {required valid}) => _onCapture(id, capture, valid: valid),
          // `SkipRow` sits between the field card and the date/time group
          // (report.jsx), so it threads through the metric's own chrome.
          belowField: skippable ? _skipRow(id, skipped: skipped) : null,
        ),
      ],
    );
  }

  /// `SkipRow` — "I didn't measure this today" under a vital's field card.
  /// A checkbox to a screen reader: the circle icon alone does not say it is on.
  Widget _skipRow(String id, {required bool skipped}) => Padding(
        padding: const EdgeInsets.only(top: 14),
        child: Center(
          child: Semantics(
            checked: skipped,
            child: PButton(
              s.strings.meds.skip_q,
              icon: skipped ? LucideIcons.checkCircle2 : LucideIcons.circle,
              variant: BtnVariant.ghost,
              accent: s.accent,
              ar: s.rtl,
              onTap: () => _toggleSkip(id),
            ),
          ),
        ),
      );
}

/// One medication on the meds step: tap to mark it taken (again to clear),
/// or "Skip" to mark it skipped. The mark lives in the check-in's draft.
class _MedCheck extends ConsumerWidget {
  const _MedCheck({required this.s, required this.form, required this.medication, required this.day});
  final PatientAppState s;

  /// The check-in's [checkInDraftProvider] key.
  final Object form;
  final Medication medication;

  /// The day the check-in is for.
  final DateTime day;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final m = medication;
    final mark = ref.watch(checkInDraftProvider(form).select((d) => d.medMarks[m.id.value]));
    final taken = mark == DoseOutcome.taken;
    final skipped = mark == DoseOutcome.skipped;
    final amount = m.doseAmount ?? '';
    // What is logged already, so that one dose is not logged as two. Not
    // without own-cloud sync, where one phone knows of every dose.
    final day = ref.watch(syncedDoseRulesProvider)
        ? ref.watch(takenDosesProvider(this.day)).value ?? const <TakenDose>[]
        : const <TakenDose>[];
    final own = day.where((d) => d.medication.id == m.id);
    final asked = ref.watch(
      ownSyncProvider.select(
        (v) => v.reviews.where((r) => r.key.entity == 'medication' && r.key.itemId == m.id.value).firstOrNull,
      ),
    );
    final notes = [
      if (own.isNotEmpty) s.strings.meds.dose_done(s.doseTimes(own.map((d) => d.at))),
      ...own.map((d) => d.log).where((log) => log.isDisputed).map(s.differsNote),
      ...day.where((d) => d.medication.id != m.id && d.isNamedLike(m)).map(s.alikeNote),
      if (asked != null) s.askedThere(asked),
    ];
    final drafts = ref.read(checkInDraftProvider(form).notifier);
    final isAgain = ref.watch(checkInDraftProvider(form).select((d) => d.again.contains(m.id.value)));
    if (own.isNotEmpty && !isAgain) {
      return _MedDone(s: s, name: m.name, notes: notes, onAgain: () => drafts.askAgain(m.id.value));
    }
    // One checkbox per medication — its name, dose and whether it was skipped
    // in words — with "Skip" as its own button beside it.
    final spoken = [
      m.name,
      if (amount.isNotEmpty) amount,
      if (skipped) s.strings.meds.skipped,
      ...notes,
    ].join(s.strings.checkin.list_sep);
    // Large text: the skip control goes under the name, which keeps the
    // card's width — a medicine's name is never squeezed to a few letters.
    final large = BalsmWindow.isLargeText(context);
    final Widget skip = skipped
        ? ExcludeSemantics(child: Pill(s.strings.meds.skipped, ar: s.rtl))
        : Semantics(
            button: true,
            label: s.strings.meds.mark_skip,
            excludeSemantics: true,
            onTap: () => drafts.markSkipped(m.id.value),
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: () => drafts.markSkipped(m.id.value),
              child: MinTapTarget(
                child: Padding(
                  padding: const EdgeInsets.all(8),
                  child: Text(
                    s.strings.meds.mark_skip,
                    style: Typo.metaOf(context, ar: s.rtl).copyWith(fontWeight: FontWeight.w600),
                  ),
                ),
              ),
            ),
          );
    return Semantics(
      container: true,
      checked: taken,
      label: spoken,
      child: GestureDetector(
        onTap: () => drafts.toggleTaken(m.id.value),
        child: AnimatedOpacity(
          duration: Motion.base,
          curve: Motion.easeOut,
          opacity: skipped ? 0.6 : 1,
          child: AnimatedContainer(
            duration: Motion.base,
            curve: Motion.easeOut,
            margin: const EdgeInsets.only(bottom: 10),
            padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 16),
            decoration: BoxDecoration(
              color: taken ? AppColors.hueMint50 : AppColors.white,
              borderRadius: BorderRadius.circular(AppRadii.lg),
              border: Border.all(
                color: taken ? AppColors.hueMint : ContrastPalette.of(context).border,
                width: ContrastPalette.of(context).outline(1.5),
              ),
            ),
            child: Row(
              children: [
                ExcludeSemantics(
                  child: AnimatedContainer(
                    duration: Motion.base,
                    curve: Motion.easeOut,
                    width: 30,
                    height: 30,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: taken ? AppColors.hueMint : Colors.transparent,
                      borderRadius: BorderRadius.circular(_doseCheckRadius),
                      border: Border.all(
                        color: taken ? AppColors.hueMint : ContrastPalette.of(context).borderStrong,
                        width: ContrastPalette.of(context).outline(2),
                      ),
                    ),
                    child: taken ? const Icon(LucideIcons.check, size: 18, color: AppColors.white) : null,
                  ),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      ExcludeSemantics(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              m.name,
                              style: Typo.body(ar: s.rtl)
                                  .copyWith(fontWeight: FontWeight.w600, color: AppColors.textPrimary),
                            ),
                            if (amount.isNotEmpty)
                              Text(
                                s.isolate(amount),
                                style: Typo.bodySm(ar: s.rtl).copyWith(color: ContrastPalette.of(context).textTertiary),
                              ),
                            ...notes.map(
                              (n) => Text(n, style: Typo.bodySm(ar: s.rtl).copyWith(color: AppColors.textPrimary)),
                            ),
                          ],
                        ),
                      ),
                      if (large) skip,
                    ],
                  ),
                ),
                if (!large) skip,
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// A medicine that was logged as taken that day: done, with when it was, and
/// another dose only when it is asked for.
class _MedDone extends StatelessWidget {
  const _MedDone({required this.s, required this.name, required this.notes, required this.onAgain});
  final PatientAppState s;
  final String name;
  final List<String> notes;
  final VoidCallback onAgain;

  @override
  Widget build(BuildContext context) => Container(
        margin: const EdgeInsets.only(bottom: 10),
        padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
        decoration: BoxDecoration(
          color: AppColors.hueMint50,
          borderRadius: BorderRadius.circular(AppRadii.lg),
          border: Border.all(color: AppColors.hueMint, width: ContrastPalette.of(context).outline(1.5)),
        ),
        child: Row(
          children: [
            const ExcludeSemantics(child: Icon(LucideIcons.circleCheck, size: 26, color: AppColors.hueMint600)),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  MergeSemantics(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          name,
                          style:
                              Typo.body(ar: s.rtl).copyWith(fontWeight: FontWeight.w600, color: AppColors.textPrimary),
                        ),
                        ...notes.map(
                          (n) => Text(n, style: Typo.bodySm(ar: s.rtl).copyWith(color: AppColors.textPrimary)),
                        ),
                      ],
                    ),
                  ),
                  Semantics(
                    button: true,
                    label: '${s.strings.meds.dose_another} $name',
                    excludeSemantics: true,
                    onTap: onAgain,
                    child: GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      onTap: onAgain,
                      child: MinTapTarget(
                        child: Align(
                          alignment: AlignmentDirectional.centerStart,
                          widthFactor: 1,
                          child: Text(
                            s.strings.meds.dose_another,
                            style: Typo.bodySm(ar: s.rtl)
                                .copyWith(fontWeight: FontWeight.w700, color: AppColors.hueMintInk),
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      );
}

// ── Summary ──────────────────────────────────────────────────
class _Summary extends StatelessWidget {
  const _Summary({required this.state, required this.draft});
  final _ReportFlowState state;

  /// What the check-in held when it was stored.
  final CheckInDraft draft;
  @override
  Widget build(BuildContext context) {
    final s = state.s;
    final taken = state._meds
        .where((m) => draft.medMarks[m.id.value] == DoseOutcome.taken || state._doneBefore.contains(m.id))
        .length;
    final items = <(IconData, PillKind, String, String)>[
      ...state._steps.expand(
        (id) => [
          if (id == kMedsCheckInStepId)
            (
              LucideIcons.pill,
              PillKind.info,
              s.strings.meds.meds_today,
              '$taken/${state._meds.length} ${s.strings.meds.meds_taken}'
            )
          else if (draft.captures[id] case final c? when c.summary.isNotEmpty)
            (
              _summaryIcon(id).$1,
              _summaryIcon(id).$2,
              _summaryLabel(s, id),
              c.summary,
            ),
        ],
      ),
    ];
    return Scaffold(
      backgroundColor: AppColors.white,
      body: ContentColumn(
        maxWidth: 480,
        child: Column(
          children: [
            const PadTop(),
            Expanded(
              child: SingleChildScrollView(
                child: Column(
                  children: [
                    RiseIn(
                      child: Padding(
                        padding: const EdgeInsetsDirectional.fromSTEB(24, 30, 24, 8),
                        child: Column(
                          children: [
                            Container(
                              width: 88,
                              height: 88,
                              alignment: Alignment.center,
                              decoration: const BoxDecoration(color: AppColors.hueMint50, shape: BoxShape.circle),
                              child: const Icon(LucideIcons.check, size: 44, color: AppColors.hueMint600),
                            ),
                            const SizedBox(height: 18),
                            Semantics(
                              header: true,
                              child: Text(
                                switch (state._member) {
                                  final m? => s.strings.checkin.m_saved_t(m.shortName),
                                  null => s.strings.common.saved_t,
                                },
                                textAlign: TextAlign.center,
                                style: Typo.title(ar: s.rtl),
                              ),
                            ),
                            const SizedBox(height: 14),
                            SavedLocallyNote(s: s),
                          ],
                        ),
                      ),
                    ),
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 20),
                      child: Column(
                        children:
                            items.indexed.map((e) => _SummaryItem(s, e.$2, last: e.$1 == items.length - 1)).toList(),
                      ),
                    ),
                    const SizedBox(height: 16),
                  ],
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsetsDirectional.fromSTEB(24, 14, 24, 38),
              // Side by side; stacked at large text.
              child: AdaptiveRow(
                breakpoint: 0,
                gap: 12,
                children: [
                  PButton(
                    s.strings.checkin.view_trends,
                    variant: BtnVariant.secondary,
                    large: true,
                    block: true,
                    ar: s.rtl,
                    onTap: () => state._close(AppTab.trends),
                  ),
                  PButton(
                    s.strings.care.to_home,
                    large: true,
                    block: true,
                    accent: s.accent,
                    ar: s.rtl,
                    onTap: () => state._close(AppTab.home),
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

/// The "saved on this device" pill under the check-in's closing tick.
///
/// Its own widget so the overflow it used to cause can be pumped on its own:
/// the screen around it needs a half-finished check-in to reach.
///
/// The row is [MainAxisSize.min] so the pill hugs its label rather than
/// stretching across the screen, and the label is [Flexible] so that when the
/// label is wider than the screen — "Saved locally. Will sync when you
/// reconnect." wants more than the ~261pt a 360pt phone leaves it, and the
/// Arabic more again — the pill wraps instead of running off the right edge.
/// Without the Flexible the row asked for the full single-line width and the
/// hug became an overflow.
class SavedLocallyNote extends StatelessWidget {
  const SavedLocallyNote({required this.s, super.key});

  final PatientAppState s;

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
        decoration: BoxDecoration(color: AppColors.ink50, borderRadius: BorderRadius.circular(AppRadii.pill)),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(LucideIcons.cloudOff, size: 15, color: ContrastPalette.of(context).textTertiary),
            const SizedBox(width: 8),
            Flexible(
              child: Text(
                s.savedHereText,
                style: Typo.bodySm(ar: s.rtl).copyWith(color: ContrastPalette.of(context).textTertiary),
              ),
            ),
          ],
        ),
      );
}

(IconData, PillKind) _summaryIcon(String id) {
  final metric = CheckInMetric.fromId(id);
  if (metric == CheckInMetric.mood) return (LucideIcons.smile, PillKind.info);
  if (metric == CheckInMetric.bloodPressure) return (LucideIcons.activity, PillKind.violet);
  if (metric == CheckInMetric.glucose) return (LucideIcons.droplet, PillKind.success);
  if (metric == CheckInMetric.weight) return (LucideIcons.scale, PillKind.info);
  if (metric == CheckInMetric.spo2) return (LucideIcons.wind, PillKind.info);
  if (metric == CheckInMetric.heartRate) return (LucideIcons.heartPulse, PillKind.violet);
  if (metric == CheckInMetric.pain) return (LucideIcons.zap, PillKind.warn);
  if (metric == CheckInMetric.symptoms) return (LucideIcons.stethoscope, PillKind.neutral);
  return (LucideIcons.activity, PillKind.neutral);
}

String _summaryLabel(PatientAppState s, String id) {
  final metric = CheckInMetric.fromId(id);
  if (metric == CheckInMetric.mood) return s.strings.profile.m_mood;
  if (metric == CheckInMetric.bloodPressure) return s.strings.profile.m_bp;
  if (metric == CheckInMetric.glucose) return s.strings.profile.m_glucose;
  if (metric == CheckInMetric.weight) return s.strings.profile.m_weight;
  if (metric == CheckInMetric.spo2) return s.strings.profile.m_o2;
  if (metric == CheckInMetric.heartRate) return s.strings.profile.m_pulse;
  if (metric == CheckInMetric.pain) return s.strings.profile.m_pain;
  if (metric == CheckInMetric.symptoms) return s.strings.checkin.symptoms;
  return id;
}

class _SummaryItem extends StatelessWidget {
  const _SummaryItem(this.s, this.it, {required this.last});
  final PatientAppState s;
  final (IconData, PillKind, String, String) it;
  final bool last;

  @override
  Widget build(BuildContext context) {
    final c = switch (it.$2) {
      PillKind.info => (bg: AppColors.hueBlue50, fg: AppColors.hueBlue),
      PillKind.violet => (bg: AppColors.hueViolet50, fg: AppColors.hueViolet),
      PillKind.success => (bg: AppColors.hueMint50, fg: AppColors.hueMint600),
      PillKind.warn => (bg: AppColors.warningBackground, fg: AppColors.sun600),
      _ => (bg: AppColors.ink100, fg: AppColors.ink600),
    };
    // "Blood pressure, 118/76 mmHg" as one line, not two stray fragments.
    return MergeSemantics(
      child: Container(
        decoration: BoxDecoration(border: last ? null : const Border(bottom: BorderSide(color: AppColors.ink100))),
        padding: const EdgeInsets.symmetric(vertical: 15),
        child: Row(
          children: [
            IconSquare(it.$1, bg: c.bg, fg: c.fg, size: 40, iconSize: 20),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(it.$3, style: Typo.bodySm(ar: s.rtl).copyWith(color: ContrastPalette.of(context).textTertiary)),
                  Text(it.$4, style: Typo.subhead(ar: s.rtl).copyWith(fontSize: FontSizes.body)),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
