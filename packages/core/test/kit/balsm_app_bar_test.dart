import 'package:core/core.dart';
import 'package:flutter/rendering.dart' show RenderParagraph;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

/// The back button of [BalsmAppBar.withBack] (Storage & sync's cloud screens
/// and others) is announced as a "Back" button, in the app's language, so a
/// screen reader user, and a test, can find it.
void main() {
  Future<void> pump(WidgetTester tester, Locale locale, VoidCallback onBack) => tester.pumpWidget(
        MaterialApp(
          locale: locale,
          supportedLocales: const [Locale('en'), Locale('ar')],
          localizationsDelegates: GlobalMaterialLocalizations.delegates,
          home: Scaffold(body: BalsmAppBar.withBack(title: 'iCloud', onBack: onBack)),
        ),
      );

  testWidgets('is a labelled button that goes back', (tester) async {
    final semantics = tester.ensureSemantics();
    var backs = 0;
    await pump(tester, const Locale('en'), () => backs++);

    expect(
      tester.getSemantics(find.bySemanticsLabel('Back')),
      matchesSemantics(label: 'Back', isButton: true, hasTapAction: true),
    );
    await tester.tap(find.bySemanticsLabel('Back'));
    expect(backs, 1);
    semantics.dispose();
  });

  Future<Size> titleBar(WidgetTester tester, double scale) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        home: MediaQuery(
          data: MediaQueryData(size: const Size(390, 844), textScaler: TextScaler.linear(scale)),
          child: Scaffold(
            body: Column(children: [BalsmAppBar.withBack(title: 'Data cloud', onBack: () {})]),
          ),
        ),
      ),
    );
    return tester.getSize(find.byType(BalsmAppBar));
  }

  testWidgets('a long title is whole at very large text', (tester) async {
    await titleBar(tester, 2);
    final title = tester.renderObject<RenderParagraph>(
      find.descendant(of: find.text('Data cloud'), matching: find.byType(RichText)),
    );
    expect(title.didExceedMaxLines, isFalse);
  });

  testWidgets('is 56 high at the designed text size', (tester) async {
    expect((await titleBar(tester, 1)).height, 56);
  });

  testWidgets('is labelled in Arabic', (tester) async {
    final semantics = tester.ensureSemantics();
    await pump(tester, const Locale('ar'), () {});

    final label = const DefaultMaterialLocalizations().backButtonTooltip;
    expect(find.bySemanticsLabel(label), findsNothing);
    expect(find.bySemanticsLabel('رجوع'), findsOneWidget);
    semantics.dispose();
  });
}
