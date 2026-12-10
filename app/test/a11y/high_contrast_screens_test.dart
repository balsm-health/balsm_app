import 'dart:io';

import 'package:app/balsm_app/theme.dart';
import 'package:core/core.dart';
import 'package:disclosure/disclosure.dart' show DisclosureId;
import 'package:flutter/rendering.dart' show RenderParagraph;
import 'package:flutter/services.dart' show MethodChannel;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mocktail/mocktail.dart';

import '../support/app_fonts.dart';
import '../support/screen_sweep.dart';

/// Increase Contrast reaches the screens, not only the shared widgets
/// (MASTER.md §7.5, CODING_STANDARDS §15).
///
/// Every screen of the large-text sweep (`test/support/screen_sweep.dart`) is
/// pumped with `MediaQuery.highContrast` on, on a 360×800 phone in English and
/// Arabic. On each, every run of text drawn in one of the neutral grey inks
/// (body, meta, hint) must clear 7:1 (WCAG AAA) against the surface behind it,
/// and the four guidelines must pass. With the setting off, the context-aware
/// styles and the palette are exactly the stock tokens.
void main() {
  setUpAll(() async {
    await loadAppFonts();
    registerFallbackValue(const DisclosureId.value('consolidated'));
    final cache = Directory.systemTemp.createTempSync('high_contrast_tiles');
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(
      const MethodChannel('plugins.flutter.io/path_provider'),
      (_) async => cache.path,
    );
  });

  setUp(() {
    FlavorConfig.init(
      brand: AppBrand.balsm,
      flavor: Flavor.dev,
      servers: const [ServerPreset(label: 'Local', apiBaseUrl: 'http://localhost:5050')],
    );
  });

  const languages = [('en', false), ('ar', true)];

  group('Increase Contrast on every screen', () {
    for (final (screen, run) in sweepScreens) {
      for (final (language, ar) in languages) {
        testWidgets('$screen · $language', (tester) async {
          final h = ScreenHarness(tester, size: const Size(360, 800), ar: ar, textScale: 1, highContrast: true);
          await h.setUp();
          final failures = <String>{};
          try {
            await run(h);
            failures.addAll(aaaFailures(tester));
            await h.scrollThrough();
            failures.addAll(aaaFailures(tester));
          } finally {
            h.restoreErrorHandler();
          }
          try {
            expect(failures, isEmpty, reason: 'grey text under 7:1 with Increase Contrast on');
            await h.verifyLayout();
            await h.verifyTapTargets();
          } finally {
            await h.unmount();
          }
        });
      }
    }
  });

  testWidgets('with Increase Contrast off the screen styles are the stock tokens', (tester) async {
    late BuildContext ctx;
    await tester.pumpWidget(
      MaterialApp(
        theme: balsmTheme(),
        highContrastTheme: balsmTheme(highContrast: true),
        home: Builder(
          builder: (context) {
            ctx = context;
            return const SizedBox.shrink();
          },
        ),
      ),
    );
    final palette = ContrastPalette.of(ctx);
    expect(palette, ContrastPalette.standard);
    for (final ar in [false, true]) {
      expect(Typo.metaOf(ctx, ar: ar), Typo.meta(ar: ar));
      expect(Typo.bodyOf(ctx, ar: ar), Typo.body(ar: ar));
      expect(Typo.bodySmOf(ctx, ar: ar), Typo.bodySm(ar: ar));
    }
    expect(palette.textSecondary, AppColors.textSecondary);
    expect(palette.textTertiary, AppColors.textTertiary);
    expect(palette.textHint, AppColors.textHint);
    expect(palette.border, AppColors.border);
    expect(palette.borderStrong, AppColors.borderStrong);
    expect(palette.boxBorder, Border.all(color: AppColors.border));
    expect(palette.side, const BorderSide(color: AppColors.border));
    expect(palette.outline(1.5), 1.5);
    expect(palette.accent(Accent.violet).main, Accent.violet.main);
  });

  testWidgets('with Increase Contrast on the screen styles take the AAA inks', (tester) async {
    late BuildContext ctx;
    await tester.pumpWidget(
      MediaQuery(
        data: const MediaQueryData(highContrast: true),
        child: Builder(
          builder: (context) {
            ctx = context;
            return const SizedBox.shrink();
          },
        ),
      ),
    );
    expect(Typo.metaOf(ctx).color, AppColors.ink700);
    expect(Typo.bodyOf(ctx).color, AppColors.ink800);
    expect(Typo.bodySmOf(ctx).color, AppColors.ink800);
    for (final surface in [AppColors.white, AppColors.cream50, AppColors.ink50, AppColors.ink100]) {
      expect(ColorContrast.ratio(Typo.metaOf(ctx).color!, surface), greaterThanOrEqualTo(7));
    }
  });
}

