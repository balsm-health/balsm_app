// Account linking at Apple/Google sign-in, end to end on a device or simulator.
//
// The real sign-in screens (Welcome → "Continue with Google/Apple" → the
// account-link flow), the real SignInUseCase and BalsmAuthAdapter, and the
// shell's LinkDialogHost, against the shared in-memory FakeAuthApi, scripted
// per scenario. The native Google/Apple sheets cannot be driven, so their
// credential ports return a scripted token. The device time zone comes from
// the real platform plugin.
//
// Run on a booted iOS simulator:
//   fvm flutter test integration_test/account_link_e2e_test.dart -d <simulator-udid>
//
// Emails are synthetic (`example.test`); no health data is involved.

import 'dart:async';

import 'package:app/balsm_app/app_state.dart';
import 'package:app/balsm_app/auth/server_social_providers.dart';
import 'package:app/balsm_app/flags.dart';
import 'package:app/balsm_app/i18n/strings.i69n.dart' show Strings;
import 'package:app/balsm_app/routes.dart';
import 'package:app/balsm_app/screens/auth_flow.dart';
import 'package:app/balsm_app/widgets/link_dialog.dart';
import 'package:auth/auth.dart';
import 'package:balsm_api/balsm_api.dart'
    show ApiException, SocialLinkCodeRequest, SocialLinkSeparateRequest, SocialLinkVerifyRequest;
import 'package:core/core.dart';
import 'package:disclosure/disclosure.dart'
    show DisclosureAcceptance, DisclosureDao, DisclosureId, disclosureDaoProvider;
import 'package:flutter/foundation.dart' show defaultTargetPlatform;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mocktail/mocktail.dart';

import '../test/support/flag_overrides.dart';
import '../test/support/server_providers.dart';

class _AcceptedDisclosure extends Mock implements DisclosureDao {}

class _Credentials implements SocialCredentialsPort {
  _Credentials(this.result);
  final SocialCredentials result;

  @override
  Future<SocialCredentialsResult> obtain() async => result;
}

const _account = 'jane.doe@example.test';
const _masked = 'ja•••8@example.test';
const _google = SocialCredentials(idToken: 'g-token', email: _account, givenName: 'Jane', familyName: 'Doe');
const _gmail = SocialCredentials(idToken: 'g-token', email: 'jane.doe@gmail.example.test');
const _apple = SocialCredentials(idToken: 'a-token', authorizationCode: 'a-code', nonce: 'n', email: _account);
const _appleRelay = SocialCredentials(
  idToken: 'a-token',
  authorizationCode: 'a-code',
  nonce: 'n',
  email: 'k7q2m9xd4p@privaterelay.example.test',
);

/// The `link` body of a 409 AccountLinkRequired, as the server sends it.
Map<String, dynamic> _offer({
  String provider = 'google',
  bool hidden = false,
  bool alreadyLinked = false,
}) =>
    {
      'ticket': 'tk-1',
      'reason': hidden ? 'hidden_email' : 'email_match',
      'provider': provider,
      'email': hidden ? null : _account,
      'account_since': hidden ? null : '2025-03',
      'sign_in_methods': alreadyLinked ? ['email', 'google'] : ['email'],
      'has_password': true,
      'provider_already_linked': alreadyLinked,
      'linked_provider_email': alreadyLinked ? _masked : null,
      'expires_in_seconds': 600,
    };

ApiException _wrongCode(int left) => ApiException(
      code: 'InvalidCode',
      statusCode: 401,
      details: {'code': 'InvalidCode', 'attempts_left': left},
    );

/// One run of the app's sign-in: the scripted API, what was signed in, and
/// the screens.
class _Run {
  _Run(this.api, this.state, this.signedIn);
  final FakeAuthApi api;
  final PatientAppState state;
  final List<UserSignedIn> signedIn;

  Strings get t => state.strings;

  /// `link_outcome` of the one sign-in, or null for a plain one.
  Object? get linkOutcome => signedIn.single.toJson()['link_outcome'];
}

/// The app's top: Home once signed in, the sign-in screens before.
class _Root extends StatelessWidget {
  const _Root();

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    return s.route == AppRoutes.app
        ? const Scaffold(body: Center(child: Text('HOME')))
        : const Material(type: MaterialType.transparency, child: AuthRouter());
  }
}

