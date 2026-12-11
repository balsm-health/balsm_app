import 'package:core/core.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../app_state.dart';
import '../kit.dart';
import '../responsive.dart';
import 'med_plan_draft.dart';
import 'select_field.dart';

export 'med_plan_draft.dart';

/// The medication fields card: name, dose, notes, frequency, duration and when
/// it's taken.
///
/// The card owns its text controllers (view state); every edit reports a new
/// [MedPlanDraft] through [onChanged], and the owner keeps it in a Notifier
/// (its Save button depends on the name). The controllers start from [draft]
/// once, so the owner keys a card per medication.
class MedPlanCard extends StatefulWidget {
  const MedPlanCard({required this.draft, required this.onChanged, super.key, this.onRemove});
  final MedPlanDraft draft;
  final ValueChanged<MedPlanDraft> onChanged;

  /// Shows the remove button when set (more than one med in a prescription).
  final VoidCallback? onRemove;

  @override
  State<MedPlanCard> createState() => _MedPlanCardState();
}

class _MedPlanCardState extends State<MedPlanCard> {
  late final _name = TextEditingController(text: widget.draft.name);
  late final _dose = TextEditingController(text: widget.draft.dose);
  late final _notes = TextEditingController(text: widget.draft.notes);
  late final _freqN = TextEditingController(text: widget.draft.freqN);
  late final _freqOther = TextEditingController(text: widget.draft.freqOther);
  late final _durN = TextEditingController(text: widget.draft.durN);
  late final _durOther = TextEditingController(text: widget.draft.durOther);

