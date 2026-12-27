import 'package:app/balsm_app/app_state.dart';
import 'package:core/core.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

/// Harness for the `cov_auth_` suites.

Future<void> expectGuidelines(WidgetTester tester) async {
  await expectLater(tester, meetsGuideline(textContrastGuideline));
  await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
  await expectLater(tester, meetsGuideline(iOSTapTargetGuideline));
  await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
}

Future<PatientAppState> pumpScreen(
  WidgetTester tester,
  Widget screen, {
  List<Override> overrides = const [],
  PatientAppState? state,
  Size size = const Size(402, 2600),
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);
  final s = state ?? PatientAppState();
  await tester.pumpWidget(
    ProviderScope(
      retry: noProviderRetry,
      overrides: overrides,
      child: AppScope(
        state: s,
        child: AccentScope(accent: s.accent, child: MaterialApp(home: Scaffold(body: screen))),
      ),
    ),
  );
  await tester.pumpAndSettle();
  return s;
}

/// Pumps an "open" button running [open], then taps it.
Future<PatientAppState> pumpOpener(
  WidgetTester tester,
  void Function(BuildContext context) open, {
  List<Override> overrides = const [],
  PatientAppState? state,
  Size size = const Size(402, 1400),
}) async {
  final s = await pumpScreen(
    tester,
    Builder(builder: (c) => Center(child: TextButton(onPressed: () => open(c), child: const Text('open')))),
    overrides: overrides,
    state: state,
    size: size,
  );
  await tester.tap(find.text('open'));
  await tester.pumpAndSettle();
  return s;
}

/// Answers a platform channel with [handler] for the rest of the test.
void mockChannel(WidgetTester tester, String name, Future<Object?> Function(MethodCall call) handler) {
  final channel = MethodChannel(name);
  tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(channel, handler);
  addTearDown(() => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(channel, null));
}
