import 'dart:math' as math;

import 'package:app/balsm_app/app_state.dart';
import 'package:app/balsm_app/kit.dart';
import 'package:app/balsm_app/screens/walkthrough_screen.dart';
import 'package:app/balsm_app/theme.dart';
import 'package:app/balsm_app/widgets/lost_data_screen.dart';
import 'package:app/balsm_app/widgets/other_tab_screen.dart';
import 'package:core/core.dart';
import 'package:flutter/rendering.dart' show RenderParagraph;
import 'package:flutter/semantics.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

/// The two low-vision system settings: Bold Text (iOS Bold Text, Android "Bold text" / font weight) and Increase
/// Contrast (iOS Increase Contrast, Android high-contrast text), as `MediaQuery.boldText` / `.highContrast`.
///
/// What is promised (MASTER.md §7.5, `ContrastPalette`, `Typo.adapt`):
/// * Bold Text: text is heavier than designed; headings keep their edge over the body (w800–w900 Montserrat rather
///   than the flat w700 Flutter would give them).
/// * Increase Contrast: outlines go to 2px in a darker ink, focus and selection rings to 3px, soft text inks clear 7:1
///   on the light surfaces, the accent switches to its ink shade.
/// * With both off nothing changes.
///
/// Fixtures are synthetic; no patient data.
void main() {
  // ── Contrast, as in accessibility_guidelines_test.dart ────────────────────
  double luminance(Color c) {
    double channel(double v) => v <= 0.03928 ? v / 12.92 : math.pow((v + 0.055) / 1.055, 2.4).toDouble();
    return 0.2126 * channel(c.r) + 0.7152 * channel(c.g) + 0.0722 * channel(c.b);
  }

  double contrast(Color a, Color b) {
    final la = luminance(a);
    final lb = luminance(b);
    return (math.max(la, lb) + 0.05) / (math.min(la, lb) + 0.05);
  }

  /// The light surfaces text sits on: page, cards, muted panels and the accent washes.
  const surfaces = {
    'white': AppColors.white,
    'cream50': AppColors.cream50,
    'cream100': AppColors.cream100,
    'ink50': AppColors.ink50,
    'ink100': AppColors.ink100,
    'hueBlue50': AppColors.hueBlue50,
    'hueViolet50': AppColors.hueViolet50,
    'hueAqua50': AppColors.hueAqua50,
    'hueEmerald50': AppColors.hueEmerald50,
    'hueMint50': AppColors.hueMint50,
  };

  const accents = {
    'blue': Accent.blue,
    'aqua': Accent.aqua,
    'emerald': Accent.emerald,
    'violet': Accent.violet,
    'mint': Accent.mint,
  };

  Future<void> expectAccessible(WidgetTester tester) async {
    await expectLater(tester, meetsGuideline(textContrastGuideline));
    await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
    await expectLater(tester, meetsGuideline(iOSTapTargetGuideline));
    await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
  }

  /// [child] under the given settings, with the theme pair the shell mounts.
  Widget withSettings(Widget child, {required bool bold, required bool contrast}) => Builder(
        builder: (context) => MediaQuery(
          data: MediaQuery.of(context).copyWith(boldText: bold, highContrast: contrast),
          child: child,
        ),
      );

  Future<SemanticsHandle> pumpApp(
    WidgetTester tester,
    Widget child, {
    bool bold = false,
    bool contrast = false,
    Size size = const Size(402, 1400),
  }) async {
    final handle = tester.ensureSemantics();
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    final state = PatientAppState();
    await tester.pumpWidget(
      withSettings(
        bold: bold,
        contrast: contrast,
        AppScope(
          state: state,
          child: AccentScope(
            accent: state.accent,
            child: MaterialApp(
              theme: balsmTheme(),
              highContrastTheme: balsmTheme(highContrast: true),
              home: Scaffold(backgroundColor: AppColors.cream50, body: child),
            ),
          ),
        ),
      ),
    );
    return handle;
  }

  void noop() {}

  /// A filter chip as the screens place it (add_member_screen): the chip keeps its 37dp look inside a 48dp row
  /// that carries the one button node.
  Widget chip(String label, {required bool active}) => Semantics(
        container: true,
        button: true,
        selected: active,
        label: label,
        onTap: noop,
        excludeSemantics: true,
        child: SizedBox(
          height: BalsmWindow.touchTarget,
          child: Center(
            widthFactor: 1,
            child: BChip(label, active: active, accent: Accent.violet.main, onTap: noop),
          ),
        ),
      );

  /// The shared widgets most screens are built from.
  Widget gallery() => SingleChildScrollView(
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 24),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const RowHead('Today'),
            const BalsmField(label: 'Full name', hint: 'As on your ID', helperText: 'Shown on your card'),
            const SizedBox(height: 12),
            PButton('Save', onTap: noop, block: true),
            const SizedBox(height: 8),
            PButton('Cancel', variant: BtnVariant.secondary, onTap: noop, block: true),
            PButton('Skip for now', variant: BtnVariant.ghost, onTap: noop),
            chip('Morning', active: false),
            chip('Evening', active: true),
            BCheck(label: 'Remind me', checked: false, accent: Accent.violet, onTap: noop),
            const PCard(padding: EdgeInsets.all(16), child: Text('Card body')),
            const Pill('Pending', kind: PillKind.outline),
            BalsmListRow(label: 'Blood type', sublabel: 'Updated today', onTap: noop),
          ],
        ),
      );

  TextStyle styleOf(WidgetTester tester, String text) =>
      tester.widget<RichText>(find.descendant(of: find.text(text), matching: find.byType(RichText)).first).text.style!;

  Border borderOf(WidgetTester tester, Finder owner) {
    final decorated = find.descendant(of: owner, matching: find.byWidgetPredicate(_hasBorder)).first;
    return switch (tester.widget(decorated)) {
      final Container c => (c.decoration! as BoxDecoration).border! as Border,
      final AnimatedContainer c => (c.decoration! as BoxDecoration).border! as Border,
      final DecoratedBox d => (d.decoration as BoxDecoration).border! as Border,
      final other => throw StateError('no border on $other'),
    };
  }

  double? wght(TextStyle style) => style.fontVariations?.where((v) => v.axis == 'wght').firstOrNull?.value;

  // ── Tokens ───────────────────────────────────────────────────────────────

  group('tokens', () {
    test('the standard palette is exactly the design roles, so nothing changes with the setting off', () {
      const p = ContrastPalette.standard;
      expect(p.textPrimary, AppColors.textPrimary);
      expect(p.textSecondary, AppColors.textSecondary);
      expect(p.textTertiary, AppColors.textTertiary);
      expect(p.textHint, AppColors.textHint);
      expect(p.border, AppColors.border);
      expect(p.borderStrong, AppColors.borderStrong);
      expect(p.borderFocus, AppColors.borderFocus);
      expect(p.borderWidth, 1);
      expect(p.outline(1.5), 1.5);
      expect(p.outline(1.5, focused: true), 1.5);
      for (final c in [AppColors.ink400, AppColors.ink600, AppColors.hueViolet, AppColors.ink200]) {
        expect(p.ink(c), c);
      }
      for (final a in accents.values) {
        expect(identical(p.accent(a), a), isTrue);
      }
    });

    test('Increase Contrast: secondary, tertiary and hint inks clear 7:1 on every light surface', () {
      const p = ContrastPalette.high;
      for (final MapEntry(key: name, value: bg) in surfaces.entries) {
        for (final (role, ink) in [
          ('textPrimary', p.textPrimary),
          ('textSecondary', p.textSecondary),
          ('textTertiary', p.textTertiary),
          ('textHint', p.textHint),
        ]) {
          expect(contrast(ink, bg), greaterThanOrEqualTo(7), reason: '$role on $name');
        }
      }
    });

    test('Increase Contrast: outlines are 2px and clear 3:1 by a wide margin; focus rings are 3px', () {
      const p = ContrastPalette.high;
      expect(p.borderWidth, 2);
      expect(p.focusWidth, 3);
      expect(p.outline(1.5), 2);
      expect(p.outline(1.5, focused: true), 3);
      for (final MapEntry(key: name, value: bg) in surfaces.entries) {
        expect(contrast(p.border, bg), greaterThanOrEqualTo(4.5), reason: 'border on $name');
        expect(contrast(p.borderFocus, bg), greaterThanOrEqualTo(4.5), reason: 'focus ring on $name');
      }
    });

    test('Increase Contrast: soft inks and accent hues used as text move to a step that reads', () {
      const p = ContrastPalette.high;
      for (final c in [AppColors.ink400, AppColors.ink500, AppColors.ink600, AppColors.ink700]) {
        expect(contrast(p.ink(c), AppColors.white), greaterThanOrEqualTo(7), reason: '$c');
      }
      for (final MapEntry(key: name, value: a) in accents.entries) {
        final hc = p.accent(a);
        // As text on white and as a fill under its label, both ways AA, and AAA for the dark hues.
        final floor = name == 'violet' || name == 'blue' ? 7.0 : 4.5;
        expect(contrast(hc.main, AppColors.white), greaterThanOrEqualTo(floor), reason: '$name on white');
        expect(contrast(ColorContrast.onFill(hc.main), hc.main), greaterThanOrEqualTo(floor), reason: 'on $name');
        expect(p.ink(a.main), hc.main, reason: '$name main as text');
      }
    });

    test('Bold Text: one step heavier, never under w700, w900 at most; heavy steps pin the wght axis', () {
      expect(Typo.bolder(Typo.body()).fontWeight, FontWeight.w700);
      expect(wght(Typo.bolder(Typo.body())), isNull, reason: 'w700 is the merge Flutter applies anyway');
      expect(Typo.bolder(Typo.subhead()).fontWeight, FontWeight.w800);
      expect(wght(Typo.bolder(Typo.subhead())), 800);
      expect(Typo.bolder(Typo.title()).fontWeight, FontWeight.w900);
      expect(Typo.bolder(Typo.display()).fontWeight, FontWeight.w900);
      expect(wght(Typo.bolder(Typo.display())), 900);
    });
  });

  // ── Shared widgets ────────────────────────────────────────────────────────

  group('shared widgets', () {
    testWidgets('with both settings off the widgets draw the stock design', (tester) async {
      final handle = await pumpApp(tester, gallery());
      await tester.pumpAndSettle();

      expect(borderOf(tester, find.byType(PCard)).top, const BorderSide(color: AppColors.border));
      expect(borderOf(tester, find.byType(BalsmField)).top, const BorderSide(color: AppColors.border, width: 1.5));
      expect(borderOf(tester, find.widgetWithText(PButton, 'Cancel')).top, const BorderSide(color: AppColors.border));
      expect(borderOf(tester, find.widgetWithText(BChip, 'Morning')).top.width, 1.5);
      expect(styleOf(tester, 'Full name').color, AppColors.textSecondary);
      expect(styleOf(tester, 'As on your ID').color, AppColors.textHint);
      expect(styleOf(tester, 'Shown on your card').color, AppColors.textTertiary);
      expect(styleOf(tester, 'Updated today').color, AppColors.textTertiary);
      expect(styleOf(tester, 'Today').fontWeight, FontWeight.w700);
      expect(styleOf(tester, 'Full name').fontWeight, FontWeight.w600);
      // No text gains a pinned weight (icon fonts carry their own axes at their regular 400).
      for (final p in tester.renderObjectList<RenderParagraph>(find.byType(RichText))) {
        expect(wght(p.text.style!) ?? 400, 400, reason: '"${p.text.toPlainText()}" gained a weight axis');
      }
      // The violet accent as designed.
      final save = borderlessFill(tester, find.widgetWithText(PButton, 'Save'));
      expect(save, AppColors.hueViolet);
      await expectAccessible(tester);
      handle.dispose();
    });

    testWidgets('Increase Contrast: 2px outlines, 3px selection, AAA inks, the accent ink', (tester) async {
      final handle = await pumpApp(tester, gallery(), contrast: true);
      await tester.pumpAndSettle();

      expect(borderOf(tester, find.byType(PCard)).top, const BorderSide(color: AppColors.ink600, width: 2));
      expect(borderOf(tester, find.byType(BalsmField)).top, const BorderSide(color: AppColors.ink600, width: 2));
      expect(borderOf(tester, find.widgetWithText(PButton, 'Cancel')).top.width, 2);
      expect(borderOf(tester, find.widgetWithText(BChip, 'Morning')).top.width, 2);
      expect(borderOf(tester, find.widgetWithText(BChip, 'Evening')).top.width, 3);
      expect(borderOf(tester, find.byType(Pill)).top.width, 2);

      for (final text in ['Full name', 'As on your ID', 'Shown on your card', 'Updated today', 'Skip for now']) {
        final ink = styleOf(tester, text).color!;
        expect(contrast(ink, AppColors.cream50), greaterThanOrEqualTo(7), reason: '"$text" on the page');
        expect(contrast(ink, AppColors.white), greaterThanOrEqualTo(7), reason: '"$text" on a card');
      }
      expect(borderlessFill(tester, find.widgetWithText(PButton, 'Save')), AppColors.hueVioletInk);
      expect(contrast(styleOf(tester, 'Save').color!, AppColors.hueVioletInk), greaterThanOrEqualTo(7));
      await expectAccessible(tester);
      handle.dispose();
    });

    testWidgets('Bold Text: body text thickens and headings stay heavier than it', (tester) async {
      final handle = await pumpApp(tester, gallery(), bold: true);
      await tester.pumpAndSettle();

      // Flutter's own merge: everything at least w700.
      expect(styleOf(tester, 'Full name').fontWeight!.value, greaterThan(FontWeight.w600.value));
      expect(styleOf(tester, 'Card body').fontWeight, FontWeight.w700);
      // The heading, adapted by the kit: w700 designed, rendered at w900 on the wght axis.
      expect(wght(styleOf(tester, 'Today')), 900);
      await expectAccessible(tester);
      handle.dispose();
    });

    testWidgets('both settings at once, in Arabic', (tester) async {
      final handle = await pumpApp(
        tester,
        Directionality(textDirection: TextDirection.rtl, child: gallery()),
        bold: true,
        contrast: true,
      );
      await tester.pumpAndSettle();
      expect(borderOf(tester, find.byType(PCard)).top.width, 2);
      expect(wght(styleOf(tester, 'Today')), 900);
      await expectAccessible(tester);
      handle.dispose();
    });
  });

  // ── Screens ───────────────────────────────────────────────────────────────

  group('screens', () {
    for (final (bold, hc) in [(false, false), (true, false), (false, true), (true, true)]) {
      final mode = 'bold: $bold, contrast: $hc';

      testWidgets('lost data screen ($mode)', (tester) async {
        final handle = tester.ensureSemantics();
        await tester.pumpWidget(
          withSettings(bold: bold, contrast: hc, LostDataScreen(lang: 'en', onStartFresh: () async {})),
        );
        await tester.pumpAndSettle();
        await expectAccessible(tester);
        handle.dispose();
      });

      testWidgets('other tab screen ($mode)', (tester) async {
        final handle = tester.ensureSemantics();
        await tester.pumpWidget(
          withSettings(bold: bold, contrast: hc, MaterialApp(home: OtherTabScreen(state: PatientAppState()))),
        );
        await tester.pumpAndSettle();
        await expectAccessible(tester);
        handle.dispose();
      });

      testWidgets('not found screen ($mode)', (tester) async {
        final handle = await pumpApp(tester, NotFoundScreen(onGoHome: noop), bold: bold, contrast: hc);
        await tester.pumpAndSettle();
        final body = tester
            .renderObjectList<RenderParagraph>(find.byType(RichText))
            .map((p) => p.text.style?.color)
            .whereType<Color>()
            .where((c) => c != AppColors.white);
        for (final ink in body) {
          expect(contrast(ink, AppColors.cream50), greaterThanOrEqualTo(hc ? 7 : 4.5));
        }
        await expectAccessible(tester);
        handle.dispose();
      });

      testWidgets('walkthrough ($mode)', (tester) async {
        final handle = await pumpApp(
          tester,
          const WalkthroughScreen(),
          bold: bold,
          contrast: hc,
          size: const Size(480, 900),
        );
        // The aura loops forever: step past the entrance instead of settling.
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 400));
        final next = find.byType(PButton).last;
        expect(next, findsOne);
        final fill = borderlessFill(tester, next);
        // The app accent (violet) the Next button takes from the scope; its ink under Increase Contrast.
        expect(fill, hc ? AppColors.hueVioletInk : AppColors.hueViolet);
        await expectAccessible(tester);
        handle.dispose();
      });
    }
  });
}

bool _hasBorder(Widget w) => switch (w) {
      Container(decoration: BoxDecoration(border: Border())) => true,
      AnimatedContainer(decoration: BoxDecoration(border: Border())) => true,
      DecoratedBox(decoration: BoxDecoration(border: Border())) => true,
      _ => false,
    };

/// The solid fill of the button found by [owner].
Color? borderlessFill(WidgetTester tester, Finder owner) {
  final box = find.descendant(
    of: owner,
    matching: find.byWidgetPredicate((w) => w is Container && w.decoration is BoxDecoration),
  );
  return (tester.widget<Container>(box.first).decoration! as BoxDecoration).color;
}
