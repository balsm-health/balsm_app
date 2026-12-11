import 'package:app/balsm_app/app_state.dart';
import 'package:app/balsm_app/routes.dart';
import 'package:app/balsm_app/widgets/link_dialog.dart';
import 'package:auth/auth.dart' show LinkProvider;
import 'package:core/core.dart';
import 'package:flutter/rendering.dart' show RenderParagraph;
import 'package:flutter/services.dart' show LogicalKeyboardKey, SystemChannels;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

/// The verified-address shortcut's alert dialog (Google or Apple) (linking.jsx `LnLinkDialog`,
/// board S.1): modal over the app, named by its title, focus on Continue, the
/// screen behind inert, closed only by Continue / Escape / Back, the marks
/// animating unless motion is reduced, in English and Arabic, at large text.
/// The email is synthetic.
void main() {
  setUp(ScreenReader.reset);

  const title = 'Signed in to your existing Balsm account';
  const email = 'jane.doe@example.test';

  Future<void> expectAccessible(WidgetTester tester) async {
    await expectLater(tester, meetsGuideline(textContrastGuideline));
    await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
    await expectLater(tester, meetsGuideline(iOSTapTargetGuideline));
    await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
  }

  /// Accessibility focus moves sent to the platform.
  List<int?> captureFocus(WidgetTester tester) {
    final focused = <int?>[];
    tester.binding.defaultBinaryMessenger.setMockDecodedMessageHandler<Object?>(SystemChannels.accessibility,
        (m) async {
      if (m is Map<Object?, Object?> && m['type'] == 'focus') focused.add(m['nodeId'] as int?);
      return null;
    });
    addTearDown(
      () => tester.binding.defaultBinaryMessenger
          .setMockDecodedMessageHandler<Object?>(SystemChannels.accessibility, null),
    );
    return focused;
  }

  /// The host as the shell places it: over the app navigator, which watches
  /// headings like the app's does.
  Future<(ProviderContainer, PatientAppState)> pump(
    WidgetTester tester, {
    bool ar = false,
    Size size = const Size(402, 874),
    double textScale = 1,
    bool reduceMotion = false,
    String route = AppRoutes.app,
  }) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    final state = PatientAppState()..route = route;
    if (ar) state.lang = LanguageCode.ar;
    final container = ProviderContainer(retry: noProviderRetry);
    addTearDown(container.dispose);
    final navKey = GlobalKey<NavigatorState>();
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: AppScope(
          state: state,
          child: MaterialApp(
            navigatorKey: navKey,
            navigatorObservers: [RouteHeadingFocus()],
            locale: ar ? const Locale('ar', 'EG') : const Locale('en'),
            localizationsDelegates: GlobalMaterialLocalizations.delegates,
            supportedLocales: const [Locale('en'), Locale('ar', 'EG')],
            builder: (context, child) => MediaQuery(
              data: MediaQuery.of(context).copyWith(
                textScaler: TextScaler.linear(textScale),
                disableAnimations: reduceMotion,
              ),
              child: LinkDialogHost(navigatorKey: navKey, child: child ?? const SizedBox.shrink()),
            ),
            home: Scaffold(
              body: Center(child: TextButton(onPressed: () {}, child: const Text('Next screen'))),
            ),
          ),
        ),
      ),
    );
    return (container, state);
  }

  /// Lets a closing dialog animate out and leave the tree.
  Future<void> closed(WidgetTester tester) async {
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    await tester.pump();
  }

  Future<void> show(
    WidgetTester tester,
    ProviderContainer c, {
    LinkProvider provider = LinkProvider.google,
    String address = email,
  }) async {
    c.read(linkNoticeProvider.notifier).show(provider, address);
    await tester.pump();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
  }

  /// Past the marks' animation and the Android settle delay.
  Future<void> settle(WidgetTester tester) async {
    await tester.pump(const Duration(milliseconds: 1400));
    await tester.pump(const Duration(milliseconds: 400));
  }

  testWidgets('a dialog named by its title; header; focus on Continue; the screen behind is hidden', (tester) async {
    final handle = tester.ensureSemantics();
    final focused = captureFocus(tester);
    final (c, _) = await pump(tester);
    expect(find.semantics.byLabel('Next screen'), findsOneWidget);
    await show(tester, c);
    await settle(tester);

    expect(find.byType(LinkDialog), findsOneWidget);
    expect(
      tester.getSemantics(find.byType(LinkDialog)),
      isSemantics(scopesRoute: true, namesRoute: true, label: title),
    );
    expect(
      tester.getSemantics(find.descendant(of: find.byType(LinkDialog), matching: find.text(title))),
      isSemantics(isHeader: true),
    );
    expect(find.text('Google is now linked.'), findsOneWidget);
    expect(
      find.text('You can sign in with Google or with your email. We sent a heads-up to \u2066$email\u2069.'),
      findsOneWidget,
      reason: 'the account may have no password, so it never promises one',
    );
    final continueNode = tester.getSemantics(find.bySemanticsLabel('Continue'));
    expect(continueNode, isSemantics(isButton: true, hasTapAction: true));
    expect(focused.last, continueNode.id, reason: 'focus lands on Continue, after the heading move');
    expect(find.semantics.byLabel('Next screen'), findsNothing, reason: 'the screen behind is inert');
    await expectAccessible(tester);
    handle.dispose();
  });

  testWidgets('waits for the app: not over a sign-in screen', (tester) async {
    final (c, state) = await pump(tester, route: AppRoutes.welcome);
    await show(tester, c);
    expect(find.byType(LinkDialog), findsNothing);
    state.go(AppRoutes.app);
    await tester.pump();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.byType(LinkDialog), findsOneWidget);
    await settle(tester);
  });

  testWidgets('never closes on its own or by tapping outside; Continue closes it', (tester) async {
    final (c, _) = await pump(tester);
    await show(tester, c);
    await tester.pump(const Duration(minutes: 5));
    expect(find.byType(LinkDialog), findsOneWidget);

    await tester.tapAt(const Offset(5, 5));
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.byType(LinkDialog), findsOneWidget);
    expect(c.read(linkNoticeProvider), isNotNull);

    await tester.tap(find.text('Continue'));
    await closed(tester);
    expect(find.byType(LinkDialog), findsNothing);
    expect(c.read(linkNoticeProvider), isNull);
  });

  testWidgets('Continue works while the marks are still animating', (tester) async {
    final (c, _) = await pump(tester);
    await show(tester, c);
    await tester.tap(find.text('Continue'));
    await closed(tester);
    expect(find.byType(LinkDialog), findsNothing);
  });

  testWidgets('Back closes it', (tester) async {
    final (c, _) = await pump(tester);
    await show(tester, c);
    await tester.binding.handlePopRoute();
    await closed(tester);
    expect(find.byType(LinkDialog), findsNothing);
    expect(c.read(linkNoticeProvider), isNull);
  });

  testWidgets('Escape closes it', (tester) async {
    final (c, _) = await pump(tester);
    await show(tester, c);
    await settle(tester);
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await closed(tester);
    expect(find.byType(LinkDialog), findsNothing);
  });

  /// The opacity of every layer inside the dialog: below 1 while something
  /// is still fading or popping in.
  List<double> opacities(WidgetTester tester) => tester
      .widgetList<Opacity>(find.descendant(of: find.byType(LinkDialog), matching: find.byType(Opacity)))
      .map((o) => o.opacity)
      .toList();

  testWidgets('motion: the marks slide in and the check pops after the dialog rises', (tester) async {
    final (c, _) = await pump(tester);
    await show(tester, c);
    expect(opacities(tester).any((o) => o < 1), isTrue, reason: 'the check is still to come');
    await settle(tester);
    expect(opacities(tester).every((o) => o == 1), isTrue);
  });

  testWidgets('reduced motion: a fade, then the final state at once', (tester) async {
    final (c, _) = await pump(tester, reduceMotion: true);
    await show(tester, c);
    expect(opacities(tester), isNotEmpty);
    expect(opacities(tester).every((o) => o == 1), isTrue, reason: 'nothing slides, pops or draws');
    await expectAccessible(tester);
    await settle(tester);
  });

  testWidgets('Arabic: mirrored, the email left to right inside the sentence', (tester) async {
    final handle = tester.ensureSemantics();
    final (c, _) = await pump(tester, ar: true);
    await show(tester, c);
    await settle(tester);

    expect(find.text('سجّلت الدخول إلى حسابك الحالي في بلسم'), findsOneWidget);
    expect(find.text('تم ربط Google.'), findsOneWidget);
    expect(find.textContaining('أرسلنا رسالة تنبيه إلى \u2066$email\u2069.'), findsOneWidget);
    expect(Directionality.of(tester.element(find.text('تم ربط Google.'))), TextDirection.rtl);
    expect(find.bySemanticsLabel('متابعة'), findsOneWidget);
    await expectAccessible(tester);
    handle.dispose();
  });

  testWidgets('Apple: named as Apple, same dialog semantics and focus', (tester) async {
    final handle = tester.ensureSemantics();
    final focused = captureFocus(tester);
    final (c, _) = await pump(tester);
    await show(tester, c, provider: LinkProvider.apple);
    await settle(tester);

    expect(
      tester.getSemantics(find.byType(LinkDialog)),
      isSemantics(scopesRoute: true, namesRoute: true, label: title),
    );
    expect(
      tester.getSemantics(find.descendant(of: find.byType(LinkDialog), matching: find.text(title))),
      isSemantics(isHeader: true),
    );
    expect(find.text('Apple is now linked.'), findsOneWidget);
    expect(
      find.text('You can sign in with Apple or with your email. We sent a heads-up to \u2066$email\u2069.'),
      findsOneWidget,
    );
    expect(find.textContaining('Google'), findsNothing);
    final continueNode = tester.getSemantics(find.bySemanticsLabel('Continue'));
    expect(continueNode, isSemantics(isButton: true, hasTapAction: true));
    expect(focused.last, continueNode.id);
    expect(find.semantics.byLabel('Next screen'), findsNothing);
    await expectAccessible(tester);

    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await closed(tester);
    expect(find.byType(LinkDialog), findsNothing);
    expect(c.read(linkNoticeProvider), isNull);
    handle.dispose();
  });

  testWidgets('Apple without a shared address: says the heads-up went to the account email', (tester) async {
    final handle = tester.ensureSemantics();
    final (c, _) = await pump(tester);
    await show(tester, c, provider: LinkProvider.apple, address: '');
    await settle(tester);
    expect(
      find.text('You can sign in with Apple or with your email. We sent a heads-up to your account\u2019s email.'),
      findsOneWidget,
    );
    await expectAccessible(tester);
    handle.dispose();
  });

  testWidgets('Arabic · Apple: mirrored, named as Apple', (tester) async {
    final handle = tester.ensureSemantics();
    final (c, _) = await pump(tester, ar: true);
    await show(tester, c, provider: LinkProvider.apple);
    await settle(tester);

    expect(
      tester.getSemantics(find.byType(LinkDialog)),
      isSemantics(scopesRoute: true, namesRoute: true, label: 'سجّلت الدخول إلى حسابك الحالي في بلسم'),
    );
    expect(find.text('تم ربط Apple.'), findsOneWidget);
    expect(find.text('يمكنك الدخول بـ Apple أو ببريدك. أرسلنا رسالة تنبيه إلى \u2066$email\u2069.'), findsOneWidget);
    expect(Directionality.of(tester.element(find.text('تم ربط Apple.'))), TextDirection.rtl);
    expect(find.bySemanticsLabel('متابعة'), findsOneWidget);
    await expectAccessible(tester);
    handle.dispose();
  });

  testWidgets('Arabic · Apple without a shared address', (tester) async {
    final handle = tester.ensureSemantics();
    final (c, _) = await pump(tester, ar: true);
    await show(tester, c, provider: LinkProvider.apple, address: '');
    await settle(tester);
    expect(find.text('يمكنك الدخول بـ Apple أو ببريدك. أرسلنا رسالة تنبيه إلى بريد حسابك.'), findsOneWidget);
    await expectAccessible(tester);
    handle.dispose();
  });

  for (final (ar, provider) in [false, true].expand((ar) => LinkProvider.values.map((p) => (ar, p)))) {
    testWidgets('${ar ? 'ar' : 'en'} · ${provider.name} · text 2.0 on 320 × 568: scrolls, no overflow, nothing cut off',
        (tester) async {
      final (c, _) = await pump(tester, ar: ar, size: const Size(320, 568), textScale: 2);
      await show(tester, c, provider: provider);
      await settle(tester);
      expect(tester.takeException(), isNull);
      final cut = tester.renderObjectList<RenderParagraph>(find.byType(RichText)).where((p) => p.didExceedMaxLines);
      expect(cut.map((p) => p.text.toPlainText()), isEmpty);

      final button = find.descendant(of: find.byType(LinkDialog), matching: find.byType(PButton));
      await tester.scrollUntilVisible(
        button,
        100,
        scrollable: find.descendant(of: find.byType(LinkDialog), matching: find.byType(Scrollable)).first,
      );
      expect(tester.getRect(button).bottom, lessThanOrEqualTo(568));
      await tester.tap(button);
      await closed(tester);
      expect(find.byType(LinkDialog), findsNothing);
    });
  }
}
