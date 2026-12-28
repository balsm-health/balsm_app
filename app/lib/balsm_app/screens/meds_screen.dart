import 'dart:async';
import 'package:core/core.dart';
import 'package:core/own_sync.dart' show SyncReview;
import 'package:family/family.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';
import 'package:medications/medications.dart';
import 'package:prescriptions/prescriptions.dart';

import '../app_state.dart';
import '../flags.dart';
import '../kit.dart';
import '../maintenance/maintenance_guard.dart';
import '../own_sync/own_sync_controller.dart';
import '../own_sync/ui/own_sync_dose_warning.dart';
import '../own_sync/ui/own_sync_people.dart';
import '../own_sync/ui/own_sync_review_card.dart';
import '../own_sync/ui/own_sync_same_medicine.dart';
import '../responsive.dart';
import '../routes.dart';
import '../storage_target.dart';
import '../widgets/data_loc_pill.dart';
import '../widgets/delete_kit.dart';
import '../widgets/dose_words.dart';
import '../widgets/entry_attribution.dart';
import '../widgets/med_changed_question.dart';
import '../widgets/med_plan_form.dart';
import 'family/profile_bar.dart';

/// Medications tab (home.jsx MedsScreen).
///
/// Ported onto the REAL medications module: the med list + today's doses come
/// from the on-device (SQLCipher) DAO for [currentUserIdProvider]; add-med and
/// dose actions (taken / skip / snooze) go through the module use-cases and
/// invalidate-after-write. Signed out → empty/disabled, no crash. PHI (drug
/// names/doses) never leaves the device.
///
/// Each dose row deletes its medication through the shared [DeleteKit]
/// (swipe, `⋮`, Select). Deleting ends the medication (its dose history
/// stays), so every dose row of it leaves today's schedule.
///
/// Also hosts the FR-023 / gap-G9 timezone-shift confirm modal: on app
/// foreground it compares the device timezone to the last-seen one and, if it
/// changed, asks whether to recompute dose times before rebuilding.
class MedsScreen extends ConsumerStatefulWidget {
  const MedsScreen({super.key});
  @override
  ConsumerState<MedsScreen> createState() => _MedsScreenState();
}

class _MedsScreenState extends ConsumerState<MedsScreen> with DeleteKit<MedsScreen, MedicationId> {
  // Opened again on another day, or after the clock was changed: today's
  // doses are other ones.
  late final AppLifecycleListener _lifecycle;

  @override
  void initState() {
    super.initState();
    _lifecycle = AppLifecycleListener(onResume: _reload);
  }

  @override
  void dispose() {
    _lifecycle.dispose();
    super.dispose();
  }

  void _reload() => ref
    ..invalidate(todayDosesProvider)
    ..invalidate(weekAdherenceProvider)
    ..invalidate(medicationListProvider);

  // ── Real writes (on-device only; nothing sent to the cloud) ──────────────

  Future<void> _recordDose(TodayDose dose, DoseOutcome outcome) async {
    final userId = ref.read(currentUserIdProvider);
    if (userId == null) return;
    await ref.read(recordDoseOutcomeUseCaseProvider).call(
          medication: dose.medication,
          scheduledAt: dose.scheduledAt,
          outcome: outcome,
          snoozeUntil: outcome == DoseOutcome.snoozed ? DateTime.now().add(const Duration(minutes: 15)) : null,
          seen: dose.log.standing,
        );
    if (!mounted) return;
    _reload();
    // The row's pill changes silently; say what was logged.
    final m = AppScope.of(context).strings.meds;
    final word = switch (outcome) {
      DoseOutcome.taken => m.taken,
      DoseOutcome.skipped => m.dose_skipped,
      DoseOutcome.snoozed => m.dose_snoozed,
      DoseOutcome.missed => m.dose_missed,
      DoseOutcome.correction => null,
    };
    if (word != null) _announce('${dose.name}, $word');
  }

  Future<void> _undoDose(TodayDose dose) async {
    if (dose.log.standing.length > 1 && !await _asksToUndoAll(dose.log.standing.length)) return;
    await ref.read(recordDoseOutcomeUseCaseProvider).undo(dose.medication, dose.log.standing);
    if (!mounted) return;
    _reload();
    _announce('${dose.name}, ${AppScope.of(context).strings.meds.dose_undone}');
  }

  /// Undoing what two phones logged makes the dose due again: it is asked
  /// first.
  Future<bool> _asksToUndoAll(int count) async {
    final s = AppScope.of(context);
    final isSure = await showAppSheet<bool>(
      context,
      name: 'meds/dose_undo_all',
      textDirection: s.dir,
      builder: (_) => _UndoAllSheet(s: s, count: count),
    );
    return (isSure ?? false) && mounted;
  }

  Future<void> _wasOneDose(TodayDose dose) async {
    await ref.read(recordDoseOutcomeUseCaseProvider).wasOneDose(dose.medication, dose.log.standing);
    if (!mounted) return;
    _reload();
    _announce('${dose.name}, ${AppScope.of(context).strings.meds.dose_one}');
  }

  void _announce(String message) =>
      unawaited(SemanticsService.sendAnnouncement(View.of(context), message, AppScope.of(context).dir));

  Future<MedicationEditQuestion?> _addMedication(UserId userId, Medication med) async {
    await ref.read(addMedicationUseCaseProvider(userId)).call(med);
    if (mounted) _reload();
    return null;
  }

  Future<MedicationEditQuestion?> _editMedication(UserId userId, Medication med, Medication? since) async {
    final question = await ref.read(editMedicationUseCaseProvider(userId)).call(med, since: since);
    if (mounted) _reload();
    return question;
  }

