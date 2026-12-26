import 'package:core/core.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import 'backup_brand_marks.dart';

/// The design's tones for backup notes and the status card
/// (`backup.jsx` BK_TONE / BkNote): a wash behind, an ink for the icon.
enum BackupTone {
  ok(AppColors.successBackground, AppColors.onSuccessBackground),
  accent(AppColors.hueBlue50, AppColors.hueBlue600),
  warn(AppColors.warningBackground, AppColors.warningInk),
  danger(AppColors.dangerBackground, AppColors.danger),
  neutral(AppColors.ink50, AppColors.textSecondary);

  const BackupTone(this.background, this.ink);

  final Color background;
  final Color ink;
}

/// `BkNote`: an icon and a short text (optionally a bold first line) on a
/// tinted panel.
class BackupNote extends StatelessWidget {
  const BackupNote({required this.body, super.key, this.title, this.icon = LucideIcons.info, this.tone});

  final IconData icon;
  final BackupTone? tone;
  final String? title;
  final String body;

  @override
  Widget build(BuildContext context) {
    final t = tone;
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: t?.background ?? AppColors.ink50,
        borderRadius: BorderRadius.circular(AppRadii.md),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsetsDirectional.only(top: 2),
            child: ExcludeSemantics(child: Icon(icon, size: 16, color: t?.ink ?? AppColors.textTertiary)),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text.rich(
              TextSpan(
                children: [
                  if (title case final title?)
                    TextSpan(
                      text: '$title\n',
                      style: const TextStyle(fontWeight: FontWeight.w700, color: AppColors.textPrimary),
                    ),
                  TextSpan(text: body),
                ],
              ),
              style: const TextStyle(fontSize: FontSizes.bodySm, height: 1.5, color: AppColors.textSecondary),
            ),
          ),
        ],
      ),
    );
  }
}

/// `SettingsSection`: a small icon in the app accent and the section's name
/// above its card.
class BackupSectionHeader extends StatelessWidget {
  const BackupSectionHeader({required this.icon, required this.title, super.key, this.action});

  final IconData icon;
  final String title;

  /// Drawn at the end of the header row.
  final Widget? action;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsetsDirectional.fromSTEB(0, 18, 0, 10),
        child: Row(
          children: [
            ExcludeSemantics(child: Icon(icon, size: 16, color: AccentScope.of(context).main)),
            const SizedBox(width: 8),
            Expanded(
              child: Semantics(
                header: true,
                child: Text(
                  title,
                  style: const TextStyle(
                    fontSize: FontSizes.bodySm,
                    fontWeight: FontWeight.w700,
                    color: AppColors.textSecondary,
                  ),
                ),
              ),
            ),
            if (action case final action?) action,
          ],
        ),
      );
}

/// One row of a [BackupRowCard] (`SettingsActionRow` / `SettingsToggleRow`).
class BackupRowData {
  const BackupRowData({
    required this.id,
    required this.icon,
    required this.label,
    this.sublabel,
    this.trailing,
    this.onTap,
    this.danger = false,
    this.chevron = true,
  });

  /// Semantics identifier (`backup.*`).
  final String id;

  /// The glyph on the row's neutral tile; null for a row with no tile (the
  /// design's `SettingsToggleRow`).
  final IconData? icon;
  final String label;
  final String? sublabel;
  final Widget? trailing;
  final VoidCallback? onTap;
  final bool danger;

  /// Whether a tappable row without [trailing] ends in a chevron.
  final bool chevron;
}

/// A card of [BackupActionRow]s, each under its own Semantics identifier.
class BackupRowCard extends StatelessWidget {
  const BackupRowCard({required this.rows, super.key, this.header});

  final List<BackupRowData> rows;

  /// Drawn above the rows (the current cloud in "Where it's saved").
  final Widget? header;

  @override
  Widget build(BuildContext context) => Container(
        decoration: BoxDecoration(
          color: AppColors.surface,
          borderRadius: BorderRadius.circular(AppRadii.lg),
          border: Border.all(color: AppColors.border),
        ),
        clipBehavior: Clip.antiAlias,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (header case final header?) ...[
              header,
              if (rows.isNotEmpty) const Divider(height: 1, thickness: 1, color: AppColors.ink100),
            ],
            ...rows.indexed.map(
              (e) => Semantics(
                identifier: e.$2.id,
                container: true,
                child: BackupActionRow(row: e.$2, last: e.$1 == rows.length - 1),
              ),
            ),
          ],
        ),
      );
}

