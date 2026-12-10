import 'dart:io';

import 'package:core/core.dart';
import 'package:disclosure/disclosure.dart' show DisclosureId;
import 'package:flutter/services.dart' show MethodChannel;
import 'package:flutter/widgets.dart' show Size;
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';

import '../support/app_fonts.dart';
import '../support/screen_sweep.dart';

/// Text contrast on every screen of the sweep (`test/support/screen_sweep.dart`),
/// in English and Arabic, with Increase Contrast off and on.
///
/// Drawn in a solid test font on purpose ([loadSolidFonts], Latin and Arabic):
/// every glyph is a block of the text color, so `textContrastGuideline`
/// measures the ink against what is behind it on any machine. With the app's
/// real faces it measures anti-aliased glyph edges at 1×, which macOS and
/// Linux draw differently (see `ScreenHarness.verify`); Flutter's own test
/// font has no Arabic, which then fell back to whatever the machine had.
/// Layout, cut-short text and tap targets are checked with the real faces in
/// `large_text_test.dart` and
/// `high_contrast_screens_test.dart`; the 7:1 grey-ink rule with Increase
/// Contrast on is checked there too, from the styles themselves.
///
/// Every name and value here is invented for the test; nothing is patient data.
void main() {
  setUpAll(() async {
    await loadSolidFonts();
    registerFallbackValue(const DisclosureId.value('consolidated'));
    final cache = Directory.systemTemp.createTempSync('contrast_tiles');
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

  const modes = [('standard', false), ('Increase Contrast', true)];
  const languages = [('en', false), ('ar', true)];

  for (final (screen, run) in sweepScreens) {
    for (final (mode, highContrast) in modes) {
      for (final (language, ar) in languages) {
        testWidgets('$screen · $mode · $language', (tester) async {
          final h = ScreenHarness(
            tester,
            size: const Size(360, 800),
            ar: ar,
            textScale: 1,
            highContrast: highContrast,
          );
          await h.setUp();
          try {
            await run(h);
          } finally {
            h.restoreErrorHandler();
          }
          try {
            await h.verifyTextContrast();
          } finally {
            await h.unmount();
          }
        });
      }
    }
  }
}
