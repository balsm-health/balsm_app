import 'package:material_ui/material_ui.dart';
import '../tokens.dart';

/// List row porting prototype `.list-row` (icon + grow text + chevron-right).
/// RTL flips chevron via Transform.scale(-1, 1).
///
/// The row reads as one node: label, sublabel and a text [trailing] (a value,
/// a status) are spoken together, as a button when [onTap] is set. The leading
/// icon and the chevron are decoration. A trailing control with its own action
/// (a switch, a button) stays a separate node.
class BalsmListRow extends StatelessWidget {
  const BalsmListRow({
    required this.label,
    super.key,
    this.leading,
    this.sublabel,
    this.trailing,
    this.onTap,
    this.mergeTrailing,
    this.showChevron = true,
    this.showDivider = true,
  });

  final Widget? leading;
  final String label;
  final String? sublabel;
  final Widget? trailing;
  final VoidCallback? onTap;

  /// Whether a text [trailing] (a status pill, a value) is read in the row's
  /// own node. Defaults to true for a tappable row and false otherwise, where
  /// the trailing is usually action buttons that must stay separate nodes.
  /// Pass true for a non-tappable row whose trailing is only a status.
  final bool? mergeTrailing;
  final bool showChevron;
  final bool showDivider;

  @override
  Widget build(BuildContext context) {
    final palette = ContrastPalette.of(context);
    return Semantics(
      container: true,
      button: onTap != null,
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: onTap,
          highlightColor: AppColors.ink50,
          splashColor: Colors.transparent,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 15),
                child: Row(
                  children: [
                    if (leading case final leading?) ...[
                      ExcludeSemantics(child: _IconContainer(child: leading)),
                      const SizedBox(width: 14),
                    ],
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            label,
                            style: const TextStyle(
                              fontWeight: FontWeight.w500,
                              fontSize: FontSizes.body,
                              color: AppColors.textPrimary,
                            ),
                          ),
                          if (sublabel case final sublabel?) ...[
                            const SizedBox(height: 2),
                            Text(
                              sublabel,
                              style: TextStyle(
                                fontSize: FontSizes.bodySm,
                                color: palette.textTertiary,
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                    if (trailing case final trailing?) ...[
                      const SizedBox(width: 8),
                      if (mergeTrailing ?? onTap != null) trailing else Semantics(container: true, child: trailing),
                    ] else if (showChevron)
                      Icon(
                        Icons.chevron_right,
                        size: 18,
                        color: palette.textHint,
                      ),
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
}

class _IconContainer extends StatelessWidget {
  const _IconContainer({required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 34,
      height: 34,
      decoration: BoxDecoration(
        color: AppColors.hueBlue50,
        borderRadius: BorderRadius.circular(AppRadii.sm),
      ),
      child: IconTheme(
        data: const IconThemeData(
          size: 19,
          color: AppColors.hueBlue600,
        ),
        child: Center(child: child),
      ),
    );
  }
}
