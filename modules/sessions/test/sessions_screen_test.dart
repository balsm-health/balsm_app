import 'package:balsm_api/balsm_api.dart';
import 'package:core/core.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:material_ui/material_ui.dart';
import 'package:sessions/sessions.dart';

import 'support/fakes.dart';

const _envelope = ApiException(code: 'bad', fromEnvelope: true, serverMessage: 'Server says no');

void main() {
  late ScriptedSessionsApi api;
  setUpAll(initializeDateFormatting);
  setUp(() => api = ScriptedSessionsApi());

  Future<void> pump(WidgetTester tester, {String? userId = 'u-test', bool settle = true}) async {
    tester.view
      ..physicalSize = const Size(402, 1400)
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final router = GoRouter(
      initialLocation: '/home',
      routes: [GoRoute(path: '/home', builder: (_, __) => const Scaffold(body: Text('Home'))), ...sessionsRoutes],
    );
    await tester.pumpWidget(
      ProviderScope(
        retry: noProviderRetry,
        overrides: [
          sessionsApiProvider.overrideWithValue(api),
          eventBusProvider.overrideWithValue(EventBus()),
          currentUserIdProvider.overrideWithValue(UserId.fromString(userId)),
        ],
        child: MaterialApp.router(routerConfig: router),
      ),
    );
    router.push<void>('/sessions').ignore();
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    await (settle ? tester.pumpAndSettle() : tester.pump());
  }

  Future<void> expectAccessible(WidgetTester tester) async {
    await expectLater(tester, meetsGuideline(textContrastGuideline));
    await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
    await expectLater(tester, meetsGuideline(iOSTapTargetGuideline));
    await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
  }

  Future<void> tapText(WidgetTester tester, String text) async {
    await tester.tap(find.text(text).last);
    await tester.pumpAndSettle();
  }

  group('accessibility', () {
    testWidgets('with devices meets the guidelines', (tester) async {
      api.sessions = [session('a', current: true), session('b')];
      await pump(tester);
      await expectAccessible(tester);
    });

    testWidgets('empty meets the guidelines', (tester) async {
      await pump(tester);
      await expectAccessible(tester);
    });

    testWidgets('a load failure meets the guidelines', (tester) async {
      api.error = _envelope;
      await pump(tester);
      await expectAccessible(tester);
    });

    testWidgets('both dialogs meet the guidelines', (tester) async {
      api.sessions = [session('b')];
      await pump(tester);
      await tapText(tester, 'Device b');
      await expectAccessible(tester);
      await tapText(tester, 'Cancel');
      await tapText(tester, 'Sign out everywhere');
      await expectAccessible(tester);
    });

    testWidgets('title is a heading, another device is a button, this one says so', (tester) async {
      api.sessions = [session('a', current: true), session('b')];
      await pump(tester);
      expect(tester.getSemantics(find.text('Active sessions')), isSemantics(isHeader: true));
      expect(tester.getSemantics(find.text('Device b')), isSemantics(isButton: true, hasTapAction: true));
      expect(find.bySemanticsLabel(RegExp('Device b.*Sign out', dotAll: true)), findsOne);
      expect(find.bySemanticsLabel(RegExp('Device a.*This device', dotAll: true)), findsOne);
    });
  });

  group('list', () {
    testWidgets('signed out shows the empty state without calling the server', (tester) async {
      await pump(tester, userId: null);
      expect(find.text('No devices found.'), findsOne);
      expect(api.listCalls, 0);
    });

    for (final (type, label, icon) in [
      ('ios', 'iOS', Icons.smartphone),
      ('android', 'Android', Icons.smartphone),
      ('mobile', 'Mobile', Icons.smartphone),
      ('phone', 'Phone', Icons.smartphone),
      ('tablet', 'Tablet', Icons.tablet_mac),
      ('ipad', 'Ipad', Icons.tablet_mac),
      ('ipados', 'iPadOS', Icons.tablet_mac),
      ('web', 'Browser', Icons.language),
      ('browser', 'Browser', Icons.language),
      ('desktop', 'Computer', Icons.computer),
      ('mac', 'macOS', Icons.computer),
      ('macos', 'macOS', Icons.computer),
      ('windows', 'Windows', Icons.computer),
      ('', 'Device', Icons.devices_other),
      ('watch', 'Watch', Icons.devices_other),
    ]) {
      testWidgets('device type "$type" reads "$label"', (tester) async {
        api.sessions = [session('a', type: type, current: true)];
        await pump(tester);
        expect(find.textContaining('$label · Signed in'), findsOne);
        expect(find.byIcon(icon), findsOne);
      });
    }

    for (final (ago, label) in [
      (Duration.zero, 'just now'),
      (const Duration(minutes: 5), '5 minutes ago'),
      (const Duration(hours: 3), '3 hours ago'),
      (const Duration(days: 2), '2 days ago'),
      (const Duration(days: 15), '2 weeks ago'),
    ]) {
      testWidgets('last activity reads "$label"', (tester) async {
        api.sessions = [session('a', current: true, lastActivity: DateTime.now().toUtc().subtract(ago))];
        await pump(tester);
        expect(find.textContaining('Active $label'), findsOne);
      });
    }

    testWidgets('location is shown trimmed; a blank one is left out', (tester) async {
      api.sessions = [session('a', location: ' Test City '), session('b', location: '  ')];
      await pump(tester);
      expect(find.textContaining('· Test City'), findsOne);
      expect(
        tester.widget<Text>(find.textContaining('Signed in').last).data,
        isNot(endsWith('· ')),
      );
    });

    testWidgets('a server failure offers a retry that reloads', (tester) async {
      api.error = _envelope;
      await pump(tester);
      expect(find.text("Couldn't load your devices. Try again."), findsOne);
      expect(find.text('Sign out everywhere'), findsNothing);
      api
        ..error = null
        ..sessions = [session('a', current: true)];
      await tapText(tester, 'Retry');
      expect(find.text('Device a'), findsOne);
    });

    testWidgets('offline explains, with no retry', (tester) async {
      api.error = const ApiException(code: 'network_error', isOffline: true);
      await pump(tester);
      expect(find.text('You need internet to see your devices.'), findsOne);
      expect(find.text('Retry'), findsNothing);
    });

    testWidgets('back returns to the previous screen', (tester) async {
      await pump(tester);
      await tester.tap(find.bySemanticsLabel('Back'));
      await tester.pumpAndSettle();
      expect(find.text('Home'), findsOne);
    });
  });

  group('revoke one device', () {
    testWidgets('cancel revokes nothing', (tester) async {
      api.sessions = [session('b')];
      await pump(tester);
      await tapText(tester, 'Device b');
      expect(find.text('Sign out "Device b"? That device will need to sign in again.'), findsOne);
      await tapText(tester, 'Cancel');
      expect(api.revoked, isEmpty);
    });

    testWidgets('confirm revokes, says so and reloads', (tester) async {
      api.sessions = [session('b')];
      await pump(tester);
      await tapText(tester, 'Device b');
      await tapText(tester, 'Sign out');
      expect(api.revoked, ['b']);
      expect(find.text('Signed out.'), findsOne);
      expect(api.listCalls, 2);
    });

    testWidgets('a failure says why', (tester) async {
      api.sessions = [session('b')];
      await pump(tester);
      api.error = _envelope;
      await tapText(tester, 'Device b');
      await tapText(tester, 'Sign out');
      expect(find.text('Server says no'), findsOne);
      expect(api.listCalls, 1);
    });

    testWidgets('this device cannot be revoked from the list', (tester) async {
      api.sessions = [session('a', current: true)];
      await pump(tester);
      await tapText(tester, 'Device a');
      expect(find.byType(AlertDialog), findsNothing);
    });
  });

  group('sign out everywhere', () {
    testWidgets('cancel does nothing', (tester) async {
      api.sessions = [session('b')];
      await pump(tester);
      await tapText(tester, 'Sign out everywhere');
      await tapText(tester, 'Cancel');
      expect(api.listCalls, 1);
      expect(find.textContaining('Signed out of'), findsNothing);
    });

    testWidgets('confirm says how many devices and reloads', (tester) async {
      api
        ..sessions = [session('b')]
        ..revokedCount = 2;
      await pump(tester);
      await tapText(tester, 'Sign out everywhere');
      await tapText(tester, 'Sign out everywhere');
      expect(find.text('Signed out of 2 devices.'), findsOne);
      expect(api.listCalls, 2);
    });

    testWidgets('a failure says why', (tester) async {
      api.sessions = [session('b')];
      await pump(tester);
      api.error = _envelope;
      await tapText(tester, 'Sign out everywhere');
      await tapText(tester, 'Sign out everywhere');
      expect(find.text('Server says no'), findsOne);
    });
  });
}
