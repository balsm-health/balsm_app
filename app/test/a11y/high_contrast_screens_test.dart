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

  group('Increase Contrast on every screen', () {
    for (final (screen, run) in sweepScreens) {
      for (final language in sweepLanguages) {
        testWidgets('$screen · ${language.name}', (tester) async {
          final h =
              ScreenHarness(tester, size: const Size(360, 800), language: language, textScale: 1, highContrast: true);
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
Set<String> aaaFailures(WidgetTester tester) => find
    .byType(RichText)
    .evaluate()
    .map((e) => (e, e.renderObject))
    .whereType<(Element, RenderParagraph)>()
    .where((r) => r.$2.attached && r.$2.hasSize && !r.$2.size.isEmpty)
    .expand((r) => _surface(r.$1).expand((surface) => _greyRunsUnder7(r.$2.text, surface)))
    .toSet();

/// The runs of [text] in a grey ink below 7:1 against [surface].
Iterable<String> _greyRunsUnder7(InlineSpan text, Color surface) => _runs(text, const TextStyle())
    // An icon is a glyph in a private-use code point: not text, and held to 3:1 by its own rules.
    .where((run) => run.text.trim().runes.any((r) => r < 0xE000 || (r > 0xF8FF && r < 0xF0000)))
    .where((run) => _greyInks.contains(run.color.withValues(alpha: 1)))
    .map((run) => (run: run, ratio: ColorContrast.ratio(Color.alphaBlend(run.color, surface), surface)))
    .where((r) => r.ratio < 7)
    .map((r) => '"${r.run.text.trim()}" ${_hex(r.run.color)} on ${_hex(surface)} = ${r.ratio.toStringAsFixed(2)}');

/// Every text span in [span] that has a colour, with that colour: its own
/// style merged onto [inherited], down the spans.
Iterable<({String text, Color color})> _runs(InlineSpan span, TextStyle inherited) {
  final style = inherited.merge(span.style);
  return [span].whereType<TextSpan>().expand(
        (t) => [
          ...[t.text].whereType<String>().expand(
                (text) => [style.color].whereType<Color>().map((color) => (text: text, color: color)),
              ),
          ...[t.children].whereType<List<InlineSpan>>().expand((c) => c).expand((child) => _runs(child, style)),
        ],
      );
}

/// The opaque colour behind [e]: one, or none when [e] is dimmed by an
/// [Opacity] before an opaque fill.
Iterable<Color> _surface(Element e) {
  // Nearest first, ending on the white page in case no ancestor is opaque.
  final layers = [
    ...e.debugGetDiagnosticChain().skip(1).map(_layer),
    (dims: false, fill: [AppColors.white]),
  ];
  final end = layers.indexWhere((l) => l.dims || l.fill.any((c) => c.a >= 1));
  final washes = layers.take(end + 1).expand((l) => l.fill).toList();
  return [layers[end]]
      .where((l) => !l.dims)
      .map((_) => washes.reversed.fold<Color>(AppColors.white, (under, wash) => Color.alphaBlend(wash, under)));
}

/// Whether [a] dims what is under it, and the colour it fills with (none,
/// or one that is not fully transparent).
({bool dims, List<Color> fill}) _layer(Element a) {
  final w = a.widget;
  return (
    dims: [w].whereType<Opacity>().any((o) => o.opacity < 1),
    fill: [
      ...[w].whereType<ColoredBox>().map((b) => b.color),
      ...[w]
          .whereType<DecoratedBox>()
          .map((b) => b.decoration)
          .whereType<BoxDecoration>()
          .where((d) => d.gradient == null)
          .map((d) => d.color)
          .whereType<Color>(),
      ...[w]
          .whereType<Material>()
          .where((m) => m.type != MaterialType.transparency)
          .map((m) => [m.color, Theme.of(a).canvasColor].whereType<Color>().first),
      ...[w].whereType<PhysicalModel>().map((m) => m.color),
      ...[w].whereType<PhysicalShape>().map((m) => m.color),
    ].where((c) => c.a > 0).toList(),
  );
}

String _hex(Color c) => '#${c.toARGB32().toRadixString(16).padLeft(8, '0')}';
