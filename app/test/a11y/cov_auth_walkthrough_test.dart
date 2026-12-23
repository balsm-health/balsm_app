import 'package:app/balsm_app/app_state.dart';
import 'package:app/balsm_app/screens/walkthrough_screen.dart';
import 'package:core/core.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../support/app_fonts.dart';
import '../support/cov_auth_harness.dart';

/// The walkthrough's live demos, and the guidelines on every slide and tab.
/// The screen never settles (it loops), so frames are stepped by hand.
void main() {
  // Solid glyphs, so contrast is the ink's and not its anti-aliased edges, which Linux and macOS draw differently.
  setUpAll(loadSolidFonts);

  Future<void> frames(WidgetTester tester) async {
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
  }

  // A solid glyph is a full em wide, so text overflows here that fits in the real faces (responsive_sweep_test checks
  // layout with those).
  void ignoreOverflow() {
    final report = FlutterError.onError;
    FlutterError.onError = (d) {
      if (!d.exceptionAsString().contains('overflowed')) report!(d);
    };
    addTearDown(() => FlutterError.onError = report);
  }

  Future<PatientAppState> pump(WidgetTester tester, {PatientAppState? state}) async {
    ignoreOverflow();
    tester.view.physicalSize = const Size(420, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    final s = state ?? PatientAppState();
    await tester.pumpWidget(
      AppScope(
        state: s,
        child: AccentScope(accent: s.accent, child: const MaterialApp(home: Scaffold(body: WalkthroughScreen()))),
      ),
    );
    await frames(tester);
    return s;
  }

  Future<void> tapAndStep(WidgetTester tester, Finder f) async {
    await tester.tap(f);
    await frames(tester);
  }

  testWidgets('every slide passes the guidelines', (tester) async {
    final handle = tester.ensureSemantics();
    final s = await pump(tester);
    for (var slide = 0; slide < 2; slide++) {
      await expectGuidelines(tester);
      await tapAndStep(tester, find.widgetWithText(PButton, s.strings.walkthrough.wt_next));
    }
    await expectGuidelines(tester);
    handle.dispose();
  });

  testWidgets('the demo cycles on its own until the patient touches it', (tester) async {
    final handle = tester.ensureSemantics();
    final s = await pump(tester);
    final wt = s.strings.walkthrough;
    await tapAndStep(tester, find.widgetWithText(PButton, wt.wt_next));

    await tapAndStep(tester, find.text(wt.wt_demo_checkin));
    await expectGuidelines(tester);
    await tapAndStep(tester, find.bySemanticsLabel(wt.wt_demo_mood_great));
    expect(
      tester.getSemantics(find.bySemanticsLabel(wt.wt_demo_mood_great)),
      isSemantics(isButton: true, isSelected: true, hasTapAction: true),
    );

    await tapAndStep(tester, find.text(wt.wt_demo_nearby));
    await expectGuidelines(tester);
    await tapAndStep(tester, find.bySemanticsLabel(wt.wt_demo_pin2));
    expect(find.text(wt.wt_demo_pin2), findsOne);

    // A screen reader's activate works on the pins, and a drag on the demo
    // does not swipe the slide underneath.
    tester.semantics.tap(find.semantics.byLabel(wt.wt_demo_pin3));
    await frames(tester);
    expect(find.text(wt.wt_demo_pin3), findsOne);
    await tester.drag(find.text(wt.wt_demo_nearby), const Offset(-200, 0));
    await frames(tester);
    expect(find.text(wt.wt_demo_nearby), findsOne);

    // Touched, so it stays where it is.
    await tester.pump(const Duration(seconds: 8));
    expect(find.byIcon(LucideIcons.mapPin), findsNWidgets(4));
    handle.dispose();
  });

  testWidgets('untouched, the demo moves to the next tab by itself', (tester) async {
    final s = await pump(tester);
    await tapAndStep(tester, find.widgetWithText(PButton, s.strings.walkthrough.wt_next));
    await tester.pump(const Duration(milliseconds: 3400));
    await frames(tester);
    expect(find.byIcon(LucideIcons.smile), findsOne);
  });

  testWidgets('a dot jumps to its slide', (tester) async {
    final s = await pump(tester);
    final dots = find.descendant(
      of: find.byWidgetPredicate((w) => w is Semantics && (w.properties.liveRegion ?? false)),
      matching: find.byType(GestureDetector),
    );
    await tapAndStep(tester, dots.at(2));
    expect(find.text(s.strings.walkthrough.wt_start), findsOne);
    await tapAndStep(tester, dots.at(0));
    expect(find.text(s.strings.walkthrough.wt_title_1), findsOne);
  });

  testWidgets('in Arabic every slide passes the guidelines', (tester) async {
    final handle = tester.ensureSemantics();
    final s = await pump(tester, state: PatientAppState()..setLang(LanguageCode.ar));
    for (var slide = 0; slide < 2; slide++) {
      await tapAndStep(tester, find.widgetWithText(PButton, s.strings.walkthrough.wt_next));
      await expectGuidelines(tester);
    }
    handle.dispose();
  });
}