  @override
  void dispose() {
    for (final c in [_name, _dose, _notes, _freqN, _freqOther, _durN, _durOther]) {
      c.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final palette = ContrastPalette.of(context);
    final s = AppScope.of(context);
    final m = s.strings.meds;
    final d = widget.draft;
    final onChanged = widget.onChanged;
    final onRemove = widget.onRemove;
    return PCard(
      margin: EdgeInsets.zero,
      padding: const EdgeInsets.all(14),
      child: Stack(
        children: [
          Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _Input(
                controller: _name,
                label: m.rx_med_name_ph,
                hint: m.rx_med_name_ph,
                onChanged: (v) => onChanged(d.copyWith(name: v)),
                maxLength: 100,
              ),
              const SizedBox(height: 12),
              _Input(
                controller: _dose,
                label: m.rx_med_dose_ph,
                hint: m.rx_med_dose_ph,
                onChanged: (v) => onChanged(d.copyWith(dose: v)),
                maxLength: 50,
              ),
              const SizedBox(height: 12),
              _Input(
                controller: _notes,
                label: m.rx_med_desc_ph,
                hint: m.rx_med_desc_ph,
                onChanged: (v) => onChanged(d.copyWith(notes: v)),
                lines: 2,
                maxLength: 500,
              ),
              const SizedBox(height: 12),
              // The select below reads its name with its value.
              ExcludeSemantics(child: _FieldLabel(m.rx_frequency)),
              Row(
                children: [
                  Expanded(
                    child: SelectField<String>(
                      value: d.freqType,
                      semanticsLabel: m.rx_frequency,
                      items: [
                        ('once', m.freq_once),
                        ('per_day', m.freq_per_day),
                        ('every_x', m.freq_every_x),
                        ('other', m.freq_other),
                      ],
                      onChanged: (v) => onChanged(d.copyWith(freqType: v).synced()),
                    ),
                  ),
                  if (d.freqType == 'per_day' || d.freqType == 'every_x') ...[
                    const SizedBox(width: 8),
                    SizedBox(
                      width: 64,
                      child: _Input(
                        controller: _freqN,
                        label: d.freqType == 'per_day' ? m.freq_per_day : m.freq_every,
                        number: true,
                        onChanged: (v) => onChanged(d.copyWith(freqN: v).synced()),
                      ),
                    ),
                  ],
                  if (d.freqType == 'every_x') ...[
                    const SizedBox(width: 8),
                    Expanded(
                      child: SelectField<String>(
                        value: d.freqUnit,
                        items: [('hours', m.unit_hours), ('days', m.unit_days)],
                        onChanged: (v) => onChanged(d.copyWith(freqUnit: v).synced()),
                      ),
                    ),
                  ],
                ],
              ),
              if (d.freqType == 'other') ...[
                const SizedBox(height: 8),
                _Input(
                  controller: _freqOther,
                  label: m.freq_other_ph(s.gender),
                  hint: m.freq_other_ph(s.gender),
                  onChanged: (v) => onChanged(d.copyWith(freqOther: v)),
                ),
              ],
              const SizedBox(height: 12),
              ExcludeSemantics(child: _FieldLabel(m.rx_duration)),
              SelectField<String>(
                value: d.durType,
                semanticsLabel: m.rx_duration,
                items: [
                  ('period', m.dur_period),
                  ('until_empty', m.dur_until_empty),
                  ('ongoing', m.dur_ongoing),
                  ('other', m.dur_other),
                ],
                onChanged: (v) => onChanged(d.copyWith(durType: v)),
              ),
              if (d.durType == 'period') ...[
                const SizedBox(height: 8),
                Row(
                  children: [
                    SizedBox(
                      width: 64,
                      child: _Input(
                        controller: _durN,
                        label: m.rx_duration,
                        hint: '1',
                        number: true,
                        onChanged: (v) => onChanged(d.copyWith(durN: v)),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: SelectField<String>(
                        value: d.durUnit,
                        items: [('days', m.unit_days), ('weeks', m.unit_weeks), ('months', m.unit_months)],
                        onChanged: (v) => onChanged(d.copyWith(durUnit: v)),
                      ),
                    ),
                  ],
                ),
              ],
              if (d.durType == 'other') ...[
                const SizedBox(height: 8),
                _Input(
                  controller: _durOther,
                  label: m.dur_other_ph(s.gender),
                  hint: m.dur_other_ph(s.gender),
                  onChanged: (v) => onChanged(d.copyWith(durOther: v)),
                ),
              ],
              const SizedBox(height: 14),
              _Timing(draft: d, onChanged: onChanged),
            ],
          ),
          if (onRemove != null)
            // A "Remove" button (it was read as "Close", with no role). The hit
            // area stays the drawn 26: a 48 square here would sit over the name
            // field's end and turn a stray tap into a removal.
            PositionedDirectional(
              top: 0,
              end: 0,
              child: Semantics(
                button: true,
                label: s.strings.common.a11y_remove(d.name).trim(),
                onTap: onRemove,
                excludeSemantics: true,
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: onRemove,
                  child: Container(
                    width: 26,
                    height: 26,
                    decoration: const BoxDecoration(color: AppColors.ink50, shape: BoxShape.circle),
                    child: Icon(LucideIcons.x, size: 13, color: palette.textTertiary),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// When the doses happen: Morning/Evening for one dose a day (the design's
/// segmented control), editable time chips for several, or the first dose of an
/// hourly interval.
class _Timing extends StatelessWidget {
  const _Timing({required this.draft, required this.onChanged});
  final MedPlanDraft draft;
  final ValueChanged<MedPlanDraft> onChanged;

  Future<void> _pick(BuildContext context, int i) async {
    final parts = draft.times[i].split(':');
    final picked = await showTimePicker(
      routeSettings: const RouteSettings(name: 'time_picker'),
      context: context,
      initialTime: TimeOfDay(hour: int.parse(parts[0]), minute: int.parse(parts[1])),
    );
    // The sheet may have closed while the picker was up.
    if (picked == null || !context.mounted) return;
    onChanged(
      draft.withTime(i, '${picked.hour.toString().padLeft(2, '0')}:${picked.minute.toString().padLeft(2, '0')}'),
    );
  }

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    final m = s.strings.meds;
    return switch (draft.timing) {
      MedTiming.halfOfDay => Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _FieldLabel(m.med_when, strong: true),
            // Side by side; stacked at large text.
            AdaptiveRow(
              breakpoint: 0,
              gap: 8,
              children: [
                ...[
                  (false, LucideIcons.sunrise, m.morning),
                  (true, LucideIcons.moon, m.evening),
                ].map((e) {
                  final (evening, icon, label) = e;
                  return _Choice(
                    selected: draft.evening == evening,
                    icon: icon,
                    label: label,
                    onTap: () => onChanged(draft.copyWith(evening: evening)),
                  );
                }),
              ],
            ),
          ],
        ),
      MedTiming.times || MedTiming.firstDose => Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _FieldLabel(draft.timing == MedTiming.times ? m.med_dose_times : m.med_first_dose, strong: true),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                ...draft.times.indexed.map(
                  (e) => _Choice(
                    selected: true,
                    icon: LucideIcons.clock,
                    label: e.$2,
                    numeric: true,
                    onTap: () => _pick(context, e.$1),
                  ),
                ),
              ],
            ),
          ],
        ),
    };
  }
}

/// A 44px option button (in a 48 target), accent-washed when selected (AddMedSheet `seg`).
class _Choice extends StatelessWidget {
  const _Choice({
    required this.selected,
    required this.icon,
    required this.label,
    required this.onTap,
    this.numeric = false,
  });
  final bool selected;
  final IconData icon;
  final String label;
  final VoidCallback onTap;
  final bool numeric;

