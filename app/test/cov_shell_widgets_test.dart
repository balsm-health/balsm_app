import 'package:app/balsm_app/app_state.dart';
import 'package:app/balsm_app/kit.dart';
import 'package:app/balsm_app/maintenance/maintenance_controller.dart';
import 'package:app/balsm_app/previews/kit_previews.dart' as kit;
import 'package:app/balsm_app/previews/preview_harness.dart';
import 'package:app/balsm_app/responsive.dart';
import 'package:app/update/update_gate.dart';
import 'package:core/core.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:plugin_platform_interface/plugin_platform_interface.dart';
import 'package:url_launcher_platform_interface/link.dart';
import 'package:url_launcher_platform_interface/url_launcher_platform_interface.dart';

import 'support/cov_shell_harness.dart';

class _Launcher extends UrlLauncherPlatform with MockPlatformInterfaceMixin {
  final launched = <String>[];

  @override
  LinkDelegate? get linkDelegate => null;

  @override
  Future<bool> launchUrl(String url, LaunchOptions options) async {
    launched.add(url);
    return true;
  }
}

_Launcher _launcher() {
  final previous = UrlLauncherPlatform.instance;
  addTearDown(() => UrlLauncherPlatform.instance = previous);
  return UrlLauncherPlatform.instance = _Launcher();
}

void main() {
  group('previews answer touches', () {
    for (final preview in <(String, Widget Function(), Type)>[
      ('round button', kit.roundBtn, RoundBtn),
      ('pressable', kit.pressable, Pressable),
      ('press highlight', kit.pressHighlight, PressHighlight),
      ('chips', kit.bChip, BChip),
    ]) {
      testWidgets(preview.$1, (tester) async {
        await tester.pumpWidget(balsmPreviewPadded(preview.$2()));
        await tester.pump(const Duration(seconds: 1));
        final target = find.byType(preview.$3).first;
        await tester.tap(target);
        // A press that drifts away is cancelled, not tapped.
        final gesture = await tester.startGesture(tester.getCenter(target));
        await tester.pump(const Duration(milliseconds: 200));
        await gesture.moveBy(const Offset(300, 300));
        await gesture.up();
        await tester.pump(const Duration(seconds: 1));
        expect(tester.takeException(), isNull);
      });
    }

    for (final preview in <(String, Widget Function(), Type)>[
      ('row head', kit.rowHead, RowHead),
      ('rise in', kit.riseIn, RiseIn),
      ('shimmer', kit.shimmer, Shimmer),
      ('spinner', kit.spinner, Spinner),
      ('loading overlay', kit.loadingOverlay, LoadingOverlay),
      ('line icons', kit.lIcon, LIcon),
    ]) {
      testWidgets('${preview.$1} animates and leaves cleanly', (tester) async {
        await tester.pumpWidget(balsmPreviewPadded(preview.$2()));
        await tester.pump(const Duration(milliseconds: 100));
        await tester.pump(const Duration(seconds: 1));
        expect(find.byType(preview.$3), findsWidgets);
        await tester.pumpWidget(const SizedBox());
        expect(tester.takeException(), isNull);
      });
    }

    testWidgets('pieces built at run time', (tester) async {
      const icon = Icons.add;
      const label = 'Heading';
      await tester.pumpWidget(
        balsmPreviewPadded(
          Column(
            children: [
              const LIcon(icon),
              const RowHead(label),
              PressHighlight(onTap: () {}, semanticLabel: label, child: const SizedBox(width: 48, height: 48)),
              BChip(label, active: true, onTap: () {}, accent: Accent.violet.main),
            ],
          ),
        ),
      );
      expect(find.bySemanticsLabel(label), findsWidgets);
    });
  });

  group('adaptive split', () {
    for (final mode in SplitMode.values) {
      testWidgets('${mode.name} stacks when narrow and pairs when wide', (tester) async {
        tester.view.physicalSize = const Size(1200, 800);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.reset);
        await tester.pumpWidget(
          MaterialApp(
            home: AdaptiveSplit(mode: mode, primary: const Text('primary'), aside: const Text('aside')),
          ),
        );
        final primary = tester.getTopLeft(find.text('primary'));
        final aside = tester.getTopLeft(find.text('aside'));
        expect(primary.dy, aside.dy);
        expect(primary.dx > aside.dx, mode == SplitMode.start);
        tester.view.physicalSize = const Size(400, 800);
        await tester.pump();
        expect(tester.getTopLeft(find.text('aside')).dy, greaterThan(tester.getTopLeft(find.text('primary')).dy));
      });
    }
  });

  testWidgets('a dated release note and the full-notes link', (tester) async {
    final launcher = _launcher();
    final state = PatientAppState();
    await tester.pumpWidget(
      ProviderScope(
        retry: noProviderRetry,
        child: AppScope(
          state: state,
          child: MaterialApp(
            builder: (context, child) => UpdateGate(
              brand: AppBrand.balsm,
              lang: 'en',
              look: UpdateLook(
                rtl: false,
                accent: state.accent,
                copy: const UpdateCopy(
                  eyebrowNew: 'New',
                  eyebrowRequired: 'Required',
                  availableTitle: 'Update',
                  availableBody: 'Body',
                  requiredTitle: 'Update now',
                  requiredBody: 'Body',
                  current: 'Current',
                  newVersion: 'New version',
                  whatsNew: 'What is new',
                  updateNow: 'Get it',
                  skip: 'Skip',
                  fullNotes: 'All notes',
                  close: 'Close',
                ),
                mark: const SizedBox(width: 52, height: 52),
              ),
              cached: (_) async => AppUpdateInfo.none,
              check: (_) async => AppUpdateInfo(
                status: UpdateStatus.available,
                installed: '1.0.0',
                latest: '2.0.0',
                notesUrl: 'https://example.test/notes',
                url: 'https://example.test/get',
                notes: [
                  ReleaseNote(
                    version: '2.0.0',
                    date: DateTime(2026, 3, 4),
                    items: const [ReleaseNoteItem(title: 'Fixes')],
                  ),
                ],
              ),
              child: child!,
            ),
            home: const Scaffold(),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.textContaining('2026'), findsOneWidget);
    await tester.ensureVisible(find.text('All notes'));
    await tester.tap(find.text('All notes'));
    await tester.tap(find.text('Get it'));
    await tester.pump();
    expect(launcher.launched, ['https://example.test/notes', 'https://example.test/get']);
  });

  testWidgets('during maintenance the card and the emergency number stay reachable', (tester) async {
    final launcher = _launcher();
    final app = await pumpShell(tester, status: const MaintenanceStatus(mode: MaintenanceMode.block));
    final m = app.state.strings.maintenance;
    final number = app.state.country.emergencyNumber;
    final call = find.text(m.call_emergency(number, app.state.gender));
    await tester.ensureVisible(call);
    await tester.tap(call);
    await frames(tester);
    expect(launcher.launched, ['tel:$number']);
    await tester.ensureVisible(find.text(m.open_card));
    await tester.tap(find.text(m.open_card));
    await frames(tester);
    expect(find.text(m.open_card).hitTestable(), findsNothing);
    await unmountShell(tester);
  });
}
