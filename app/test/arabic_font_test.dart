import 'dart:io';

import 'package:core/core.dart';
import 'package:disclosure/disclosure.dart' show DisclosureId;
import 'package:flutter/services.dart' show MethodChannel;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mocktail/mocktail.dart';

import 'support/app_fonts.dart';
import 'support/screen_sweep.dart';

/// Every screen of the sweep (`support/screen_sweep.dart`) draws its Arabic in
/// Balsm's Arabic face, whatever language the app is in, and in Arabic without
/// space between letters that join.
void main() {
  setUpAll(() async {
    await loadAppFonts();
    registerFallbackValue(const DisclosureId.value('consolidated'));
    final cache = Directory.systemTemp.createTempSync('arabic_font_tiles');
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

  Future<Set<String>> sweep(
    WidgetTester tester,
    SweepLanguage language,
    Future<void> Function(ScreenHarness h) run,
    Iterable<String> Function(ScreenHarness h) wrongIn,
  ) async {
    final h = ScreenHarness(tester, size: const Size(360, 800), language: language, textScale: 1);
    await h.setUp();
    final wrong = <String>{};
    try {
      await run(h);
      wrong.addAll(wrongIn(h));
      await h.scrollThrough();
      wrong.addAll(wrongIn(h));
    } finally {
      h.restoreErrorHandler();
    }
    await h.unmount();
    return wrong;
  }

  for (final (screen, run) in sweepScreens) {
    for (final language in sweepLanguages) {
      testWidgets('$screen · ${language.name}: in the Arabic face', (tester) async {
        expect(await sweep(tester, language, run, (h) => h.arabicInOtherFaces()), isEmpty);
      });
    }

    testWidgets('$screen: letters joined', (tester) async {
      expect(await sweep(tester, sweepLanguages.last, run, (h) => h.arabicSpacedOut()), isEmpty);
    });
  }
}
