import 'package:flutter/widgets.dart';

import 'accent.dart';
import 'app_colors.dart';

/// The inks and stroke widths the kit draws text, borders and focus rings with, for the reader's contrast setting.
///
/// Increase Contrast (iOS) and high-contrast text (Android) reach Flutter as `MediaQuery.highContrastOf`. MASTER.md
/// §7.5 asks for border weights of 2px under it; this palette also moves the soft text inks to darker steps of the same
/// cool grey, so every role clears 7:1 (WCAG AAA) on the app's light surfaces (white, cream, ink50/100, the accent
/// washes): secondary 11.5:1 and up, tertiary and hint 7.8:1 and up. With the setting off it is exactly the
/// [AppColors] roles, so nothing changes for anyone else.
///
/// Read it with [ContrastPalette.of] in a build method. A widget that takes a colour from its caller passes it through
/// [ink] so a stock role the caller chose still follows the setting.
enum ContrastPalette {
  /// The stock palette: the [AppColors] roles at their design widths.
  standard(
    highContrast: false,
    textSecondary: AppColors.textSecondary,
    textTertiary: AppColors.textTertiary,
    textHint: AppColors.textHint,
    border: AppColors.border,
    borderStrong: AppColors.borderStrong,
    hairline: AppColors.hairlineSoft,
    borderFocus: AppColors.borderFocus,
    borderWidth: 1,
    focusWidth: 2,
  ),

  /// Increase Contrast: darker inks, 2px borders, a 3px focus ring.
  high(
    highContrast: true,
    textSecondary: AppColors.ink800,
    textTertiary: AppColors.ink700,
    // The same step as tertiary: a placeholder stays apart from typed text (ink900) by weight of colour and by the
    // field's own cues, not by being faint.
    textHint: AppColors.ink700,
    // 5.2:1 or more against every light surface, well past the 3:1 a control's outline needs.
    border: AppColors.ink600,
    borderStrong: AppColors.ink700,
    hairline: AppColors.ink600,
    borderFocus: AppColors.hueBlueInk,
    borderWidth: 2,
    focusWidth: 3,
  );

  const ContrastPalette({
    required this.highContrast,
    required this.textSecondary,
    required this.textTertiary,
    required this.textHint,
    required this.border,
    required this.borderStrong,
    required this.hairline,
    required this.borderFocus,
    required this.borderWidth,
    required this.focusWidth,
  });

  /// The palette for the reader's contrast setting.
  static ContrastPalette of(BuildContext context) =>
      (MediaQuery.maybeHighContrastOf(context) ?? false) ? high : standard;

  /// Whether Increase Contrast is on.
  final bool highContrast;

  /// Always [AppColors.textPrimary]: ink900 already clears 14:1 on every light surface.
  Color get textPrimary => AppColors.textPrimary;

  /// Body copy (`AppColors.textSecondary`).
  final Color textSecondary;

  /// Meta lines, captions and quiet icons (`AppColors.textTertiary`).
  final Color textTertiary;

  /// Placeholders and disabled labels (`AppColors.textHint`).
  final Color textHint;

  /// Outlines of fields, cards, chips and outlined buttons (`AppColors.border`).
  final Color border;

  /// A heavier outline (`AppColors.borderStrong`): unchecked boxes, panels that must stand off the page.
  final Color borderStrong;

  /// Rules between rows and the faint edges of cards (`AppColors.hairlineSoft`; [ink] maps `hairline` here too).
  final Color hairline;

  /// The ring around a focused field (`AppColors.borderFocus`).
  final Color borderFocus;

  /// Width of an ordinary outline, a divider rule or a hairline: 1, and 2 under Increase Contrast.
  final double borderWidth;

  /// Width of a focus or selection ring: 2, and 3 under Increase Contrast.
  final double focusWidth;

  /// An ordinary outline on all four sides: [border] at [borderWidth].
  Border get boxBorder => Border.all(color: border, width: borderWidth);

  /// One side of an ordinary outline or rule: [border] at [borderWidth].
  BorderSide get side => BorderSide(color: border, width: borderWidth);

  /// The width of an outline the design draws at [width] (1.5 on fields and selected chips): as designed normally;
  /// under Increase Contrast at least [borderWidth], and [focusWidth] when it marks focus or selection ([focused]).
  double outline(double width, {bool focused = false}) => switch (this) {
        standard => width,
        high when focused => focusWidth,
        high => width < borderWidth ? borderWidth : width,
      };

  /// [color] as this palette draws it: under Increase Contrast a stock soft ink, outline grey or accent hue becomes its
  /// darker step; anything else (fills, semantic inks, white) is returned as is.
  Color ink(Color color) {
    if (!highContrast) return color;
    return switch (color) {
      AppColors.ink700 => textSecondary,
      AppColors.ink600 || AppColors.ink500 || AppColors.ink400 => textTertiary,
      AppColors.ink300 => borderStrong,
      AppColors.ink200 || AppColors.hairline || AppColors.hairlineSoft => border,
      AppColors.hueBlue || AppColors.hueBlue600 => AppColors.hueBlueInk,
      AppColors.hueAqua || AppColors.hueAqua600 => AppColors.hueAquaInk,
      AppColors.hueEmerald || AppColors.hueEmerald600 => AppColors.hueEmeraldInk,
      AppColors.hueViolet || AppColors.hueViolet600 => AppColors.hueVioletInk,
      AppColors.hueMint || AppColors.hueMint600 => AppColors.hueMintInk,
      _ => color,
    };
  }

  /// [accent] as this palette draws it: under Increase Contrast its ink shade, for fills and for text on white.
  Accent accent(Accent accent) => highContrast ? accent.highContrast : accent;
}
