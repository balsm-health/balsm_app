// Sentry's test mode (no native SDK, errors rethrown) has no public switch.
// ignore_for_file: invalid_use_of_internal_member

import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:core/core.dart';
import 'package:core/src/dev/dev_console_state.dart';
import 'package:dio/dio.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:sentry_flutter/sentry_flutter.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../media/image_providers.dart';

const _local = 'http://localhost:5050';
const _staging = 'https://staging.example.test';
const _prod = 'https://prod.example.test';
const _dev = 'https://dev.example.test';
const _servers = [
  ServerPreset(label: 'Local', apiBaseUrl: _local),
  ServerPreset(label: 'Dev', apiBaseUrl: _dev),
  ServerPreset(label: 'Staging', apiBaseUrl: _staging),
  ServerPreset(label: 'Production', apiBaseUrl: _prod),
];

class _Probe extends ServerHealthProbe {
  Completer<ServerHealthResult> answer = Completer();
  @override
  Future<ServerHealthResult> check(String baseUrl) => answer.future;
}

/// A controller that can be told to refuse a preset.
class _Controller extends BalsmApiController {
  _Controller(BalsmApiClient client)
      : super(
          client: client,
          store: const ActiveServerStore(FlutterSecureStorage()),
          bus: EventBus(),
          devHost: DevHostLocator(probe: (_, __, ___) async => false, subnets: () async => const []),
        );
  bool refuse = false;
  Completer<void>? hold;

  @override
  Future<void> reconfigure(ServerPreset preset) async {
    await hold?.future;
    if (refuse) throw const FormatException('refused');
    await super.reconfigure(preset);
  }
}

class _Source extends FeatureFlagSource {
  @override
  String get name => 'fake';
  @override
  Future<void> refresh() async {}
  @override
  Future<bool?> read(String key) async => key == 'from_source' ? true : null;
}

const _flags = [
  FeatureFlag('from_source', fallback: false, label: 'Sourced flag'),
  FeatureFlag('plain', fallback: false, label: 'Plain flag'),
];

class _Transport implements Transport {
  int sent = 0;
  @override
  Future<SentryId?> send(SentryEnvelope envelope) async {
    sent++;
    return envelope.header.eventId;
  }
}