  /// Asks before ending [meds]; nothing changes on Cancel.
  void _askDelete(UserId userId, List<Medication> meds) {
    if (meds.isEmpty) return;
    final s = AppScope.of(context);
    final m = s.strings.meds;
    final one = meds.length == 1 ? meds.single : null;
    final what = one?.name ?? m.med_count(meds.length);
    unawaited(
      confirmDelete(
        title: s.strings.common.del_title(what),
        body: one != null ? m.med_del_body_one : m.med_del_body_n,
        done: what,
        onConfirmed: () async {
          final delete = ref.read(deleteMedicationUseCaseProvider(userId));
          for (final med in meds) {
            await delete(med.id);
          }
          if (!mounted) return;
          ref
            ..invalidate(todayDosesProvider)
            ..invalidate(medicationListProvider);
        },
      ),
    );
  }

  // ── UI actions ───────────────────────────────────────────────────────────

  /// Taken / snooze / skip for a pending dose; for a logged one what was
  /// logged, and undo. Both: the history, and Edit medication. Without
  /// own-cloud sync a logged dose goes straight to Edit.
  Future<void> _openDoseActions(UserId userId, TodayDose dose, {required bool isSynced, SyncReview? asked}) async {
    if (!isSynced && !dose.isPending) return _openEditMedication(userId, dose.medication);
    final s = AppScope.of(context);
    final picked = await showAppSheet<Object>(
      context,
      name: 'meds/dose_actions',
      textDirection: s.dir,
      builder: (_) => _DoseActionSheet(s: s, dose: dose, isSynced: isSynced, asked: asked),
    );
    if (picked is DoseOutcome) await _recordDose(dose, picked);
    if (picked == _DoseActionSheet.undo) await _undoDose(dose);
    if (picked == _DoseActionSheet.one) await _wasOneDose(dose);
    if (picked == _DoseActionSheet.edit && mounted) await _openEditMedication(userId, dose.medication);
    if (picked == _DoseActionSheet.history && mounted) await _openHistory(dose.medication.id);
  }

  Future<void> _openHistory(MedicationId id) => Navigator.of(context).push<void>(
        MaterialPageRoute(
          settings: const RouteSettings(name: 'meds/dose_history'),
          builder: (_) => DoseHistoryScreen(medicationId: id),
        ),
      );

  /// Edit medication (prescriptions.jsx AddMedSheet with `initial`).
  Future<void> _openEditMedication(UserId userId, Medication med) async {
    if (maintenancePaused(context)) return;
    final s = AppScope.of(context);
    await showAppSheet<void>(
      context,
      name: 'meds/edit',
      size: SheetSize.lg,
      textDirection: s.dir,
      builder: (_) => _AddMedSheet(
        s: s,
        userId: userId,
        initial: med,
        onSave: (edited, since) => _editMedication(userId, edited, since),
      ),
    );
  }

  Future<void> _openAddMedication(UserId userId) async {
    if (maintenancePaused(context)) return;
    final s = AppScope.of(context);
    await showAppSheet<void>(
      context,
      name: 'meds/add',
      size: SheetSize.lg,
      textDirection: s.dir,
      builder: (_) => _AddMedSheet(s: s, userId: userId, onSave: (med, _) => _addMedication(userId, med)),
    );
  }

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    final userId = ref.watch(currentUserIdProvider);
    final profileId = ref.watch(currentProfileIdProvider)?.value;
    // Mother & Child: a family member is the active profile, so the tab reads
    // as theirs (home-base-mc.jsx MedsScreen `member`).
    final member = s.flags.isOn(AppFlags.motherChild) ? ref.watch(activeFamilyMemberProvider) : null;
    final doses = ref.watch(todayDosesProvider).value ?? const <TodayDose>[];
    // A deleted medication is ended, not removed, so count the current ones.
    final medCount =
        (ref.watch(medicationListProvider).value ?? const <Medication>[]).where((m) => !m.isExpired()).length;
    // Each medication once, in schedule order — what Select can tick.
    final scheduled = Map.fromEntries(doses.map((d) => MapEntry(d.medication.id, d.medication))).values.toList();
    // Two plans of one medicine, from two phones: asked here too, above the
    // doses, and said on each of its rows.
    final cloudId = ref.watch(ownSyncPeopleProvider).where((p) => p.profile == profileId).firstOrNull?.cloudId;
    final asked = ref
        .watch(ownSyncProvider)
        .reviews
        .where((r) => r.key.entity == 'medication' && r.profile == cloudId)
        .toList(growable: false);
    final askedOf = Map.fromEntries(asked.map((r) => MapEntry(r.key.itemId, r)));
    final isSynced = ref.watch(syncedDoseRulesProvider);
    // The prescriptions row counts *prescriptions* still in force — not meds.
    final activeRxCount =
        (ref.watch(prescriptionListProvider).value ?? const <Prescription>[]).where((rx) => rx.isActive()).length;

    // Group today's doses into morning (< 12:00) / evening for the two cards.
    final morning = doses.where((d) => d.scheduledAt.hour < 12).toList();
    final evening = doses.where((d) => d.scheduledAt.hour >= 12).toList();
    final groups = [
      ('morning', LucideIcons.sunrise, morning),
      ('evening', LucideIcons.moon, evening),
    ];

    // Adherence over the last 7 calendar days (design MedsScreen `last_7d`).
    final week = ref.watch(weekAdherenceProvider).value;
    final total = week?.scheduled ?? 0;
    final adherence = week?.ratio ?? 0.0;
    final adherencePct = week?.percent ?? 0;
    // Large text: side-by-side pieces (the header's storage pill, the ring
    // beside its words, a count pill) go onto their own lines, so the words
    // keep the width to wrap in rather than splitting mid-word.
    final large = BalsmWindow.isLargeText(context);
    final actions = [
      if (userId != null && scheduled.isNotEmpty) kitSelectButton(),
      // Add medication — disabled (hidden) when signed out.
      if (userId != null)
        RoundBtn(
          icon: LucideIcons.plus,
          semanticLabel: s.strings.meds.med_add_title,
          identifier: 'meds.add',
          iconSize: 20,
          onTap: () => _openAddMedication(userId),
        ),
    ];
    final rxCount = Pill('$activeRxCount ${s.strings.meds.rx_active.toLowerCase()}', kind: PillKind.success, ar: s.rtl);

