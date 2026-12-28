import 'package:core/core.dart';
import 'package:core/own_sync.dart';
import 'package:family/family.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../app_state.dart';
import '../../kit.dart';
import '../../own_sync/ui/own_sync_deletion.dart';
import 'family_kit.dart';
import 'growth_draft.dart';
import 'health_log_form.dart';
import 'profile_bar.dart';

/// Opens person [id]'s growth log (mother-child.jsx `MCGrowthScreen`).
Future<void> openGrowth(BuildContext context, HealthProfileId id) =>
    pushFamilyScreen<void>(context, name: 'family/growth', (_) => GrowthScreen(id: id));

/// A person's growth log — a manual list, no charts: the add form (weight
/// and/or height, and the day measured) above every entry, newest first.
/// Tapping an entry loads it into the form to edit in place; each row's bin
/// deletes it after a confirm sheet (`MCConfirmSheet`).
class GrowthScreen extends ConsumerStatefulWidget {
  const GrowthScreen({required this.id, super.key});
  final HealthProfileId id;
  @override
  ConsumerState<GrowthScreen> createState() => _GrowthScreenState();
}

class _GrowthScreenState extends ConsumerState<GrowthScreen> {
  final _weight = TextEditingController();
  final _height = TextEditingController();
  final Object _form = Object();
  bool _saving = false;

  PatientAppState get s => AppScope.of(context);

  @override
  void dispose() {
    _weight.dispose();
    _height.dispose();
    super.dispose();
  }

  bool get _typed => _weight.text.trim().isNotEmpty || _height.text.trim().isNotEmpty;

  Future<void> _add() async {
    if (_saving) return;
    final g = s.strings.growth;
    final messenger = ScaffoldMessenger.of(context);
    final wText = _weight.text.trim();
    final hText = _height.text.trim();
    final w = parseMeasure(wText);
    final h = parseMeasure(hText);
    if ((wText.isNotEmpty && w == null) || (hText.isNotEmpty && h == null)) {
      messenger.showSnackBar(SnackBar(content: Text(g.invalid(s.gender))));
      return;
    }
    setState(() => _saving = true);
    final GrowthDraft(:day, :editing) = ref.read(growthDraftProvider(_form));
    // Shown rounded: what was not typed is what it was.
    double? edited(double? now, String text, double? opened) => text == _textOf(opened) ? opened : now;
    final result = editing == null
        ? await ref.read(recordGrowthEntryUseCaseProvider)(
            measuredOn: day,
            weightKg: w,
            heightCm: h,
            now: DateTime.now(),
            profileId: widget.id,
          )
        : await ref.read(updateGrowthEntryUseCaseProvider)(
            id: editing.id,
            measuredOn: day,
            weightKg: edited(w, wText, editing.weightKg),
            heightCm: edited(h, hText, editing.heightCm),
            now: DateTime.now(),
            profileId: widget.id,
            since: editing,
          );
    if (!mounted) return;
    setState(() => _saving = false);
    if (result.isFailure) {
      final invalid = result.error is ValidationFailure;
      messenger.showSnackBar(
        SnackBar(
          content: Text(
            invalid ? g.invalid(s.gender) : s.saveFailed(result.error, orElse: s.strings.family.save_failed(s.gender)),
          ),
        ),
      );
      return;
    }
    _reset();
  }

  /// Back to adding a new entry, with an empty form dated today.
  void _reset() {
    _weight.clear();
    _height.clear();
    ref.read(growthDraftProvider(_form).notifier).reset();
  }

  static String _textOf(double? measure) => measure == null ? '' : formatMeasure(measure);

  void _startEdit(GrowthEntry e) {
    _weight.text = _textOf(e.weightKg);
    _height.text = _textOf(e.heightCm);
    ref.read(growthDraftProvider(_form).notifier).startEdit(e);
  }

