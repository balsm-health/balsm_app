import 'package:material_ui/material_ui.dart';

import '../a11y/screen_reader.dart';
import '../tokens.dart';
import 'accent_scope.dart';
import 'min_tap_target.dart';
import 'pressable.dart';

enum BtnVariant { primary, secondary, ghost, soft, danger, link }

/// Touch-density sizes — app.css retunes the DS `--btn-h-*` for a thumb-first
/// surface (DS is 30/38/46; the app is 40/52/56).
enum BtnSize { sm, md, lg }

/// Button (.b-btn) with variants + sizes.
class PButton extends StatelessWidget {
  const PButton(
    this.label, {
    super.key,
    this.icon,
    this.trailingIcon,
    this.onTap,
    this.variant = BtnVariant.primary,
    this.large = false,
    this.size,
    this.block = false,
    this.accent,
    this.ar = false,
    this.color,
    this.gradient = false,
    this.animateLabel = false,
    this.loading = false,
    this.showsLabelWhileLoading = false,
    this.blockedReason,
  });
  final String label;
  final IconData? icon;

  /// Cross-fade the label when it changes (Next → Get started) instead of
  /// snapping, while the button itself stays put. Off by default: most labels
  /// never change, and a change should be seen as the new state, not a fade.
  final bool animateLabel;

  /// A spinner in place of the label while the action runs. The button stops
  /// taking taps but keeps full opacity, so it reads as busy, not disabled.
  final bool loading;

  /// The spinner stands before the label instead of in its place, for a label
  /// that says what is going on ("Syncing…").
  final bool showsLabelWhileLoading;

  /// Why the button is disabled, in words ("Enter the medication name"), for a
  /// form whose Save waits on a required field. A screen reader reads it with
  /// the button and speaks it when the disabled button is activated, so a
  /// blocked Save is never silent. Ignored while the button is enabled.
  final String? blockedReason;

  /// An icon after the label (a "Next" arrow); use the app kit's `forwardArrow` so it follows reading order.
  final IconData? trailingIcon;
  final VoidCallback? onTap;
  final BtnVariant variant;

  /// Shorthand for `size: BtnSize.lg`, kept for existing call sites.
  final bool large;

  /// Explicit size; wins over [large].
  final BtnSize? size;
  final bool block;
  final Accent? accent;
  final bool ar;
  final Color? color; // text-color override
  /// Horizontal accent wash on primary (welcome CTA in the live Claude Design).
  final bool gradient;

  BtnSize get _size => size ?? (large ? BtnSize.lg : BtnSize.md);

  double get _height => switch (_size) { BtnSize.sm => 40, BtnSize.md => 52, BtnSize.lg => 56 };
  double get _padX => switch (_size) { BtnSize.sm => 14, BtnSize.md => 20, BtnSize.lg => 24 };
  double get _fontSize =>
      switch (_size) { BtnSize.sm => FontSizes.bodySm, BtnSize.md => FontSizes.body, BtnSize.lg => FontSizes.subhead };
  double get _radius =>
      switch (_size) { BtnSize.sm => AppRadii.sm, BtnSize.md => AppRadii.md, BtnSize.lg => AppRadii.lg };
  double get _gap => switch (_size) { BtnSize.sm => 6, BtnSize.md => 9, BtnSize.lg => 10 };

  /// [wrap]: under enlarged system text a label that no longer fits on one
  /// line wraps (and the button grows) instead of being cut off with "…".
  Widget labelText(Color fg, {bool wrap = false}) => Text(
        label,
        key: ValueKey(label),
        textAlign: TextAlign.center,
        overflow: wrap ? null : TextOverflow.ellipsis,
        style: Typo.bodyFace(ar).copyWith(fontSize: _fontSize, fontWeight: FontWeight.w600, color: fg),
      );

