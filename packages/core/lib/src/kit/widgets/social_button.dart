import 'package:flutter_svg/flutter_svg.dart';
import 'package:material_ui/material_ui.dart';

import '../tokens.dart';
import 'brand_marks.dart';
import 'pressable.dart';

/// Which provider a [SocialButton] stands for.
enum SocialBrand { apple, google }

/// auth.jsx `SocialButtons` button: Apple black with a white mark, Google
/// white with an ink-200 border and the four-colour "G".
///
/// The sign-in screen and every re-auth surface (the account-deletion sheet)
/// draw this one button, so "Continue with Google" looks the same everywhere.
class SocialButton extends StatelessWidget {
  const SocialButton({
    required this.brand,
    required this.label,
    required this.onTap,
    super.key,
    this.busy = false,
    this.loadingLabel,
    this.height = 52,
  });

  final SocialBrand brand;
  final String label;

  /// Null while any provider flow is in flight, so no button re-enters.
  final VoidCallback? onTap;

  /// Spinner in place of the mark + label while this provider's flow runs.
  final bool busy;

  /// What a screen reader hears while [busy].
  final String? loadingLabel;
  final double height;

  @override
  Widget build(BuildContext context) {
    final dark = brand == SocialBrand.apple;
    final foreground = dark ? AppColors.white : AppColors.textPrimary;
    final ar = Directionality.maybeOf(context) == TextDirection.rtl;
    // Inactive because another flow is running: dim it, as PButton does.
    final dimmed = onTap == null && !busy;
    // As PButton: with larger system text the height is a minimum and the
    // label wraps, so the provider's name is never cut off.
    final wrap = MediaQuery.textScalerOf(context).scale(1) > 1;
    return Semantics(
      button: true,
      enabled: onTap != null,
      // "Continue with Google, Loading": name first, in one label. Android
      // reads a `value:` before the label.
      label: busy ? '$label${ar ? '، ' : ', '}$loadingLabel' : label,
      // The excluded Pressable's tap goes with it; the node carries its own.
      onTap: onTap,
      excludeSemantics: true,
      child: Opacity(
        opacity: dimmed ? 0.4 : 1,
        child: Pressable(
          onTap: onTap,
          child: Container(
            height: wrap ? null : height,
            constraints: wrap ? BoxConstraints(minHeight: height) : null,
            width: double.infinity,
            padding: EdgeInsets.symmetric(horizontal: 14, vertical: wrap ? 8 : 0),
            decoration: BoxDecoration(
              color: dark ? AppColors.nearBlack : AppColors.white,
              borderRadius: BorderRadius.circular(AppRadii.md),
              border: Border.all(color: dark ? AppColors.nearBlack : AppColors.ink200),
            ),
            child: busy
                ? Center(
                    heightFactor: wrap ? 1 : null,
                    child: SizedBox(
                      width: 20,
                      height: 20,
                      child: CircularProgressIndicator(strokeWidth: 2, color: foreground),
                    ),
                  )
                : Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      SvgPicture.string(dark ? kAppleSvg : kGoogleGSvg, width: 18, height: 18),
                      const SizedBox(width: 10),
                      // Flexible, not bare: the label is translated and text-scaled,
                      // so a fixed-width row overflows on a narrow phone in Arabic.
                      Flexible(
                        child: Text(
                          label,
                          textAlign: TextAlign.center,
                          maxLines: wrap ? null : 1,
                          overflow: wrap ? null : TextOverflow.ellipsis,
                          style: Typo.body(ar: ar).copyWith(fontWeight: FontWeight.w600, color: foreground),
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
