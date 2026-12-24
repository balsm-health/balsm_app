import 'dart:async';
import 'package:core/core.dart';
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
import '../responsive.dart';
import '../routes.dart';
import '../storage_target.dart';
import '../widgets/data_loc_pill.dart';
import '../widgets/delete_kit.dart';
import '../widgets/entry_attribution.dart';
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
/// changed, asks whether to recompute reminder times before rebuilding.
class MedsScreen extends ConsumerStatefulWidget {
  const MedsScreen({super.key});
  @override
  ConsumerState<MedsScreen> createState() => _MedsScreenState();
}

class _MedsScreenState extends ConsumerState<MedsScreen> with DeleteKit<MedsScreen, MedicationId> {
  // ── Real writes (on-device only; nothing sent to the cloud) ──────────────

  Future<void> _recordDose(TodayDose dose, DoseOutcome outcome) async {
    final userId = ref.read(currentUserIdProvider);
    if (userId == null) return;
    await ref.read(recordDoseOutcomeUseCaseProvider).call(
          medicationId: dose.medication.id,
          scheduledAt: dose.scheduledAt,
          outcome: outcome,
          snoozeUntil: outcome == DoseOutcome.snoozed ? DateTime.now().add(const Duration(minutes: 15)) : null,
        );
    if (!mounted) return;
    ref
      ..invalidate(todayDosesProvider)
      ..invalidate(medicationListProvider);
    // The row's pill changes silently; say what was logged.
    final m = AppScope.of(context).strings.meds;
    final word = switch (outcome) {
      DoseOutcome.taken => m.taken,
      DoseOutcome.skipped => m.dose_skipped,
      DoseOutcome.snoozed => m.dose_snoozed,
      DoseOutcome.missed => m.dose_missed,
      DoseOutcome.correction => null,
    };
    if (word != null) _announce('${dose.medication.name}, $word');
  }

  void _announce(String message) =>
      unawaited(SemanticsService.sendAnnouncement(View.of(context), message, AppScope.of(context).dir));

  Future<void> _addMedication(UserId userId, Medication med) async {
    await ref.read(addMedicationUseCaseProvider(userId)).call(med);
    if (!mounted) return;
    ref
      ..invalidate(todayDosesProvider)
      ..invalidate(medicationListProvider);
  }

