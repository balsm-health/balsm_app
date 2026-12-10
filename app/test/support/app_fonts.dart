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
