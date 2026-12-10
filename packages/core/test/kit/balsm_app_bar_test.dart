import 'package:core/core.dart';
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

  testWidgets('is labelled in Arabic', (tester) async {
    final semantics = tester.ensureSemantics();
    await pump(tester, const Locale('ar'), () {});

    final label = const DefaultMaterialLocalizations().backButtonTooltip;
    expect(find.bySemanticsLabel(label), findsNothing);
    expect(find.bySemanticsLabel('رجوع'), findsOneWidget);
    semantics.dispose();
  });
}
