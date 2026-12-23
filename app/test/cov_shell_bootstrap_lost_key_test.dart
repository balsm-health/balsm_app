import 'dart:io';

import 'package:app/balsm_app/shell.dart';
import 'package:app/balsm_app/strings.dart';
import 'package:app/brands/balsm/main_balsm.dart' as balsm;
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'support/cov_shell_boot.dart';
import 'support/cov_shell_harness.dart';

void main() {
  testWidgets('a database whose key is gone is set aside before the app starts', (tester) async {
    final (dir, _) = bootDevice(tester);
    final print = debugPrint;
    final file = File('${dir.path}/balsm.db')..writeAsBytesSync(List.generate(4096, (i) => (i * 37) % 256));
    late Future<void> booting;
    late ProviderContainer container;
    final onError = FlutterError.onError;
    await tester.runAsync(() async {
      booting = balsm.bootstrap(onContainerReady: (c) async => container = c);
      await Future<void>.delayed(const Duration(seconds: 1));
    });
    await tester.pumpAndSettle();
    final strings = stringsFor('en').boot;
    await tester.tap(find.text(strings.lost_start));
    await tester.pumpAndSettle();
    await tester.tap(find.text(strings.lost_confirm_yes));
    await tester.runAsync(() => booting);
    FlutterError.onError = onError;
    await tester.pump(const Duration(seconds: 3));
    await frames(tester);
    expect(find.byType(PatientApp), findsOneWidget);
    expect(dir.listSync().where((f) => f.path.startsWith('${file.path}.lost-')), hasLength(1));
    await bootDown(tester, container);
    debugPrint = print;
  });
}
