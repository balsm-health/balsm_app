import 'dart:async';

import 'package:app/balsm_app/care/care_entity.dart';
import 'package:app/balsm_app/deep_link_handler.dart';
import 'package:app/balsm_app/deep_links.dart';
import 'package:app/balsm_app/routes.dart';
import 'package:app/balsm_app/screens/care_team_screen.dart';
import 'package:app/balsm_app/screens/map_screen.dart';
import 'package:app/balsm_app/screens/personal_details.dart';
import 'package:app/balsm_app/screens/profile_subscreens.dart';
import 'package:app/balsm_app/screens/report_flow.dart';
import 'package:auth/auth.dart';
import 'package:core/core.dart';
import 'package:deletion/deletion.dart';
import 'package:disclosure/disclosure.dart' show DisclosureDao, DisclosureId, disclosureDaoProvider;
import 'package:emergency_card/emergency_card.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mocktail/mocktail.dart';
import 'package:plugin_platform_interface/plugin_platform_interface.dart';
import 'package:url_launcher_platform_interface/link.dart';
import 'package:url_launcher_platform_interface/url_launcher_platform_interface.dart';

import 'support/cov_shell_harness.dart';

class _SignIn extends Mock implements SignInUseCase {}

class _Disclosure extends Mock implements DisclosureDao {}

class _Browser extends UrlLauncherPlatform with MockPlatformInterfaceMixin {
  _Browser({this.fails = false});

  final bool fails;
  final opened = <String>[];

  @override
  LinkDelegate? get linkDelegate => null;

  @override
  Future<bool> launchUrl(String url, LaunchOptions options) async {
    opened.add(url);
    if (fails) throw PlatformException(code: 'no-browser');
    return true;
  }
}

class _Events implements AnalyticsLogger {
  final opened = <(Object?, Object?)>[];

  @override
  void logEvent(String name, {Map<String, Object?>? props, bool key = false}) {
    if (name == kDeepLinkOpened) opened.add((props!['source'], props['result']));
  }

  @override
  void log(String message, {LogLevel level = LogLevel.info, Map<String, Object?>? props}) {}

  @override
  void logError(
    Object error, {
    StackTrace? stackTrace,
    String? message,
    Map<String, Object?>? context,
    bool fatal = false,
  }) {}

  @override
  void setUser(String? id) {}

  @override
  Future<void> flush() async {}
}

Future<(ShellApp, _Events)> _pump(
  WidgetTester tester, {
  String route = 'app',
  List<Override> overrides = const [],
}) async {
  final events = _Events();
  final app = await pumpShell(
    tester,
    route: route,
    overrides: [analyticsLoggerProvider.overrideWithValue(events), ...overrides],
  );
  return (app, events);
}

Future<void> _open(WidgetTester tester, ShellApp app, String link) async {
  app.links.add(Uri.parse(link));
  await frames(tester);
}

Future<void> _home(WidgetTester tester) async {
  tester.state<NavigatorState>(find.byType(Navigator).first).popUntil((r) => r.isFirst);
  await frames(tester);
}

