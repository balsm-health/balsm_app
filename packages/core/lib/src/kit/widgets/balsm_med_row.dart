import 'package:material_ui/material_ui.dart';
import '../tokens.dart';

enum BalsmMedTone { info, controlled, success }

/// Med row porting prototype `.med-row` (icon + name + dose + status/action).
/// Tone: `info` (hue-blue), `controlled` (hue-violet), `success` (mint).
///
/// The row reads as one node: name, dose and a text [trailing] (a status pill
/// such as "Taken") are spoken together, as a button when [onTap] is set. The
/// tone colour is never the only signal — pass the status as text. Trailing
/// controls with their own actions (Take / Skip) stay separate nodes; see
/// [mergeTrailing].
class BalsmMedRow extends StatelessWidget {
  const BalsmMedRow({
    required this.name,
    required this.dose,
    required this.tone,
    super.key,
    this.icon = Icons.medication_rounded,
    this.trailing,
    this.showDivider = true,
    this.onTap,
    this.mergeTrailing,
  });

  final String name;
  final String dose;
  final BalsmMedTone tone;
  final IconData icon;
  final Widget? trailing;
  final bool showDivider;
  final VoidCallback? onTap;

  /// Whether a text [trailing] (a status pill, a value) is read in the row's
  /// own node. Defaults to true for a tappable row and false otherwise, where
  /// the trailing is usually action buttons that must stay separate nodes.
  /// Pass true for a non-tappable row whose trailing is only a status.
  final bool? mergeTrailing;

  @override
  Widget build(BuildContext context) {
    final palette = ContrastPalette.of(context);
    final (bg, fg) = _toneColors;
    return Semantics(
      container: true,
      button: onTap != null,
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: onTap,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 14),
                child: Row(
                  children: [
                    ExcludeSemantics(
                      child: Container(
                        width: 42,
                        height: 42,
                        decoration: BoxDecoration(
                          color: bg,
                          borderRadius: BorderRadius.circular(AppRadii.md),
                        ),
                        child: Icon(icon, size: 21, color: fg),
                      ),
                    ),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            name,
                            style: const TextStyle(
                              fontWeight: FontWeight.w600,
                              fontSize: FontSizes.body,
                              color: AppColors.textPrimary,
                            ),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                          const SizedBox(height: 2),
                          Text(
                            dose,
                            style: TextStyle(
                              fontSize: FontSizes.bodySm,
                              color: palette.textTertiary,
                            ),
                          ),
                        ],
                      ),
                    ),
                    if (trailing case final trailing?) ...[
                      const SizedBox(width: 12),
                      if (mergeTrailing ?? onTap != null) trailing else Semantics(container: true, child: trailing),
                    ],
                  ],
                ),
              ),
              if (showDivider)
                const Divider(
                  height: 1,
                  thickness: 1,
                  color: AppColors.ink100,
                  indent: 18,
                  endIndent: 18,
                ),
            ],
          ),
        ),
      ),
    );
  }

  (Color, Color) get _toneColors {
    switch (tone) {
      case BalsmMedTone.info:
        return (AppColors.hueBlue50, AppColors.hueBlue);
      case BalsmMedTone.controlled:
        return (AppColors.controlledBackground, AppColors.controlled);
      case BalsmMedTone.success:
        return (AppColors.successBackground, AppColors.success);
    }
  }
}
