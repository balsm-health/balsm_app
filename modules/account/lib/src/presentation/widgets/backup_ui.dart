import 'package:core/core.dart';
import 'package:material_ui/material_ui.dart';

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
  const BackupNote({required this.body, super.key, this.title, this.icon = Icons.info_outline, this.tone});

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

/// `SettingsSection`: a small icon and the section's name above its card.
class BackupSectionHeader extends StatelessWidget {
  const BackupSectionHeader({required this.icon, required this.title, super.key});

  final IconData icon;
  final String title;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsetsDirectional.fromSTEB(4, 22, 4, 10),
        child: Semantics(
          header: true,
          child: Row(
            children: [
              ExcludeSemantics(child: Icon(icon, size: 16, color: AppColors.textTertiary)),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  title,
                  style: const TextStyle(
                    fontSize: FontSizes.bodySm,
                    fontWeight: FontWeight.w700,
                    color: AppColors.textSecondary,
                  ),
                ),
              ),
            ],
          ),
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
  });

  /// Semantics identifier (`backup.*`).
  final String id;
  final IconData icon;
  final String label;
  final String? sublabel;
  final Widget? trailing;
  final VoidCallback? onTap;
  final bool danger;
}

/// A card of [BalsmListRow]s, each under its own Semantics identifier.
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
                child: BalsmListRow(
                  leading: Icon(e.$2.icon, color: e.$2.danger ? AppColors.danger : null),
                  label: e.$2.label,
                  sublabel: e.$2.sublabel,
                  trailing: e.$2.trailing,
                  onTap: e.$2.onTap,
                  showChevron: e.$2.onTap != null && e.$2.trailing == null,
                  showDivider: e.$1 < rows.length - 1,
                ),
              ),
            ),
          ],
        ),
      );
}

/// `BkCloudIcon`: the cloud's glyph on its tint. Google Drive's own green is
/// a vendor mark the app draws (`badges.dart`); this module uses the nearest
/// palette hue, since it cannot import the app.
class BackupCloudIcon extends StatelessWidget {
  const BackupCloudIcon({required this.target, super.key, this.size = 42});

  final BackupTarget target;
  final double size;

  @override
  Widget build(BuildContext context) {
    final (icon, fg, bg) = switch (target) {
      BackupTarget.icloud => (Icons.cloud_outlined, AppColors.hueBlue, AppColors.hueBlue50),
      BackupTarget.drive => (Icons.folder_open_outlined, AppColors.hueEmerald600, AppColors.hueEmerald50),
    };
    return ExcludeSemantics(
      child: Container(
        width: size,
        height: size,
        decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(AppRadii.control)),
        child: Icon(icon, size: size * 0.52, color: fg),
      ),
    );
  }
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
              padding: const EdgeInsetsDirectional.only(bottom: 8),
              decoration: const BoxDecoration(border: Border(bottom: BorderSide(color: AppColors.ink100))),
              child: Row(
                children: [
                  if (icon case final icon?) ...[icon, const SizedBox(width: 10)],
                  Expanded(
                    child: Semantics(
                      header: true,
                      child: Text(
                        title,
                        style: TextStyle(
                          fontSize: FontSizes.subhead,
                          fontWeight: FontWeight.w700,
                          color: danger ? AppColors.danger : AppColors.textPrimary,
                        ),
                      ),
                    ),
                  ),
                  IconButton(
                    tooltip: closeLabel,
                    onPressed: () => Navigator.maybePop(context),
                    icon: const Icon(Icons.close, size: 18, color: AppColors.textTertiary),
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
/// my password…").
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
            padding: const EdgeInsets.symmetric(vertical: 4),
            child: Row(
              children: [
                Checkbox(
                  value: value,
                  onChanged: (v) => onChanged(v ?? false),
                  activeColor: danger ? AppColors.danger : AccentScope.of(context).main,
                ),
                const SizedBox(width: 4),
                Expanded(
                  child: Text(
                    label,
                    style: const TextStyle(fontSize: FontSizes.bodySm, color: AppColors.textPrimary, height: 1.4),
                  ),
                ),
              ],
            ),
          ),
        ),
      );
}
