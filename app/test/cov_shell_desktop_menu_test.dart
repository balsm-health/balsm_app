import 'dart:async';

import 'package:app/balsm_app/app_state.dart';
import 'package:app/balsm_app/desktop_menu.dart';
import 'package:app/balsm_app/routes.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:plugin_platform_interface/plugin_platform_interface.dart';

import 'support/cov_shell_harness.dart';

/// The labelled leaf items of a native menu, however deeply grouped.
Iterable<PlatformMenuItem> _leaves(Iterable<PlatformMenuItem> items) => items.expand(
      (item) => switch (item) {
        PlatformMenu(:final menus) => _leaves(menus),
        PlatformMenuItemGroup(:final members) => _leaves(members),
        _ => [item],
      },
    );

/// The save dialog: keeps what it was handed and writes nowhere.
class _SaveDialog extends FilePickerPlatform with MockPlatformInterfaceMixin {
  final saved = <({String name, Uint8List bytes})>[];
  final _saves = StreamController<void>.broadcast();

  /// Completes at the next save.
  Future<void> get next => _saves.stream.first;

  @override
  Future<Uri?> saveFile({
    required String fileName,
    required Uint8List bytes,
    required String mimeType,
    String? dialogTitle,
    String? initialDirectory,
    void Function(FilePickerStatus)? onFileSaving,
    WindowsOptions windowsOptions = const WindowsOptions(),
    LinuxOptions linuxOptions = const LinuxOptions(),
    WebOptions webOptions = const WebOptions(),
  }) async {
    saved.add((name: fileName, bytes: bytes));
    _saves.add(null);
    return null;
  }
}