/// `SettingsActionRow` / `SettingsToggleRow`: a neutral icon tile (danger:
/// the red wash), the title and its line, then [BackupRowData.trailing] or a
/// chevron, over a hairline unless [last].
class BackupActionRow extends StatelessWidget {
  const BackupActionRow({required this.row, super.key, this.last = true});

  final BackupRowData row;
  final bool last;

  @override
  Widget build(BuildContext context) {
    final icon = row.icon;
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: row.onTap,
        highlightColor: AppColors.ink50,
        splashColor: Colors.transparent,
        child: Container(
          padding: const EdgeInsetsDirectional.fromSTEB(16, 14, 16, 14),
          decoration: BoxDecoration(
            border: last ? null : const Border(bottom: BorderSide(color: AppColors.ink100)),
          ),
          child: Row(
            children: [
              if (icon != null) ...[
                BackupIconTile(icon: icon, danger: row.danger),
                const SizedBox(width: 14),
              ],
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      row.label,
                      style: TextStyle(
                        fontSize: FontSizes.body,
                        fontWeight: FontWeight.w600,
                        color: row.danger ? AppColors.danger : AppColors.textPrimary,
                      ),
                    ),
                    if (row.sublabel case final sub?) ...[
                      const SizedBox(height: 2),
                      Text(
                        sub,
                        style: const TextStyle(fontSize: FontSizes.meta, height: 1.4, color: AppColors.textTertiary),
                      ),
                    ],
                  ],
                ),
              ),
              if (row.trailing case final trailing?) ...[
                const SizedBox(width: 14),
                trailing,
              ] else if (row.onTap != null && row.chevron) ...[
                const SizedBox(width: 8),
                const BackupChevron(),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

/// The 38×38 tile of a settings row: ink-50 with a grey glyph, or the red
/// wash with a red glyph for [danger].
class BackupIconTile extends StatelessWidget {
  const BackupIconTile({required this.icon, super.key, this.danger = false});

  final IconData icon;
  final bool danger;

  @override
  Widget build(BuildContext context) => ExcludeSemantics(
        child: Container(
          width: 38,
          height: 38,
          decoration: BoxDecoration(
            color: danger ? AppColors.dangerBackground : AppColors.ink50,
            borderRadius: BorderRadius.circular(AppRadii.md),
          ),
          child: Icon(icon, size: 18, color: danger ? AppColors.danger : AppColors.textSecondary),
        ),
      );
}

/// A row's trailing chevron, pointing forward in the reading direction.
class BackupChevron extends StatelessWidget {
  const BackupChevron({super.key});

  @override
  Widget build(BuildContext context) => ExcludeSemantics(
        child: Icon(
          Directionality.of(context) == TextDirection.rtl ? LucideIcons.chevronLeft : LucideIcons.chevronRight,
          size: 18,
          color: AppColors.textTertiary,
        ),
      );
}

/// `Switch` (`.b-switch`): a 40×23 pill, the app accent when on and the
/// control border (ink-500) when off, with a white thumb.
class BackupSwitch extends StatelessWidget {
  const BackupSwitch({required this.value, required this.onChanged, required this.label, super.key});

  final bool value;

  /// What the switch turns on, for a screen reader.
  final String label;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) => Semantics(
        toggled: value,
        label: label,
        // The excluded GestureDetector's tap goes with it; the node carries its own.
        onTap: () => onChanged(!value),
        excludeSemantics: true,
        child: GestureDetector(
          onTap: () => onChanged(!value),
          behavior: HitTestBehavior.opaque,
          // A 48dp target; the switch keeps its place at the row's end.
          child: Container(
            constraints: const BoxConstraints.tightFor(width: BalsmWindow.touchTarget, height: BalsmWindow.touchTarget),
            alignment: AlignmentDirectional.centerEnd,
            child: AnimatedContainer(
              duration: Motion.fast,
              curve: Motion.easeOut,
              width: 40,
              height: 23,
              padding: const EdgeInsets.all(2.5),
              alignment: value ? AlignmentDirectional.centerEnd : AlignmentDirectional.centerStart,
              decoration: BoxDecoration(
                color: value ? AccentScope.of(context).main : AppColors.ink500,
                borderRadius: BorderRadius.circular(AppRadii.pill),
              ),
              child: Container(
                width: 18,
                height: 18,
                decoration: const BoxDecoration(
                  color: AppColors.white,
                  shape: BoxShape.circle,
                  // rgba(20,32,43,.28)
                  boxShadow: [BoxShadow(color: AppColors.shadowStrong, blurRadius: 3, offset: Offset(0, 1))],
                ),
              ),
            ),
          ),
        ),
      );
}

/// A cloud's own mark on its light tile (`BkCloudIcon`), never a stand-in
/// glyph.
class BackupBrandTile extends StatelessWidget {
  const BackupBrandTile({required this.svg, required this.background, super.key, this.size = 42});

