import 'package:core/core.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'support.dart';

/// Runs [body] with a context under the given contrast and Bold Text settings.
Future<void> withContext(
  WidgetTester tester,
  void Function(BuildContext) body, {
  bool highContrast = false,
  bool boldText = false,
}) =>
    tester.pumpWidget(
      MediaQuery(
        data: MediaQueryData(highContrast: highContrast, boldText: boldText),
        child: Builder(
          builder: (context) {
            body(context);
            return const SizedBox();
          },
        ),
      ),
    );

void main() {
  group('BalsmWindow', () {
    test('window class follows the width thresholds', () {
      expect([599.0, 600.0, 1023.0, 1024.0, 1439.0, 1440.0].map(BalsmWindowClass.of), [
        BalsmWindowClass.compact,
        BalsmWindowClass.medium,
        BalsmWindowClass.medium,
        BalsmWindowClass.expanded,
        BalsmWindowClass.expanded,
        BalsmWindowClass.wide,
      ]);
    });

    test('a short window gets the shorter top bar', () {
      expect(BalsmWindow.topBarHeightFor(700), 48);
      expect(BalsmWindow.topBarHeightFor(701), 56);
    });

    test('gutter, columns and list pane grow with the class', () {
      expect(BalsmWindowClass.values.map(BalsmWindow.gutterFor), [16, 24, 48, 48]);
      expect(BalsmWindowClass.values.map(BalsmWindow.columnsFor), [4, 8, 12, 12]);
      expect(BalsmWindowClass.values.map(BalsmWindow.paneListWidthFor), [null, 288, 320, 352]);
    });

    test('density defaults by class and never goes compact on touch', () {
      expect(
        BalsmWindowClass.values.map((c) => BalsmWindow.densityFor(c, touch: true)),
        [BalsmDensity.comfortable, BalsmDensity.comfortable, BalsmDensity.standard, BalsmDensity.standard],
      );
      expect(BalsmWindow.densityFor(BalsmWindowClass.medium, touch: false), BalsmDensity.standard);
      expect(
        BalsmWindow.densityFor(BalsmWindowClass.wide, touch: true, override: BalsmDensity.compact),
        BalsmDensity.standard,
      );
      expect(
        BalsmWindow.densityFor(BalsmWindowClass.wide, touch: false, override: BalsmDensity.compact),
        BalsmDensity.compact,
      );
      expect(BalsmDensity.values.map(BalsmWindow.rowHeight), [32, 40, 52]);
    });

    testWidgets('large text starts above 1.3', (tester) async {
      final seen = <bool>[];
      for (final scale in [1.3, 1.4]) {
        await tester.pumpWidget(
          MediaQuery(
            data: MediaQueryData(textScaler: TextScaler.linear(scale)),
            child: Builder(
              builder: (context) {
                seen.add(BalsmWindow.isLargeText(context));
                return const SizedBox();
              },
            ),
          ),
        );
      }
      expect(seen, [false, true]);
    });
  });

  group('colour', () {
    test('onFill picks the readable ink for the fill', () {
      expect(ColorContrast.onFill(AppColors.hueMint), AppColors.ink900);
      expect(ColorContrast.onFill(AppColors.hueViolet), AppColors.white);
      expect(ColorContrast.ratio(AppColors.black, AppColors.white), closeTo(21, 0.01));
    });

    test('standard palette leaves colours, widths and accents alone', () {
      const p = ContrastPalette.standard;
      expect(p.ink(AppColors.ink500), AppColors.ink500);
      expect(p.outline(1.5, focused: true), 1.5);
      expect(p.accent(Accent.mint), Accent.mint);
      expect(p.textPrimary, AppColors.textPrimary);
      expect(p.side.width, 1);
    });

    test('high palette darkens soft inks and hues and thickens outlines', () {
      const p = ContrastPalette.high;
      final mapped = {
        AppColors.ink700: p.textSecondary,
        AppColors.ink500: p.textTertiary,
        AppColors.ink300: p.borderStrong,
        AppColors.ink200: p.border,
        AppColors.hueBlue: AppColors.hueBlueInk,
        AppColors.hueAqua: AppColors.hueAquaInk,
        AppColors.hueEmerald: AppColors.hueEmeraldInk,
        AppColors.hueViolet: AppColors.hueVioletInk,
        AppColors.hueMint: AppColors.hueMintInk,
        AppColors.danger: AppColors.danger,
      };
      expect({for (final c in mapped.keys) c: p.ink(c)}, mapped);
      expect(p.outline(1.5), 2);
      expect(p.outline(2.5), 2.5);
      expect(p.outline(1.5, focused: true), 3);
      expect(p.accent(Accent.blue).main, AppColors.hueBlueInk);
      expect(p.boxBorder.top.width, 2);
    });

    test('an accent casts its own shadow', () {
      expect(Accent.violet.boxShadow.single.color, Accent.violet.shadow);
    });

    testWidgets('AccentScope falls back to blue and follows contrast', (tester) async {
      final seen = <Color>[];
      for (final (high, accent) in [(false, Accent.mint), (true, Accent.mint)]) {
        await tester.pumpWidget(
          MediaQuery(
            data: MediaQueryData(highContrast: high),
            child: AccentScope(
              accent: accent,
              child: Builder(
                builder: (context) {
                  seen.add(AccentScope.of(context).main);
                  return const SizedBox();
                },
              ),
            ),
          ),
        );
      }
      await withContext(tester, (c) => seen.add(AccentScope.of(c).main));
      expect(seen, [Accent.mint.main, Accent.mint.ink, Accent.blue.main]);
      expect(
        const AccentScope(accent: Accent.blue, child: SizedBox())
            .updateShouldNotify(const AccentScope(accent: Accent.mint, child: SizedBox())),
        isTrue,
      );
    });
  });

  group('Typo', () {
    test('Arabic swaps the families', () {
      expect(Typo.title().fontFamily, 'Montserrat');
      expect(Typo.title(ar: true).fontFamily, 'IBM Plex Sans Arabic');
      expect(Typo.body().fontFamily, 'IBM Plex Sans');
      expect(Typo.eyebrow(AppColors.ink600, ar: true).letterSpacing, 0);
      expect(Typo.eyebrow(AppColors.ink600).letterSpacing, 1.76);
      expect(Typo.num().fontFamily, 'IBM Plex Mono');
    });

    test('the scale runs from display down to meta', () {
      final sizes = [
        Typo.display(),
        Typo.title(),
        Typo.heading(),
        Typo.subhead(),
        Typo.body(),
        Typo.bodySm(),
        Typo.meta(),
      ].map((s) => s.fontSize!).toList();
      expect(sizes, [...sizes]..sort((a, b) => b.compareTo(a)));
    });

    test('bolder adds two steps, at least bold, and drives the variable axis above bold', () {
      expect(Typo.bolder(const TextStyle()).fontWeight, FontWeight.w700);
      expect(Typo.bolder(const TextStyle()).fontVariations, isNull);
      final heavy = Typo.bolder(const TextStyle(fontWeight: FontWeight.w800));
      expect(heavy.fontWeight, FontWeight.w900);
      expect(heavy.fontVariations, [const FontVariation.weight(900)]);
    });

    testWidgets('adapt and the *Of styles follow contrast and Bold Text', (tester) async {
      const style = TextStyle(color: AppColors.ink500);
      late TextStyle plain;
      await withContext(tester, (c) => plain = Typo.adapt(c, style));
      expect(plain, style);

      late List<Color?> inks;
      late TextStyle adapted;
      await withContext(tester, highContrast: true, boldText: true, (c) {
        adapted = Typo.adapt(c, style);
        inks = [Typo.bodyOf(c).color, Typo.bodySmOf(c).color, Typo.metaOf(c).color];
      });
      expect(adapted.color, AppColors.ink700);
      expect(adapted.fontWeight, FontWeight.w700);
      expect(inks, [AppColors.ink800, AppColors.ink800, AppColors.ink700]);
    });
  });

  group('BalsmTheme', () {
    test('light and dark differ in brightness and surfaces', () {
      expect(BalsmTheme.light().brightness, Brightness.light);
      expect(BalsmTheme.light().inputDecorationTheme.fillColor, AppColors.surface);
      expect(BalsmTheme.dark().brightness, Brightness.dark);
      expect(BalsmTheme.dark().inputDecorationTheme.fillColor, AppColors.nearBlack);
      expect(BalsmTheme.dark().colorScheme.surface, AppColors.nearBlack);
    });

    for (final (isRtl, direction) in [(true, TextDirection.rtl), (false, TextDirection.ltr)]) {
      testWidgets('RtlWrapper sets $direction', (tester) async {
        late TextDirection seen;
        await tester.pumpWidget(
          app(
            RtlWrapper(
              isRtl: isRtl,
              child: Builder(
                builder: (context) {
                  seen = Directionality.of(context);
                  return const SizedBox();
                },
              ),
            ),
          ),
        );
        expect(seen, direction);
      });
    }
  });
}
