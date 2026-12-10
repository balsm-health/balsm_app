import 'dart:io';

import 'package:flutter/services.dart' show FontLoader;
import 'package:yaml/yaml.dart';

/// Loads the app's own faces (every family in `pubspec.yaml`) so text is
/// measured as users see it.
///
/// `flutter test` draws every glyph a full em wide in its stand-in font, about
/// twice a real face. That is a fine stress at the designed size, but at 200%
/// system text it measures a layout no reader ever gets. Text with no family
/// of its own gets the platform face (Roboto on the test's Android), which
/// IBM Plex Sans stands in for with similar metrics.
Future<void> loadAppFonts() async {
  final pubspec = loadYaml(File('pubspec.yaml').readAsStringSync()) as YamlMap;
  for (final family in (pubspec['flutter'] as YamlMap)['fonts'] as YamlList) {
    final loader = FontLoader((family as YamlMap)['family'] as String);
    for (final face in family['fonts'] as YamlList) {
      loader.addFont(Future.value(File((face as YamlMap)['asset'] as String).readAsBytesSync().buffer.asByteData()));
    }
    await loader.load();
  }
  final plex = File('assets/fonts/IBMPlexSans-VariableFont_wdth_wght.ttf').readAsBytesSync();
  await (FontLoader('Roboto')..addFont(Future.value(plex.buffer.asByteData()))).load();
}

/// Registers `test/fonts/solid_test.ttf` (every glyph a full-em block, Latin
/// and Arabic) under every family the app's styles name, and as the platform
/// face, so all text is drawn as solid blocks of its color. For
/// `contrast_sweep_test.dart`: see `make_solid_font.py` beside the font.
Future<void> loadSolidFonts() async {
  final solid = File('test/fonts/solid_test.ttf').readAsBytesSync().buffer.asByteData();
  final pubspec = loadYaml(File('pubspec.yaml').readAsStringSync()) as YamlMap;
  final families = {
    ...((pubspec['flutter'] as YamlMap)['fonts'] as YamlList).map((f) => (f as YamlMap)['family'] as String),
    'Roboto',
    'monospace',
  };
  await Future.wait(families.map((f) => (FontLoader(f)..addFont(Future.value(solid))).load()));
}
