import 'package:core/core.dart';
import 'package:family/family.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pregnancy/pregnancy.dart';

import '../../app_state.dart';
import '../../i18n/strings.i69n.dart';
import '../../kit.dart';
import '../../own_sync/ui/own_sync_file_note.dart';
import '../../widgets/vault_file_viewer.dart';
import '../family/family_kit.dart';

/// Shared pieces of the pregnancy screens (mother-child.jsx `MC_KINDS`,
/// `mcBabyLabel`, `mcPregType`, `MCItemRow`).

/// The family member whose pregnancy a screen shows (mother-child.jsx
/// `useMCPreg` owner), or null for the account holder's own — [mother] null
/// or their self profile id, which is no member.
FamilyMember? pregnancyOwner(WidgetRef ref, HealthProfileId? mother) => mother == null
    ? null
    : (ref.watch(familyMembersProvider).value ?? const <FamilyMember>[]).where((m) => m.id == mother).firstOrNull;

/// `mcBabyLabel` — the name the mother gave, "Baby" for an only baby, or
/// "Baby A"… ("الطفل الأول"…) by position among every baby of the pregnancy.
String babyLabel(PatientAppState s, PregnancyBaby baby, List<PregnancyBaby> all) {
  final p = s.strings.pregnancy;
  return switch (BabyLabel.of(baby, all)) {
    NamedBaby(:final name) => name,
    OnlyBaby() => p.baby,
    LetteredBaby(:final index) => p.baby_lettered(_letter(p, index)),
  };
}

String _letter(PregnancyStrings p, int index) {
  final letters = p.baby_letters.split('|');
  return index < letters.length ? letters[index] : '${index + 1}';
}

/// "First trimester"… for trimester [n] (1–3).
String trimesterLabel(PatientAppState s, int n) {
  final p = s.strings.pregnancy;
  return switch (n) { 1 => p.tri_1, 2 => p.tri_2, _ => p.tri_3 };
}

/// "12 days to go", "Due today" or "3 days past your due date" for [info].
String dueLine(PatientAppState s, PregnancyInfo info) {
  final p = s.strings.pregnancy;
  if (info.daysLeft > 0) return p.days_to_go(info.daysLeft);
  if (info.daysLeft == 0) return p.due_today;
  return p.days_past_due(-info.daysLeft);
}

/// `mcPregType` — "Twin pregnancy"…, or null for a single baby.
String? pregnancyTypeLabel(PatientAppState s, int babies) {
  final p = s.strings.pregnancy;
  return switch (babies) {
    <= 1 => null,
    2 => p.type_2,
    3 => p.type_3,
    4 => p.type_4,
    _ => p.type_n(babies),
  };
}

/// `MC_KINDS` — label and icon of an item kind.
String itemKindLabel(PatientAppState s, ItemKind kind) {
  final p = s.strings.pregnancy;
  return switch (kind) { ItemKind.scan => p.kind_scan, ItemKind.measure => p.kind_measure, ItemKind.doc => p.kind_doc };
}

IconData itemKindIcon(ItemKind kind) => switch (kind) {
      ItemKind.scan => LucideIcons.scanLine,
      ItemKind.measure => LucideIcons.ruler,
      ItemKind.doc => LucideIcons.fileText,
    };

/// The aqua wash and ink of everything about a baby.
const Color babyWash = AppColors.hueAqua50;
const Color babyInk = AppColors.hueAquaInk;

/// Picks a calendar day with the app's date sheet.
Future<DateTime?> pickDay(
  BuildContext context, {
  required String title,
  required DateTime first,
  required DateTime last,
  DateTime? initial,
}) {
  final s = AppScope.of(context);
  return showBalsmDatePicker(
    context,
    initial: initial,
    firstDate: first,
    lastDate: last,
    title: title,
    confirmLabel: s.strings.onboarding.dob_confirm,
    months: s.strings.settings.cal_months.split('|'),
    weekdays: s.strings.settings.cal_weekdays.split('|'),
    rtl: s.rtl,
    accent: s.accent.main,
  );
}

