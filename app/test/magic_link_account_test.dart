import 'package:app/balsm_app/i18n/strings_ar.i69n.dart' as ar;
import 'package:app/balsm_app/routes.dart';
import 'package:auth/auth.dart';
import 'package:core/core.dart';
import 'package:disclosure/disclosure.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';

import 'support/cov_shell_harness.dart';

class _SignIn extends Mock implements SignInUseCase {}

class _SignOut extends Mock implements SignOutUseCase {}

class _Disclosure extends Mock implements DisclosureDao {}

/// A sign-in link opened on a device that already holds an account.
void main() {
  late _SignIn signIn;
  late _SignOut signOut;
  late _Disclosure disclosure;
  late FakeSecureStorage storage;

  setUpAll(() => registerFallbackValue(const DisclosureId.value('any')));

  setUp(() {
    signIn = _SignIn();
    signOut = _SignOut();
    disclosure = _Disclosure();
    storage = FakeSecureStorage();
    when(() => signIn.verifyMagicLink(token: any(named: 'token')))
        .thenAnswer((_) async => AppResult.success(const SignInSuccess()));
    when(() => signOut.call()).thenAnswer((_) async => AppResult.success(null));
    when(() => disclosure.watchAcceptance(any(), any())).thenAnswer((_) => Stream.error(StateError('closed')));
  });

  Future<ShellApp> pump(WidgetTester tester, {String route = AppRoutes.app}) => pumpShell(
        tester,
        route: route,
        overrides: [
          signInUseCaseProvider.overrideWithValue(signIn),
          signOutUseCaseProvider.overrideWithValue(signOut),
          disclosureDaoProvider.overrideWithValue(disclosure),
          secureStorageProvider.overrideWithValue(storage),
        ],
      );

  Future<void> openLink(WidgetTester tester, ShellApp app, [String token = 'one']) async {
    app.links.add(Uri.parse('balsm://auth/link?t=$token'));
    await frames(tester);
  }

  void verifyNotRedeemed() => verifyNever(() => signIn.verifyMagicLink(token: any(named: 'token')));

  group('a device-only account', () {
    setUp(() async {
      await storage.writeToken('balsm.user_id', 'device-id');
      await storage.writeToken(kAccountModeKey, AccountMode.deviceOnly.wire);
    });

    testWidgets('open: the link is not redeemed', (tester) async {
      final app = await pump(tester);
      await openLink(tester, app);
      verifyNotRedeemed();
      await unmountShell(tester);
    });

    testWidgets('open: the go-online sheet opens', (tester) async {
      final app = await pump(tester);
      await openLink(tester, app);
      expect(find.text(app.state.strings.offline.go_help), findsOneWidget);
      await unmountShell(tester);
    });

    testWidgets('a second link does not open a second sheet', (tester) async {
      final app = await pump(tester);
      await openLink(tester, app);
      await openLink(tester, app, 'two');
      expect(find.text(app.state.strings.offline.go_help), findsOneWidget);
      await unmountShell(tester);
    });

    void testsWaitingAt(String route) {
      testWidgets('at $route: the link is not redeemed', (tester) async {
        final app = await pump(tester, route: route);
        await openLink(tester, app);
        verifyNotRedeemed();
        await unmountShell(tester);
      });

      testWidgets('at $route: the patient is told about going online', (tester) async {
        final app = await pump(tester, route: route);
        await openLink(tester, app);
        expect(find.text(app.state.strings.auth.link_device_only), findsOneWidget);
        await unmountShell(tester);
      });

      testWidgets('at $route: the screen stays', (tester) async {
        final app = await pump(tester, route: route);
        await openLink(tester, app);
        expect(app.state.route, route);
        await unmountShell(tester);
      });
    }

    [AppRoutes.unlock, AppRoutes.mergeOrDiscard].forEach(testsWaitingAt);
  });

  group('someone signed in', () {
    setUp(() async {
      await storage.writeToken('balsm.user_id', 'online-id');
      await storage.writeToken('balsm.refresh_token', 'refresh');
      await storage.writeToken(kAccountModeKey, AccountMode.online.wire);
    });

    testWidgets('is asked before the link is redeemed', (tester) async {
      final app = await pump(tester);
      await openLink(tester, app);
      expect(find.text(app.state.strings.auth.link_switch_title), findsOneWidget);
      verifyNotRedeemed();
      await unmountShell(tester);
    });

    testWidgets('is asked from stored state, before the screen knows', (tester) async {
      final app = await pump(tester, route: AppRoutes.welcome);
      await openLink(tester, app);
      expect(find.text(app.state.strings.auth.link_switch_title), findsOneWidget);
      await unmountShell(tester);
    });

    testWidgets('Cancel does not redeem', (tester) async {
      final app = await pump(tester);
      await openLink(tester, app);
      await tester.tap(find.text(app.state.strings.common.cancel));
      await frames(tester);
      verifyNotRedeemed();
      await unmountShell(tester);
    });

    testWidgets('Cancel stays signed in', (tester) async {
      final app = await pump(tester);
      await openLink(tester, app);
      await tester.tap(find.text(app.state.strings.common.cancel));
      await frames(tester);
      verifyNever(() => signOut.call());
      await unmountShell(tester);
    });

    testWidgets('Sign in signs out first, then redeems', (tester) async {
      final app = await pump(tester);
      await openLink(tester, app);
      await tester.tap(find.text(app.state.strings.auth.pw_signin));
      await frames(tester);
      verifyInOrder([() => signOut.call(), () => signIn.verifyMagicLink(token: 'one')]);
      await unmountShell(tester);
    });

    testWidgets('a sign-out that failed does not redeem', (tester) async {
      when(() => signOut.call()).thenAnswer((_) async => AppResult.failure(const StorageFailure()));
      final app = await pump(tester);
      await openLink(tester, app);
      await tester.tap(find.text(app.state.strings.auth.pw_signin));
      await frames(tester);
      verifyNotRedeemed();
      await unmountShell(tester);
    });

    testWidgets('the question meets the accessibility guidelines', (tester) async {
      final handle = tester.ensureSemantics();
      final app = await pump(tester);
      await openLink(tester, app);
      await expectGuidelines(tester);
      handle.dispose();
      await unmountShell(tester);
    });

    testWidgets('the question is asked in Arabic', (tester) async {
      final app = await pump(tester);
      app.state.setLang(LanguageCode.ar);
      await frames(tester);
      await openLink(tester, app);
      expect(find.text(const ar.Strings_ar().auth.link_switch_title), findsOneWidget);
      await unmountShell(tester);
    });
  });

  testWidgets('nobody signed in: the link is redeemed without a question', (tester) async {
    final app = await pump(tester, route: AppRoutes.welcome);
    await openLink(tester, app);
    verify(() => signIn.verifyMagicLink(token: 'one')).called(1);
    await unmountShell(tester);
  });
}