    return PopScope(
      canPop: !selecting,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop && selecting) endSelect();
      },
      child: ContentColumn(
        maxWidth: 720,
        child: Stack(
          children: [
            ListView(
              padding: EdgeInsets.zero,
              children: [
                const PadTop(),
                if (selecting)
                  kitSelectAppBar(scheduled.map((m) => m.id))
                else
                  AppBarRow(
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            RouteTitle(
                              child: Text(
                                s.strings.meds.medications,
                                style: Typo.heading(ar: s.rtl).copyWith(fontSize: FontSizes.heading),
                              ),
                            ),
                            const SizedBox(height: 2),
                            // A node of its own, read after the title: on its
                            // own it merged into the row and was read first.
                            Semantics(
                              container: true,
                              child: Text(
                                member == null ? s.strings.meds.regimen : s.strings.meds.regimen_of(member.shortName),
                                style: Typo.bodySm(ar: s.rtl).copyWith(color: ContrastPalette.of(context).textTertiary),
                              ),
                            ),
                            // Large text: the storage pill and the actions go
                            // under the title, which keeps the row's width.
                            if (large) ...[
                              const SizedBox(height: 6),
                              Wrap(
                                spacing: 8,
                                runSpacing: 8,
                                crossAxisAlignment: WrapCrossAlignment.center,
                                children: [const DataLocPill(category: DataCategory.meds), ...actions],
                              ),
                            ],
                          ],
                        ),
                      ),
                      if (!large) ...[
                        // Icon only: this header already holds Select and Add.
                        const DataLocPill(category: DataCategory.meds, compact: true),
                        const SizedBox(width: 8),
                        ...actions.indexed.expand((e) => [if (e.$1 > 0) const SizedBox(width: 8), e.$2]),
                      ],
                    ],
                  ),
                // Mother & Child: whose medicines these are (records-mc.jsx).
                if (s.flags.isOn(AppFlags.motherChild)) const ProfileBar(family: true),

                // Adherence (last 7 days). Gradient card from the Claude Design.
                // The member's tab shows neither this nor the prescriptions row.
                if (member == null) ...[
                  _AdherenceSummary(
                    s: s,
                    taken: week?.taken ?? 0,
                    total: total,
                    onTrack: total > 0 && adherencePct >= 80,
                    child: Container(
                      margin: const EdgeInsetsDirectional.fromSTEB(20, 4, 20, 16),
                      padding: const EdgeInsets.all(20),
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(AppRadii.lg),
                        border: Border.all(color: AppColors.hueMint50),
                        gradient: const LinearGradient(
                          begin: AlignmentDirectional.topStart,
                          end: AlignmentDirectional.bottomEnd,
                          stops: [0.0, 0.65],
                          colors: [AppColors.hueMint50, AppColors.white],
                        ),
                        boxShadow: AppShadows.sm,
                      ),
                      child: Flex(
                        direction: large ? Axis.vertical : Axis.horizontal,
                        crossAxisAlignment: large ? CrossAxisAlignment.start : CrossAxisAlignment.center,
                        spacing: large ? 12 : 18,
                        children: [
                          RingProgress(
                            progress: adherence,
                            size: 68,
                            color: AppColors.hueMint,
                            label: '$adherencePct%',
                            labelStyle: Typo.num(size: FontSizes.bodyLg, weight: FontWeight.w700),
                          ),
                          // Fills the row beside the ring; under it at large text.
                          Flexible(
                            flex: large ? 0 : 1,
                            fit: FlexFit.tight,
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  s.strings.meds.adherence,
                                  style: Typo.subhead(ar: s.rtl).copyWith(fontWeight: FontWeight.w700),
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  s.strings.meds.last_7d,
                                  style:
                                      Typo.bodySm(ar: s.rtl).copyWith(color: ContrastPalette.of(context).textTertiary),
                                ),
                                const SizedBox(height: 8),
                                if (total > 0 && adherencePct >= 80)
                                  Pill(s.strings.home.on_track, kind: PillKind.success, ar: s.rtl),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),

                  // Prescriptions link (navigates to the separate rx tab).
                  Semantics(
                    button: true,
                    child: PCard(
                      margin: const EdgeInsets.symmetric(horizontal: 20),
                      padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 15),
                      onTap: () => s.setTab(AppTab.prescriptions),
                      child: Row(
                        children: [
                          // A glyph beside the words; at large text the words
                          // get its room.
                          if (!large) ...[
                            const IconSquare(
                              LucideIcons.fileText,
                              bg: AppColors.hueViolet50,
                              fg: AppColors.hueViolet,
                              size: 34,
                              radius: AppRadii.sm,
                            ),
                            const SizedBox(width: 14),
                          ],
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  s.strings.records.prescriptions,
                                  style: Typo.body(ar: s.rtl)
                                      .copyWith(fontWeight: FontWeight.w600, color: AppColors.textPrimary),
                                ),
                                const SizedBox(height: 1),
                                Text(s.strings.meds.rx_manage, style: Typo.metaOf(context, ar: s.rtl)),
                                if (large) ...[const SizedBox(height: 6), rxCount],
                              ],
                            ),
                          ),
                          if (!large) rxCount,
                          const SizedBox(width: 8),
                          Chevron(rtl: s.rtl),
                        ],
                      ),
                    ),
                  ),
                ],

                ...asked.map(
                  (r) => Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 20),
                    child: OwnSyncReviewCard(s: s, review: r),
                  ),
                ),
                OwnSyncSameMedicine(
                  s: s,
                  margin: const EdgeInsets.symmetric(horizontal: 20),
                  onKeep: _reload,
                ),
                if (doses.isNotEmpty)
                  OwnSyncDoseWarning(s: s, margin: const EdgeInsetsDirectional.symmetric(horizontal: 20)),

                if (userId == null)
                  _EmptyState(s: s, text: s.strings.meds.meds_signin_help)
                else if (member != null && medCount == 0)
                  _MemberEmptyState(s: s, name: member.shortName, onAdd: () => _openAddMedication(userId))
                else if (doses.isEmpty)
                  _EmptyState(
                    s: s,
                    text: medCount == 0 ? s.strings.meds.meds_empty_help(s.gender) : s.strings.meds.meds_none_today,
                  )
                else
                  ...groups.expand((e) {
                    final (key, icon, list) = e;
                    // Those logged outside the plan are not doses to take.
                    final planned = list.where((d) => d.isInPlan).length;
                    return [
                      if (list.isNotEmpty) ...[
                        _GroupHead(
                          // Doses from noon on: "Evening" put 12:00 there.
                          label: key == 'morning' ? s.strings.meds.morning : s.strings.meds.sec_pm,
                          icon: icon,
                          count: planned,
                          countLabel: s.strings.meds.dose_count(planned),
                          ar: s.rtl,
                        ),
                        PCard(
                          margin: const EdgeInsets.symmetric(horizontal: 20),
                          child: ClipRRect(
                            borderRadius: BorderRadius.circular(AppRadii.lg - 1),
                            child: Column(
                              children: list.indexed.map((e) {
                                final med = e.$2.medication;
                                void ask() => _askDelete(userId, [med]);
                                return kitSwipe(
                                  item: med.id,
                                  rowKey: (med.id, e.$2.scheduledAt),
                                  label: med.name,
                                  onDelete: ask,
                                  child: _MedDoseRow(
                                    s: s,
                                    dose: e.$2,
                                    first: e.$1 == 0,
                                    lead: kitCheck(med.id),
                                    trail: kitMore(label: med.name, onDelete: ask),
                                    asked: askedOf[med.id.value],
                                    onTap: () => _openDoseActions(
                                      userId,
                                      e.$2,
                                      isSynced: isSynced,
                                      asked: askedOf[med.id.value],
                                    ),
                                  ),
                                );
                              }).toList(),
                            ),
                          ),
                        ),
                      ],
                    ];
                  }),
                // Design: "Tap a medicine to edit it." With sync, the tap
                // opens the dose.
                if (userId != null && doses.isNotEmpty && !selecting)
                  Padding(
                    padding: const EdgeInsetsDirectional.fromSTEB(22, 12, 22, 0),
                    child: Row(
                      children: [
                        Icon(LucideIcons.pencil, size: 13, color: ContrastPalette.of(context).textTertiary),
                        const SizedBox(width: 6),
                        Expanded(
                          child: Text(
                            isSynced ? s.strings.meds.med_dose_hint(s.gender) : s.strings.meds.med_edit_hint(s.gender),
                            style: Typo.metaOf(context, ar: s.rtl),
                          ),
                        ),
                      ],
                    ),
                  ),
                SizedBox(height: selecting ? kitBottomRoom : 24),
              ],
            ),
            ...deleteKitOverlays(
              count: s.strings.meds.med_count,
              onDeleteSelected: () {
                if (userId != null) _askDelete(userId, scheduled.where((m) => selected.contains(m.id)).toList());
              },
            ),
          ],
        ),
      ),
    );
  }
}

