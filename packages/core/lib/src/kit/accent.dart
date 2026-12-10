import 'package:flutter/widgets.dart';

import 'app_colors.dart';

/// The accent hue that tints CTAs, rings, active states. Default = blue.
class Accent {
  const Accent(this.main, this.d, this.bg, this.shadow, {required this.ink});
  final Color main;
  final Color d; // darker (pressed)
  final Color bg; // wash
  final Color shadow;

  /// The hue's darkest step: text and icons on [bg] or white that must clear 7:1 (AAA) for the violet and blue
  /// accents and 6.3:1 for the light ones, and the whole accent under Increase Contrast ([highContrast]).
  final Color ink;

  /// This accent under Increase Contrast: [ink] for the fill, the pressed state and accent text alike, so a filled
  /// button carries white at 6.3:1 or more and accent text on white reads at the same ratio.
  Accent get highContrast => Accent(ink, ink, bg, shadow, ink: ink);

  static const blue = Accent(
    AppColors.hueBlue,
    AppColors.hueBlue600,
    AppColors.hueBlue50,
    Color(0x421283FF),
    ink: AppColors.hueBlueInk,
  );
  static const aqua = Accent(
    AppColors.hueAqua,
    AppColors.hueAqua600,
    AppColors.hueAqua50,
    Color(0x4202BBB5),
    ink: AppColors.hueAquaInk,
  );
  static const emerald = Accent(
    AppColors.hueEmerald,
    AppColors.hueEmerald600,
    AppColors.hueEmerald50,
    Color(0x4201C4A2),
    ink: AppColors.hueEmeraldInk,
  );
  static const violet = Accent(
    AppColors.hueViolet,
    AppColors.hueViolet600,
    AppColors.hueViolet50,
    Color(0x42724DD0),
    ink: AppColors.hueVioletInk,
  );
  static const mint = Accent(
    AppColors.hueMint600,
    Color(0xFF2FA552),
    AppColors.hueMint50,
    Color(0x4D55D77F),
    ink: AppColors.hueMintInk,
  );

  List<BoxShadow> get boxShadow => [BoxShadow(color: shadow, blurRadius: 22, offset: const Offset(0, 8))];
}