void main() {
  testWidgets('tab, map and screen links open their place', (tester) async {
    final (app, events) = await _pump(tester);

    await _open(tester, app, 'balsm://meds');
    expect(app.state.tab, AppTab.meds);
    await _open(tester, app, 'balsm://map?type=pharmacy');
    expect(app.state.tab, AppTab.map);
    expect(tester.widget<MapScreen>(find.byType(MapScreen)).filterRequest?.types, {CareEntityType.pharmacy});

    for (final (link, screen) in [
      ('balsm://profile/medical', MedicalProfileScreen),
      ('balsm://profile/privacy', PrivacyDataScreen),
      ('balsm://profile/emergency-numbers', EmergencyScreen),
      ('balsm://profile/care-team', CareTeamScreen),
      ('balsm://profile/details', PersonalDetailsScreen),
      ('balsm://checkin', ReportFlow),
    ]) {
      await _open(tester, app, link);
      expect(find.byType(screen), findsOneWidget, reason: link);
      await _home(tester);
    }

    await _open(tester, app, 'balsm://profile/privacy');
    tester.widget<PrivacyDataScreen>(find.byType(PrivacyDataScreen)).onDeleteAccount!();
    await frames(tester);
    await _home(tester);

    await _open(tester, app, 'balsm://no/such/place');
    await _open(tester, app, 'https://balsm.health/');
    expect(events.opened.first, ('tab_meds', 'ok'));
    expect(events.opened.last, ('other', 'ignored'));
    await unmountShell(tester);
  });

  testWidgets('a signed-out link waits for the shell', (tester) async {
    final (app, events) = await _pump(tester, route: AppRoutes.welcome);

    await _open(tester, app, 'balsm://rx');
    expect(events.opened, [('tab_rx', 'deferred')]);
    app.state.setLang(app.state.lang);
    await frames(tester);
    app.state.go(AppRoutes.app);
    await frames(tester);

    expect(app.state.tab, AppTab.prescriptions);
    await unmountShell(tester);
  });

  testWidgets('public links open their screens', (tester) async {
    final (app, events) = await _pump(tester, route: AppRoutes.welcome);

    for (final (link, screen) in [
      ('https://balsm.health/t/jti-1#k=abc', PublicEmergencyResolveScreen),
      ('https://balsm.health/delete-account', PublicDeleteScreen),
      ('https://balsm.health/delete-account-cancel', PublicDeleteCancelledScreen),
      ('https://balsm.health/deletion/cancel?token=abc', DeletionLinkScreen),
    ]) {
      await _open(tester, app, link);
      expect(find.byType(screen), findsOneWidget, reason: link);
      await _home(tester);
    }
    await _open(tester, app, 'https://balsm.health/deletion/confirm');
    expect(find.byType(DeletionLinkScreen), findsNothing);
    expect(events.opened.last, ('account_delete_link_confirm', 'malformed'));
    await unmountShell(tester);
  });

  testWidgets('an emailed deletion link can finish in the browser, on the API host', (tester) async {
    final (app, _) = await _pump(
      tester,
      route: AppRoutes.welcome,
      overrides: [balsmApiClientProvider.overrideWithValue(BalsmApiClient.create(baseUrl: 'https://api.example.test'))],
    );
    final before = UrlLauncherPlatform.instance;
    addTearDown(() => UrlLauncherPlatform.instance = before);

    // Two tokens: the inbox drops the same link twice within two seconds.
    for (final (token, browser) in [('abc', _Browser()), ('def', _Browser(fails: true))]) {
      UrlLauncherPlatform.instance = browser;
      await _open(tester, app, 'balsm://deletion/confirm?token=$token');
      tester.widget<DeletionLinkScreen>(find.byType(DeletionLinkScreen).last).onOpenInBrowser!();
      await frames(tester);
      expect(browser.opened, ['https://api.example.test/deletion/confirm?token=$token']);
      await _home(tester);
    }
    await unmountShell(tester);
  });

  group('magic link', () {
    late _SignIn signIn;
    late _Disclosure disclosure;

    setUpAll(() => registerFallbackValue(const DisclosureId.value('consolidated')));
    setUp(() {
      signIn = _SignIn();
      disclosure = _Disclosure();
      when(() => disclosure.watchAcceptance(any(), any())).thenAnswer((_) => Stream.error(StateError('closed')));
    });

    Future<(ShellApp, _Events)> pump(WidgetTester tester) => _pump(
          tester,
          route: AppRoutes.welcome,
          overrides: [
            signInUseCaseProvider.overrideWithValue(signIn),
            disclosureDaoProvider.overrideWithValue(disclosure),
            // Nobody signed in.
            secureStorageProvider.overrideWithValue(FakeSecureStorage()),
          ],
        );

    testWidgets('a truncated one is counted and ignored', (tester) async {
      final (app, events) = await pump(tester);
      await _open(tester, app, 'balsm://auth/link');
      expect(events.opened, [('auth_magic_link', 'malformed')]);
      verifyNever(() => signIn.verifyMagicLink(token: any(named: 'token')));
      await unmountShell(tester);
    });

    testWidgets('a good one enters the app flow; a second while redeeming is dropped', (tester) async {
      final answer = Completer<AppResult<SignInResult>>();
      when(() => signIn.verifyMagicLink(token: any(named: 'token'))).thenAnswer((_) => answer.future);
      final (app, events) = await pump(tester);

      await _open(tester, app, 'balsm://auth/link?t=one');
      await _open(tester, app, 'balsm://auth/link?t=two');
      verify(() => signIn.verifyMagicLink(token: 'one')).called(1);
      verifyNever(() => signIn.verifyMagicLink(token: 'two'));

      answer.complete(AppResult.success(const SignInSuccess()));
      await frames(tester);
      expect(events.opened, [('auth_magic_link', 'ok')]);
      expect(find.text(app.state.strings.boot.lost_unavailable), findsOneWidget);
      await unmountShell(tester);
    });

    testWidgets('a deletion one opens the confirmation step', (tester) async {
      when(() => signIn.verifyMagicLink(token: any(named: 'token')))
          .thenAnswer((_) async => AppResult.success(const SignInSuccess()));
      final (app, _) = await pump(tester);
      await _open(tester, app, 'balsm://auth/link?t=one&p=delete');
      expect(tester.widget<PublicDeleteScreen>(find.byType(PublicDeleteScreen)).alreadyVerified, isTrue);
      await unmountShell(tester);
    });

    testWidgets('a spent or failed one says why', (tester) async {
      final (app, events) = await pump(tester);
      for (final (token, failure, message) in <(String, AppFailure, String)>[
        ('spent', const UnauthorizedFailure(), app.state.strings.auth.link_used_or_expired),
        ('down', const ValidationFailure('No connection'), 'No connection'),
      ]) {
        when(() => signIn.verifyMagicLink(token: token)).thenAnswer((_) async => AppResult.failure(failure));
        await _open(tester, app, 'balsm://auth/link?t=$token');
        expect(find.text(message), findsOneWidget);
        ScaffoldMessenger.of(tester.element(find.text(message))).removeCurrentSnackBar();
        await frames(tester);
      }
      expect(events.opened, [('auth_magic_link', 'failed'), ('auth_magic_link', 'failed')]);
      await unmountShell(tester);
    });

    testWidgets('an answer after the app is gone is dropped', (tester) async {
      final answer = Completer<AppResult<SignInResult>>();
      when(() => signIn.verifyMagicLink(token: any(named: 'token'))).thenAnswer((_) => answer.future);
      final (app, events) = await pump(tester);
      await _open(tester, app, 'balsm://auth/link?t=one');
      await unmountShell(tester);
      answer.complete(AppResult.success(const SignInSuccess()));
      await tester.pump();
      expect(events.opened, isEmpty);
    });
  });

  test('the inbox delivers a launch link once, and only to the attached sink', () async {
    final links = StreamController<Uri>(sync: true);
    final inbox = DeepLinkInbox.forTest(links.stream, launchLink: Future.value(Uri.parse('balsm://meds')));
    await Future<void>.delayed(Duration.zero);
    final got = <Uri>[];
    void sink(Uri u) => got.add(u);
    inbox.attach(sink);
    links.add(Uri.parse('balsm://meds'));
    expect(got, [Uri.parse('balsm://meds')]);
    inbox.detach((_) {});
    links.addError(StateError('plugin'));
    // Separate steps of the scenario.
    // ignore: cascade_invocations
    links.add(Uri.parse('balsm://rx'));
    expect(got, hasLength(2));
    inbox.detach(sink);
    links.add(Uri.parse('balsm://map'));
    expect(got, hasLength(2));
  });

  test('link kinds never carry anything from the address', () {
    expect(deepLinkKind(Uri.parse('https://balsm.health/')), 'other');
    for (final link in [
      'balsm://map?type=pharmacy',
      'balsm://profile/care-team',
      'balsm://auth/link?t=secret',
      'balsm://deletion/cancel?t=secret',
    ]) {
      expect(deepLinkKind(Uri.parse(link)), parseDeepLink(Uri.parse(link))!.kind);
      expect(deepLinkKind(Uri.parse(link)), isNot(contains('secret')));
    }
    expect(const TabTarget(AppTab.meds).requiresSession, isTrue);
    expect(const MapTarget().requiresSession, isTrue);
    expect(const ScreenTarget(AppScreen.checkIn).requiresSession, isTrue);
    expect(const UnknownTarget().requiresSession, isFalse);
    expect(const MagicLinkTarget(token: null).requiresSession, isFalse);
    expect(const DeletionEmailLinkTarget(confirm: true, token: null).requiresSession, isFalse);
    expect(const DeleteAccountTarget().requiresSession, isFalse);
    expect(const DeleteAccountCancelTarget().requiresSession, isFalse);
    expect(const EmergencyCardTarget(tokenId: 'x', key: null).requiresSession, isFalse);
    // Not const: the constructor lines themselves are exercised.
    final kinds = [const MapTarget(), const ScreenTarget(AppScreen.privacy), const DeleteAccountTarget()];
    expect(kinds.map((k) => k.kind), ['tab_map', 'screen_privacy', 'account_delete']);
  });
}
