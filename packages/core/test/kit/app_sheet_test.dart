import 'package:core/core.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  /// Opens a sheet from inside [scope] (or no scope) and returns the accent
  /// the sheet's body reads.
  Future<Accent> sheetAccent(WidgetTester tester, {Accent? scope}) async {
    late Accent seen;
    final opener = Builder(
      builder: (context) => TextButton(
        onPressed: () => showAppSheet<void>(
          context,
          name: 'test/sheet',
          builder: (ctx) {
            seen = AccentScope.of(ctx);
            return const SizedBox(height: 100);
          },
        ),
        child: const Text('open'),
      ),
    );
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(body: scope == null ? opener : AccentScope(accent: scope, child: opener)),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    return seen;
  }

  testWidgets("a dialog-placed sheet keeps the caller's accent, though its route sits above the caller's scope",
      (tester) async {
    expect(await sheetAccent(tester, scope: Accent.violet), Accent.violet);
  });

  testWidgets("a phone's bottom sheet keeps the caller's accent too", (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    expect(await sheetAccent(tester, scope: Accent.violet), Accent.violet);
  });

  testWidgets("a phone's tall sheet stops under the status bar", (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    tester.view.padding = const FakeViewPadding(top: 47);
    tester.view.viewPadding = const FakeViewPadding(top: 47);
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Builder(
            builder: (context) => TextButton(
              onPressed: () => showAppSheet<void>(
                context,
                name: 'test/tall',
                builder: (_) => const SizedBox(key: Key('tall'), height: 2000),
              ),
              child: const Text('open'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    expect(tester.getTopLeft(find.byKey(const Key('tall'))).dy, greaterThanOrEqualTo(47));
  });

  testWidgets('a caller with no accent leaves the kit fallback', (tester) async {
    expect(await sheetAccent(tester), Accent.blue);
  });
}