/// The neutral text inks: body, meta, hint and the raw steps screens draw with.
final _greyInks = <Color>{
  AppColors.ink400,
  AppColors.ink500,
  AppColors.ink600,
  AppColors.ink700,
  AppColors.ink800,
};

/// Every run of grey text on screen below 7:1 against the surface behind it,
/// as `"text" ink on surface = ratio`.
///
/// Like Flutter's `textContrastGuideline`, but read from the widget tree rather
/// than pixels and held to AAA: the text colour is the run's own style merged
/// down its spans; the surface is the nearest opaque fill among its ancestors
/// (`ColoredBox`, a `DecoratedBox` colour, `Material`, `PhysicalModel`), with
/// translucent washes above it blended in. Text under an `Opacity` below 1 is
/// left out: it is dimmed on purpose (disabled, past).
Set<String> aaaFailures(WidgetTester tester) {
  final failures = <String>{};
  for (final e in find.byType(RichText).evaluate()) {
    final p = e.renderObject;
    if (p is! RenderParagraph || !p.attached || !p.hasSize || p.size.isEmpty) continue;
    final surface = _surface(e);
    if (surface == null) continue;
    void walk(InlineSpan span, TextStyle? inherited) {
      final style = inherited?.merge(span.style) ?? span.style;
      if (span is! TextSpan) return;
      final text = span.text ?? '';
      final color = style?.color;
      // An icon is a glyph in a private-use code point: not text, and held to 3:1 by its own rules.
      final isText = text.trim().runes.any((r) => r < 0xE000 || (r > 0xF8FF && r < 0xF0000));
      if (isText && color != null && _greyInks.contains(color.withValues(alpha: 1))) {
        final ratio = ColorContrast.ratio(Color.alphaBlend(color, surface), surface);
        if (ratio < 7) {
          failures.add('"${text.trim()}" ${_hex(color)} on ${_hex(surface)} = ${ratio.toStringAsFixed(2)}');
        }
      }
      for (final child in span.children ?? const <InlineSpan>[]) {
        walk(child, style);
      }
    }

    walk(p.text, null);
  }
  return failures;
}

/// The opaque colour behind [e], or null when [e] is dimmed by an [Opacity].
Color? _surface(Element e) {
  final washes = <Color>[];
  var dimmed = false;
  e.visitAncestorElements((a) {
    final w = a.widget;
    if (w is Opacity && w.opacity < 1) {
      dimmed = true;
      return false;
    }
    final fill = switch (w) {
      ColoredBox(:final color) => color,
      DecoratedBox(:final BoxDecoration decoration) when decoration.gradient == null => decoration.color,
      Material(:final type) when type == MaterialType.transparency => null,
      Material(:final color) => color ?? Theme.of(a).canvasColor,
      PhysicalModel(:final color) => color,
      PhysicalShape(:final color) => color,
      _ => null,
    };
    if (fill == null || fill.a == 0) return true;
    washes.add(fill);
    return fill.a < 1;
  });
  if (dimmed) return null;
  return washes.reversed.fold<Color>(AppColors.white, (under, wash) => Color.alphaBlend(wash, under));
}

String _hex(Color c) => '#${c.toARGB32().toRadixString(16).padLeft(8, '0')}';