/// Morning / evening section title with the accent icon square from the design.
class _GroupHead extends StatelessWidget {
  const _GroupHead({
    required this.label,
    required this.icon,
    required this.count,
    required this.countLabel,
    required this.ar,
  });
  final String label;
  final IconData icon;
  final int count;

  /// "2 doses" — what the `· 2` reads as.
  final String countLabel;
  final bool ar;

  @override
  Widget build(BuildContext context) {
    final accent = AppScope.of(context).accent;
    return Semantics(
      header: true,
      container: true,
      label: count == 0 ? label : '$label, $countLabel',
      excludeSemantics: true,
      child: Padding(
        padding: const EdgeInsetsDirectional.fromSTEB(20, 20, 20, 10),
        // `.row-head` keeps `justify-content: space-between`, so the three items
        // spread across the row: icon chip at the start, label between, count at
        // the far end — not clustered together.
        child: Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Container(
              width: 26,
              height: 26,
              alignment: Alignment.center,
              decoration: BoxDecoration(color: accent.bg, borderRadius: BorderRadius.circular(AppRadii.sm)),
              child: Icon(icon, size: 15, color: accent.d),
            ),
            Flexible(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 10),
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: Typo.body(ar: ar).copyWith(fontWeight: FontWeight.w700, color: AppColors.textPrimary),
                ),
              ),
            ),
            Text(count == 0 ? '' : '· $count', style: Typo.metaOf(context, ar: ar)),
          ],
        ),
      ),
    );
  }
}

/// (bg, fg) wash + icon color for a medication, keyed off its id so the same
/// med always gets the same tone. Mirrors the prototype `medTone` palette.
({Color bg, Color fg}) _toneFor(MedicationId id) {
  const tones = <({Color bg, Color fg})>[
    (bg: AppColors.hueBlue50, fg: AppColors.hueBlue),
    (bg: AppColors.hueViolet50, fg: AppColors.hueViolet),
    (bg: AppColors.hueMint50, fg: AppColors.hueMint600),
  ];
  return tones[id.value.hashCode.abs() % tones.length];
}