  @override
  Widget build(BuildContext context) {
    final palette = ContrastPalette.of(context);
    // Increase Contrast swaps the accent for its ink shade, whether it came from the scope or the caller.
    final a = palette.accent(accent ?? AccentScope.of(context));
    // `.b-btn:disabled { opacity: .4; pointer-events: none }`
    final enabled = onTap != null && !loading;
    Color bg;
    Color fg;
    Border? border;
    List<BoxShadow>? shadow;
    switch (variant) {
      case BtnVariant.primary:
        bg = a.main;
        // Measured against the fill rather than assumed: white on the mint and
        // sun accents is 2.28:1 and 1.93:1, which is not readable.
        fg = ColorContrast.onFill(a.main);
        shadow = a.boxShadow;
      case BtnVariant.secondary:
        bg = AppColors.white;
        fg = palette.ink(color ?? AppColors.textPrimary);
        border = Border.all(color: palette.border, width: palette.borderWidth);
      case BtnVariant.ghost:
        bg = Colors.transparent;
        // The darker shade by default: the bright accent is 3.7:1 on white,
        // under the 4.5:1 a label needs.
        fg = palette.ink(color ?? a.d);
      case BtnVariant.soft:
        bg = a.bg;
        fg = a.d;
      case BtnVariant.danger:
        bg = AppColors.danger;
        fg = ColorContrast.onFill(AppColors.danger);
      case BtnVariant.link:
        bg = Colors.transparent;
        fg = palette.ink(color ?? a.d); // as ghost: readable on white
    }

    // The gradient's light end thins the label's contrast, so Increase Contrast draws the solid fill.
    final useGrad = gradient && variant == BtnVariant.primary && !palette.highContrast;
    // At the default text size the button keeps its fixed height and a long
    // label ellipsizes, as designed. With larger system text the height is a
    // minimum and the label wraps, so nothing is cut off.
    final wrap = MediaQuery.textScalerOf(context).scale(1) > 1;
    // `.b-btn-link` is text, not a slab: auto height, underlined, 2px inset.
    final link = Padding(
      padding: const EdgeInsets.symmetric(horizontal: 2),
      child: Text(
        label,
        style: Typo.bodyFace(ar).copyWith(
          fontSize: _fontSize,
          fontWeight: FontWeight.w600,
          color: fg,
          decoration: TextDecoration.underline,
          decorationColor: fg,
        ),
      ),
    );
    final slab = Container(
      height: wrap ? null : _height,
      constraints: wrap ? BoxConstraints(minHeight: _height) : null,
      width: block ? double.infinity : null,
      padding: EdgeInsets.symmetric(horizontal: _padX, vertical: wrap ? 8 : 0),
      decoration: BoxDecoration(
        color: useGrad ? null : bg,
        gradient: useGrad
            ? LinearGradient(
                begin: AlignmentDirectional.centerStart,
                end: AlignmentDirectional.centerEnd,
                // Live Claude Design: lighter wash on the left, accent on the right.
                colors: [Color.lerp(a.main, AppColors.white, 0.28)!, a.main],
              )
            : null,
        borderRadius: BorderRadius.circular(_radius),
        border: border,
        // A shadow under a faded button reads as an enabled control.
        boxShadow: enabled ? shadow : null,
      ),
      child: Row(
        mainAxisSize: block ? MainAxisSize.max : MainAxisSize.min,
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          if (icon != null && !loading) ...[Icon(icon, size: 20, color: fg), SizedBox(width: _gap)],
          // Flexible, not a bare Text: inside an Expanded, a `block` button or
          // a narrow screen the row is width-constrained, and an unyielding
          // label overflows sideways instead of wrapping. Arabic runs longer
          // than English for the same string, so it hits this first.
          if (loading) SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2, color: fg)),
          if (loading && showsLabelWhileLoading) SizedBox(width: _gap),
          if (!loading || showsLabelWhileLoading)
            Flexible(
              child: animateLabel
                  ? AnimatedSwitcher(
                      duration: MediaQuery.disableAnimationsOf(context) ? Duration.zero : Motion.base,
                      switchInCurve: Motion.easeOut,
                      switchOutCurve: Motion.easeOut,
                      child: labelText(fg, wrap: wrap),
                    )
                  : labelText(fg, wrap: wrap),
            ),
          if (trailingIcon != null && !loading) ...[SizedBox(width: _gap), Icon(trailingIcon, size: 20, color: fg)],
        ],
      ),
    );
    // .b-btn:active { transform: scale(0.98) } — press feedback.
    //
    // Semantics wrap every button in the app, since Pressable underneath is a
    // bare GestureDetector and announces nothing on its own. The label is
    // already on screen, so the children are excluded to stop a screen reader
    // reading it twice.
    final blocked = enabled || loading ? null : blockedReason;
    return Semantics(
      button: true,
      enabled: enabled,
      label: label,
      hint: blocked,
      // Excluding the children drops the GestureDetector's tap with them, so
      // the node carries the action itself — otherwise a screen reader's
      // double-tap has nothing to invoke. A blocked Save says why instead.
      onTap: switch (blocked) {
        final reason? => () => ScreenReader.announce(context, reason, assertive: true),
        _ => enabled ? onTap : null,
      },
      excludeSemantics: true,
      child: MinTapTarget(
        child: Opacity(
          opacity: enabled || loading ? 1 : 0.4,
          child: Pressable(onTap: enabled ? onTap : null, child: variant == BtnVariant.link ? link : slab),
        ),
      ),
    );
  }
}
