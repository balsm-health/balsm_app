import 'package:app/balsm_app/theme.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

/// Text that names no font (the backup screens, a stock dialog) is drawn in
/// the app's own, not in the phone's.
void main() {
  Future<TextStyle> drawnWith(WidgetTester tester, ThemeData theme) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: theme,
        home: const Scaffold(body: Text('x', style: TextStyle(fontWeight: FontWeight.w700))),
      ),
    );
    return tester.widget<RichText>(find.byType(RichText)).text.style!;
  }

  for (final highContrast in [false, true]) {
    testWidgets('Arabic text, high contrast $highContrast', (tester) async {
      final style = await drawnWith(tester, balsmTheme(ar: true, highContrast: highContrast));
      expect(style.fontFamily, 'IBM Plex Sans Arabic');
    });

    testWidgets('English text, high contrast $highContrast', (tester) async {
      final style = await drawnWith(tester, balsmTheme(highContrast: highContrast));
      expect(style.fontFamily, 'IBM Plex Sans');
    });
  }

  testWidgets('an Arabic name on an English screen', (tester) async {
    final style = await drawnWith(tester, balsmTheme());
    expect(style.fontFamilyFallback, contains('IBM Plex Sans Arabic'));
  });

  test('both are bundled with the app', () async {
    TestWidgetsFlutterBinding.ensureInitialized();
    final manifest = await rootBundle.loadString('FontManifest.json');
    expect(manifest, allOf(contains('"IBM Plex Sans"'), contains('"IBM Plex Sans Arabic"')));
  });
}
