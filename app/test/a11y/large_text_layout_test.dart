/// The three layouts that change at large text (welcome, the language sheet,
/// the password rule) and proof that they do not change at the designed size.
///
/// Every name and value here is invented for the test; nothing is patient data.
library;

import 'package:app/balsm_app/widgets/language_pill.dart';
import 'package:core/core.dart';
import 'package:disclosure/disclosure.dart' show DisclosureId;
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mocktail/mocktail.dart';

import '../support/app_fonts.dart';
import '../support/screen_sweep.dart';

Future<ScreenHarness> _open(WidgetTester tester, String screen, double scale) async {
  final h = ScreenHarness(tester, size: const Size(320, 568), language: sweepLanguages.first, textScale: scale);
  await h.setUp();
  try {
    await sweepScreens.firstWhere((e) => e.$1 == screen).$2(h);
  } finally {
    h.restoreErrorHandler();
  }
  return h;
}

bool _inScroll(Finder f) => find.ancestor(of: f, matching: find.byType(SingleChildScrollView)).evaluate().isNotEmpty;

/// The badge in the sheet's "English" row (the sheet is last in the tree; the
/// profile row behind it also says "English").
Finder _badgeOf(WidgetTester tester, String badge) => find.descendant(
      of: find.ancestor(of: find.text('English').last, matching: find.byType(MergeSemantics)).first,
      matching: find.text(badge),
    );

RenderParagraph _paragraph(WidgetTester tester, String text) =>
    tester.renderObject<RenderParagraph>(find.descendant(of: find.text(text).last, matching: find.byType(RichText)));

void main() {
  setUpAll(() async {
    await loadAppFonts();
    registerFallbackValue(const DisclosureId.value('consolidated'));
  });

  setUp(() {
    FlavorConfig.init(
      brand: AppBrand.balsm,
      flavor: Flavor.dev,
      servers: const [ServerPreset(label: 'Local', apiBaseUrl: 'http://localhost:5050')],
    );
  });

  group('welcome', () {
    testWidgets('designed size: trust strip pinned under the scroll, pill floats in the corner', (tester) async {
      final h = await _open(tester, 'auth: welcome', 1);
      expect(_inScroll(find.byKey(const Key('welcomeTrust'))), isFalse);
      expect(_inScroll(find.byType(LanguagePill)), isFalse);
      expect(
        find.ancestor(of: find.byType(LanguagePill), matching: find.byType(PositionedDirectional)),
        findsOneWidget,
      );
      await h.unmount();
    });

    testWidgets('large text: trust strip after the buttons, pill heads the scroll', (tester) async {
      final h = await _open(tester, 'auth: welcome', largeTextScale);
      expect(_inScroll(find.byKey(const Key('welcomeTrust'))), isTrue);
      expect(_inScroll(find.byType(LanguagePill)), isTrue);
      expect(find.ancestor(of: find.byType(LanguagePill), matching: find.byType(PositionedDirectional)), findsNothing);
      // Still in the end corner, at its own width.
      final pill = tester.getRect(find.byType(LanguagePill));
      expect(pill.width, lessThan(200));
      expect(pill.right, greaterThan(280));
      final signIn = tester.getRect(find.text(h.state.strings.onboarding.w_signin));
      expect(tester.getRect(find.byKey(const Key('welcomeTrust'))).top, greaterThan(signIn.bottom));
      await h.unmount();
    });
  });

  group('language sheet', () {
    testWidgets('designed size: the badge sits in the name row', (tester) async {
      final h = await _open(tester, 'profile: language sheet', 1);
      final full = h.state.strings.settings.lang_full;
      // Side by side: the badge's line overlaps the name's line. The sheet is
      // last in the tree (the profile row behind it also says "English").
      final name = tester.getRect(find.text('English').last);
      final badge = tester.getRect(_badgeOf(tester, full));
      expect(badge.top, lessThan(name.bottom));
      expect(badge.bottom, greaterThan(name.top));
      await h.unmount();
    });

    testWidgets('large text: the badge goes under the name, names keep whole words', (tester) async {
      final h = await _open(tester, 'profile: language sheet', largeTextScale);
      expect(
        tester.getRect(_badgeOf(tester, h.state.strings.settings.lang_full)).top,
        greaterThan(tester.getRect(find.text('English').last).bottom),
      );
      ['English', 'العربية'].map((t) => _paragraph(tester, t)).forEach(
            (p) => expect(p.getMinIntrinsicWidth(double.infinity), lessThanOrEqualTo(p.size.width + 1)),
          );
      await h.unmount();
    });
  });

  group('password rule', () {
    testWidgets('designed size: the rule is the field hint', (tester) async {
      final h = await _open(tester, 'auth: device only', 1);
      final rule = h.state.strings.auth.pw_min_hint;
      // Shown once, and not as the helper line: it is the field's placeholder.
      expect(find.text(rule), findsOneWidget);
      expect(find.byKey(const Key('passwordRule')), findsNothing);
      await h.unmount();
    });

    testWidgets('large text: the rule wraps under the field, whole', (tester) async {
      final h = await _open(tester, 'auth: device only', largeTextScale);
      final rule = h.state.strings.auth.pw_min_hint;
      // Shown once, as the helper line under the field, not as the placeholder.
      expect(find.text(rule), findsOneWidget);
      expect(find.descendant(of: find.byKey(const Key('passwordRule')), matching: find.text(rule)), findsOneWidget);
      final p = _paragraph(tester, rule);
      expect(p.didExceedMaxLines, isFalse);
      expect(p.size.height + 1, greaterThanOrEqualTo(p.getMaxIntrinsicHeight(p.size.width)));
      await h.unmount();
    });
  });
}
