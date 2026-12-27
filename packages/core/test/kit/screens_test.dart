import 'dart:async';

import 'package:core/core.dart';
import 'package:dio/dio.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mocktail/mocktail.dart';

import 'support.dart';

class _Client extends Mock implements BalsmApiClient {}

const List<({String code, String name})> _countries = [(code: 'eg', name: 'Egypt'), (code: 'sa', name: 'Saudi Arabia')];

/// Records launched URLs; [fail] makes the platform refuse.
List<String> launches(WidgetTester tester, {bool fail = false}) {
  const channel = MethodChannel('plugins.flutter.io/url_launcher');
  final urls = <String>[];
  tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(channel, (call) async {
    urls.add((call.arguments as Map<Object?, Object?>)['url']! as String);
    return fail ? throw PlatformException(code: 'no_mail_app') : true;
  });
  addTearDown(() => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(channel, null));
  return urls;
}

Widget status(Future<ServiceHealth> Function() load, {String language = 'en', bool highContrast = false}) =>
    ProviderScope(
      retry: (_, __) => null,
      overrides: [serviceStatusProvider.overrideWith((ref) => load())],
      child: app(const StatusScreen(), language: language, highContrast: highContrast),
    );

void main() {
  setUp(ScreenReader.reset);

  group('shared widgets', () {
    Widget content({VoidCallback? onRetry}) => ListView(
          padding: const EdgeInsets.all(16),
          children: [
            BalsmButton(label: 'Primary', icon: Icons.add, onPressed: () {}),
            BalsmButton(label: 'Secondary', variant: BalsmButtonVariant.secondary, onPressed: () {}),
            BalsmButton(label: 'Danger', variant: BalsmButtonVariant.danger, onPressed: () {}),
            const BalsmTextField(label: 'Name', hint: 'Your name', errorText: 'Required'),
            BalsmCountryPicker(countries: _countries, selected: 'eg', onSelected: (_) {}),
            BalsmCountryPicker(countries: _countries, selected: null, onSelected: (_) {}),
            BalsmErrorBanner(message: 'Something failed', onRetry: onRetry),
          ],
        );

    testWidgets('are accessible', (tester) async {
      final handle = tester.ensureSemantics();
      await tester.pumpWidget(app(content(onRetry: () {})));

      await expectAccessible(tester);
      handle.dispose();
    });

    testWidgets('the error banner retries', (tester) async {
      var retries = 0;
      await tester.pumpWidget(app(content(onRetry: () => retries++)));

      await tester.tap(find.text('Retry'));
      expect(retries, 1);
    });

    testWidgets('loading buttons and indicators spin, and the indicator is named', (tester) async {
      final handle = tester.ensureSemantics();
      await tester.pumpWidget(
        app(
          Column(
            children: [
              BalsmButton(label: 'Save', loading: true, onPressed: () {}),
              const BalsmLoadingIndicator(),
            ],
          ),
        ),
      );

      expect(find.byType(CircularProgressIndicator), findsNWidgets(2));
      expect(find.bySemanticsLabel(RegExp('Loading')), findsOneWidget);
      expect(tester.widget<ElevatedButton>(find.byType(ElevatedButton)).onPressed, isNull);
      handle.dispose();
    });

    testWidgets('the text field folds Arabic digits', (tester) async {
      final typed = <String>[];
      await tester.pumpWidget(
        app(
          Column(
            children: [
              BalsmTextField(label: 'Code', onChanged: typed.add),
              const BalsmTextField(label: 'Other'),
            ],
          ),
        ),
      );

      await tester.enterText(find.byType(TextFormField).first, '١٢');
      expect(typed, ['12']);
    });

    testWidgets('the country picker searches and returns the code', (tester) async {
      final handle = tester.ensureSemantics();
      final picked = <String>[];
      await tester.pumpWidget(
        app(BalsmCountryPicker(countries: _countries, selected: 'xx', onSelected: picked.add)),
      );
      expect(find.text('Select country'), findsOneWidget);

      await tester.tap(find.text('Select country'));
      await tester.pumpAndSettle();
      await expectAccessible(tester);
      await tester.enterText(find.byType(TextField), 'saud');
      await tester.pump();
      expect(find.text('Egypt'), findsNothing);
      await tester.tap(find.text('Saudi Arabia'));
      await tester.pumpAndSettle();

      expect(picked, ['sa']);
      expect(find.byType(TextField), findsNothing);
      handle.dispose();
    });
  });

  group('ServiceHealth', () {
    test('maps every status word to a level', () {
      expect(
        ['up', 'WARN', 'outage', 'mystery'].map((s) => ServiceHealth.fromJson({'status': s}).level),
        ServiceStatusLevel.values,
      );
    });

    test('a blank or missing status gets the default label for its level', () {
      expect(ServiceHealth.fromJson(const <String, Object>{}).label, 'Status unknown');
      expect(ServiceHealth.fromJson('  ').label, 'Status unknown');
      expect(ServiceHealth.fromJson(42).label, 'Status unknown');
      expect(ServiceHealth.fromJson(' ok ').label, 'ok');
    });

    test('reads incidents in either shape and drops the unreadable ones', () {
      final health = ServiceHealth.fromJson({
        'state': 'down',
        'events': [
          ' Outage ',
          '  ',
          7,
          {'name': 'Slow', 'body': 'Details', 'impact': 'minor'},
          <String, Object>{},
        ],
      });

      expect(health.incidents.map((i) => (i.title, i.detail, i.severity)), [
        ('Outage', null, null),
        ('Slow', 'Details', 'minor'),
        ('Incident', null, null),
      ]);
      expect(ServiceHealth.fromJson(const {'status': 'ok', 'incidents': 'none'}).incidents, isEmpty);
    });
  });

  test('the status provider reads GET /status', () async {
    final dio = Dio()
      ..interceptors.add(
        InterceptorsWrapper(
          onRequest: (options, handler) =>
              handler.resolve(Response(requestOptions: options, data: {'status': options.path})),
        ),
      );
    final client = _Client();
    when(() => client.dio).thenReturn(dio);
    final container = ProviderContainer(overrides: [balsmApiClientProvider.overrideWithValue(client)]);
    addTearDown(container.dispose);
    container.listen(serviceStatusProvider, (_, __) {});

    expect((await container.read(serviceStatusProvider.future)).label, '/status');
  });

  group('StatusScreen', () {
    const incidents = [
      StatusIncident(title: 'Delay', severity: 'minor', detail: 'Codes are slow'),
      StatusIncident(title: 'Fixed', severity: '', detail: ''),
    ];

    for (final level in ServiceStatusLevel.values) {
      testWidgets('$level is accessible, with incidents and in high contrast', (tester) async {
        final handle = tester.ensureSemantics();
        await tester.pumpWidget(
          status(
            highContrast: level == ServiceStatusLevel.unknown,
            () async => ServiceHealth(level: level, label: '', incidents: incidents),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.text('Delay'), findsOneWidget);
        await expectAccessible(tester);
        handle.dispose();
      });
    }

    testWidgets('an empty feed says so and pull-to-refresh reloads', (tester) async {
      final handle = tester.ensureSemantics();
      var loads = 0;
      await tester.pumpWidget(
        status(language: 'ar', () async {
          loads++;
          return const ServiceHealth(level: ServiceStatusLevel.operational, label: '', incidents: []);
        }),
      );
      await tester.pumpAndSettle();
      await expectAccessible(tester);

      await tester.fling(find.byType(ListView), const Offset(0, 400), 1000);
      await tester.pumpAndSettle();

      expect(loads, 2);
      handle.dispose();
    });

    testWidgets('a failed load still offers the support address', (tester) async {
      final handle = tester.ensureSemantics();
      final urls = launches(tester);
      await tester.pumpWidget(status(() async => throw StateError('offline')));
      await tester.pumpAndSettle();

      await expectAccessible(tester);
      await tester.tap(find.text(StatusScreen.supportEmail));
      await tester.pump();

      expect(urls.single, startsWith('mailto:support@balsm.health'));
      handle.dispose();
    });

    testWidgets('shows a spinner while loading and swallows a mail failure', (tester) async {
      final urls = launches(tester, fail: true);
      await tester.pumpWidget(status(() => Completer<ServiceHealth>().future));
      expect(find.byType(BalsmLoadingIndicator), findsOneWidget);

      await tester.tap(find.text(StatusScreen.supportEmail));
      await tester.pump();

      expect(urls, hasLength(1));
      expect(tester.takeException(), isNull);
    });

    testWidgets('is reachable on its public route', (tester) async {
      await tester.pumpWidget(
        ProviderScope(
          overrides: [serviceStatusProvider.overrideWith((ref) => Completer<ServiceHealth>().future)],
          child: MaterialApp.router(
            routerConfig: GoRouter(initialLocation: StatusScreen.routePath, routes: statusRoutes),
          ),
        ),
      );
      await tester.pump();

      expect(find.byType(StatusScreen), findsOneWidget);
    });
  });

  group('NotFoundScreen', () {
    for (final (language, onGoHome) in [('en', () {}), ('ar', null)]) {
      testWidgets('is accessible ($language)', (tester) async {
        final handle = tester.ensureSemantics();
        await tester.pumpWidget(app(NotFoundScreen(onGoHome: onGoHome), language: language));

        await expectAccessible(tester);
        handle.dispose();
      });
    }

    testWidgets('goes home, emails support and opens the status page', (tester) async {
      var home = 0;
      final urls = launches(tester);
      await tester.pumpWidget(
        ProviderScope(
          overrides: [serviceStatusProvider.overrideWith((ref) => Completer<ServiceHealth>().future)],
          child: app(NotFoundScreen(onGoHome: () => home++)),
        ),
      );

      await tester.tap(find.byType(FilledButton));
      await tester.tap(find.text(StatusScreen.supportEmail));
      await tester.tap(find.text('Service status'));
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));

      expect(home, 1);
      expect(urls.single, startsWith('mailto:'));
      expect(find.byType(StatusScreen), findsOneWidget);
    });

    testWidgets('swallows a mail failure', (tester) async {
      launches(tester, fail: true);
      await tester.pumpWidget(app(const NotFoundScreen()));

      await tester.tap(find.text(StatusScreen.supportEmail));
      await tester.pump();

      expect(tester.takeException(), isNull);
    });
  });
}
