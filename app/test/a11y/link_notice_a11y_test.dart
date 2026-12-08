import 'package:app/balsm_app/app_state.dart';
import 'package:app/balsm_app/widgets/link_notice.dart';
import 'package:core/core.dart';
import 'package:flutter/foundation.dart' show TargetPlatform, debugDefaultTargetPlatformOverride;
import 'package:flutter/rendering.dart' show RenderParagraph;
import 'package:flutter/services.dart' show SystemChannels;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

/// The Gmail / Workspace shortcut's notice (linking.jsx `LnNotice`, board S.1):
/// over the next screen, said once, a labelled close button, 12 seconds unless
/// held, in English and Arabic, at large text. The email is synthetic.
void main() {
  setUp(ScreenReader.reset);

  const title = 'Signed in to your existing Balsm account. Google is now linked.';

  Future<void> expectAccessible(WidgetTester tester) async {
    await expectLater(tester, meetsGuideline(textContrastGuideline));
    await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
    await expectLater(tester, meetsGuideline(iOSTapTargetGuideline));
    await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
  }

  List<String> capture(WidgetTester tester) {
    final spoken = <String>[];
    tester.binding.defaultBinaryMessenger.setMockDecodedMessageHandler<Object?>(SystemChannels.accessibility,
        (m) async {
      if (m is Map<Object?, Object?> && m['type'] == 'announce') {
        spoken.add((m['data']! as Map<Object?, Object?>)['message']! as String);
      }
      return null;
    });
    addTearDown(
      () => tester.binding.defaultBinaryMessenger
          .setMockDecodedMessageHandler<Object?>(SystemChannels.accessibility, null),
    );
    return spoken;
  }

  /// The host as the shell places it: over the navigator, under the scopes.
  Future<ProviderContainer> pump(
    WidgetTester tester, {
    bool ar = false,
    Size size = const Size(402, 874),
    double textScale = 1,
  }) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    final state = PatientAppState();
    if (ar) state.lang = LanguageCode.ar;
    final container = ProviderContainer(retry: noProviderRetry);
    addTearDown(container.dispose);
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: AppScope(
          state: state,
          child: MaterialApp(
            locale: ar ? const Locale('ar', 'EG') : const Locale('en'),
            localizationsDelegates: GlobalMaterialLocalizations.delegates,
            supportedLocales: const [Locale('en'), Locale('ar', 'EG')],
            builder: (context, child) => MediaQuery(
              data: MediaQuery.of(context).copyWith(textScaler: TextScaler.linear(textScale)),
              child: LinkNoticeHost(child: child ?? const SizedBox.shrink()),
            ),
            home: const Scaffold(body: Center(child: Text('Next screen'))),
          ),
        ),
      ),
    );
    return container;
  }

  Future<void> show(WidgetTester tester, ProviderContainer c) async {
    c.read(linkNoticeProvider.notifier).show('jane.doe@example.test');
    await tester.pump();
    await tester.pump();
  }

  testWidgets('over the next screen: what happened, where the heads-up went, said once', (tester) async {
    final handle = tester.ensureSemantics();
    final spoken = capture(tester);
    final c = await pump(tester);
    await show(tester, c);

    expect(find.text('Next screen'), findsOneWidget);
    expect(find.text(title), findsOneWidget);
    expect(find.textContaining('We sent a heads-up to'), findsOneWidget);
    expect(find.textContaining('jane.doe@example.test'), findsOneWidget);
    // A polite live region: Android reads it as it appears (iOS gets an announcement).
    expect(
      find.descendant(
        of: find.byType(LinkNoticeCard),
        matching: find.byWidgetPredicate((w) => w is Semantics && w.properties.liveRegion == true),
      ),
      findsOneWidget,
    );
    expect(
      tester.getSemantics(find.bySemanticsLabel('Dismiss notice')),
      isSemantics(isButton: true, hasTapAction: true),
    );
    expect(tester.getSemantics(find.bySemanticsLabel('Dismiss notice')).rect.size, const Size(48, 48));
    await expectAccessible(tester);

    expect(
      spoken,
      isNot(contains(startsWith(title))),
      reason: 'Android: the live region speaks, not a second announcement',
    );
    handle.dispose();
  });

  testWidgets('iOS: announced once, not again on rebuild', (tester) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
    try {
      final handle = tester.ensureSemantics();
      final spoken = capture(tester);
      final c = await pump(tester);
      await show(tester, c);
      await tester.pump();
      expect(spoken.where((m) => m.startsWith(title)), hasLength(1));
      handle.dispose();
      await tester.pump(kLinkNoticeDuration);
    } finally {
      debugDefaultTargetPlatformOverride = null;
    }
  });

  testWidgets('the close button dismisses it', (tester) async {
    final c = await pump(tester);
    await show(tester, c);
    await tester.tap(find.byIcon(LucideIcons.x));
    await tester.pump();
    expect(find.text(title), findsNothing);
    expect(c.read(linkNoticeProvider), isNull);
  });

  testWidgets('goes on its own after 12 seconds', (tester) async {
    final c = await pump(tester);
    await show(tester, c);
    await tester.pump(const Duration(seconds: 11));
    expect(find.text(title), findsOneWidget);
    await tester.pump(const Duration(seconds: 2));
    expect(find.text(title), findsNothing);
  });

  testWidgets('held while touched: stays, then 12 seconds after it is let go', (tester) async {
    final c = await pump(tester);
    await show(tester, c);
    final gesture = await tester.startGesture(tester.getCenter(find.text(title)));
    await tester.pump(const Duration(seconds: 20));
    expect(find.text(title), findsOneWidget);
    await gesture.up();
    await tester.pump(const Duration(seconds: 11));
    expect(find.text(title), findsOneWidget);
    await tester.pump(const Duration(seconds: 2));
    expect(find.text(title), findsNothing);
  });

  testWidgets('held while focused', (tester) async {
    final c = await pump(tester);
    await show(tester, c);
    Focus.of(tester.element(find.text(title))).requestFocus();
    await tester.pump(const Duration(seconds: 20));
    expect(find.text(title), findsOneWidget);
    FocusManager.instance.primaryFocus?.unfocus();
    await tester.pump(const Duration(seconds: 13));
    expect(find.text(title), findsNothing);
  });

  testWidgets('Arabic: mirrored, the email left to right inside the sentence', (tester) async {
    final handle = tester.ensureSemantics();
    final c = await pump(tester, ar: true);
    await show(tester, c);

    expect(find.text('سجّلت الدخول إلى حسابك الحالي في بلسم. تم ربط Google.'), findsOneWidget);
    expect(find.text('أرسلنا رسالة تنبيه إلى \u2066jane.doe@example.test\u2069.'), findsOneWidget);
    expect(Directionality.of(tester.element(find.textContaining('أرسلنا رسالة'))), TextDirection.rtl);
    expect(find.bySemanticsLabel('إغلاق التنبيه'), findsOneWidget);
    // The close button sits at the end, which is the left in Arabic.
    expect(
      tester.getCenter(find.byIcon(LucideIcons.x)).dx,
      lessThan(tester.getCenter(find.byType(LinkNoticeCard)).dx),
    );
    await expectAccessible(tester);
    handle.dispose();
  });

  for (final ar in [false, true]) {
    testWidgets('${ar ? 'ar' : 'en'} · text 2.0 on 320 × 568: no overflow, nothing cut off', (tester) async {
      final c = await pump(tester, ar: ar, size: const Size(320, 568), textScale: 2);
      await show(tester, c);
      expect(tester.takeException(), isNull);
      final cut = tester.renderObjectList<RenderParagraph>(find.byType(RichText)).where((p) => p.didExceedMaxLines);
      expect(cut.map((p) => p.text.toPlainText()), isEmpty);
      expect(tester.getRect(find.byType(LinkNoticeCard)).bottom, lessThanOrEqualTo(568));
      await tester.pump(kLinkNoticeDuration);
    });
  }
}