  final String svg;
  final Color background;
  final double size;

  @override
  Widget build(BuildContext context) => ExcludeSemantics(
        child: Container(
          width: size,
          height: size,
          alignment: Alignment.center,
          decoration: BoxDecoration(color: background, borderRadius: BorderRadius.circular(AppRadii.control)),
          child: SvgPicture.string(svg, width: size * 0.54, height: size * 0.54),
        ),
      );
}

/// `BkCloudIcon`: iCloud's or Google Drive's own mark on a light tile.
class BackupCloudIcon extends StatelessWidget {
  const BackupCloudIcon({required this.target, super.key, this.size = 42});

  final BackupTarget target;
  final double size;

  @override
  Widget build(BuildContext context) => switch (target) {
        BackupTarget.icloud => BackupBrandTile(svg: kBackupICloudSvg, background: AppColors.hueBlue50, size: size),
        BackupTarget.drive => BackupBrandTile(svg: kBackupDriveSvg, background: AppColors.hueEmerald50, size: size),
      };
}

/// Balsm Cloud: the Balsm mark on its aqua tile.
class BackupBalsmCloudIcon extends StatelessWidget {
  const BackupBalsmCloudIcon({super.key, this.size = 42});

  final double size;

  @override
  Widget build(BuildContext context) =>
      BackupBrandTile(svg: kBackupBalsmMarkSvg, background: AppColors.hueAqua50, size: size);
}

/// `AppModal`: the app sheet with a title row (an optional icon, a close
/// button) over a rule, then [children]. [danger] colours the title.
class BackupSheetFrame extends StatelessWidget {
  const BackupSheetFrame({
    required this.title,
    required this.closeLabel,
    required this.children,
    super.key,
    this.icon,
    this.danger = false,
  });

  final String title;
  final String closeLabel;
  final Widget? icon;
  final bool danger;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final rtl = Directionality.of(context) == TextDirection.rtl;
    return Material(
      color: AppColors.white,
      borderRadius: const BorderRadius.vertical(top: Radius.circular(AppRadii.xl)),
      clipBehavior: Clip.antiAlias,
      child: SingleChildScrollView(
        padding: EdgeInsetsDirectional.fromSTEB(
          20,
          10,
          20,
          MediaQuery.viewInsetsOf(context).bottom + MediaQuery.paddingOf(context).bottom + 28,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const SheetGrab(),
            const SizedBox(height: 12),
            Container(
              padding: const EdgeInsetsDirectional.only(bottom: 10),
              decoration: const BoxDecoration(border: Border(bottom: BorderSide(color: AppColors.ink100))),
              child: Row(
                children: [
                  if (icon case final icon?) ...[icon, const SizedBox(width: 12)],
                  Expanded(
                    child: Semantics(
                      header: true,
                      child: Text(
                        title,
                        style: Typo.displayFace(rtl).copyWith(
                          fontSize: FontSizes.headline,
                          fontWeight: FontWeight.w700,
                          height: 1.25,
                          color: danger ? AppColors.danger : AppColors.textPrimary,
                        ),
                      ),
                    ),
                  ),
                  IconButton(
                    tooltip: closeLabel,
                    onPressed: () => Navigator.maybePop(context),
                    icon: const Icon(LucideIcons.x, size: 20, color: AppColors.textSecondary),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 16),
            ...children,
          ],
        ),
      ),
    );
  }
}

/// An icon and a sentence, the lines of the move and delete sheets.
class BackupIconLine extends StatelessWidget {
  const BackupIconLine({required this.icon, required this.text, super.key});