void main() {
  late _Controller controller;
  late _Probe probe;
  late List<String> copied;

  void flavor(Flavor f, {List<ServerPreset> servers = _servers}) =>
      FlavorConfig.init(brand: AppBrand.balsm, flavor: f, servers: servers);

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    FlutterSecureStorage.setMockInitialValues({});
    flavor(Flavor.dev);
    for (final env in DevConfigStore.instance.savedEnvs) {
      await DevConfigStore.instance.deleteSavedEnv(env.id);
    }
    DevLogBuffer.instance.clear();
    FeatureFlags.current = null;
    controller = _Controller(BalsmApiClient(dio: Dio(BaseOptions(baseUrl: _dev))));
    probe = _Probe();
  });

  Future<void> pump(WidgetTester tester, {Uint8List? screenshot}) async {
    tester.view
      ..physicalSize = const Size(420, 3200)
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    copied = [];
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
      if (call.method == 'Clipboard.setData') copied.add((call.arguments as Map)['text'] as String);
      return null;
    });
    await tester.pumpWidget(
      ProviderScope(
        overrides: [serverHealthProvider.overrideWith(() => ServerHealthNotifier(probe))],
        child: MaterialApp(home: ServerSelectorScreen(controller: controller, screenshot: screenshot)),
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

  Future<void> tap(WidgetTester tester, Finder finder) async {
    await tester.tap(finder);
    await tester.pumpAndSettle();
  }

  Finder field(String label) => find.descendant(
        of: find.byWidgetPredicate((w) => w is Semantics && w.properties.label == label),
        matching: find.byType(TextField),
      );

  SemanticsFinder button(String label) => find.semantics.byPredicate(
        (n) => n.label.contains(label) && n.flagsCollection.isButton,
        describeMatch: (_) => 'button "$label"',
      );

  group('environment tab', () {
    testWidgets('lists the servers, marks the selected one and meets the guidelines', (tester) async {
      final semantics = tester.ensureSemantics();
      await pump(tester);
      expect(find.text('LIVE'), findsOneWidget);
      expect(find.text('SAVED'), findsNothing);
      expect(find.text('APP FEATURE FLAGS'), findsNothing);
      expect(button(_dev).evaluate().single.flagsCollection.isSelected.toBoolOrNull(), isTrue);
      expect(button(_prod).evaluate().single.flagsCollection.isSelected.toBoolOrNull(), isFalse);
      expect(button('Environment').evaluate().single.flagsCollection.isSelected.toBoolOrNull(), isTrue);
      expect(find.byTooltip('Close'), findsOneWidget);
      await expectAccessible(tester);
      semantics.dispose();
    });

    for (final url in [_local, _staging, _dev]) {
      testWidgets('selected $url stays readable', (tester) async {
        final semantics = tester.ensureSemantics();
        controller.client.baseUrl = url;
        await pump(tester);
        await expectAccessible(tester);
        semantics.dispose();
      });
    }

    testWidgets('tapping a server switches to it; the selected one does nothing', (tester) async {
      await pump(tester);
      await tap(tester, find.text(_dev).first);
      await tap(tester, find.text(_staging).first);
      expect(controller.selectedBaseUrl, _staging);
      expect(find.text('Staging'), findsWidgets);
    });

    testWidgets('production asks first, and can be cancelled', (tester) async {
      final semantics = tester.ensureSemantics();
      await pump(tester);
      await tap(tester, find.text(_prod));
      expect(find.text('Switch to production?'), findsOneWidget);
      await expectAccessible(tester);
      await tap(tester, find.text('Cancel'));
      expect(controller.selectedBaseUrl, _dev);

      await tap(tester, find.text(_prod));
      await tap(tester, find.text('Switch anyway'));
      expect(controller.selectedBaseUrl, _prod);
      expect(find.text('Switch to production?'), findsNothing);
      await expectAccessible(tester);
      semantics.dispose();
    });

    testWidgets('a slow switch shows progress, and closing the console meanwhile is harmless', (tester) async {
      await pump(tester);
      controller.hold = Completer();
      await tester.tap(find.text(_staging));
      await tester.pump();
      expect(find.byType(LinearProgressIndicator), findsOneWidget);
      await tester.pumpWidget(const SizedBox());
      controller.hold!.complete();
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    });

    testWidgets('a refused server is explained', (tester) async {
      await pump(tester);
      controller.refuse = true;
      await tap(tester, find.text(_staging));
      expect(find.text('Cannot use "$_staging" — refused'), findsOneWidget);
    });

    testWidgets('a custom server is validated, saved, selected, edited and deleted', (tester) async {
      final semantics = tester.ensureSemantics();
      await pump(tester);
      await tap(tester, find.text('Add custom environment'));
      await expectAccessible(tester);
      await tap(tester, find.text('Cancel'));
      await tap(tester, find.text('Add custom environment'));
      await tap(tester, find.text('Save')); // empty: nothing happens
      await tester.enterText(field('name'), 'Desk');
      await tester.enterText(field('url'), 'http://[');
      await tap(tester, find.text('Save'));
      expect(find.textContaining('Enter a valid server URL'), findsOneWidget);
      expect(DevConfigStore.instance.savedEnvs, isEmpty);

      await tester.enterText(field('url'), 'desk.example.test:5050');
      await tap(tester, find.text('Save'));
      expect(controller.selectedBaseUrl, 'http://desk.example.test:5050');
      expect(find.text('SAVED'), findsOneWidget);
      expect(field('url'), findsNothing);
      await expectAccessible(tester);

      await tap(tester, find.text('edit'));
      await expectAccessible(tester);
      await tap(tester, find.text('edit')); // toggles closed
      expect(field('url'), findsNothing);
      await tap(tester, find.text('edit'));
      await tap(tester, find.text('Cancel'));
      expect(field('url'), findsNothing);

      await tap(tester, find.text('edit'));
      await tester.enterText(field('name'), '');
      await tap(tester, find.text('Save'));
      expect(field('url'), findsOneWidget);
      await tester.enterText(field('name'), 'Bench');
      await tester.enterText(field('url'), 'http://[');
      await tap(tester, find.text('Save'));
      expect(DevConfigStore.instance.savedEnvs.single.name, 'Desk');
      await tester.enterText(field('url'), 'bench.example.test');
      await tap(tester, find.text('Save'));
      expect(DevConfigStore.instance.savedEnvs.single.url, 'http://bench.example.test');

      // Tapping the saved row selects it again.
      await tap(tester, find.text('Bench'));
      expect(controller.selectedBaseUrl, 'http://bench.example.test');

      await tap(tester, find.byTooltip('Delete Bench'));
      expect(DevConfigStore.instance.savedEnvs, isEmpty);
      expect(find.text('SAVED'), findsNothing);
      semantics.dispose();
    });

    testWidgets('dev flags toggle and speak their state', (tester) async {
      final semantics = tester.ensureSemantics();
      await pump(tester);
      final flag = button('Force offline mode');
      expect(flag.evaluate().single.flagsCollection.isToggled.toBoolOrNull(), isFalse);
      await tap(tester, find.text('Force offline mode'));
      expect(DevConfigStore.instance.flag('offline'), isTrue);
      expect(flag.evaluate().single.flagsCollection.isToggled.toBoolOrNull(), isTrue);
      await expectAccessible(tester);
      await tap(tester, find.text('Force offline mode'));
      expect(DevConfigStore.instance.flag('offline'), isFalse);
      semantics.dispose();
    });

    testWidgets('app flags cycle forced on, forced off, then back to their source', (tester) async {
      final semantics = tester.ensureSemantics();
      final flags = FeatureFlags(flags: _flags, sources: [_Source()], allowOverrides: true);
      await flags.refresh();
      FeatureFlags.current = flags;
      await pump(tester);
      expect(find.text('from_source · from fake'), findsOneWidget);
      expect(find.text('plain · default'), findsOneWidget);
      await expectAccessible(tester);
      for (final (text, on) in [('forced here', true), ('forced here', false), ('default', false)]) {
        await tap(tester, find.text('Plain flag'));
        expect(find.text('plain · $text'), findsOneWidget);
        expect(flags.isOn(_flags[1]), on);
      }
      await expectAccessible(tester);
      semantics.dispose();
    });

    testWidgets('the connection check shows progress, the answer and its details', (tester) async {
      final semantics = tester.ensureSemantics();
      await pump(tester);
      expect(find.text('Not checked yet'), findsOneWidget);
      probe.answer = Completer(); // in the test's own zone, so pump drives it
      await tester.tap(find.text('Check connection'));
      await tester.pump();
      expect(find.text('Checking…'), findsOneWidget);
      expect(find.byType(CircularProgressIndicator), findsOneWidget);
      await tester.tap(find.text('Checking…')); // ignored while running
      probe.answer.complete(
        const ServerHealthy(statusCode: 200, elapsed: Duration.zero, details: {'version': '1', 'reason': null}),
      );
      await tester.pumpAndSettle();
      expect(find.textContaining('200 OK · v1'), findsOneWidget);
      expect(find.text('—'), findsOneWidget);
      await expectAccessible(tester);

      probe.answer = Completer()..complete(const ServerUnreachable('Connection refused'));
      await tap(tester, find.text('Check connection'));
      expect(find.text('Connection refused'), findsOneWidget);
      expect(find.text('version'), findsNothing);
      await expectAccessible(tester);
      semantics.dispose();
    });

    testWidgets('production is read-only and meets the guidelines', (tester) async {
      final semantics = tester.ensureSemantics();
      flavor(Flavor.prod);
      controller.client.baseUrl = _prod;
      await pump(tester);
      expect(find.text('Read-only in production. Server switching is disabled.'), findsOneWidget);
      expect(find.text(_staging), findsNothing);
      expect(find.text('Add custom environment'), findsNothing);
      await expectAccessible(tester);
      semantics.dispose();
    });

    testWidgets('an unlisted production server reads as custom', (tester) async {
      flavor(Flavor.prod);
      controller.client.baseUrl = 'https://other.example.test';
      await pump(tester);
      expect(find.text('Custom'), findsWidgets);
    });
  });

  group('logs tab', () {
    Future<void> open(WidgetTester tester) async {
      await pump(tester);
      await tap(tester, find.textContaining('Logs'));
    }

    testWidgets('empty and with entries, meets the guidelines and never shows log text', (tester) async {
      final semantics = tester.ensureSemantics();
      await open(tester);
      expect(find.text('Last entry: —'), findsOneWidget);
      await expectAccessible(tester);
      DevLogBuffer.instance
        ..add('error', 'secret-line')
        ..add('warn', 'w');
      await tester.pumpAndSettle();
      expect(find.text('Logs · 1 err'), findsOneWidget);
      expect(find.textContaining('secret-line'), findsNothing);
      expect(find.textContaining(RegExp(r'Last entry: \d\d:\d\d:\d\d')), findsOneWidget);
      expect(find.semantics.byLabel(RegExp('Errors\n1')), findsOneWidget);
      await expectAccessible(tester);
      await tap(tester, find.text('Clear all logs'));
      expect(DevLogBuffer.instance.total, 0);
      expect(find.text('Logs cleared'), findsOneWidget);
      semantics.dispose();
    });

    testWidgets('the key is copied, and replaced only when confirmed', (tester) async {
      final semantics = tester.ensureSemantics();
      await open(tester);
      final key = DevConfigStore.instance.encKey;
      await tap(tester, find.text('copy'));
      expect(copied, [key]);
      expect(find.text('Key copied'), findsOneWidget);

      await tap(tester, find.text('new'));
      expect(find.text('New encryption key?'), findsOneWidget);
      await expectAccessible(tester);
      await tap(tester, find.text('Cancel'));
      expect(DevConfigStore.instance.encKey, key);
      await tap(tester, find.text('new'));
      await tap(tester, find.text('Regenerate'));
      expect(DevConfigStore.instance.encKey, isNot(key));
      expect(find.text(DevConfigStore.instance.encKey), findsOneWidget);
      semantics.dispose();
    });

    testWidgets('saves an encrypted bundle to a file and the clipboard', (tester) async {
      await open(tester);
      final dir = Directory.systemTemp.createTempSync('devconfig');
      addTearDown(() => dir.deleteSync(recursive: true));
      await IOOverrides.runZoned(
        () async {
          await tester.runAsync(() async {
            await tester.tap(find.text('Save encrypted file'));
            await Future<void>.delayed(const Duration(milliseconds: 500));
          });
          await tester.pumpAndSettle();
        },
        getSystemTempDirectory: () => dir,
      );
      final file = dir.listSync().single as File;
      expect((jsonDecode(file.readAsStringSync()) as Map)['alg'], 'AES-256-GCM');
      expect(copied, [file.readAsStringSync()]);
      expect(find.textContaining('Encrypted bundle copied'), findsOneWidget);
    });

    testWidgets('a bundle that cannot be written says so', (tester) async {
      await open(tester);
      await IOOverrides.runZoned(
        () async {
          await tester.runAsync(() async {
            await tester.tap(find.text('Save encrypted file'));
            await Future<void>.delayed(const Duration(milliseconds: 500));
          });
          await tester.pumpAndSettle();
        },
        getSystemTempDirectory: () => Directory('/nonexistent/balsm'),
      );
      expect(find.textContaining('Encrypt failed'), findsOneWidget);
    });

    testWidgets('without Sentry, sending fails and the button resets', (tester) async {
      final semantics = tester.ensureSemantics();
      await open(tester);
      await tester.tap(find.text('Send to Sentry'));
      await tester.pump();
      await tester.pump();
      expect(find.text('Failed to send'), findsOneWidget);
      await expectAccessible(tester);
      await tester.pump(const Duration(seconds: 4));
      expect(find.text('Send to Sentry'), findsOneWidget);
      semantics.dispose();
    });

    testWidgets('production offers no export', (tester) async {
      final semantics = tester.ensureSemantics();
      flavor(Flavor.prod);
      await open(tester);
      expect(find.text('Save encrypted file'), findsNothing);
      expect(find.text('Clear all logs'), findsNothing);
      await expectAccessible(tester);
      semantics.dispose();
    });
  });

  group('bug tab', () {
    final shot = Uint8List.fromList(testPng);

    Future<void> open(WidgetTester tester, {Uint8List? screenshot}) async {
      await pump(tester, screenshot: screenshot);
      await tap(tester, find.text('Report bug'));
    }

    testWidgets('empty: no screenshot, medium severity, meets the guidelines', (tester) async {
      final semantics = tester.ensureSemantics();
      await open(tester);
      expect(find.text('No screenshot captured'), findsOneWidget);
      expect(find.textContaining('shot      none'), findsOneWidget);
      expect(button('Medium').evaluate().single.flagsCollection.isSelected.toBoolOrNull(), isTrue);
      await expectAccessible(tester);
      semantics.dispose();
    });

    testWidgets('with data: severity and screenshot choice survive a tab change and reach the report', (tester) async {
      final semantics = tester.ensureSemantics();
      await open(tester, screenshot: shot);
      await tester.enterText(field('Title'), 'Broken');
      await tester.enterText(field('Steps to reproduce'), 'one');
      await tap(tester, find.text('Critical'));
      expect(button('Critical').evaluate().single.flagsCollection.isSelected.toBoolOrNull(), isTrue);
      await tap(tester, find.text('Remove'));
      expect(find.textContaining('shot      removed'), findsOneWidget);
      await tap(tester, find.text('Environment'));
      await tap(tester, find.text('Report bug'));
      expect(find.text('Attach'), findsOneWidget);
      await tap(tester, find.text('Attach'));
      expect(find.textContaining('shot      attached'), findsOneWidget);
      await expectAccessible(tester);

      await tester.tap(find.text('Copy report to clipboard'));
      await tester.pump();
      expect(find.text('Copied to clipboard!'), findsOneWidget);
      expect(copied.single, allOf(contains('Title:    Broken'), contains('Severity: critical'), contains('\none\n')));
      await tester.pump(const Duration(seconds: 3));
      expect(find.text('Copy report to clipboard'), findsOneWidget);
      semantics.dispose();
    });

    testWidgets('a tap outside a field drops the keyboard', (tester) async {
      await open(tester);
      for (final label in ['Title', 'Steps to reproduce']) {
        await tap(tester, field(label));
        await tester.tapAt(const Offset(5, 3100));
        await tester.pumpAndSettle();
        expect(tester.testTextInput.isVisible, isFalse, reason: label);
      }
    });

    testWidgets('without Sentry, sending fails and the button resets', (tester) async {
      await open(tester);
      await tester.tap(find.text('Send report to Sentry'));
      await tester.pump();
      await tester.pump();
      expect(find.text('Failed to send'), findsOneWidget);
      await tester.pump(const Duration(seconds: 4));
      expect(find.text('Send report to Sentry'), findsOneWidget);
    });

    testWidgets('production can only copy', (tester) async {
      final semantics = tester.ensureSemantics();
      flavor(Flavor.prod);
      await open(tester, screenshot: shot);
      expect(find.text('Send report to Sentry'), findsNothing);
      expect(find.text('Copy report to clipboard'), findsOneWidget);
      await expectAccessible(tester);
      semantics.dispose();
    });
  });

  group('with Sentry configured', () {
    final transport = _Transport();
    setUp(() async {
      transport.sent = 0;
      await Sentry.init((o) {
        o
          ..dsn = 'https://key@sentry.invalid/1'
          ..automatedTestMode = true
          ..transport = transport;
      });
    });
    tearDown(Sentry.close);

    for (final (tab, send, sending, sent) in [
      ('Logs', 'Send to Sentry', 'Sending…', 'Sent to Sentry!'),
      ('Report bug', 'Send report to Sentry', 'Sending…', 'Report sent to Sentry!'),
    ]) {
      testWidgets('$tab: sends, says so, then resets', (tester) async {
        final semantics = tester.ensureSemantics();
        await pump(tester, screenshot: Uint8List.fromList(testPng));
        await tap(tester, find.text(tab));
        await tester.runAsync(() async {
          await tester.tap(find.text(send));
          await tester.pump();
          expect(find.text(sending), findsOneWidget);
          await Future<void>.delayed(const Duration(milliseconds: 500));
        });
        await tester.pump();
        expect(find.text(sent), findsOneWidget);
        expect(transport.sent, 1);
        await expectAccessible(tester);
        await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 3500)));
        await tester.pump(const Duration(seconds: 4));
        expect(find.text(send), findsOneWidget);
        semantics.dispose();
      });
    }
  });

  group('when Sentry itself throws', () {
    setUp(() async {
      await Sentry.init((o) {
        o
          ..dsn = 'https://key@sentry.invalid/1'
          ..automatedTestMode = true
          ..beforeSend = (event, hint) => throw StateError('sdk');
      });
    });
    tearDown(Sentry.close);

    for (final (tab, send) in [('Logs', 'Send to Sentry'), ('Report bug', 'Send report to Sentry')]) {
      testWidgets('$tab: reports the failure', (tester) async {
        await pump(tester);
        await tap(tester, find.text(tab));
        await tester.runAsync(() async {
          await tester.tap(find.text(send));
          await Future<void>.delayed(const Duration(milliseconds: 500));
        });
        await tester.pump();
        expect(find.text('Failed to send'), findsOneWidget);
        await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 3500)));
        await tester.pump(const Duration(seconds: 4));
        expect(find.text(send), findsOneWidget);
      });
    }
  });

  testWidgets('the close button leaves the console', (tester) async {
    await pump(tester);
    tester.state<NavigatorState>(find.byType(Navigator)).push(
          MaterialPageRoute<void>(builder: (_) => ServerSelectorScreen(controller: controller)),
        );
    await tester.pumpAndSettle();
    expect(find.byType(ServerSelectorScreen, skipOffstage: false), findsNWidgets(2));
    await tap(tester, find.byTooltip('Close'));
    expect(find.byType(ServerSelectorScreen, skipOffstage: false), findsOneWidget);
  });
}
