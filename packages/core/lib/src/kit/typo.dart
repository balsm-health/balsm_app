import 'dart:math' as math;

import 'package:flutter/widgets.dart';

import 'app_colors.dart';
import 'contrast_palette.dart';
import 'font_sizes.dart';

/// Typography helpers. `ar` switches the family to IBM Plex Sans Arabic.
///
/// Families are **bundled** (`assets/fonts/`, declared in pubspec), not fetched
/// at runtime. The design system self-hosts for the same reason its README
/// gives: "offline-default is value #1 … nothing in the type stack touches the
/// network at runtime". Loading these from Google would mean a signal-less
/// device falls back to system glyphs, and every cold start reports the user
/// to a third party — both at odds with what this product claims to be.
abstract final class Typo {
  /// Design `--font-display` / `--font-arabic`.
  static const _familyDisplay = 'Montserrat';

  /// Design `--font-body`.
  static const _familyBody = 'IBM Plex Sans';

  /// Design `--font-arabic` — one family for both roles in Arabic.
  static const _familyArabic = 'IBM Plex Sans Arabic';

  /// Design `--font-mono` — numerics, IDs, batch codes.
  static const _familyMono = 'IBM Plex Mono';

  /// For letters a face does not have: an Arabic name in an English screen or
  /// next to a number would otherwise be drawn in the phone's own font.
  static const List<String> _fallback = [_familyArabic, _familyBody];

  /// The display family for [ar] with nothing else set: the base for a custom heading style.
  static TextStyle displayFace(bool ar) =>
      TextStyle(fontFamily: ar ? _familyArabic : _familyDisplay, fontFamilyFallback: _fallback);

  /// The body family for [ar] with nothing else set: the base for a custom text style.
  static TextStyle bodyFace(bool ar) =>
      TextStyle(fontFamily: ar ? _familyArabic : _familyBody, fontFamilyFallback: _fallback);
  static TextStyle mono() => const TextStyle(fontFamily: _familyMono, fontFamilyFallback: _fallback);

  static TextStyle display({bool ar = false}) => displayFace(ar).copyWith(
        fontWeight: FontWeight.w800,
        fontSize: FontSizes.display,
        height: 1.1,
        letterSpacing: ar ? 0 : -0.64,
        color: AppColors.textPrimary,
      );
  static TextStyle title({bool ar = false}) => displayFace(ar).copyWith(
        fontWeight: FontWeight.w700,
        fontSize: FontSizes.title,
        height: 1.18,
        letterSpacing: ar ? 0 : -0.4,
        color: AppColors.textPrimary,
      );
  static TextStyle heading({bool ar = false}) => displayFace(ar).copyWith(
        fontWeight: FontWeight.w700,
        fontSize: FontSizes.heading,
        height: 1.25,
        letterSpacing: ar ? 0 : -0.21,
        color: AppColors.textPrimary,
      );
  static TextStyle subhead({bool ar = false}) => displayFace(ar)
      .copyWith(fontWeight: FontWeight.w600, fontSize: FontSizes.subhead, height: 1.3, color: AppColors.textPrimary);
  static TextStyle body({bool ar = false}) =>
      bodyFace(ar).copyWith(fontSize: FontSizes.body, height: 1.55, color: AppColors.textSecondary);
  static TextStyle bodySm({bool ar = false}) =>
      bodyFace(ar).copyWith(fontSize: FontSizes.bodySm, height: 1.5, color: AppColors.textSecondary);
  static TextStyle meta({bool ar = false}) =>
      bodyFace(ar).copyWith(fontSize: FontSizes.meta, height: 1.4, color: AppColors.textTertiary);

  /// [body] in the reader's body ink: [ContrastPalette.textSecondary], which is [AppColors.textSecondary] unless
  /// Increase Contrast is on. Use it in a build method wherever [body] keeps its default colour.
  static TextStyle bodyOf(BuildContext context, {bool ar = false}) =>
      body(ar: ar).copyWith(color: ContrastPalette.of(context).textSecondary);

  /// [bodySm] in the reader's body ink ([ContrastPalette.textSecondary]).
  static TextStyle bodySmOf(BuildContext context, {bool ar = false}) =>
      bodySm(ar: ar).copyWith(color: ContrastPalette.of(context).textSecondary);

  /// [meta] in the reader's meta ink: [ContrastPalette.textTertiary], 7:1 or more under Increase Contrast.
  static TextStyle metaOf(BuildContext context, {bool ar = false}) =>
      meta(ar: ar).copyWith(color: ContrastPalette.of(context).textTertiary);
  static TextStyle eyebrow(Color color, {bool ar = false}) => bodyFace(ar)
      .copyWith(fontSize: FontSizes.eyebrow, fontWeight: FontWeight.w700, letterSpacing: ar ? 0 : 1.76, color: color);

  /// [style] adjusted for the reader's low-vision settings: [bolder] under Bold Text, and its colour moved to the
  /// darker step ([ContrastPalette.ink]) under Increase Contrast. With both off it returns [style] unchanged.
  ///
  /// Shared widgets pass their text styles through this, so `Typo.body(ar: ar)` drawn by a kit widget follows the
  /// system settings without the screen doing anything.
  static TextStyle adapt(BuildContext context, TextStyle style) {
    final palette = ContrastPalette.of(context);
    final bold = MediaQuery.maybeBoldTextOf(context) ?? false;
    final inked = switch (style.color) {
      final Color c when palette.highContrast => style.copyWith(color: palette.ink(c)),
      _ => style,
    };
    return bold ? bolder(inked) : inked;
  }

  /// [style] one step heavier, for Bold Text (iOS) / Bold text (Android).
  ///
  /// Flutter's `Text` already merges `FontWeight.bold` into every style when `MediaQuery.boldTextOf` is on, which
  /// lifts anything lighter than w700 but caps everything at w700: a w700 heading stays as it was and the w800 display
  /// style gets lighter, so headings lose their edge over the body just as the body thickens. This adds two steps,
  /// never lands below w700, and tops out at w900. Above w700 it also sets the variable `wght` axis, which the
  /// framework's merge leaves alone, so Montserrat headings render at w800–w900. IBM Plex Sans (variable, 100–700),
  /// IBM Plex Sans Arabic and IBM Plex Mono (static, 400–700) stop at their Bold face.
  static TextStyle bolder(TextStyle style) {
    final from = (style.fontWeight ?? FontWeight.w400).value;
    final to = math.min(math.max(from + 200, FontWeight.w700.value), FontWeight.w900.value);
    final weight = FontWeight(to);
    if (to <= FontWeight.w700.value) return style.copyWith(fontWeight: weight);
    return style.copyWith(
      fontWeight: weight,
      fontVariations: [
        ...?style.fontVariations?.where((v) => v.axis != 'wght'),
        FontVariation.weight(to.toDouble()),
      ],
    );
  }

  static TextStyle num({
    double size = FontSizes.body,
    FontWeight weight = FontWeight.w600,
    Color color = AppColors.textPrimary,
  }) =>
      mono().copyWith(fontSize: size, fontWeight: weight, color: color);
}
