import 'dart:io';

import 'package:core/core.dart';
import 'package:disclosure/disclosure.dart' show DisclosureId;
import 'package:flutter/services.dart' show MethodChannel;
import 'package:flutter/widgets.dart' show Size;
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';

import '../support/app_fonts.dart';
import '../support/screen_sweep.dart';

/// Low vision: every main screen at 200% system text (the most the shell
/// allows, MASTER.md §7.4 "Dynamic Type 200% — layout wraps, doesn't
/// truncate"), on a 360×800 phone and a 320×568 small phone, in English and
/// Arabic.
///
/// Each screen is scrolled top to bottom so lazily built rows are laid out
/// too. A screen fails on:
/// - any layout error (a `RenderFlex` overflow and the like);
/// - text cut short: a paragraph that hit its `maxLines` and ellipsised, or one
///   taller than the box it was given (clipped by a fixed height);
/// - any of Flutter's four accessibility guidelines.
///
/// The app's real faces are loaded first (see [loadAppFonts]).
///
/// Every name and value here is invented for the test; nothing is patient data.
///
/// The screens and the harness live in `test/support/screen_sweep.dart`, shared
/// with the Increase Contrast sweep.
void main() {
  setUpAll(() async {
    await loadAppFonts();
    registerFallbackValue(const DisclosureId.value('consolidated'));
    // The map's tile cache asks for a cache folder; tests have no platform.
    final cache = Directory.systemTemp.createTempSync('large_text_tiles');
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(
      const MethodChannel('plugins.flutter.io/path_provider'),
      (_) async => cache.path,
    );
  });

  setUp(() {
    FlavorConfig.init(
      brand: AppBrand.balsm,
      flavor: Flavor.dev,
      servers: const [ServerPreset(label: 'Local', apiBaseUrl: 'http://localhost:5050')],
    );
  });

  const languages = [('en', false), ('ar', true)];
  const phones = <(String, Size)>[('360×800', Size(360, 800)), ('320×568', Size(320, 568))];

  for (final (screen, run) in sweepScreens) {
    for (final (phone, size) in phones) {
      for (final (language, ar) in languages) {
        testWidgets('$screen · $phone · $language', (tester) async {
          final h = ScreenHarness(tester, size: size, ar: ar);
          await h.setUp();
          try {
            await run(h);
            await h.scrollThrough();
          } finally {
            h.restoreErrorHandler();
          }
          try {
            await h.verifyLayout();
            h.verifyNotCutShort();
            await h.verifyTapTargets();
          } finally {
            await h.unmount();
          }
        });
      }
    }
  }
}