  @override
  Widget build(BuildContext context) {
    final palette = ContrastPalette.of(context);
    final s = AppScope.of(context);
    final fg = selected ? palette.accent(s.accent).d : palette.textSecondary;
    return Pressable(
      onTap: onTap,
      scale: 0.97,
      button: true,
      selected: selected,
      // Drawn 44 high (taller when a label wraps at large text), tapped in
      // 48 at the least (the smallest target Android accepts); padding, not a
      // centring box, so the width stays the parent's.
      child: Padding(
        padding: const EdgeInsetsDirectional.symmetric(vertical: 2),
        child: AnimatedContainer(
          duration: Motion.base,
          curve: Motion.easeOut,
          constraints: const BoxConstraints(minHeight: 44),
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
          decoration: BoxDecoration(
            color: selected ? s.accent.bg : AppColors.white,
            borderRadius: BorderRadius.circular(AppRadii.md),
            border: Border.all(
              color: selected ? palette.ink(s.accent.main) : palette.border,
              width: palette.outline(1.5, focused: selected),
            ),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(icon, size: 16, color: fg),
              const SizedBox(width: 7),
              Flexible(
                child: Text(
                  label,
                  style: numeric
                      ? Typo.num(size: FontSizes.bodySm, color: fg)
                      : Typo.bodySm(ar: s.rtl).copyWith(fontWeight: FontWeight.w600, color: fg),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _FieldLabel extends StatelessWidget {
  const _FieldLabel(this.text, {this.strong = false});
  final String text;
  final bool strong;

  @override
  Widget build(BuildContext context) {
    final palette = ContrastPalette.of(context);
    final s = AppScope.of(context);
    return Padding(
      padding: EdgeInsets.only(bottom: strong ? 8 : 6),
      child: Text(
        text,
        style: strong
            ? Typo.bodySm(ar: s.rtl).copyWith(fontWeight: FontWeight.w600, color: palette.textSecondary)
            : Typo.meta(ar: s.rtl).copyWith(fontWeight: FontWeight.w600, color: palette.textTertiary),
      ),
    );
  }
}

OutlineInputBorder _border(Color color, double width) => OutlineInputBorder(
      borderRadius: BorderRadius.circular(AppRadii.md),
      borderSide: BorderSide(color: color, width: width),
    );

class _Input extends StatelessWidget {
  const _Input({
    required this.controller,
    required this.label,
    required this.onChanged,
    this.hint,
    this.lines = 1,
    this.number = false,
    this.maxLength,
  });
  final TextEditingController controller;

  /// The field's spoken name. Most of these fields have no label above, so
  /// it is their hint, kept after typing (and then not read twice).
  final String label;
  final ValueChanged<String> onChanged;
  final String? hint;
  final int lines;
  final bool number;

  /// A hard cap, so a pasted essay cannot become a medicine name.
  final int? maxLength;

  @override
  Widget build(BuildContext context) {
    final palette = ContrastPalette.of(context);
    final s = AppScope.of(context);
    final decoration = InputDecoration(
      hintText: label == hint ? null : hint,
      counterText: '',
      hintStyle: Typo.body(ar: s.rtl).copyWith(color: palette.textHint, fontSize: FontSizes.subhead),
      filled: true,
      fillColor: AppColors.white,
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 15),
      border: _border(palette.border, palette.outline(1.5)),
      enabledBorder: _border(palette.border, palette.outline(1.5)),
      focusedBorder: _border(palette.ink(s.accent.main), palette.outline(1.5, focused: true)),
    );
    return Semantics(
      label: label,
      child: TextField(
        controller: controller,
        minLines: lines,
        maxLines: lines,
        maxLength: maxLength,
        keyboardType: number ? TextInputType.number : TextInputType.text,
        textAlign: number ? TextAlign.center : TextAlign.start,
        onChanged: onChanged,
        style: Typo.body(ar: s.rtl).copyWith(color: AppColors.textPrimary, fontSize: FontSizes.subhead),
        decoration: label == hint ? decoration.withUnspokenHint(label) : decoration,
      ),
    );
  }
}