  final IconData icon;
  final String text;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsetsDirectional.only(bottom: 12),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsetsDirectional.only(top: 2),
              child: ExcludeSemantics(child: Icon(icon, size: 17, color: AppColors.textTertiary)),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                text,
                style: const TextStyle(fontSize: FontSizes.bodySm, height: 1.5, color: AppColors.textPrimary),
              ),
            ),
          ],
        ),
      );
}

/// A checkbox with its label, both tappable ("I understand…", "I've saved
/// my password…"); the box is the design system's `.b-check`.
class BackupCheckRow extends StatelessWidget {
  const BackupCheckRow({
    required this.id,
    required this.label,
    required this.value,
    required this.onChanged,
    super.key,
    this.danger = false,
  });

  final String id;
  final String label;
  final bool value;
  final ValueChanged<bool> onChanged;
  final bool danger;

  @override
  Widget build(BuildContext context) => Semantics(
        identifier: id,
        container: true,
        checked: value,
        label: label,
        excludeSemantics: true,
        onTap: () => onChanged(!value),
        child: InkWell(
          onTap: () => onChanged(!value),
          borderRadius: BorderRadius.circular(AppRadii.sm),
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 8),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                BackupCheckBox(value: value, color: danger ? AppColors.danger : AccentScope.of(context).main),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    label,
                    style: const TextStyle(fontSize: FontSizes.bodySm, color: AppColors.textPrimary, height: 1.45),
                  ),
                ),
              ],
            ),
          ),
        ),
      );
}

/// `.b-check` box: 18×18, radius 5, a 1.5px control border; filled with
/// [color] and a white tick when checked.
class BackupCheckBox extends StatelessWidget {
  const BackupCheckBox({required this.value, required this.color, super.key});

  final bool value;
  final Color color;

  @override
  Widget build(BuildContext context) => AnimatedContainer(
        duration: Motion.fast,
        curve: Motion.easeOut,
        width: 18,
        height: 18,
        margin: const EdgeInsetsDirectional.only(top: 1),
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: value ? color : AppColors.white,
          borderRadius: BorderRadius.circular(AppRadii.checkbox),
          border: Border.all(color: value ? color : AppColors.ink500, width: 1.5),
        ),
        child: value ? const Icon(LucideIcons.check, size: 12, color: AppColors.white) : null,
      );
}

/// `.field` + `.b-input` for a password: the label above (13/600), a boxed
/// field 48 high with the control border (the accent when focused) and an
/// eye button that shows or hides what was typed.
class BackupPasswordField extends StatefulWidget {
  const BackupPasswordField({
    required this.label,
    required this.controller,
    required this.showLabel,
    required this.hideLabel,
    super.key,
    this.hint,
    this.autofocus = false,
    this.onSubmitted,
  });

  final String label;
  final TextEditingController controller;

  /// The eye button's names for screen readers.
  final String showLabel;
  final String hideLabel;
  final String? hint;
  final bool autofocus;
  final ValueChanged<String>? onSubmitted;

  @override
  State<BackupPasswordField> createState() => _BackupPasswordFieldState();
}

class _BackupPasswordFieldState extends State<BackupPasswordField> {
  // View-local: whether the typed text is shown.
  final _shown = ValueNotifier<bool>(false);