/// One scheduled dose row — same layout as the prototype `_MedListRow`, but the
/// status pill reflects the real recorded outcome and a pending row is tappable
/// to record taken/skip/snooze.
class _MedDoseRow extends StatelessWidget {
  const _MedDoseRow({
    required this.s,
    required this.dose,
    required this.first,
    required this.lead,
    required this.trail,
    this.asked,
    this.onTap,
  });
  final PatientAppState s;
  final TodayDose dose;

  /// What sync asks about this medicine: which of two plans is right, or
  /// whether to keep it.
  final SyncReview? asked;
  final bool first;

  /// Select's tick box, and the row's `⋮` (design MedsScreen row).
  final Widget lead;
  final Widget trail;
  final VoidCallback? onTap;

  /// Still open an hour after its time.
  bool get _isLate => dose.isPending && DateTime.now().isAfter(dose.scheduledAt.add(const Duration(hours: 1)));

  @override
  Widget build(BuildContext context) {
    final med = dose.medication;
    final tone = _toneFor(med.id);
    final outcome = dose.event?.outcome;
    final (label, kind) = switch (outcome) {
      final logged? => (s.doseWord(logged), logged == DoseOutcome.taken ? PillKind.success : PillKind.neutral),
      // Unlogged and over an hour late reads as missed, not still due (the
      // night's doses said "due" all afternoon). Tapping still logs it.
      // One that may be taken already is never called missed: that is how it
      // is taken a second time.
      _ when _isLate => (
          dose.isMaybeTaken
              ? s.strings.meds.dose_check(s.doseTimes([...dose.logged, ...dose.alike].map((d) => d.at)))
              : s.strings.meds.dose_missed,
          dose.isMaybeTaken ? PillKind.warn : PillKind.neutral
        ),
      _ => (s.strings.meds.due, PillKind.neutral),
    };
    final subtitle = [
      if (dose.doseAmount case final amount? when amount.isNotEmpty) amount,
      doseTime(dose.scheduledAt),
    ];
    // One node reads the whole row: medication, dose, time and its state in
    // words (the pill's colour alone says nothing), and "Controlled" where the
    // icon is the only other cue. The tick box, ⋮ and attribution chip stay
    // their own controls.
    final notes = [
      ...s.doseNotes(dose, isLate: _isLate),
      if (asked case final asked?)
        if (asked.deletedAt == null) s.strings.own_sync.md_asked else s.strings.own_sync.md_deleted,
    ];
    final spoken = [
      dose.name,
      ...subtitle,
      label,
      if (med.isControlled) s.strings.meds.controlled,
      ...notes,
    ].join(', ');
    // Large text: the status pill goes under the dose, so the name, dose and
    // time keep the row's width to wrap in.
    // So does one that is a sentence.
    final large = BalsmWindow.isLargeText(context) || (_isLate && dose.isMaybeTaken);
    final status = ExcludeSemantics(child: Pill(label, kind: kind, ar: s.rtl));

    return Semantics(
      button: onTap != null,
      label: spoken,
      child: Pressable(
        onTap: onTap,
        scale: onTap == null ? 1.0 : 0.99,
        child: Container(
          decoration: BoxDecoration(
            color: AppColors.white,
            border: first ? null : const Border(top: BorderSide(color: AppColors.ink100)),
          ),
          padding: const EdgeInsetsDirectional.fromSTEB(18, 14, 8, 14),
          child: Row(
            children: [
              lead,
              ExcludeSemantics(
                child: Container(
                  width: 42,
                  height: 42,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(color: tone.bg, borderRadius: BorderRadius.circular(AppRadii.md)),
                  child: Icon(med.isControlled ? LucideIcons.heartPulse : LucideIcons.pill, size: 21, color: tone.fg),
                ),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    ExcludeSemantics(
                      child: Text(
                        dose.name,
                        style: Typo.body(ar: s.rtl).copyWith(fontWeight: FontWeight.w600, color: AppColors.textPrimary),
                      ),
                    ),
                    ExcludeSemantics(
                      child: Text(
                        subtitle.map(s.isolate).join(' · '),
                        style: Typo.bodySm(ar: s.rtl).copyWith(color: ContrastPalette.of(context).textTertiary),
                      ),
                    ),
                    ...notes.map(
                      (note) => ExcludeSemantics(
                        child: Padding(
                          padding: const EdgeInsetsDirectional.only(top: 2),
                          child: Text(note, style: Typo.bodySm(ar: s.rtl).copyWith(color: AppColors.textPrimary)),
                        ),
                      ),
                    ),
                    if (med.history.isAttributed)
                      Padding(
                        padding: const EdgeInsetsDirectional.only(top: 4),
                        child: EntryAttributionChip(history: med.history),
                      ),
                    if (large) Padding(padding: const EdgeInsetsDirectional.only(top: 6), child: status),
                  ],
                ),
              ),
              if (!large) status,
              trail,
            ],
          ),
        ),
      ),
    );
  }
}

/// The adherence card read as one sentence — "Adherence, Last 7 days. Taken
/// 12 of 14 doses in the last 7 days. On track" — instead of a bare "86%"
/// from the ring.
class _AdherenceSummary extends StatelessWidget {
  const _AdherenceSummary({
    required this.s,
    required this.taken,
    required this.total,
    required this.onTrack,
    required this.child,
  });
  final PatientAppState s;
  final int taken;
  final int total;
  final bool onTrack;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final m = s.strings.meds;
    final label = [
      m.adherence,
      if (total > 0) m.adherence_a11y(taken, m.dose_count(total)) else m.adherence_none,
      if (onTrack) s.strings.home.on_track,
    ].join('. ');
    return Semantics(container: true, label: label, excludeSemantics: true, child: child);
  }
}

