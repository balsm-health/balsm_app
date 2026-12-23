import 'dart:async';

import 'package:core/core.dart';
import 'package:disclosure/disclosure.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

class _Accept implements AcceptDisclosureUseCase {
  late Completer<AppResult<void>> answer;
  final calls = <(String, String, String, String)>[];

  @override
  Future<AppResult<void>> execute({
    required DisclosureId disclosureId,
    required String version,
    required String countryCode,
    required String supervisoryAuthority,
    required String preferredLanguage,
  }) {
    calls.add((disclosureId.value, version, countryCode, preferredLanguage));
    return answer.future;
  }

  @override
  Future<bool> resync({required DisclosureId disclosureId, required String version}) async => true;
}

const _short = Size(402, 500);
const _tall = Size(402, 3000);

void main() {
  late _Accept useCase;
  // The Arabic bundle is a deferred library: load it outside the fake clock.
  setUpAll(() => disclosureStrings.loadFor(const Locale('ar')));
  setUp(() => useCase = _Accept());

  Future<void> pump(
    WidgetTester tester, {
    Size size = _short,
    String location = '/disclosure/onboarding',
    Object? extra,
  }) async {
    // Made inside the test's zone, so completing it runs under the fake clock.
    useCase.answer = Completer();
    tester.view
      ..physicalSize = size
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final router = GoRouter(
      initialLocation: location,
      initialExtra: extra,
      routes: [GoRoute(path: '/home', builder: (_, __) => const Scaffold(body: Text('Home'))), ...disclosureRoutes],
    );
    await tester.pumpWidget(
      ProviderScope(
        retry: noProviderRetry,
        overrides: [acceptDisclosureUseCaseProvider.overrideWithValue(useCase)],
        child: MaterialApp.router(routerConfig: router),
      ),
    );
    await tester.pumpAndSettle();
  }

  Future<void> expectAccessible(WidgetTester tester) async {
    await expectLater(tester, meetsGuideline(textContrastGuideline));
    await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
    await expectLater(tester, meetsGuideline(iOSTapTargetGuideline));
    await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
  }

  Future<void> scrollToEnd(WidgetTester tester) async {
    await tester.fling(find.byType(ListView), const Offset(0, -5000), 10000);
    await tester.pumpAndSettle();
  }

  bool enabled(WidgetTester tester) => tester.widget<ElevatedButton>(find.byType(ElevatedButton)).enabled;

  ConsolidatedDisclosureScreen screen(WidgetTester tester) =>
      tester.widget<ConsolidatedDisclosureScreen>(find.byType(ConsolidatedDisclosureScreen));

  group('accessibility', () {
    testWidgets('before reading meets the guidelines', (tester) async {
      await pump(tester);
      await expectAccessible(tester);
    });

    testWidgets('ready to accept meets the guidelines', (tester) async {
      await pump(tester, size: _tall);
      await expectAccessible(tester);
    });

    testWidgets('after a failure meets the guidelines', (tester) async {
      await pump(tester, size: _tall);
      await tester.tap(find.byType(ElevatedButton));
      useCase.answer.complete(AppResult.failure(const StorageFailure('Test failure')));
      await tester.pumpAndSettle();
      await expectAccessible(tester);
    });

    testWidgets('titles are headings and the action is a labelled button', (tester) async {
      await pump(tester, size: _tall);
      final m = disclosureMessagesOf('en');
      for (final title in [m.title, m.section.dataCollected.title, m.section.deletion.title]) {
        expect(tester.getSemantics(find.text(title)), isSemantics(isHeader: true));
      }
      expect(
        tester.getSemantics(find.byType(ElevatedButton)),
        isSemantics(label: m.accept, isButton: true, isEnabled: true, hasTapAction: true),
      );
    });
  });

  group('reading', () {
    testWidgets('accept stays off until the end is reached', (tester) async {
      await pump(tester);
      expect(enabled(tester), isFalse);
      await tester.drag(find.byType(ListView), const Offset(0, -100));
      await tester.pumpAndSettle();
      expect(enabled(tester), isFalse);
      await scrollToEnd(tester);
      expect(enabled(tester), isTrue);
      expect(find.text(disclosureMessagesOf('en').scrollToContinue), findsNothing);
    });

    testWidgets('text that fits the screen can be accepted without scrolling', (tester) async {
      await pump(tester, size: _tall);
      expect(enabled(tester), isTrue);
    });
  });

  group('accepting', () {
    testWidgets('success goes home', (tester) async {
      await pump(tester, size: _tall);
      await tester.tap(find.byType(ElevatedButton));
      await tester.pump();
      expect(find.byType(CircularProgressIndicator), findsOne);
      useCase.answer.complete(AppResult.success(null));
      await tester.pumpAndSettle();
      expect(find.text('Home'), findsOne);
    });

    testWidgets('a failure shows why and retries', (tester) async {
      await pump(tester, size: _tall);
      await tester.tap(find.byType(ElevatedButton));
      useCase.answer.complete(AppResult.failure(const StorageFailure('Test failure')));
      await tester.pumpAndSettle();
      expect(find.text('Test failure'), findsOne);
      useCase.answer = Completer()..complete(AppResult.success(null));
      await tester.tap(find.text('Retry'));
      await tester.pumpAndSettle();
      expect(useCase.calls, hasLength(2));
      expect(find.text('Home'), findsOne);
    });
  });

  group('route', () {
    testWidgets('defaults', (tester) async {
      await pump(tester);
      final s = screen(tester);
      expect(
        (s.disclosureId, s.version, s.countryCode, s.preferredLanguage),
        ('consolidated', '1', '', 'en'),
      );
    });

    testWidgets('query parameters', (tester) async {
      await pump(
        tester,
        location: '/disclosure/onboarding?disclosure_id=d-2&version=3&country_code=SA&preferred_language=ar',
      );
      final s = screen(tester);
      expect((s.disclosureId, s.version, s.countryCode, s.preferredLanguage), ('d-2', '3', 'SA', 'ar'));
    });

    testWidgets('extra wins over the query', (tester) async {
      await pump(
        tester,
        location: '/disclosure/onboarding?version=3',
        extra: const DisclosureRouteArgs(disclosureId: 'd-4', version: '5', countryCode: 'EG', preferredLanguage: 'en'),
      );
      final s = screen(tester);
      expect((s.disclosureId, s.version, s.countryCode), ('d-4', '5', 'EG'));
    });

    for (final (language, direction) in [('ar', TextDirection.rtl), ('en', TextDirection.ltr)]) {
      testWidgets('$language reads ${direction.name}', (tester) async {
        await pump(tester, location: '/disclosure/onboarding?preferred_language=$language');
        final title = find.text(disclosureMessagesOf(language).title);
        expect(Directionality.of(tester.element(title)), direction);
      });
    }
  });
}