/// Sign in with Apple is offered on iOS only.
final _noApple = defaultTargetPlatform != TargetPlatform.iOS;

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  setUpAll(() {
    registerFallbackValue(const DisclosureId.value('consolidated'));
    FlavorConfig.init(
      brand: AppBrand.balsm,
      flavor: Flavor.dev,
      servers: const [ServerPreset(label: 'Local', apiBaseUrl: 'http://localhost:5050')],
      googleServerClientId: 'web-client.apps.googleusercontent.com',
      googleIosClientId: 'ios-client.apps.googleusercontent.com',
    );
  });
  setUp(ScreenReader.reset);

  Future<_Run> start(
    WidgetTester tester, {
    FakeAuthApi? api,
    SocialCredentials google = _google,
    SocialCredentials apple = _apple,
    bool ar = false,
    double textScale = 1,
  }) async {
    final auth = api ?? FakeAuthApi();
    final state = PatientAppState()..attachFlags(flagsWith({AppFlags.signInApple: true, AppFlags.signInGoogle: true}));
    if (ar) state.lang = LanguageCode.ar;
    final bus = EventBus();
    final signedIn = <UserSignedIn>[];
    final sub = bus.on<UserSignedIn>().listen(signedIn.add);
    addTearDown(sub.cancel);
    final disclosure = _AcceptedDisclosure();
    when(() => disclosure.watchAcceptance(any(), any())).thenAnswer(
      (_) => Stream.value(
        DisclosureAcceptance(
          disclosureId: const DisclosureId.value('consolidated'),
          version: '1',
          countryCodeAtAccept: 'EG',
          supervisoryAuthorityNameAtAccept: 'x',
          preferredLanguageAtAccept: 'en',
          acceptedAt: DateTime.utc(2026),
        ),
      ),
    );
    final navKey = GlobalKey<NavigatorState>();
    await tester.pumpWidget(
      ProviderScope(
        retry: noProviderRetry,
        overrides: [
          authApiProvider.overrideWithValue(auth),
          secureStorageProvider.overrideWithValue(FakeSecureStorage()),
          eventBusProvider.overrideWithValue(bus),
          disclosureDaoProvider.overrideWithValue(disclosure),
          serverSocialProvidersProvider.overrideWith(FixedServerSocialProviders.new),
          googleCredentialsPortProvider.overrideWithValue(_Credentials(google)),
          appleCredentialsPortProvider.overrideWithValue(_Credentials(apple)),
        ],
        child: AppScope(
          state: state,
          child: MaterialApp(
            navigatorKey: navKey,
            navigatorObservers: [RouteHeadingFocus()],
            locale: ar ? const Locale('ar', 'EG') : const Locale('en'),
            localizationsDelegates: GlobalMaterialLocalizations.delegates,
            supportedLocales: const [Locale('en'), Locale('ar', 'EG')],
            builder: (context, child) => MediaQuery(
              data: MediaQuery.of(context).copyWith(textScaler: TextScaler.linear(textScale)),
              child: LinkDialogHost(navigatorKey: navKey, child: child ?? const SizedBox.shrink()),
            ),
            home: Directionality(textDirection: state.dir, child: const _Root()),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    return _Run(auth, state, signedIn);
  }

  Future<void> tap(WidgetTester tester, String text) async {
    final target = find.text(text).last;
    await tester.ensureVisible(target);
    await tester.pumpAndSettle();
    await tester.tap(target);
    await tester.pumpAndSettle();
  }

  Future<void> enterCode(WidgetTester tester, String code) async {
    await tester.enterText(find.byType(TextField).last, code);
    await tester.pumpAndSettle();
  }

  Future<void> continueWith(WidgetTester tester, _Run r, {bool apple = false}) =>
      tap(tester, apple ? r.t.onboarding.w_apple : r.t.onboarding.w_google);

  void expectHome(WidgetTester tester) => expect(find.text('HOME'), findsOneWidget);

  // ── 1 ──────────────────────────────────────────────────────────────────
  testWidgets('1 · Google, new account: straight into the app, no link screens', (tester) async {
    final r = await start(tester, api: FakeAuthApi()..nextIsNewUser = true);
    await continueWith(tester, r);

    expectHome(tester);
    expect(find.text(r.t.link.found_title), findsNothing);
    expect(find.byType(LinkDialog), findsNothing);
    expect(r.linkOutcome, isNull);
    expect(r.api.socialLinkCalls, isEmpty);
  });

  // ── 2 ──────────────────────────────────────────────────────────────────
  testWidgets('2 · Gmail auto-link: the alert dialog over the app; only Continue or Back closes it', (tester) async {
    final r = await start(tester, api: FakeAuthApi()..nextLinkedExisting = true, google: _gmail);
    await continueWith(tester, r);

    expectHome(tester);
    expect(find.byType(LinkDialog), findsOneWidget);
    expect(find.text(r.t.link.dialog_title), findsOneWidget);
    expect(find.textContaining('jane.doe@gmail.example.test'), findsOneWidget);
    expect(FocusManager.instance.primaryFocus?.debugLabel, 'link dialog continue');
    expect(r.linkOutcome, 'auto_linked');

    // Never on a timer, nor by tapping outside.
    await Future<void>.delayed(const Duration(seconds: 13));
    await tester.pumpAndSettle();
    await tester.tapAt(const Offset(8, 60));
    await tester.pumpAndSettle();
    expect(find.byType(LinkDialog), findsOneWidget);

    await tap(tester, r.t.common.continue_);
    expect(find.byType(LinkDialog), findsNothing);
    expectHome(tester);
  });

  testWidgets('2b · Gmail auto-link: Back closes the dialog', (tester) async {
    final r = await start(tester, api: FakeAuthApi()..nextLinkedExisting = true, google: _gmail);
    await continueWith(tester, r);
    expect(find.byType(LinkDialog), findsOneWidget);
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.byType(LinkDialog), findsNothing);
  });

  // ── 3 ──────────────────────────────────────────────────────────────────
  Future<void> linkByCode(WidgetTester tester, _Run r) async {
    await continueWith(tester, r);
    expect(find.text(r.t.link.found_title), findsOneWidget);
    expect(find.textContaining(r.t.link.why_unverified), findsOneWidget);

    await tap(tester, r.t.common.continue_);
    expect(find.text(r.t.link.verify_title), findsOneWidget);
    expect(r.api.socialRequests.whereType<SocialLinkCodeRequest>().single.email, isNull);

    await enterCode(tester, '123456');
    expect(find.text(r.t.link.linked_title('Google')), findsOneWidget);

    await tap(tester, r.t.link.continue_to);
    expectHome(tester);
    expect(r.linkOutcome, 'linked_by_code');
    final verify = r.api.socialRequests.whereType<SocialLinkVerifyRequest>().single;
    expect(verify.code, '123456');
    expect(verify.timeZone, matches(RegExp(r'^(UTC|[A-Za-z_]+/[A-Za-z0-9_+\-/]+)$')), reason: 'the device zone');
  }

  testWidgets('3 · non-Gmail match: Found → code → Linked → app; time_zone sent', (tester) async {
    final r = await start(tester, api: FakeAuthApi()..nextLinkRequired = _offer());
    await linkByCode(tester, r);
  });

  // ── 4 ──────────────────────────────────────────────────────────────────
  testWidgets('4 · a different Google: code replaces it; Linked lists the old one as removed', (tester) async {
    final r = await start(tester, api: FakeAuthApi()..nextLinkRequired = _offer(alreadyLinked: true));
    await continueWith(tester, r);
    expect(find.text(r.t.link.choice_replace_title), findsOneWidget);
    expect(find.textContaining(_masked), findsWidgets);

    await tap(tester, r.t.common.continue_);
    await enterCode(tester, '123456');
    expect(find.text(r.t.link.replaced_title), findsOneWidget);
    expect(find.text(r.t.link.row_old_google), findsOneWidget);
    expect(find.text(r.t.link.removed_badge), findsOneWidget);

    await tap(tester, r.t.link.continue_to);
    expectHome(tester);
    expect(r.linkOutcome, 'replaced');
  });

  // ── 5 ──────────────────────────────────────────────────────────────────
  testWidgets('5 · Separate: Create waits for the box, then into the app as new', (tester) async {
    final r = await start(tester, api: FakeAuthApi()..nextLinkRequired = _offer());
    await continueWith(tester, r);
    await tap(tester, r.t.link.choice_sep_title);
    await tap(tester, r.t.common.continue_);
    expect(find.text(r.t.link.sep_title), findsOneWidget);

    await tap(tester, r.t.link.sep_create);
    expect(r.api.socialLinkCalls, isEmpty, reason: 'Create is disabled until the box is ticked');

    await tap(tester, r.t.link.sep_ack);
    await tap(tester, r.t.link.sep_create);
    expectHome(tester);
    expect(r.api.socialRequests.whereType<SocialLinkSeparateRequest>(), hasLength(1));
    expect(r.linkOutcome, 'separate');
    expect(r.state.socialGivenName, 'Jane', reason: 'a new account prefills the name');
  });

  // ── 6 ──────────────────────────────────────────────────────────────────
  testWidgets('6 · Apple, shared address: Found(apple) → code → Linked', skip: _noApple, (tester) async {
    final r = await start(tester, api: FakeAuthApi()..nextLinkRequired = _offer(provider: 'apple'));
    await continueWith(tester, r, apple: true);
    expect(find.textContaining(r.t.link.why_apple), findsOneWidget);

    await tap(tester, r.t.common.continue_);
    await enterCode(tester, '123456');
    expect(find.text(r.t.link.linked_title('Apple')), findsOneWidget);
    await tap(tester, r.t.link.continue_to);
    expectHome(tester);
    expect(r.signedIn.single.provider, 'apple');
    expect(r.linkOutcome, 'linked_by_code');
  });

  // ── 7 ──────────────────────────────────────────────────────────────────
  testWidgets('7a · Hide My Email → new: a separate account', skip: _noApple, (tester) async {
    final r = await start(
      tester,
      api: FakeAuthApi()..nextLinkRequired = _offer(provider: 'apple', hidden: true),
      apple: _appleRelay,
    );
    await continueWith(tester, r, apple: true);
    expect(find.text(r.t.link.ask_title), findsOneWidget);
    await tap(tester, r.t.link.ask_new_title);
    await tap(tester, r.t.common.continue_);
    expectHome(tester);
    expect(r.linkOutcome, 'separate');
  });

  Future<void> hiddenEmailLink(WidgetTester tester, _Run r) async {
    await continueWith(tester, r, apple: true);
    await tap(tester, r.t.link.ask_have_title);
    await tap(tester, r.t.common.continue_);
    expect(find.text(r.t.link.email_title), findsOneWidget);

    await tester.enterText(find.byType(TextField).last, 'other@example.test');
    await tester.pumpAndSettle();
    await tap(tester, r.t.link.send_code);
    expect(find.textContaining(r.t.link.verify_body_hidden('\u2066other@example.test\u2069')), findsOneWidget);

    // Use a different email: back to the address, then the right one.
    await tap(tester, r.t.link.use_other_email);
    expect(find.text(r.t.link.email_title), findsOneWidget);
    await tester.enterText(find.byType(TextField).last, _account);
    await tester.pumpAndSettle();
    await tap(tester, r.t.link.send_code);
    expect(
      r.api.socialRequests.whereType<SocialLinkCodeRequest>().map((c) => c.email),
      ['other@example.test', _account],
    );

    await enterCode(tester, '123456');
    expect(find.text(r.t.link.linked_title('Apple')), findsOneWidget);
    await tap(tester, r.t.link.continue_to);
    expectHome(tester);
    expect(r.linkOutcome, 'linked_by_code');
  }

  testWidgets('7b · Hide My Email → have an account → email → neutral Verify → Linked', skip: _noApple, (tester) async {
    final r = await start(
      tester,
      api: FakeAuthApi()..nextLinkRequired = _offer(provider: 'apple', hidden: true),
      apple: _appleRelay,
    );
    await hiddenEmailLink(tester, r);
  });

  // ── 8 ──────────────────────────────────────────────────────────────────
  testWidgets('8 · two wrong codes say the tries left; the third locks, counting Retry-After', (tester) async {
    final api = FakeAuthApi()..nextLinkRequired = _offer();
    api.linkVerifyFailures.addAll([
      _wrongCode(2),
      _wrongCode(1),
      const ApiException(code: 'AccountLocked', statusCode: 423, retryAfterSeconds: 840),
    ]);
    final r = await start(tester, api: api);
    await continueWith(tester, r);
    await tap(tester, r.t.common.continue_);

    await enterCode(tester, '000001');
    expect(find.text(r.t.link.wrong_code(2)), findsOneWidget);
    await enterCode(tester, '000002');
    expect(find.text(r.t.link.wrong_code_last), findsOneWidget);
    await enterCode(tester, '000003');
    expect(find.text(r.t.link.p_locked_title), findsOneWidget);
    expect(find.textContaining('14:00'), findsOneWidget);
    expect(r.signedIn, isEmpty);

    await tap(tester, r.t.link.signin_email_pw);
    expect(r.state.route, AppRoutes.phone);
  });

  // ── 9 ──────────────────────────────────────────────────────────────────
  testWidgets('9 · Resend after the countdown; a 429 restarts it at Retry-After', (tester) async {
    final r = await start(tester, api: FakeAuthApi()..nextLinkRequired = _offer());
    await continueWith(tester, r);
    await tap(tester, r.t.common.continue_);
    expect(find.text(r.t.link.resend), findsNothing);

    await Future<void>.delayed(const Duration(seconds: 31));
    await tester.pumpAndSettle();
    await tap(tester, r.t.link.resend);
    expect(find.text(r.t.link.resent), findsOneWidget);
    expect(r.api.socialLinkCalls, ['code', 'code']);

    await Future<void>.delayed(const Duration(seconds: 31));
    await tester.pumpAndSettle();
    r.api.linkCodeFailures.add(const ApiException(code: 'RateLimitExceeded', statusCode: 429, retryAfterSeconds: 20));
    await tap(tester, r.t.link.resend);
    // Real time on a device: a second may already have gone by.
    expect(
      find.textContaining(RegExp(r'0:(20|1\d)')),
      findsOneWidget,
      reason: 'counting down from the 20 s Retry-After',
    );
    expect(find.text(r.t.link.resend), findsNothing);
  });

  // ── 10 ─────────────────────────────────────────────────────────────────
  testWidgets('10 · expired ticket (410): the expired screen; Sign in again starts over', (tester) async {
    final api = FakeAuthApi()..nextLinkRequired = _offer();
    api.linkCodeFailures.add(const ApiException(code: 'LinkExpired', statusCode: 410));
    final r = await start(tester, api: api);
    await continueWith(tester, r);
    await tap(tester, r.t.common.continue_);
    expect(find.text(r.t.link.p_expired_title), findsOneWidget);
    expect(find.text(r.t.link.nothing_changed), findsOneWidget);

    await tap(tester, r.t.link.p_expired_a('Google'));
    // The provider sign-in ran again; this time a plain returning account.
    expectHome(tester);
    expect(api.socialRequests.where((q) => q is! SocialLinkCodeRequest), hasLength(2));
  });

  // ── 11 ─────────────────────────────────────────────────────────────────
  testWidgets('11 · no connection: the network screen; Try again sends the code', (tester) async {
    final api = FakeAuthApi()..nextLinkRequired = _offer();
    api.linkCodeFailures.add(const ApiException(code: 'network_error', isOffline: true));
    final r = await start(tester, api: api);
    await continueWith(tester, r);
    await tap(tester, r.t.common.continue_);
    expect(find.text(r.t.link.p_network_title), findsOneWidget);

    await tap(tester, r.t.link.try_again);
    expect(find.text(r.t.link.verify_title), findsOneWidget);
    expect(api.socialLinkCalls, ['code', 'code']);
  });

  // ── 12 ─────────────────────────────────────────────────────────────────
  testWidgets('12 · IdentityInUse (409) on verify: the in-use screen, nothing signed in', (tester) async {
    final api = FakeAuthApi()..nextLinkRequired = _offer();
    api.linkVerifyFailures.add(const ApiException(code: 'IdentityInUse', statusCode: 409));
    final r = await start(tester, api: api);
    await continueWith(tester, r);
    await tap(tester, r.t.common.continue_);
    await enterCode(tester, '123456');
    expect(find.text(r.t.link.p_inuse_title('Google')), findsOneWidget);
    expect(r.signedIn, isEmpty);
  });

  // ── 13 ─────────────────────────────────────────────────────────────────
  testWidgets('13 · Back from Found: Welcome again, nothing created', (tester) async {
    final r = await start(tester, api: FakeAuthApi()..nextLinkRequired = _offer());
    await continueWith(tester, r);
    expect(find.text(r.t.link.found_title), findsOneWidget);
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();

    expect(find.text(r.t.link.found_title), findsNothing);
    expect(r.state.route, AppRoutes.welcome);
    expect(r.api.socialLinkCalls, isEmpty);
    expect(r.signedIn, isEmpty);
  });

  // ── 14 ─────────────────────────────────────────────────────────────────
  testWidgets('14a · Arabic: scenario 3', (tester) async {
    final r = await start(tester, api: FakeAuthApi()..nextLinkRequired = _offer(), ar: true);
    expect(r.state.rtl, isTrue);
    await linkByCode(tester, r);
  });

  testWidgets('14b · Arabic: scenario 7', skip: _noApple, (tester) async {
    final r = await start(
      tester,
      api: FakeAuthApi()..nextLinkRequired = _offer(provider: 'apple', hidden: true),
      apple: _appleRelay,
      ar: true,
    );
    await hiddenEmailLink(tester, r);
  });

  testWidgets('14c · text 2.0: scenario 3 with no overflow', (tester) async {
    final r = await start(tester, api: FakeAuthApi()..nextLinkRequired = _offer(), textScale: 2);
    await linkByCode(tester, r);
    expect(tester.takeException(), isNull);
  });
}