  Future<void> _delete(GrowthEntry e) async {
    final g = s.strings.growth;
    final messenger = ScaffoldMessenger.of(context);
    final yes = await showFamilyConfirmSheet(
      context,
      name: 'growth/delete',
      title: g.delete_t,
      body: [g.delete_b, ref.alsoDeletedBySync(s, SyncKind.vitals, widget.id)].nonNulls.join(' '),
    );
    if (!yes || !mounted) return;
    final result = await ref.read(deleteGrowthEntryUseCaseProvider)(e.id, profileId: widget.id);
    if (!mounted) return;
    if (result.isFailure) {
      messenger.showSnackBar(SnackBar(content: Text(s.strings.family.save_failed(s.gender))));
      return;
    }
    if (ref.read(growthDraftProvider(_form)).editing?.id == e.id) _reset();
  }

  @override
  Widget build(BuildContext context) {
    final g = s.strings.growth;
    final entries = ref.watch(growthEntriesProvider(widget.id)).value;
    final editing = ref.watch(growthDraftProvider(_form).select((d) => d.editing));
    return FamilyScaffold(
      title: g.title,
      bar: const ProfileBar(),
      children: [
        PCard(
          padding: const EdgeInsetsDirectional.fromSTEB(16, 16, 16, 16),
          border: editing == null ? null : s.accent.main,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (editing != null)
                Padding(
                  padding: const EdgeInsetsDirectional.only(bottom: 12),
                  child: Text(
                    g.editing,
                    style: Typo.bodySm(ar: s.rtl).copyWith(fontWeight: FontWeight.w700, color: s.accent.d),
                  ),
                ),
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: LogField(
                      label: g.weight,
                      labelsChild: true,
                      child: _MeasureField(controller: _weight, label: g.weight),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: LogField(
                      label: g.height,
                      labelsChild: true,
                      child: _MeasureField(controller: _height, label: g.height),
                    ),
                  ),
                ],
              ),
              LogField(
                label: g.date,
                child: _GrowthDayField(form: _form),
              ),
              // Follows the fields themselves, so it is right however they
              // change: typed, filled from an entry (even the one already
              // loaded, which leaves the draft unchanged) or cleared.
              ListenableBuilder(
                listenable: Listenable.merge([_weight, _height]),
                builder: (context, _) => PButton(
                  editing == null ? g.add : g.save_changes,
                  large: true,
                  block: true,
                  accent: s.accent,
                  ar: s.rtl,
                  onTap: _typed && !_saving ? _add : null,
                ),
              ),
              if (editing != null) ...[
                const SizedBox(height: 8),
                PButton(g.cancel_edit, variant: BtnVariant.ghost, block: true, ar: s.rtl, onTap: _reset),
              ],
            ],
          ),
        ),
        Semantics(header: true, container: true, child: FamilySecHead(g.entries)),
        if (entries == null)
          const SizedBox.shrink()
        else if (entries.isEmpty)
          Text(g.empty, style: Typo.bodySmOf(context, ar: s.rtl))
        else
          PCard(
            padding: EdgeInsets.zero,
            child: ClipRRect(
              borderRadius: BorderRadius.circular(AppRadii.lg),
              child: Column(
                children: [
                  ...entries.indexed.map(
                    (e) => _EntryRow(
                      entry: e.$2,
                      divider: e.$1 > 0,
                      selected: editing?.id == e.$2.id,
                      onTap: () => _startEdit(e.$2),
                      onDelete: () => _delete(e.$2),
                    ),
                  ),
                ],
              ),
            ),
          ),
        if (entries != null && entries.isNotEmpty)
          Padding(
            padding: const EdgeInsetsDirectional.only(top: 10),
            child: Text(g.tap_hint(s.gender), style: Typo.metaOf(context, ar: s.rtl)),
          ),
      ],
    );
  }
}

/// A weight or height: digits (Western or Arabic-Indic) and one separator.
class _MeasureField extends StatelessWidget {
  const _MeasureField({required this.controller, required this.label});
  final TextEditingController controller;