/// A tappable field showing a picked day (or [placeholder]).
class DayField extends StatelessWidget {
  const DayField({required this.value, required this.placeholder, required this.onTap, super.key});
  final DateTime? value;
  final String placeholder;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    final v = value;
    return Semantics(
      button: true,
      child: GestureDetector(
        onTap: onTap,
        child: InputDecorator(
          decoration: fieldDecoration(context, s, null),
          child: Row(
            children: [
              Icon(LucideIcons.calendar, size: 17, color: ContrastPalette.of(context).textTertiary),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  v == null ? placeholder : formatDay(v),
                  textDirection: TextDirection.ltr,
                  textAlign: s.rtl ? TextAlign.right : TextAlign.left,
                  style: Typo.body(ar: s.rtl)
                      .copyWith(color: v == null ? ContrastPalette.of(context).textTertiary : AppColors.textPrimary),
                ),
              ),
              Icon(LucideIcons.chevronDown, size: 15, color: ContrastPalette.of(context).textTertiary),
            ],
          ),
        ),
      ),
    );
  }
}

/// The outlined input look of the family forms.
InputDecoration fieldDecoration(BuildContext context, PatientAppState s, String? hint) => InputDecoration(
      hintText: hint,
      hintStyle: Typo.body(ar: s.rtl).copyWith(color: ContrastPalette.of(context).textHint),
      filled: true,
      fillColor: AppColors.white,
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 15),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(AppRadii.md),
        borderSide:
            BorderSide(color: ContrastPalette.of(context).border, width: ContrastPalette.of(context).outline(1.5)),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(AppRadii.md),
        borderSide:
            BorderSide(color: ContrastPalette.of(context).border, width: ContrastPalette.of(context).outline(1.5)),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(AppRadii.md),
        borderSide: BorderSide(color: ContrastPalette.of(context).accent(s.accent).main, width: 1.5),
      ),
    );

/// A labelled form field.
class LabelledField extends StatelessWidget {
  const LabelledField({required this.label, required this.child, super.key, this.help, this.labelsChild = false});
  final String label;
  final Widget child;
  final String? help;

  /// Whether [child] is a field that already carries [label] as its own
  /// semantics label; then the drawn label is not read a second time.
  final bool labelsChild;

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    return Padding(
      padding: const EdgeInsets.only(bottom: 18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          ExcludeSemantics(
            excluding: labelsChild,
            child: Text(
              label,
              style: Typo.meta(ar: s.rtl)
                  .copyWith(fontWeight: FontWeight.w600, color: ContrastPalette.of(context).textSecondary),
            ),
          ),
          const SizedBox(height: 8),
          child,
          if (help case final help?) ...[
            const SizedBox(height: 6),
            Text(help, style: Typo.metaOf(context, ar: s.rtl)),
          ],
        ],
      ),
    );
  }
}