class _EmptyState extends StatelessWidget {
  const _EmptyState({required this.s, required this.text});
  final PatientAppState s;
  final String text;
  @override
  Widget build(BuildContext context) => PCard(
        margin: const EdgeInsetsDirectional.fromSTEB(20, 12, 20, 8),
        padding: const EdgeInsets.all(22),
        child: Row(
          children: [
            const IconSquare(
              LucideIcons.pill,
              bg: AppColors.hueBlue50,
              fg: AppColors.hueBlue,
              iconSize: 20,
              radius: AppRadii.sm,
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Text(text, style: Typo.body(ar: s.rtl).copyWith(color: ContrastPalette.of(context).textTertiary)),
            ),
          ],
        ),
      );
}

/// The Meds tab's empty state for a family member with no medicines yet
/// (home-base-mc.jsx MedsScreen, `member && allMeds.length === 0`).
class _MemberEmptyState extends StatelessWidget {
  const _MemberEmptyState({required this.s, required this.name, required this.onAdd});
  final PatientAppState s;
  final String name;
  final VoidCallback onAdd;
  @override
  Widget build(BuildContext context) {
    final m = s.strings.meds;
    return PCard(
      margin: const EdgeInsetsDirectional.symmetric(horizontal: 20),
      padding: const EdgeInsetsDirectional.symmetric(horizontal: 26, vertical: 36),
      child: Column(
        children: [
          Icon(LucideIcons.pill, size: 36, color: ContrastPalette.of(context).textHint),
          const SizedBox(height: 14),
          Text(
            m.member_meds_empty(name),
            textAlign: TextAlign.center,
            style: Typo.body(ar: s.rtl)
                .copyWith(fontWeight: FontWeight.w700, color: ContrastPalette.of(context).textSecondary),
          ),
          const SizedBox(height: 8),
          Text(
            m.member_meds_empty_h(s.gender, name),
            textAlign: TextAlign.center,
            style: Typo.metaOf(context, ar: s.rtl),
          ),
          const SizedBox(height: 16),
          PButton(m.med_add_title, icon: LucideIcons.plus, accent: s.accent, ar: s.rtl, onTap: onAdd),
        ],
      ),
    );
  }
}

// ── Bottom-sheet shell (local; mirrors the prototype sheet chrome) ───────────

