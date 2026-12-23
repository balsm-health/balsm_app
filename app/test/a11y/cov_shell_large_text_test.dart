import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../support/app_fonts.dart';
import '../support/cov_shell_harness.dart';

/// The shell's navigation at 200% text, in the app's own faces.
void main() {
  setUpAll(loadAppFonts);

  for (final (name, size) in [
    ('phone', const Size(360, 1400)),
    ('rail', const Size(800, 900)),
    ('sidebar', const Size(1500, 900)),
  ]) {
    testWidgets('$name navigation lays out at 200% text', (tester) async {
      tester.platformDispatcher.textScaleFactorTestValue = 2;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      final handle = tester.ensureSemantics();
      final app = await pumpShell(tester, size: size);
      expect(find.text(app.state.strings.nav.tab_profile), findsOneWidget);
      await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
      await unmountShell(tester);
      handle.dispose();
    });
  }
}