  /// The visible label above, spoken as this field's own name.
  final String label;

  @override
  Widget build(BuildContext context) => Semantics(
        label: label,
        child: TextField(
          controller: controller,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          inputFormatters: [
            FilteringTextInputFormatter.allow(RegExp('[0-9٠-٩۰-۹.,٫]')),
            LengthLimitingTextInputFormatter(6),
          ],
          textDirection: TextDirection.ltr,
          style: Typo.num(weight: FontWeight.w500),
          decoration: logInputDecoration(context, AppScope.of(context), null),
        ),
      );
}

/// The day measured: not after today.
class _GrowthDayField extends ConsumerWidget {
  const _GrowthDayField({required this.form});
  final Object form;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final g = AppScope.of(context).strings.growth;
    final day = ref.watch(growthDraftProvider(form).select((d) => d.day));
    final now = DateTime.now();
    return LogDateField(
      value: day,
      title: g.date,
      first: DateTime(now.year - 120),
      last: now,
      onPicked: (d) => ref.read(growthDraftProvider(form).notifier).setDay(d),
    );
  }
}

/// One measurement: tap to edit it in the form above, or the bin to delete.
class _EntryRow extends StatelessWidget {
  const _EntryRow({
    required this.entry,
    required this.divider,
    required this.selected,
    required this.onTap,
    required this.onDelete,
  });
  final GrowthEntry entry;
  final bool divider;

  /// The entry is the one loaded in the form.
  final bool selected;
  final VoidCallback onTap;
  final VoidCallback onDelete;
  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    final g = s.strings.growth;
    final value = Typo.num();
    final large = BalsmWindow.isLargeText(context);
    final day = ExcludeSemantics(
      child: Text(
        formatDay(entry.measuredOn),
        textDirection: TextDirection.ltr,
        textAlign: s.rtl ? TextAlign.right : TextAlign.left,
        style:
            Typo.num(size: FontSizes.bodySm, weight: FontWeight.w500, color: ContrastPalette.of(context).textTertiary),
      ),
    );
    final weight = ExcludeSemantics(
      child: Text(switch (entry.weightKg) { final weightKg? => g.kg(formatMeasure(weightKg)), _ => '—' }, style: value),
    );
    final height = ExcludeSemantics(
      child: Text(
        switch (entry.heightCm) { final heightCm? => g.cm(formatMeasure(heightCm)), _ => '—' },
        textAlign: TextAlign.end,
        style: value,
      ),
    );
    // "12 Nov 2026, 12 kg, 88 cm" — the dash of a missing number is not read.
    final spoken = [
      formatDay(entry.measuredOn),
      if (entry.weightKg case final weightKg?) g.kg(formatMeasure(weightKg)),
      if (entry.heightCm case final heightCm?) g.cm(formatMeasure(heightCm)),
    ].join(', ');
    return Semantics(
      button: true,
      selected: selected,
      label: spoken,
      child: Pressable(
        onTap: onTap,
        child: Container(
          padding: const EdgeInsetsDirectional.fromSTEB(16, 8, 8, 8),
          decoration: BoxDecoration(
            color: selected ? s.accent.bg : null,
            border: divider ? const Border(top: BorderSide(color: AppColors.ink100)) : null,
          ),
          child: Row(
            children: [
              // Large text: the day on its own line and the two numbers under
              // it, instead of three columns squeezed beside the delete button.
              if (large)
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      day,
                      Wrap(spacing: 16, children: [weight, height]),
                    ],
                  ),
                )
              else ...[
                Expanded(child: day),
                weight,
                ConstrainedBox(constraints: const BoxConstraints(minWidth: 86), child: height),
              ],
              const SizedBox(width: 4),
              RoundBtn(
                icon: LucideIcons.trash2,
                semanticLabel: g.a11y_delete,
                ghost: true,
                iconSize: 16,
                fg: ContrastPalette.of(context).textTertiary,
                onTap: onDelete,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
