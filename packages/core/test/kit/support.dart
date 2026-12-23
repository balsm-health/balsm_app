import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

/// A MaterialApp around [child] in [language], with the reader's settings applied to every route.
Widget app(
  Widget child, {
  String language = 'en',
  bool highContrast = false,
  bool reduceMotion = false,
  double textScale = 1,
  EdgeInsets padding = EdgeInsets.zero,
  List<NavigatorObserver> observers = const [],
}) =>
    MaterialApp(
      locale: Locale(language),
      supportedLocales: const [Locale('en'), Locale('ar')],
      localizationsDelegates: GlobalMaterialLocalizations.delegates,
      navigatorObservers: observers,
      builder: (context, navigator) => MediaQuery(
        data: MediaQuery.of(context).copyWith(
          highContrast: highContrast,
          disableAnimations: reduceMotion,
          textScaler: TextScaler.linear(textScale),
          padding: padding,
        ),
        child: navigator!,
      ),
      home: Scaffold(body: child),
    );

/// The four accessibility guidelines every screen and widget must meet.
Future<void> expectAccessible(WidgetTester tester) async {
  await expectLater(tester, meetsGuideline(textContrastGuideline));
  await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
  await expectLater(tester, meetsGuideline(iOSTapTargetGuideline));
  await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
}