/// `MCItemRow` — one pregnancy item: kind icon, title, date and week, the
/// values as entered, and badges for a shared report and an attached file.
class PregnancyItemRow extends StatelessWidget {
  const PregnancyItemRow({required this.item, required this.pregnancy, required this.babies, super.key});
  final PregnancyItem item;
  final Pregnancy pregnancy;
  final List<PregnancyBaby> babies;

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    final p = s.strings.pregnancy;
    final it = item;
    final me = it.about == ItemAbout.me;
    final week = PregnancyInfo.weekAt(pregnancy.dueDate, it.recordedOn);
    final strong = Typo.num(size: FontSizes.bodySm, weight: FontWeight.w700);
    final values = <InlineSpan>[
      if (it.fetalHeartRateBpm != null)
        TextSpan(
          children: [
            TextSpan(text: '${p.hr} '),
            TextSpan(text: '${it.fetalHeartRateBpm}', style: strong),
            TextSpan(text: ' ${p.bpm}'),
          ],
        ),
      if (it.estimatedFetalWeightG != null)
        TextSpan(
          children: [
            TextSpan(text: '${p.efw} '),
            TextSpan(text: '${it.estimatedFetalWeightG}', style: strong),
            TextSpan(text: ' ${p.grams}'),
          ],
        ),
      if (it.otherLabel != null && it.otherValue != null)
        TextSpan(
          children: [
            TextSpan(text: '${it.otherLabel} '),
            TextSpan(
              text: it.otherValue,
              style: const TextStyle(fontWeight: FontWeight.w700, color: AppColors.textPrimary),
            ),
          ],
        ),
    ];
    final shared = it.isShared;
    final ref = it.attachmentRef;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          IconSquare(
            itemKindIcon(it.kind),
            bg: me ? s.accent.bg : babyWash,
            fg: me ? s.accent.d : babyInk,
            iconSize: 18,
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  it.title ?? itemKindLabel(s, it.kind),
                  style: Typo.body(ar: s.rtl).copyWith(fontWeight: FontWeight.w600, color: AppColors.textPrimary),
                ),
                Text('${formatDay(it.recordedOn)} · ${p.week_lower(week)}', style: Typo.metaOf(context, ar: s.rtl)),
                if (values.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.only(top: 4),
                    child: Wrap(
                      spacing: 10,
                      runSpacing: 2,
                      children: [
                        ...values.map((v) => Text.rich(v, style: Typo.bodySmOf(context, ar: s.rtl))),
                      ],
                    ),
                  ),
                if (shared || ref != null)
                  Padding(
                    padding: const EdgeInsets.only(top: 6),
                    child: Wrap(
                      spacing: 6,
                      runSpacing: 6,
                      children: [
                        if (shared) _Badge(icon: LucideIcons.link2, label: _sharedLabel(s, it)),
                        if (ref != null)
                          _Badge(
                            icon: LucideIcons.paperclip,
                            label: p.file_attached,
                            outlined: true,
                            onTap: () => VaultFileViewer.open(
                              context,
                              path: ref,
                              title: it.title ?? itemKindLabel(s, it.kind),
                              date: it.recordedOn,
                            ),
                          ),
                      ],
                    ),
                  ),
                if (ref != null) OwnSyncFileNote(s: s, paths: [ref]),
              ],
            ),
          ),
        ],
      ),
    );
  }

  String _sharedLabel(PatientAppState s, PregnancyItem it) {
    final p = s.strings.pregnancy;
    if (it.babyIds.length == babies.length) return p.shared_all;
    return it.babyIds
        .map((id) => babies.where((b) => b.id == id).firstOrNull)
        .nonNulls
        .map((b) => babyLabel(s, b, babies))
        .join(p.list_sep);
  }
}

class _Badge extends StatelessWidget {
  const _Badge({required this.icon, required this.label, this.outlined = false, this.onTap});
  final IconData icon;
  final String label;
  final bool outlined;
  final VoidCallback? onTap;
  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    final badge = Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: outlined ? AppColors.white : AppColors.neutralBackground,
        borderRadius: BorderRadius.circular(AppRadii.pill),
        border: outlined ? ContrastPalette.of(context).boxBorder : null,
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 12, color: ContrastPalette.of(context).textSecondary),
          const SizedBox(width: 5),
          Flexible(
            child: Text(
              label,
              style: Typo.meta(ar: s.rtl)
                  .copyWith(color: ContrastPalette.of(context).textSecondary, fontWeight: FontWeight.w600),
            ),
          ),
        ],
      ),
    );
    if (onTap == null) return badge;
    return Semantics(button: true, child: Pressable(onTap: onTap, child: badge));
  }
}

/// A white card holding rows separated by hairlines.
class RowsCard extends StatelessWidget {
  const RowsCard({required this.children, super.key});
  final List<Widget> children;
  @override
  Widget build(BuildContext context) => PCard(
        padding: EdgeInsets.zero,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            ...children.indexed.expand((e) {
              final (i, c) = e;
              return [
                if (i > 0) const Divider(height: 1, thickness: 1, color: AppColors.ink100),
                c,
              ];
            }),
          ],
        ),
      );
}

/// A tappable list row with a chevron (`list-row` + `rchev`).
class ChevronRow extends StatelessWidget {
  const ChevronRow({required this.label, required this.onTap, super.key, this.icon, this.danger = false});
  final String label;
  final VoidCallback onTap;
  final IconData? icon;
  final bool danger;
  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    return Semantics(
      button: true,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
          child: Row(
            children: [
              if (icon case final icon?) ...[
                IconSquare(
                  icon,
                  bg: AppColors.ink50,
                  fg: ContrastPalette.of(context).textSecondary,
                  size: 34,
                  iconSize: 18,
                ),
                const SizedBox(width: 12),
              ],
              Expanded(
                child: Text(
                  label,
                  style: Typo.body(ar: s.rtl)
                      .copyWith(color: danger ? AppColors.danger : AppColors.textPrimary, fontWeight: FontWeight.w500),
                ),
              ),
              Icon(forwardChevron(context), size: 18, color: ContrastPalette.of(context).textHint),
            ],
          ),
        ),
      ),
    );
  }
}
