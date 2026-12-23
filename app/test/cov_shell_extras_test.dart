import 'package:app/balsm_app/desktop_menu.dart';
import 'package:app/balsm_app/shell.dart';
import 'package:app/brands/balsm/install_source.dart';
import 'package:core/core.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pregnancy/pregnancy.dart';

import 'support/cov_shell_harness.dart';

class _Controller extends Fake implements BalsmApiController {
  @override
  BalsmApiClient get client => BalsmApiClient.create(baseUrl: 'https://api.example.test');

  @override
  String get selectedBaseUrl => 'https://api.example.test';
}

void main() {
  // First in the file: the debug hooks bind once, to the first shell mounted.
  testWidgets('the baby hook opens the first baby of the active pregnancy', (tester) async {
    const preg = PregnancyId.value('preg-x');
    await pumpShell(
      tester,
      overrides: [
        activePregnancyOfProvider.overrideWith(
          (ref, mother) => Pregnancy(
            id: preg,
            motherId: const HealthProfileId.value('hp-x'),
            dueDate: DateTime(2027),
            createdAt: DateTime(2026),
          ),
        ),
        pregnancyBabiesProvider.overrideWith(
          (ref, id) => Stream.value(const [
            PregnancyBaby(
              id: HealthProfileId.value('baby-x'),
              pregnancyId: preg,
              sequence: 1,
              status: BabyStatus.active,
            ),
          ]),
        ),
      ],
    );
    final navigator = tester.state<NavigatorState>(find.byType(Navigator).first);
    final answer = debugExtensionHandlers['ext.balsm.open']!('ext.balsm.open', {'screen': 'baby'});
    await frames(tester);
    await answer;
    expect(navigator.canPop(), isTrue);
    navigator.popUntil((r) => r.isFirst);
    await frames(tester);
    await unmountShell(tester);
  });

  testWidgets(
    'desktop menu actions open over the current screen',
    (tester) async {
      await pumpShell(
        tester,
        size: const Size(1400, 900),
        overrides: [balsmApiControllerProvider.overrideWithValue(_Controller())],
      );
      final actions = tester.widget<DesktopMenuScope>(find.byType(DesktopMenuScope)).actions;
      final navigator = tester.state<NavigatorState>(find.byType(Navigator).first);
      for (final open in [
        actions.checkIn,
        actions.quickLog,
        actions.emergency,
        actions.logs,
        actions.devConfig,
      ]) {
        open();
        // Dev Config screenshots the app first, which needs real time; a slow machine needs more of it.
        for (var i = 0; i < 50; i++) {
          await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 100)));
          await frames(tester);
          if (navigator.canPop()) break;
        }
        expect(navigator.canPop(), isTrue);
        navigator.popUntil((r) => r.isFirst);
        await frames(tester);
      }
      await unmountShell(tester);
    },
    variant: const TargetPlatformVariant({TargetPlatform.macOS}),
  );

  group('analytics capture', () {
    const source = MethodChannel('health.balsm.app/install_source');
    const device = MethodChannel('dev.fluttercommunity.plus/device_info');

    void mock(WidgetTester tester, MethodChannel channel, Object? Function() answer) {
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(channel, (_) async => answer());
      addTearDown(() => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(channel, null));
    }

    testWidgets('only a production build may send events', (tester) async {
      expect(await postHogCaptureAllowedHere(Flavor.dev), isFalse);
    });

    testWidgets(
      'a store install on a real phone sends; a check that fails does not',
      (tester) async {
        var store = true;
        mock(tester, device, () => _iosDevice);
        mock(tester, source, () => store ? false : throw PlatformException(code: 'x'));
        expect(await postHogCaptureAllowedHere(Flavor.prod), isTrue);
        store = false;
        expect(await postHogCaptureAllowedHere(Flavor.prod), isFalse);
      },
      variant: const TargetPlatformVariant({TargetPlatform.iOS}),
    );

    testWidgets(
      'a desktop is never a phone',
      (tester) async {
        mock(tester, source, () => false);
        expect(await postHogCaptureAllowedHere(Flavor.prod), isFalse);
      },
      variant: const TargetPlatformVariant({TargetPlatform.macOS}),
    );

    testWidgets(
      'an Android build that cannot read the device sends nothing',
      (tester) async {
        mock(tester, device, () => throw PlatformException(code: 'x'));
        expect(await postHogCaptureAllowedHere(Flavor.prod), isFalse);
      },
      variant: const TargetPlatformVariant({TargetPlatform.android}),
    );
  });
}

const _iosDevice = <String, Object?>{
  'name': 'test',
  'systemName': 'iOS',
  'systemVersion': '18',
  'model': 'iPhone',
  'modelName': 'iPhone',
  'localizedModel': 'iPhone',
  'identifierForVendor': 'x',
  'freeDiskSize': 1,
  'totalDiskSize': 1,
  'isPhysicalDevice': true,
  'physicalRamSize': 1,
  'availableRamSize': 1,
  'isiOSAppOnMac': false,
  'isiOSAppOnVision': false,
  'utsname': {'sysname': 'x', 'nodename': 'x', 'release': 'x', 'version': 'x', 'machine': 'x'},
};