  Future<void> _editMedication(UserId userId, Medication med) async {
    await ref.read(editMedicationUseCaseProvider(userId)).call(med);
    if (!mounted) return;
    ref
      ..invalidate(todayDosesProvider)
      ..invalidate(medicationListProvider);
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

  /// Taken / snooze / skip for a pending dose, or Edit medication.
  Future<void> _openDoseActions(UserId userId, TodayDose dose) async {
    final s = AppScope.of(context);
    final picked = await showAppSheet<Object>(
      context,
      name: 'meds/dose_actions',
      textDirection: s.dir,
      builder: (_) => _DoseActionSheet(s: s, dose: dose),
    );
    if (picked is DoseOutcome) await _recordDose(dose, picked);
    if (picked == _DoseActionSheet.edit && mounted) await _openEditMedication(userId, dose.medication);
  }

  /// Edit medication (prescriptions.jsx AddMedSheet with `initial`).
  Future<void> _openEditMedication(UserId userId, Medication med) async {
    if (maintenancePaused(context)) return;
    final s = AppScope.of(context);
    await showAppSheet<void>(
      context,
      name: 'meds/edit',
      size: SheetSize.lg,
      textDirection: s.dir,
      builder: (_) =>
          _AddMedSheet(s: s, userId: userId, initial: med, onSave: (edited) => _editMedication(userId, edited)),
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
      builder: (_) => _AddMedSheet(s: s, userId: userId, onSave: (med) => _addMedication(userId, med)),
    );
  }

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    final userId = ref.watch(currentUserIdProvider);
    // Mother & Child: a family member is the active profile, so the tab reads
    // as theirs (home-base-mc.jsx MedsScreen `member`).
    final member = s.flags.isOn(AppFlags.motherChild) ? ref.watch(activeFamilyMemberProvider) : null;
    final doses = ref.watch(todayDosesProvider).value ?? const <TodayDose>[];
    // A deleted medication is ended, not removed, so count the current ones.
    final medCount =
        (ref.watch(medicationListProvider).value ?? const <Medication>[]).where((m) => !m.isExpired()).length;
    // Each medication once, in schedule order — what Select can tick.
    final scheduled = Map.fromEntries(doses.map((d) => MapEntry(d.medication.id, d.medication))).values.toList();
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
                    return [
                      if (list.isNotEmpty) ...[
                        _GroupHead(
                          // Doses from noon on: "Evening" put 12:00 there.
                          label: key == 'morning' ? s.strings.meds.morning : s.strings.meds.sec_pm,
                          icon: icon,
                          count: list.length,
                          countLabel: s.strings.meds.dose_count(list.length),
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
                                    // A pending dose offers taken / snooze / skip and
                                    // Edit; a logged one opens Edit straight away.
                                    onTap: e.$2.isPending
                                        ? () => _openDoseActions(userId, e.$2)
                                        : () => _openEditMedication(userId, med),
                                  ),
                                );
                              }).toList(),
                            ),
                          ),
                        ),
                      ],
                    ];
                  }),
                // Design: "Tap a medicine to edit it."
                if (userId != null && doses.isNotEmpty && !selecting)
                  Padding(
                    padding: const EdgeInsetsDirectional.fromSTEB(22, 12, 22, 0),
                    child: Row(
                      children: [
                        Icon(LucideIcons.pencil, size: 13, color: ContrastPalette.of(context).textTertiary),
                        const SizedBox(width: 6),
                        Expanded(
                          child: Text(s.strings.meds.med_edit_hint(s.gender), style: Typo.metaOf(context, ar: s.rtl)),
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
      label: '$label, $countLabel',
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
            Text('· $count', style: Typo.metaOf(context, ar: ar)),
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

String _hhmm(DateTime t) => '${t.hour.toString().padLeft(2, '0')}:${t.minute.toString().padLeft(2, '0')}';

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
    this.onTap,
  });
  final PatientAppState s;
  final TodayDose dose;
  final bool first;

  /// Select's tick box, and the row's `⋮` (design MedsScreen row).
  final Widget lead;
  final Widget trail;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final med = dose.medication;
    final tone = _toneFor(med.id);
    final outcome = dose.event?.outcome;
    final (label, kind) = switch (outcome) {
      DoseOutcome.taken => (s.strings.meds.taken, PillKind.success),
      DoseOutcome.skipped => (s.strings.meds.dose_skipped, PillKind.neutral),
      DoseOutcome.snoozed => (s.strings.meds.dose_snoozed, PillKind.neutral),
      DoseOutcome.missed => (s.strings.meds.dose_missed, PillKind.neutral),
      // Unlogged and over an hour late reads as missed, not still due (the
      // night's doses said "due" all afternoon). Tapping still logs it.
      _ when DateTime.now().isAfter(dose.scheduledAt.add(const Duration(hours: 1))) => (
          s.strings.meds.dose_missed,
          PillKind.neutral
        ),
      _ => (s.strings.meds.due, PillKind.neutral),
    };
    final subtitle = [
      if (med.doseAmount case final doseAmount? when med.doseAmount!.isNotEmpty) doseAmount,
      _hhmm(dose.scheduledAt),
    ].join(' · ');
    // One node reads the whole row: medication, dose, time and its state in
    // words (the pill's colour alone says nothing), and "Controlled" where the
    // icon is the only other cue. The tick box, ⋮ and attribution chip stay
    // their own controls.
    final spoken = [
      med.name,
      subtitle.replaceAll(' · ', ', '),
      label,
      if (med.isControlled) s.strings.meds.controlled,
    ].join(', ');
    // Large text: the status pill goes under the dose, so the name, dose and
    // time keep the row's width to wrap in.
    final large = BalsmWindow.isLargeText(context);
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
                        med.name,
                        style: Typo.body(ar: s.rtl).copyWith(fontWeight: FontWeight.w600, color: AppColors.textPrimary),
                      ),
                    ),
                    ExcludeSemantics(
                      child: Text(
                        subtitle,
                        style: Typo.bodySm(ar: s.rtl).copyWith(color: ContrastPalette.of(context).textTertiary),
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

// ── Dose action sheet (taken / skip / snooze) ────────────────────────────────

class _DoseActionSheet extends StatelessWidget {
  const _DoseActionSheet({required this.s, required this.dose});

  /// Popped when the patient picks Edit medication instead of an outcome.
  static const edit = #edit;
  final PatientAppState s;
  final TodayDose dose;
  @override
  Widget build(BuildContext context) {
    return _SheetChrome(
      s: s,
      title: dose.medication.name,
      child: Column(
        children: [
          Align(
            alignment: AlignmentDirectional.centerStart,
            child: Text(
              '${s.strings.meds.med_scheduled} · ${_hhmm(dose.scheduledAt)}',
              style: Typo.bodySm(ar: s.rtl).copyWith(color: ContrastPalette.of(context).textTertiary),
            ),
          ),
          const SizedBox(height: 16),
          _SheetButton(
            s: s,
            label: s.strings.meds.taken,
            icon: LucideIcons.check,
            primary: true,
            tone: AppColors.hueMint600,
            onTap: () => Navigator.pop(context, DoseOutcome.taken),
          ),
          const SizedBox(height: 10),
          _SheetButton(
            s: s,
            label: s.strings.meds.med_snooze15,
            icon: LucideIcons.clock,
            onTap: () => Navigator.pop(context, DoseOutcome.snoozed),
          ),
          const SizedBox(height: 10),
          _SheetButton(
            s: s,
            label: s.strings.meds.med_skip,
            icon: LucideIcons.x,
            onTap: () => Navigator.pop(context, DoseOutcome.skipped),
          ),
          const SizedBox(height: 10),
          _SheetButton(
            s: s,
            label: s.strings.meds.med_edit_title,
            icon: LucideIcons.pencil,
            onTap: () => Navigator.pop(context, edit),
          ),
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
  final Future<void> Function(Medication med) onSave;
  @override
  ConsumerState<_AddMedSheet> createState() => _AddMedSheetState();
}

class _AddMedSheetState extends ConsumerState<_AddMedSheet> {
  /// This sheet's own draft, gone when it closes.
  late final MedPlanKey _key = (form: Object(), initial: widget.initial);
  bool get _editing => widget.initial != null;
  bool _saving = false;
  bool _done = false;

  PatientAppState get s => widget.s;

  Future<void> _submit() async {
    final draft = ref.read(medPlanDraftProvider(_key));
    if (!draft.isNamed || _saving) return;
    setState(() => _saving = true);
    await widget.onSave(draft.toMedication(widget.userId));
    if (!mounted) return;
    setState(() => _done = true);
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