class _SheetChrome extends StatelessWidget {
  const _SheetChrome({required this.title, required this.child, this.s});
  final String title;
  final Widget child;
  final PatientAppState? s;
  @override
  Widget build(BuildContext context) {
    final st = s ?? AppScope.of(context);
    return Container(
      constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(context).height * 0.9),
      decoration: const BoxDecoration(
        color: AppColors.white,
        borderRadius: BorderRadius.vertical(top: Radius.circular(AppRadii.xl)),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Padding(
            padding: const EdgeInsetsDirectional.fromSTEB(16, 10, 16, 0),
            child: Column(
              children: [
                const Padding(padding: EdgeInsets.only(bottom: 10), child: SheetGrab()),
                Container(
                  padding: const EdgeInsets.only(bottom: 10),
                  decoration: const BoxDecoration(border: Border(bottom: BorderSide(color: AppColors.ink100))),
                  child: Row(
                    children: [
                      Expanded(
                        child: Padding(
                          padding: const EdgeInsetsDirectional.only(start: 4),
                          child: Semantics(
                            header: true,
                            child: Text(title, style: Typo.subhead(ar: st.rtl).copyWith(fontWeight: FontWeight.w700)),
                          ),
                        ),
                      ),
                      RoundBtn(
                        icon: LucideIcons.x,
                        semanticLabel: st.strings.common.a11y_close,
                        ghost: true,
                        iconSize: 18,
                        onTap: () => Navigator.pop(context),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          Flexible(
            // Add the keyboard inset to the bottom padding so the focused field
            // and the sheet's buttons scroll ABOVE the native keyboard.
            child: SingleChildScrollView(
              padding: EdgeInsetsDirectional.fromSTEB(20, 14, 20, sheetBottomInset(context)),
              child: child,
            ),
          ),
        ],
      ),
    );
  }
}

/// Full-width pill button (accent = primary, outline = secondary).
class _SheetButton extends StatelessWidget {
  const _SheetButton({
    required this.s,
    required this.label,
    required this.onTap,
    this.icon,
    this.primary = false,
    this.tone,
  });
  final PatientAppState s;
  final String label;
  final VoidCallback onTap;
  final IconData? icon;
  final bool primary;
  final Color? tone;
  @override
  Widget build(BuildContext context) {
    final accent = tone ?? s.accent.main;
    // Measured against the fill, as PButton does: white on the mint or sun
    // accent is under 4.5:1.
    final fg = primary ? ColorContrast.onFill(accent) : AppColors.textPrimary;
    return Pressable(
      onTap: onTap,
      scale: 0.97,
      child: Container(
        width: double.infinity,
        padding: const EdgeInsets.symmetric(vertical: 15),
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: primary ? accent : AppColors.white,
          borderRadius: BorderRadius.circular(AppRadii.md),
          border: Border.all(
            color: primary ? accent : ContrastPalette.of(context).borderStrong,
            width: ContrastPalette.of(context).outline(1.5),
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (icon != null) ...[
              Icon(icon, size: 18, color: fg),
              const SizedBox(width: 8),
            ],
            Flexible(
              child: Text(
                label,
                textAlign: TextAlign.center,
                style: Typo.body(ar: s.rtl).copyWith(fontWeight: FontWeight.w700, color: fg),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ── Dose action sheet (taken / skip / snooze, or undo) ───────────────────────

class _DoseActionSheet extends StatelessWidget {
  const _DoseActionSheet({required this.s, required this.dose, required this.isSynced, this.asked});

  /// Popped when the patient picks Edit medication instead of an outcome.
  static const edit = #edit;

  /// Popped for "it was not logged", and for the medicine's dose history.
  static const undo = #undo;

  /// Popped for "it was one dose", logged on two phones.
  static const one = #one;
  static const history = #history;
  final PatientAppState s;
  final TodayDose dose;

  /// Whether what was logged is shown and can be changed here.
  final bool isSynced;

  /// What sync asks about the medicine.
  final SyncReview? asked;

  /// What the patient can say of the dose. Phones that do not agree may both
  /// be wrong: taken and skipped are always there. Taken is only undone, so that a tap by mistake cannot turn
  /// it into another.
  Iterable<DoseOutcome> get _answers {
    const all = [DoseOutcome.taken, DoseOutcome.snoozed, DoseOutcome.skipped];
    final said = dose.log.standing.map((e) => e.outcome).toSet();
    if (dose.log.isDisputed) return all.where((o) => o != DoseOutcome.snoozed || said.contains(o));
    return dose.log.outcome == DoseOutcome.taken ? const [] : all.where((o) => !said.contains(o));
  }

  @override
  Widget build(BuildContext context) {
    final m = s.strings.meds;
    final ink = Typo.bodySm(ar: s.rtl).copyWith(color: ContrastPalette.of(context).textTertiary);
    return _SheetChrome(
      s: s,
      title: dose.name,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            [
              if (dose.isInPlan) m.med_scheduled else m.dose_off_plan,
              s.isolate(doseTime(dose.scheduledAt)),
              if (isSynced)
                if (dose.doseAmount case final amount? when amount.isNotEmpty) s.isolate(amount),
            ].join(' · '),
            style: ink,
          ),
          ...dose.log.standing.map(
            (e) => Padding(
              padding: const EdgeInsetsDirectional.only(top: 4),
              child: Text(
                [
                  m.dose_logged_at(s.doseWord(e.outcome), s.isolate(doseTime(e.recordedAt))),
                  if (e.loggedDose case final amount? when amount != dose.doseAmount) s.isolate(amount),
                ].join(' · '),
                style: ink.copyWith(color: AppColors.textPrimary),
              ),
            ),
          ),
          if (dose.name != dose.medication.name)
            Padding(
              padding: const EdgeInsetsDirectional.only(top: 4),
              child: Text(m.dose_now_called(dose.medication.name), style: ink.copyWith(color: AppColors.textPrimary)),
            ),
          ...[...s.takenNotes(dose), if (asked case final asked?) s.askedThere(asked)].map(
            (note) => Padding(
              padding: const EdgeInsetsDirectional.only(top: 4),
              child: Text(note, style: ink.copyWith(color: AppColors.textPrimary, fontWeight: FontWeight.w700)),
            ),
          ),
          if (dose.log.isDisputed)
            Padding(
              padding: const EdgeInsetsDirectional.only(top: 10),
              child: Text(m.dose_differs_q, style: ink.copyWith(color: AppColors.textPrimary)),
            ),
          OwnSyncDoseWarning(s: s),
          const SizedBox(height: 16),
          ..._answers.map(
            (outcome) => Padding(
              padding: const EdgeInsetsDirectional.only(bottom: 10),
              child: switch (outcome) {
                DoseOutcome.snoozed => _SheetButton(
                    s: s,
                    label: m.med_snooze15,
                    icon: LucideIcons.clock,
                    onTap: () => Navigator.pop(context, outcome),
                  ),
                DoseOutcome.skipped => _SheetButton(
                    s: s,
                    label: m.med_skip,
                    icon: LucideIcons.x,
                    onTap: () => Navigator.pop(context, outcome),
                  ),
                _ => _SheetButton(
                    s: s,
                    label: m.taken,
                    icon: LucideIcons.check,
                    // Neither answer is proposed while the phones disagree.
                    primary: !dose.log.isDisputed,
                    tone: dose.log.isDisputed ? null : AppColors.hueMint600,
                    onTap: () => Navigator.pop(context, outcome),
                  ),
              },
            ),
          ),
          if (_answers.contains(DoseOutcome.snoozed))
            Padding(
              padding: const EdgeInsetsDirectional.only(bottom: 14),
              child: Text(m.dose_no_ring, style: ink),
            ),
          if (dose.log.isTakenTwice && !dose.log.isDisputed) ...[
            _SheetButton(
              s: s,
              label: m.dose_one,
              icon: LucideIcons.check,
              onTap: () => Navigator.pop(context, one),
            ),
            const SizedBox(height: 10),
          ],
          if (!dose.isPending) ...[
            _SheetButton(
              s: s,
              label: switch (dose.log.standing.length) {
                1 => m.dose_undo,
                2 => m.dose_undo_both,
                _ => m.dose_undo_all,
              },
              icon: LucideIcons.undo2,
              onTap: () => Navigator.pop(context, undo),
            ),
            const SizedBox(height: 10),
          ],
          if (isSynced) ...[
            _SheetButton(
              s: s,
              label: m.dose_history,
              icon: LucideIcons.history,
              onTap: () => Navigator.pop(context, history),
            ),
            const SizedBox(height: 10),
          ],
          _SheetButton(
            s: s,
            label: m.med_edit_title,
            icon: LucideIcons.pencil,
            onTap: () => Navigator.pop(context, edit),
          ),
        ],
      ),
    );
  }
}

/// "Undo both entries?", or all [count] of them: pops true when the patient is sure.
class _UndoAllSheet extends StatelessWidget {
  const _UndoAllSheet({required this.s, required this.count});
  final PatientAppState s;
  final int count;

  @override
  Widget build(BuildContext context) {
    final m = s.strings.meds;
    return _SheetChrome(
      s: s,
      title: count == 2 ? m.dose_undo_both_t : m.dose_undo_all_t,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            m.dose_undo_both_b,
            style: Typo.bodySm(ar: s.rtl).copyWith(color: ContrastPalette.of(context).textSecondary),
          ),
          const SizedBox(height: 16),
          _SheetButton(
            s: s,
            label: count == 2 ? m.dose_undo_both : m.dose_undo_all,
            icon: LucideIcons.undo2,
            onTap: () => Navigator.pop(context, true),
          ),
          const SizedBox(height: 10),
          _SheetButton(s: s, label: s.strings.common.cancel, onTap: () => Navigator.pop(context, false)),
        ],
      ),
    );
  }
}

// ── Add-medication sheet (prescriptions.jsx AddMedSheet) ─────────────────────

/// A medication with no prescription (pain relief, vitamins, carried-over
/// meds). Saved on-device, then shown as a confirmation before closing.
///
/// With [initial] it is Edit medication: the fields start from it and saving
/// replaces it under the same id.
class _AddMedSheet extends ConsumerStatefulWidget {
  const _AddMedSheet({required this.s, required this.userId, required this.onSave, this.initial});
  final PatientAppState s;
  final UserId userId;
  final Medication? initial;

  /// Stores the medication, which was the second one when the form opened on
  /// it, or returns what has to be asked first.
  final Future<MedicationEditQuestion?> Function(Medication med, Medication? since) onSave;
  @override
  ConsumerState<_AddMedSheet> createState() => _AddMedSheetState();
}

class _AddMedSheetState extends ConsumerState<_AddMedSheet> {
  /// This sheet's own draft, gone when it closes.
  late final MedPlanKey _key = (form: Object(), initial: widget.initial);
  bool get _editing => widget.initial != null;
  late final MedPlanDraft _opened;
  bool _saving = false;
  bool _done = false;

  /// Set when another phone changed the medicine while the form was open.
  MedicationEditQuestion? _question;

  PatientAppState get s => widget.s;

  @override
  void initState() {
    super.initState();
    _opened = ref.read(medPlanDraftProvider(_key));
  }

  Future<void> _submit() async {
    final draft = ref.read(medPlanDraftProvider(_key));
    if (!draft.isNamed || _saving) return;
    final initial = widget.initial;
    // Untouched, it says exactly what it opened with.
    await _store(initial != null && draft == _opened ? initial : draft.toMedication(widget.userId), since: initial);
  }

  Future<void> _store(Medication med, {Medication? since}) async {
    setState(() => _saving = true);
    final question = await widget.onSave(med, since);
    if (!mounted) return;
    setState(() {
      _question = question;
      _done = question == null;
    });
    if (question != null) {
      return SemanticsService.sendAnnouncement(View.of(context), MedChangedQuestion.titleOf(s, question), s.dir);
    }
    // The sheet shows a tick and closes on its own; say it was saved.
    unawaited(
      SemanticsService.sendAnnouncement(
        View.of(context),
        _editing ? s.strings.meds.med_changes_saved : s.strings.meds.med_added,
        s.dir,
      ),
    );
    await Future<void>.delayed(const Duration(milliseconds: 1200));
    if (mounted) Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    final m = s.strings.meds;
    if (_done) {
      return _SheetChrome(s: s, title: '', child: _Added(s: s, label: _editing ? m.med_changes_saved : m.med_added));
    }
    if (_question case final question?) {
      return _SheetChrome(
        s: s,
        title: m.med_edit_title,
        child: MedChangedQuestion(
          s: s,
          question: question,
          onStored: () async => Navigator.pop(context),
          onMine: () => _store(question.mine, since: question.stored),
        ),
      );
    }
    final draft = ref.watch(medPlanDraftProvider(_key));
    final ready = draft.isNamed && !_saving;
    return _SheetChrome(
      s: s,
      title: _editing ? m.med_edit_title : m.med_add_title,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(color: AppColors.cream50, borderRadius: BorderRadius.circular(AppRadii.lg)),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Padding(
                  padding: const EdgeInsets.only(top: 2),
                  child: Icon(LucideIcons.info, size: 16, color: ContrastPalette.of(context).textTertiary),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    m.med_self_note,
                    style:
                        Typo.bodySm(ar: s.rtl).copyWith(color: ContrastPalette.of(context).textSecondary, height: 1.45),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 18),
          MedPlanCard(draft: draft, onChanged: ref.read(medPlanDraftProvider(_key).notifier).update),
          const SizedBox(height: 18),
          Opacity(
            opacity: ready ? 1 : 0.4,
            child: PButton(
              _editing ? m.med_save_changes : m.med_add_btn,
              large: true,
              block: true,
              accent: s.accent,
              ar: s.rtl,
              onTap: ready ? _submit : null,
              // A screen reader hears what Add waits for.
              blockedReason: draft.isNamed ? null : m.med_a11y_need_name,
            ),
          ),
          if (!draft.isNamed)
            Padding(
              padding: const EdgeInsetsDirectional.only(top: 8),
              child: Text(
                m.med_a11y_need_name,
                textAlign: TextAlign.center,
                style: Typo.meta(ar: s.rtl).copyWith(color: ContrastPalette.of(context).textTertiary),
              ),
            ),
        ],
      ),
    );
  }
}

class _Added extends StatelessWidget {
  const _Added({required this.s, required this.label});
  final PatientAppState s;
  final String label;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 20),
        child: Column(
          children: [
            Container(
              width: 72,
              height: 72,
              alignment: Alignment.center,
              decoration: const BoxDecoration(color: AppColors.hueMint50, shape: BoxShape.circle),
              child: const Icon(LucideIcons.check, size: 36, color: AppColors.hueMint600),
            ),
            const SizedBox(height: 14),
            Text(label, style: Typo.heading(ar: s.rtl).copyWith(fontWeight: FontWeight.w700)),
          ],
        ),
      );
}
