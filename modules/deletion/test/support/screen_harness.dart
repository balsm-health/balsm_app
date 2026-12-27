import 'dart:async';

import 'package:core/core.dart';
import 'package:deletion/deletion.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

/// The module's routes over a placeholder home, on a surface tall enough to
/// show every control.
Future<GoRouter> pumpRoute(WidgetTester tester, String location, {List<Override> overrides = const []}) async {
  tester.view
    ..devicePixelRatio = 1
    ..physicalSize = const Size(420, 1600);
  addTearDown(tester.view.reset);
  final router = GoRouter(
    routes: [
      GoRoute(path: '/', builder: (_, __) => const Scaffold(body: Text('home'))),
      ...deletionRoutes,
    ],
  );
  addTearDown(router.dispose);
  await tester.pumpWidget(
    ProviderScope(
      retry: noProviderRetry,
      overrides: overrides,
      child: MaterialApp.router(routerConfig: router),
    ),
  );
  router.go('/');
  await tester.pumpAndSettle();
  unawaited(router.push<void>(location));
  await tester.pumpAndSettle();
  return router;
}

/// Opens [screen] over the home route, for screens the host app pushes itself.
Future<void> pumpScreen(WidgetTester tester, Widget screen, {List<Override> overrides = const []}) async {
  await pumpRoute(tester, '/', overrides: overrides);
  Navigator.of(tester.element(find.text('home'))).push(MaterialPageRoute<void>(builder: (_) => screen));
  await tester.pumpAndSettle();
}

Future<void> expectAccessible(WidgetTester tester) async {
  final semantics = tester.ensureSemantics();
  await expectLater(tester, meetsGuideline(textContrastGuideline));
  await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
  await expectLater(tester, meetsGuideline(iOSTapTargetGuideline));
  await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
  semantics.dispose();
}
