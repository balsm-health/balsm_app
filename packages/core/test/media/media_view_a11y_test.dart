import 'dart:typed_data';

import 'package:core/core.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:media_source/media_source.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'image_providers.dart';

final _media = Media(alt: 'Week 12 illustration', renditions: [MediaRendition(file: ImageNetworkMedia.url('a'))]);

const _frame = BoxDecoration(
  gradient: RadialGradient(
    center: Alignment.bottomCenter,
    radius: 1.2,
    colors: [AppColors.hueAqua50, AppColors.white],
    stops: [0, 0.7],
  ),
);

void main() {
  late GlobalKVDataSource kv;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    kv = SharedPrefsKVDataSource(await SharedPreferences.getInstance());
  });

  ImageProvider loads(String url) => MemoryImage(Uint8List.fromList(testPng));
  ImageProvider fails(String url) => MemoryImage(Uint8List.fromList([1, 2, 3]));
  ImageProvider pending(String url) => PendingImage();

  /// Builds the view and lets the picture load, with one frame after: a fade has just begun.
  Future<void> pumpLoaded(
    WidgetTester tester,
    MediaImageFor imageFor, {
    bool compact = false,
    String language = 'en',
    bool reduceMotion = false,
  }) async {
    await tester.runAsync(() async {
      await tester.pumpWidget(
        ProviderScope(
          overrides: [globalKVDataSourceProvider.overrideWithValue(kv)],
          child: MaterialApp(
            builder: (context, child) => MediaQuery(
              data: MediaQuery.of(context).copyWith(disableAnimations: reduceMotion),
              child: Localizations.override(context: context, locale: Locale(language), child: child),
            ),
            home: Scaffold(
              body: Center(
                child: SizedBox(
                  width: 320,
                  child: MediaView(
                    media: _media,
                    compact: compact,
                    height: 120,
                    decoration: _frame,
                    imageFor: imageFor,
                    footer: const Text('Illustration credit'),
                  ),
                ),
              ),
            ),
          ),
        ),
      );
      await Future<void>.delayed(const Duration(milliseconds: 100));
    });
    await tester.pump();
  }

  /// [pumpLoaded], then the fade runs out.
  Future<void> pump(
    WidgetTester tester,
    MediaImageFor imageFor, {
    bool compact = false,
    String language = 'en',
  }) async {
    await pumpLoaded(tester, imageFor, compact: compact, language: language);
    await tester.pumpAndSettle();
  }

  // Data (the picture), empty (nothing to show yet) and the failed frame, each against all four guidelines.
  for (final (name, imageFor) in [('loaded', loads), ('loading', pending), ('failed', fails)]) {
    testWidgets('the $name picture meets the four guidelines', (tester) async {
      final handle = tester.ensureSemantics();
      await pump(tester, imageFor);

      await expectLater(tester, meetsGuideline(textContrastGuideline));
      await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
      await expectLater(tester, meetsGuideline(iOSTapTargetGuideline));
      await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
      handle.dispose();
    });
  }

  testWidgets('a compact failed picture meets the four guidelines', (tester) async {
    final handle = tester.ensureSemantics();
    await pump(tester, fails, compact: true);

    await expectLater(tester, meetsGuideline(textContrastGuideline));
    await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
    await expectLater(tester, meetsGuideline(iOSTapTargetGuideline));
    await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
    handle.dispose();
  });

  testWidgets('a loaded picture is an image with its description', (tester) async {
    final handle = tester.ensureSemantics();
    await pump(tester, loads);

    expect(
      tester.getSemantics(find.bySemanticsLabel('Week 12 illustration')),
      matchesSemantics(label: 'Week 12 illustration', isImage: true),
    );
    handle.dispose();
  });

  // The frame is a button that tries again, spoken in the reader's language, and the line it draws is not read twice.
  for (final (language, label, line) in [
    ('en', 'Picture unavailable. Retry', 'Picture unavailable'),
    ('ar', 'الصورة غير متاحة. إعادة المحاولة', 'الصورة غير متاحة'),
  ]) {
    testWidgets('a failed picture is one button, $language', (tester) async {
      final handle = tester.ensureSemantics();
      await pump(tester, fails, language: language);

      // Not the live-region flag: LiveMessage leaves it off for words it has just announced.
      final data = tester.getSemantics(find.bySemanticsLabel(label)).getSemanticsData();
      expect(data.flagsCollection.isButton, isTrue);
      expect(data.hasAction(SemanticsAction.tap), isTrue);
      expect(find.bySemanticsLabel(line), findsNothing);
      expect(find.text(line), findsOneWidget);
      handle.dispose();
    });
  }

  testWidgets('under reduced motion the picture is there at once', (tester) async {
    final handle = tester.ensureSemantics();
    await pumpLoaded(tester, loads, reduceMotion: true);

    expect(find.bySemanticsLabel('Week 12 illustration'), findsOneWidget);
    handle.dispose();
  });
}
