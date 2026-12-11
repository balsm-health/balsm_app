import 'package:core/core.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';
import 'package:self_report/self_report.dart';

import '../app_state.dart';
import '../kit.dart';
import '../widgets/mood_face.dart';

/// MoodFace stroke color per level (1 = rough … 5 = great).
const moodColors = <Color>[
  AppColors.danger,
  AppColors.expiring,
  AppColors.sun600,
  AppColors.hueMint,
  AppColors.hueMint600,
];

/// The self-report symptom catalog paired with its display icon. Ids come from
/// the module's [SymptomId] catalog; icons are presentation-only.
const symptomIcons = <(SymptomId, IconData)>[
  (SymptomId.headache, LucideIcons.brain),
  (SymptomId.dizzy, LucideIcons.rotateCw),
  (SymptomId.fatigue, LucideIcons.batteryLow),
  (SymptomId.blurredVision, LucideIcons.eye),
  (SymptomId.swelling, LucideIcons.droplet),
  (SymptomId.chestTightness, LucideIcons.heartPulse),
  (SymptomId.nausea, LucideIcons.frown),
  (SymptomId.thirst, LucideIcons.cupSoda),
  (SymptomId.tingling, LucideIcons.zap),
  (SymptomId.itching, LucideIcons.hand),
  (SymptomId.vomiting, LucideIcons.thermometer),
  (SymptomId.urine, LucideIcons.droplets),
  (SymptomId.stool, LucideIcons.toilet),
];

/// The grammatical gender for copy that describes a family member: their
/// recorded [Sex]; unknown sex takes the masculine (`other`) form.
Gender genderForSex(Sex? sex) => switch (sex) {
      Sex.female => Gender.female,
      Sex.male => Gender.male,
      null => Gender.other,
    };

/// The mood word for [lv], gendered for the person it describes: [subject]
/// when logging for a family member, otherwise the account holder.
String moodLabel(PatientAppState s, int lv, {Gender? subject}) {
  final g = subject ?? s.gender;
  return switch (lv) {
    1 => s.strings.checkin.mood_1(g),
    2 => s.strings.checkin.mood_2(g),
    3 => s.strings.checkin.mood_3(g),
    4 => s.strings.checkin.mood_4(g),
    _ => s.strings.checkin.mood_5(g),
  };
}

String symptomLabel(PatientAppState s, SymptomId id) {
  final c = s.strings.checkin;
  if (id == SymptomId.headache) return c.sym_headache;
  if (id == SymptomId.dizzy) return c.sym_dizzy;
  if (id == SymptomId.fatigue) return c.sym_fatigue;
  if (id == SymptomId.blurredVision) return c.sym_blurred_vision;
  if (id == SymptomId.swelling) return c.sym_swelling;
  if (id == SymptomId.chestTightness) return c.sym_chest_tightness;
  if (id == SymptomId.nausea) return c.sym_nausea;
  if (id == SymptomId.thirst) return c.sym_thirst;
  if (id == SymptomId.tingling) return c.sym_tingling;
  if (id == SymptomId.itching) return c.sym_itching;
  if (id == SymptomId.vomiting) return c.sym_vomiting;
  if (id == SymptomId.urine) return c.sym_urine;
  if (id == SymptomId.stool) return c.sym_stool;
  return id.id;
}

/// Localized name of a reported urine colour (`URINE_COLORS[].label`).
String urineColorLabel(PatientAppState s, UrineColor colour) {
  final c = s.strings.checkin;
  return switch (colour) {
    UrineColor.pale => c.sd_u_pale,
    UrineColor.yellow => c.sd_u_yellow,
    UrineColor.dark => c.sd_u_dark,
    UrineColor.red => c.sd_u_red,
    UrineColor.brown => c.sd_u_brown,
  };
}

