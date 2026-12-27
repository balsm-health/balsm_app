import 'package:app/balsm_app/dev/log_buffer.dart';
import 'package:app/balsm_app/dev/shake_to_dev_config.dart';
import 'package:app/balsm_app/flags.dart';
import 'package:core/core.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'support/cov_shell_harness.dart';

class _Controller extends Fake implements BalsmApiController {
  @override
  BalsmApiClient get client => BalsmApiClient.create(baseUrl: 'https://api.example.test');

  @override
  String get selectedBaseUrl => 'https://api.example.test';
}

const _device = MethodChannel('dev.fluttercommunity.plus/device_info');
const _accelerometer = EventChannel('dev.fluttercommunity.plus/sensors/user_accel');

void main() {
  setUp(() {
    FlavorConfig.init(brand: AppBrand.balsm, flavor: Flavor.dev);
    SharedPreferences.setMockInitialValues(const {});
  });

  group('log screen', () {
    final buffer = LogBuffer.instance;
    setUp(buffer.clear);

    Future<void> pump(WidgetTester tester) async {
      await tester.pumpWidget(
        ProviderScope(
          child: MaterialApp(
            home: Builder(
              builder: (c) => Center(child: TextButton(onPressed: () => LogsScreen.open(c), child: const Text('open'))),
            ),
          ),
        ),
      );
      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();
    }

    test('the buffer outlives the provider scope that read it', () {
      ProviderContainer(retry: noProviderRetry)
        ..read(logBufferProvider)
        ..dispose();

      expect(() => buffer.add('after the scope'), returnsNormally);
    });

    testWidgets('empty, it says so and meets the guidelines', (tester) async {
      final handle = tester.ensureSemantics();
      await pump(tester);
      expect(find.text('Nothing logged yet.'), findsOneWidget);
      await expectGuidelines(tester);
      handle.dispose();
    });

    testWidgets('lines show newest last, errors in red; copy and clear work', (tester) async {
      final handle = tester.ensureSemantics();
      String? copied;
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
        if (call.method == 'Clipboard.setData') copied = (call.arguments as Map)['text'] as String;
        return null;
      });
      buffer
        ..add('started')
        ..add('ERROR boom');
      await pump(tester);
      final error = tester.widget<Text>(find.textContaining('ERROR boom'));
      expect(error.data, endsWith('ERROR boom'));
      expect(error.style?.color, AppColors.danger);
      await expectGuidelines(tester);

      await tester.tap(find.byTooltip('Copy all'));
      await tester.pump();
      expect(copied, allOf(contains('started'), contains('ERROR boom')));
      expect(find.text('Logs copied'), findsOneWidget);

      await tester.tap(find.byTooltip('Clear'));
      await tester.pumpAndSettle();
      expect(buffer.lines, isEmpty);
      handle.dispose();
    });

    testWidgets('once installed it keeps debugPrint and framework errors, capped', (tester) async {
      final print = debugPrint;
      final onError = FlutterError.onError;
      final printed = <String?>[];
      final reported = <Object>[];
      debugPrint = (message, {wrapWidth}) => printed.add(message);
      FlutterError.onError = (d) => reported.add(d.exception);
      buffer
        ..install()
        ..install();
      debugPrint('hello');
      debugPrint(null);
      FlutterError.onError!(const FlutterErrorDetails(exception: 'bad'));
      debugPrint = print;
      FlutterError.onError = onError;

      expect(buffer.lines.map((l) => l.$2), ['hello', 'ERROR bad']);
      expect(printed, ['hello', null]);
      expect(reported, ['bad']);
      for (var i = 0; i < 600; i++) {
        buffer.add('$i');
      }
      expect(buffer.lines, hasLength(500));
      expect(buffer.lines.last.$2, '599');
    });
  });

  group('canShakeProvider', () {
    Future<bool> read(WidgetTester tester) async {
      final c = ProviderContainer();
      addTearDown(c.dispose);
      return c.read(canShakeProvider.future);
    }

    void device(WidgetTester tester, Object? Function() answer) {
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(_device, (_) async => answer());
      addTearDown(() => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(_device, null));
    }

    testWidgets(
      'a failed lookup reads as not shakeable',
      (tester) async {
        device(tester, () => throw PlatformException(code: 'no'));
        expect(await read(tester), isFalse);
      },
      variant: TargetPlatformVariant.mobile(),
    );

    testWidgets(
      'desktops cannot be shaken',
      (tester) async {
        expect(await read(tester), isFalse);
      },
      variant: TargetPlatformVariant.only(TargetPlatform.macOS),
    );
  });

  testWidgets('a shake opens Dev Config once, with a screenshot', (tester) async {
    MockStreamHandlerEventSink? sink;
    mockShellPlugins(tester);
    const keychain = MethodChannel('plugins.it_nomads.com/flutter_secure_storage');
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(keychain, (_) async => null);
    addTearDown(() => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(keychain, null));
    tester.binding.defaultBinaryMessenger.setMockStreamHandler(
      _accelerometer,
      MockStreamHandler.inline(
        onListen: (_, events) {
          sink = events;
        },
      ),
    );
    final navigator = GlobalKey<NavigatorState>();
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          balsmApiControllerProvider.overrideWithValue(_Controller()),
          featureFlagsProvider.overrideWithValue(FeatureFlags(flags: AppFlags.all)),
        ],
        child: MaterialApp(
          navigatorKey: navigator,
          builder: (_, child) => RepaintBoundary(
            key: appCaptureKey,
            child: ShakeToDevConfig(navigatorKey: navigator, child: child!),
          ),
          home: const Scaffold(body: Text('app')),
        ),
      ),
    );
    await tester.pump();

    Future<void> jolt() async {
      sink!.success(<double>[30, 0, 0, DateTime.now().microsecondsSinceEpoch.toDouble()]);
      // The detector reads the wall clock: jolts must be 100 ms apart.
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 130)));
      await tester.pump();
    }

    for (var i = 0; i < 3; i++) {
      await jolt();
    }
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 300)));
    await tester.pumpAndSettle();
    expect(find.byType(ServerSelectorScreen), findsOneWidget);
    expect(tester.widget<ServerSelectorScreen>(find.byType(ServerSelectorScreen)).screenshot, isNotNull);

    navigator.currentState!.pop();
    await tester.pumpAndSettle();
    expect(find.byType(ServerSelectorScreen), findsNothing);
  });

  testWidgets('the desktop menu opens the same screen', (tester) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          balsmApiControllerProvider.overrideWithValue(_Controller()),
          featureFlagsProvider.overrideWithValue(FeatureFlags(flags: AppFlags.all)),
        ],
        child: MaterialApp(
          home: Builder(
            builder: (c) => Center(child: TextButton(onPressed: () => openDevConfig(c), child: const Text('open'))),
          ),
        ),
      ),
    );
    // Nothing to capture without the boundary.
    expect(await captureApp(), isNull);
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    expect(find.byType(ServerSelectorScreen), findsOneWidget);
  });
}