void main() {
  late List<String> calls;
  final captureKey = GlobalKey();

  setUp(() => calls = []);

  Future<PatientAppState> pump(WidgetTester tester, {required String route}) async {
    tester.view.physicalSize = const Size(1200, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final state = PatientAppState()..route = route;
    await tester.pumpWidget(
      MaterialApp(
        home: DesktopMenuScope(
          state: state,
          captureKey: captureKey,
          actions: (
            checkIn: () => calls.add('checkIn'),
            quickLog: () => calls.add('quickLog'),
            emergency: () => calls.add('emergency'),
            logs: () => calls.add('logs'),
            devConfig: () => calls.add('devConfig'),
          ),
          child: RepaintBoundary(key: captureKey, child: const Scaffold(body: Text('app'))),
        ),
      ),
    );
    await tester.pumpAndSettle();
    return state;
  }

  _SaveDialog fakeSaveDialog() {
    final before = FilePickerPlatform.instance;
    final dialog = _SaveDialog();
    FilePickerPlatform.instance = dialog;
    addTearDown(() => FilePickerPlatform.instance = before);
    return dialog;
  }

  // Rasterising needs the real event loop, for as long as the machine takes.
  Future<void> save(WidgetTester tester, _SaveDialog dialog, Future<void> Function() press) =>
      tester.runAsync(() async {
        final saved = dialog.next;
        await press();
        await saved.timeout(const Duration(seconds: 30));
      });

  testWidgets('phones render the app untouched', (tester) async {
    await pump(tester, route: AppRoutes.app);
    expect(find.byType(MenuBar), findsNothing);
    expect(find.byType(PlatformMenuBar), findsNothing);
  });

  testWidgets(
    'macOS: the native menus carry the patient actions and every section',
    (tester) async {
      final dialog = fakeSaveDialog();
      final state = await pump(tester, route: AppRoutes.app);
      final menus = tester.widget<PlatformMenuBar>(find.byType(PlatformMenuBar)).menus;
      final items = _leaves(menus).where((i) => i.onSelected != null).toList();
      PlatformMenuItem item(String label) => items.firstWhere((i) => i.label == label);
      final nav = state.strings.nav;

      for (final label in [nav.menu_checkin, nav.menu_quicklog, nav.menu_emergency, nav.menu_logs]) {
        item(label).onSelected!();
      }
      item(nav.menu_devconfig).onSelected!();
      expect(calls, ['checkIn', 'quickLog', 'emergency', 'logs', 'devConfig']);

      for (final (label, tab) in [
        (nav.tab_map, AppTab.map),
        (nav.tab_meds, AppTab.meds),
        (nav.menu_prescriptions, AppTab.prescriptions),
        (nav.menu_records, AppTab.records),
        (nav.menu_trends, AppTab.trends),
        (nav.tab_profile, AppTab.profile),
        (nav.tab_home, AppTab.home),
      ]) {
        item(label).onSelected!();
        expect(state.tab, tab);
      }

      await save(tester, dialog, () async => item(nav.menu_screenshot).onSelected!());
      expect(dialog.saved.single.bytes.take(4), [0x89, 0x50, 0x4E, 0x47]);
      expect(dialog.saved.single.name, matches(r'^balsm-[0-9T-]+\.png$'));
    },
    variant: TargetPlatformVariant.only(TargetPlatform.macOS),
  );

  testWidgets(
    'macOS signed out: diagnostics only',
    (tester) async {
      final state = await pump(tester, route: AppRoutes.welcome);
      final menus = tester.widget<PlatformMenuBar>(find.byType(PlatformMenuBar)).menus;
      final labels = _leaves(menus).map((i) => i.label);
      expect(labels, isNot(contains(state.strings.nav.menu_checkin)));
      expect(labels, contains(state.strings.nav.menu_logs));
      expect(menus.map((m) => m.label), isNot(contains(state.strings.nav.menu_go)));
    },
    variant: TargetPlatformVariant.only(TargetPlatform.macOS),
  );

  testWidgets(
    'Windows: the in-window menu and its accelerators',
    (tester) async {
      final handle = tester.ensureSemantics();
      final dialog = fakeSaveDialog();
      final state = await pump(tester, route: AppRoutes.app);
      final nav = state.strings.nav;
      await expectGuidelines(tester);

      for (final label in [
        nav.menu_checkin,
        nav.menu_quicklog,
        nav.menu_emergency,
        nav.menu_logs,
        nav.menu_devconfig,
      ]) {
        await tester.tap(find.text(nav.menu_actions));
        await tester.pumpAndSettle();
        await tester.tap(find.text(label));
        await tester.pumpAndSettle();
      }
      expect(calls, ['checkIn', 'quickLog', 'emergency', 'logs', 'devConfig']);

      await tester.tap(find.text(nav.menu_go));
      await tester.pumpAndSettle();
      await tester.tap(find.text(nav.menu_records));
      await tester.pumpAndSettle();
      expect(state.tab, AppTab.records);

      await tester.tap(find.text(nav.menu_actions));
      await tester.pumpAndSettle();
      await save(tester, dialog, () async {
        await tester.tap(find.text(nav.menu_screenshot));
        await tester.pump();
      });
      expect(dialog.saved, hasLength(1));

      calls.clear();
      await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
      await tester.sendKeyEvent(LogicalKeyboardKey.keyN);
      await tester.sendKeyEvent(LogicalKeyboardKey.digit3);
      await tester.sendKeyDownEvent(LogicalKeyboardKey.shiftLeft);
      await save(tester, dialog, () async => tester.sendKeyEvent(LogicalKeyboardKey.keyS));
      await tester.sendKeyUpEvent(LogicalKeyboardKey.shiftLeft);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
      expect(calls, ['checkIn']);
      expect(state.tab, AppTab.meds);
      expect(dialog.saved, hasLength(2));
      handle.dispose();
    },
    variant: TargetPlatformVariant.only(TargetPlatform.windows),
  );

  testWidgets(
    'Linux signed out: no patient actions or sections',
    (tester) async {
      final handle = tester.ensureSemantics();
      final state = await pump(tester, route: AppRoutes.welcome);
      expect(find.text(state.strings.nav.menu_go), findsNothing);
      await tester.tap(find.text(state.strings.nav.menu_actions));
      await tester.pumpAndSettle();
      expect(find.text(state.strings.nav.menu_checkin), findsNothing);
      await expectGuidelines(tester);
      handle.dispose();
    },
    variant: TargetPlatformVariant.only(TargetPlatform.linux),
  );
}