/// Copy + colour for a pain score. The banding itself is [PainLevel.band] —
/// this only picks how each band reads and looks. `ink` is the band's colour
/// dark enough for text on white (the bright `color` measured 1.75:1 as the
/// big number); `color` stays for the slider knob.
({String lbl, Color color, Color ink}) painInfo(PatientAppState s, int n) {
  final c = s.strings.checkin;
  return switch (PainLevel(n).band) {
    PainBand.none => (lbl: c.pain_0, color: AppColors.hueMint, ink: AppColors.hueMintInk),
    PainBand.mild => (lbl: c.pain_mild, color: AppColors.hueMint600, ink: AppColors.hueMintInk),
    PainBand.moderate => (lbl: c.pain_mod, color: AppColors.sun600, ink: AppColors.warningInk),
    PainBand.severe => (lbl: c.pain_sev, color: AppColors.expiring, ink: AppColors.warningInk),
    PainBand.worst => (lbl: c.pain_worst, color: AppColors.danger, ink: AppColors.danger),
  };
}

/// A pain score as a screen reader says it: "3 out of 10, Mild".
String painSpoken(PatientAppState s, int n) => s.strings.checkin.a11y_pain_value('$n', painInfo(s, n).lbl);

/// One of the five mood faces (`.mood` cell) — shared by the full check-in
/// and the one-metric log templates.
class MoodCell extends StatelessWidget {
  const MoodCell({
    required this.lv,
    required this.selected,
    required this.s,
    required this.onTap,
    super.key,
    this.subject,
  });
  final int lv;

