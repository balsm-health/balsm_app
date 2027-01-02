import 'package:material_ui/material_ui.dart';

import '../../localization/core_messages.dart';
import '../a11y/screen_reader.dart';
import '../tokens.dart';
import 'min_tap_target.dart';

enum BalsmAppBarVariant { withAvatar, titleOnly, withBackButton }

/// App bar (56pt, taller when large text puts the title on more lines) porting prototype `.appbar`.
/// Use inside a screen's Column header — not a PreferredSizeWidget.
class BalsmAppBar extends StatelessWidget {
  const BalsmAppBar({
    super.key,
    this.variant = BalsmAppBarVariant.titleOnly,
    this.title,
    this.leading,
    this.trailing,
    this.onBack,
  });

  const BalsmAppBar.withAvatar({
    super.key,
    required this.leading, // avatar widget, super.key,, super.key,, super.key,, super.key,, super.key,, super.key,
    this.title,
    this.trailing,
    this.onBack,
  }) : variant = BalsmAppBarVariant.withAvatar;

  const BalsmAppBar.withBack({
    required this.onBack,
    super.key,
    this.title,
    this.trailing,
  })  : variant = BalsmAppBarVariant.withBackButton,
        leading = null;

  final BalsmAppBarVariant variant;
  final String? title;
  final Widget? leading;
  final Widget? trailing;
  final VoidCallback? onBack;

  @override
  Widget build(BuildContext context) {
    final isRtl = Directionality.of(context) == TextDirection.rtl;
    final wrap = MediaQuery.textScalerOf(context).scale(1) > 1;
    return ConstrainedBox(
      constraints: const BoxConstraints(minHeight: 56),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 20),
        child: Row(
          children: [
            _buildLeading(context),
            const SizedBox(width: 12),
            Expanded(
              child: switch (title) {
                // The screen's title is a heading that names the route, so a
                // screen reader says it on arrival and can jump to it.
                final title? => RouteTitle(
                    child: Text(
                      title,
                      style: Typo.adapt(
                        context,
                        Typo.displayFace(isRtl).copyWith(
                          fontWeight: FontWeight.w700,
                          fontSize: FontSizes.heading,
                          letterSpacing: isRtl ? 0 : -0.01 * 21,
                          color: AppColors.textPrimary,
                        ),
                      ),
                      maxLines: wrap ? 3 : 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                _ => const SizedBox.shrink()
              },
            ),
            if (trailing case final trailing?) ...[
              const SizedBox(width: 8),
              trailing,
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildLeading(BuildContext context) {
    switch (variant) {
      case BalsmAppBarVariant.withAvatar:
        return leading ?? const SizedBox(width: 44);
      case BalsmAppBarVariant.withBackButton:
        return _BackButton(onTap: onBack ?? () => Navigator.maybePop(context));
      case BalsmAppBarVariant.titleOnly:
        return const SizedBox.shrink();
    }
  }
}

class _BackButton extends StatelessWidget {
  const _BackButton({required this.onTap});
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final palette = ContrastPalette.of(context);
    // The 44 disc sits in a 48 target (CODING_STANDARDS §15); the arrow alone
    // says nothing to a screen reader, so the button carries "Back".
    return Semantics(
      button: true,
      label: coreMessagesOf(context).common.back,
      onTap: onTap,
      excludeSemantics: true,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: MinTapTarget(
          child: Container(
            width: 44,
            height: 44,
            decoration: BoxDecoration(
              color: AppColors.ink50,
              borderRadius: BorderRadius.circular(AppRadii.pill),
              border: ContrastPalette.of(context).boxBorder,
            ),
            child: Icon(Icons.arrow_back, size: 20, color: palette.textSecondary),
          ),
        ),
      ),
    );
  }
}