  @override
  void dispose() {
    _shown.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final accent = AccentScope.of(context);
    OutlineInputBorder border(Color c, [double w = 1]) => OutlineInputBorder(
          borderRadius: BorderRadius.circular(AppRadii.md),
          borderSide: BorderSide(color: c, width: w),
        );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ExcludeSemantics(
          child: Text(
            widget.label,
            style: const TextStyle(
              fontSize: FontSizes.bodySm,
              fontWeight: FontWeight.w600,
              color: AppColors.textSecondary,
            ),
          ),
        ),
        const SizedBox(height: 8),
        ValueListenableBuilder<bool>(
          valueListenable: _shown,
          builder: (context, shown, _) => Semantics(
            label: widget.label,
            child: TextField(
              controller: widget.controller,
              obscureText: !shown,
              autofocus: widget.autofocus,
              autocorrect: false,
              enableSuggestions: false,
              onSubmitted: widget.onSubmitted,
              style: const TextStyle(fontSize: FontSizes.body, color: AppColors.textPrimary),
              decoration: InputDecoration(
                hintText: widget.hint,
                hintStyle: const TextStyle(color: AppColors.textHint),
                isDense: true,
                filled: true,
                fillColor: AppColors.surface,
                contentPadding: const EdgeInsetsDirectional.fromSTEB(14, 14, 4, 14),
                enabledBorder: border(AppColors.ink500),
                border: border(AppColors.ink500),
                focusedBorder: border(accent.main, 1.5),
                suffixIcon: IconButton(
                  tooltip: shown ? widget.hideLabel : widget.showLabel,
                  onPressed: () => _shown.value = !shown,
                  icon: Icon(shown ? LucideIcons.eyeOff : LucideIcons.eye, size: 20, color: AppColors.textSecondary),
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}

/// One answer of a sheet's single choice (the stop sheet's "Keep it" /
/// "Delete it"): an icon, a title and its line, and a radio dot; the app
/// accent's border and wash when chosen, the danger red for [danger].
class BackupChoiceCard extends StatelessWidget {
  const BackupChoiceCard({
    required this.id,
    required this.icon,
    required this.title,
    required this.sublabel,
    required this.selected,
    required this.onTap,
    super.key,
    this.danger = false,
  });

  final String id;
  final IconData icon;
  final String title;
  final String sublabel;
  final bool selected;
  final VoidCallback onTap;
  final bool danger;

  @override
  Widget build(BuildContext context) {
    final accent = AccentScope.of(context);
    final on = danger ? AppColors.danger : accent.main;
    return Semantics(
      identifier: id,
      container: true,
      inMutuallyExclusiveGroup: true,
      checked: selected,
      label: '$title, $sublabel',
      excludeSemantics: true,
      onTap: onTap,
      child: Material(
        color: selected ? (danger ? AppColors.dangerBackground : accent.bg) : AppColors.surface,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppRadii.lg),
          side: BorderSide(color: selected ? on : AppColors.ink100, width: 1.5),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Row(
              children: [
                Icon(icon, size: 18, color: danger ? AppColors.danger : AppColors.textSecondary),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        title,
                        style: const TextStyle(
                          fontSize: FontSizes.body,
                          fontWeight: FontWeight.w600,
                          color: AppColors.textPrimary,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        sublabel,
                        style: const TextStyle(fontSize: FontSizes.meta, height: 1.45, color: AppColors.textTertiary),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 12),
                AnimatedContainer(
                  duration: Motion.fast,
                  curve: Motion.easeOut,
                  width: 20,
                  height: 20,
                  decoration: BoxDecoration(
                    color: AppColors.surface,
                    shape: BoxShape.circle,
                    border: Border.all(color: selected ? on : AppColors.textTertiary, width: selected ? 6 : 1.5),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// "After the first backup, only new and changed files upload…"
/// (`BkIncrLine`): said once, quietly, under Back up now.
class BackupIncrementalLine extends StatelessWidget {
  const BackupIncrementalLine({required this.text, super.key});

  final String text;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsetsDirectional.symmetric(horizontal: 4),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Padding(
              padding: EdgeInsetsDirectional.only(top: 2),
              child: ExcludeSemantics(
                child: Icon(LucideIcons.arrowUpFromLine, size: 13, color: AppColors.textTertiary),
              ),
            ),
            const SizedBox(width: 6),
            Expanded(
              child: Text(
                text,
                style: const TextStyle(fontSize: FontSizes.meta, height: 1.5, color: AppColors.textTertiary),
              ),
            ),
          ],
        ),
      );
}

/// One line of "What's in your backup" (`BkWhatsIn` Row): a green tick for
/// what is backed up, a grey minus for what never is.
class BackupScopeLine extends StatelessWidget {
  const BackupScopeLine({required this.text, required this.included, super.key});

  final String text;
  final bool included;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 7),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsetsDirectional.only(top: 2),
              child: ExcludeSemantics(
                child: Icon(
                  included ? LucideIcons.circleCheck : LucideIcons.circleMinus,
                  size: 17,
                  color: included ? AppColors.onSuccessBackground : AppColors.textHint,
                ),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                text,
                style: const TextStyle(fontSize: FontSizes.bodySm, height: 1.5, color: AppColors.textPrimary),
              ),
            ),
          ],
        ),
      );
}