  /// Gender of the person being logged for, when it is a family member.
  final Gender? subject;
  final bool selected;
  final PatientAppState s;
  final VoidCallback onTap;
  // One radio-like node per face: its word, and whether it is the one picked.
  // The face itself is drawing, not content.
  @override
  Widget build(BuildContext context) => Semantics(
        button: true,
        inMutuallyExclusiveGroup: true,
        selected: selected,
        label: moodLabel(s, lv, subject: subject),
        excludeSemantics: true,
        onTap: onTap,
        child: GestureDetector(
          onTap: onTap,
          child: AspectRatio(
            aspectRatio: 1,
            child: AnimatedContainer(
              duration: Motion.base,
              curve: Motion.easeOut,
              transform: Matrix4.translationValues(0, selected ? -2 : 0, 0),
              transformAlignment: Alignment.center,
              decoration: BoxDecoration(
                color: selected ? s.accent.bg : AppColors.white,
                borderRadius: BorderRadius.circular(AppRadii.lg),
                border: Border.all(
                  color:
                      selected ? ContrastPalette.of(context).accent(s.accent).main : ContrastPalette.of(context).border,
                  width: ContrastPalette.of(context).outline(1.5),
                ),
              ),
              // A 360dp phone leaves each square ~51dp — less than the face and
              // label need — so the content scales down rather than overflow.
              // 4 inside the 1.5 outline; under Increase Contrast the outline is
              // 2 and the padding gives the half point back, so the face and
              // label keep their size instead of shrinking with the cell.
              padding: EdgeInsets.all(5.5 - ContrastPalette.of(context).outline(1.5)),
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    MoodFace(level: lv, color: selected ? moodColors[lv - 1] : AppColors.ink400),
                    const SizedBox(height: 8),
                    Text(
                      moodLabel(s, lv, subject: subject),
                      maxLines: 1,
                      style: Typo.meta(ar: s.rtl).copyWith(
                        fontSize: FontSizes.eyebrow,
                        fontWeight: FontWeight.w600,
                        color: selected ? s.accent.d : ContrastPalette.of(context).textTertiary,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      );
}

/// Localized 3-letter month abbreviation (i69n `settings.cal_months_short`) —
/// was a hardcoded EN/AR ternary; routed through the string bundle so a new
/// locale doesn't need a Dart-side edit (CODING_STANDARDS: no inline
/// bilingual ternaries).
String checkInMonthShort(PatientAppState s, DateTime d) => s.strings.settings.cal_months_short.split('|')[d.month - 1];

/// Pain badge tone for a `.history-row` — mild / moderate / severe.
PillKind painBadgeKind(int pain) {
  if (pain <= 3) return PillKind.success;
  if (pain <= 6) return PillKind.warn;
  return PillKind.danger;
}

/// Groups newest-first [history] by the patient's local calendar day: days
/// newest first, each day's check-ins oldest first (the order the day screen
/// lists them).
List<List<CheckIn>> groupCheckInsByDay(Iterable<CheckIn> history) {
  DateTime dayOf(CheckIn c) {
    final d = c.recordedAt.toLocal();
    return DateTime(d.year, d.month, d.day);
  }

  return history.fold(<List<CheckIn>>[], (days, c) {
    if (days.isEmpty || dayOf(days.last.first) != dayOf(c)) days.add([]);
    days.last.insert(0, c);
    return days;
  });
}

/// `.history-row` for one day — day chip, then the day's newest blood
/// pressure, glucose, mood and pain, whichever check-in each came from.
class CheckInDayRow extends StatelessWidget {
  const CheckInDayRow({required this.day, required this.first, super.key, this.onTap});

  /// The day's check-ins, oldest first, as [groupCheckInsByDay] gives them.
  final List<CheckIn> day;
  final bool first;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    final d = day.first.recordedAt.toLocal();
    final newestFirst = day.reversed;
    R? newest<R>(R? Function(CheckIn c) pick) => newestFirst.map(pick).firstWhere((x) => x != null, orElse: () => null);

    final bp = newest((c) => c.vitals.systolic != null && c.vitals.diastolic != null ? c.vitals : null);
    final glucose = newest((c) => c.vitals.glucoseFasting ?? c.vitals.glucosePostMeal ?? c.vitals.glucoseRandom);
    final mood = newest((c) => c.mood);
    final pain = newest((c) => c.reportsPain ? c.painLevel.value : null);

    final row = Container(
      decoration: BoxDecoration(border: first ? null : const Border(top: BorderSide(color: AppColors.ink100))),
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
      child: Row(
        children: [
          SizedBox(
            width: 50,
            child: Column(
              children: [
                Text(
                  d.day.toString(),
                  style: Typo.num(size: FontSizes.subhead, weight: FontWeight.w800).copyWith(height: 1),
                ),
                Text(
                  checkInMonthShort(s, d),
                  style: Typo.metaOf(context, ar: s.rtl)
                      .copyWith(fontSize: FontSizes.eyebrow, letterSpacing: s.rtl ? 0 : 1.1),
                ),
              ],
            ),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Wrap(
              spacing: 8,
              runSpacing: 4,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                if (bp != null) ...[
                  const Icon(LucideIcons.activity, size: 14, color: AppColors.hueViolet),
                  Text(
                    '${bp.systolic}/${bp.diastolic}',
                    textDirection: TextDirection.ltr,
                    style: Typo.num(size: FontSizes.bodySm),
                  ),
                ],
                if (glucose != null) ...[
                  const Icon(LucideIcons.droplet, size: 14, color: AppColors.hueMint600),
                  Text('$glucose', style: Typo.num(size: FontSizes.bodySm)),
                ],
              ],
            ),
          ),
          if (mood != null) ...[
            MoodFace(level: mood.score, size: 26, color: moodColors[mood.score - 1]),
            const SizedBox(width: 10),
          ],
          if (pain != null) Pill('$pain', kind: painBadgeKind(pain), small: true, dot: false, ar: s.rtl),
        ],
      ),
    );
    // The row is drawn as glyphs and colour (a face, a pain pill); a screen
    // reader gets the same readings as one sentence instead.
    final c = s.strings.checkin;
    final p = s.strings.profile;
    final spoken = [
      '${d.day} ${s.strings.settings.cal_months.split('|')[d.month - 1]}',
      if (bp != null) '${p.m_bp} ${c.a11y_bp_value('${bp.systolic}', '${bp.diastolic}')} ${c.unit_bp}',
      if (glucose != null) '${p.m_glucose} $glucose ${c.unit_glu}',
      if (mood != null) '${p.m_mood} ${moodLabel(s, mood.score)}',
      if (pain != null) '${p.m_pain} ${painSpoken(s, pain)}',
    ].join(c.list_sep);
    return Semantics(
      button: onTap != null,
      label: spoken,
      excludeSemantics: true,
      onTap: onTap,
      child: onTap == null ? row : Pressable(onTap: onTap, scale: 0.99, child: row),
    );
  }
}

/// Short caption per check-in step, for [CheckInSteps].
String checkInStepLabel(PatientAppState s, String id) {
  final c = s.strings.checkin;
  return switch (id) {
    'mood' => c.st_mood,
    'bp' => c.st_bp,
    'glucose' => c.st_glucose,
    'heartRate' => c.st_heart_rate,
    'temperature' => c.st_temperature,
    'weight' => c.st_weight,
    'spo2' => c.st_spo2,
    'pain' => c.st_pain,
    'symptoms' => c.st_symptoms,
    kMedsCheckInStepId => c.st_meds,
    _ => id,
  };
}

/// The design-system Steps row (`UX Enhancement Screens.html`, "Full check-in
/// — DS Steps"): a numbered disc per step joined by a rule, the done ones
/// ticked, the current one filled and captioned in full ink.
///
/// Replaces the single progress bar the flow used to carry — the same progress
/// language the dispense and onboarding flows use, so a patient reads one
/// pattern everywhere.
class CheckInSteps extends StatelessWidget {
  const CheckInSteps({required this.s, required this.steps, required this.current, super.key});

  final PatientAppState s;
  final List<String> steps;
  final int current;

  /// A long check-in would squeeze the captions to nothing, so past a point
  /// the row keeps the discs and drops the words.
  static const _captionsUpTo = 5;

  @override
  Widget build(BuildContext context) {
    final accent = s.accent.main;
    // Large text leaves each caption a few letters: the discs stay, and the
    // step is named once, in full, under them.
    final large = BalsmWindow.isLargeText(context);
    final showCaptions = steps.length <= _captionsUpTo && !large;
    // Discs, ticks and rules are one fact for a screen reader: where you are.
    final spoken = steps.isEmpty
        ? ''
        : s.strings.checkin.a11y_step('${current + 1}', '${steps.length}', checkInStepLabel(s, steps[current]));
    final row = Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        ...steps.indexed.expand((e) {
          final (i, id) = e;
          return [
            if (i > 0)
              Expanded(
                child: Padding(
                  // Sits against the discs, not the captions under them.
                  padding: EdgeInsets.only(top: 12, bottom: showCaptions ? 20 : 0),
                  child: Container(height: 2, color: i <= current ? accent : AppColors.ink100),
                ),
              ),
            // Both the step and the rule are `flex: 1` in the design, so discs
            // land at even intervals whatever their captions measure.
            Expanded(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    width: 26,
                    height: 26,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: i <= current ? accent : AppColors.ink100,
                      shape: BoxShape.circle,
                    ),
                    child: i < current
                        ? const Icon(LucideIcons.check, size: 14, color: AppColors.white)
                        : Text(
                            '${i + 1}',
                            // A step number inside a fixed 26px disc; the
                            // step is named in scaled text under the row.
                            textScaler: TextScaler.noScaling,
                            textDirection: TextDirection.ltr,
                            style: Typo.num(
                              size: 12,
                              weight: FontWeight.w700,
                              // textHint on ink100 measured 4.16:1, under the 4.5 floor.
                              color: i <= current ? AppColors.white : ContrastPalette.of(context).textTertiary,
                            ),
                          ),
                  ),
                  if (showCaptions) ...[
                    const SizedBox(height: 6),
                    Text(
                      checkInStepLabel(s, id),
                      textAlign: TextAlign.center,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: Typo.bodySm(ar: s.rtl).copyWith(
                        fontSize: FontSizes.micro,
                        fontWeight: i == current ? FontWeight.w700 : FontWeight.w600,
                        color: i == current
                            ? AppColors.textPrimary
                            : i < current
                                ? ContrastPalette.of(context).textTertiary
                                : ContrastPalette.of(context).textHint,
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ];
        }),
      ],
    );
    return Semantics(
      label: spoken,
      excludeSemantics: true,
      child: large && spoken.isNotEmpty
          ? Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                row,
                const SizedBox(height: 6),
                Text(
                  spoken,
                  textAlign: TextAlign.center,
                  style: Typo.bodySm(ar: s.rtl).copyWith(fontWeight: FontWeight.w700, color: AppColors.textPrimary),
                ),
              ],
            )
          : row,
    );
  }
}
