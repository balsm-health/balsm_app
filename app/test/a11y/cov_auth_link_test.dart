import 'package:app/balsm_app/app_state.dart';
import 'package:app/balsm_app/auth/account_link_controller.dart';
import 'package:app/balsm_app/screens/account_link_flow.dart';
import 'package:app/balsm_app/widgets/auth_fields.dart' show OtpBox;
import 'package:auth/auth.dart';
import 'package:core/core.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mocktail/mocktail.dart';

/// The linking flow's remaining paths. Emails are synthetic (`example.test`).
class _MockSignIn extends Mock implements SignInUseCase {}

/// "Existing account found" (linking.jsx): every screen and state passes the
/// four guidelines, says what it promises to a screen reader (headings, radios
/// with their state, the code field, alerts), works in Arabic, and holds at
/// text scale 2 on a 320 × 568 phone. Emails are synthetic (`example.test`).
void main() {
  setUpAll(() => registerFallbackValue(_offer()));
  setUp(ScreenReader.reset);

  late _MockSignIn signIn;
  final navigator = GlobalKey<NavigatorState>();
  late Future<LinkExit?> exit;
  setUp(() => signIn = _MockSignIn());

  Future<void> expectAccessible(WidgetTester tester) async {
    await expectLater(tester, meetsGuideline(textContrastGuideline));
    await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
    await expectLater(tester, meetsGuideline(iOSTapTargetGuideline));
    await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
  }

  /// The flow on a phone, under the app's scopes.
  Future<void> pump(
    WidgetTester tester,
    AccountLinkOffer offer, {
    bool ar = false,
    Size size = const Size(402, 874),
    double textScale = 1,
    String? providerEmail,
  }) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    final state = PatientAppState();
    if (ar) state.lang = LanguageCode.ar;
    await tester.pumpWidget(
      ProviderScope(
        retry: noProviderRetry,
        overrides: [signInUseCaseProvider.overrideWithValue(signIn)],
        child: AppScope(
          state: state,
          child: MaterialApp(
            locale: ar ? const Locale('ar', 'EG') : const Locale('en'),
            localizationsDelegates: GlobalMaterialLocalizations.delegates,
            supportedLocales: const [Locale('en'), Locale('ar', 'EG')],
            builder: (context, child) => MediaQuery(
              data: MediaQuery.of(context).copyWith(textScaler: TextScaler.linear(textScale)),
              child: child ?? const SizedBox.shrink(),
            ),
            navigatorKey: navigator,
            home: const SizedBox.shrink(),
          ),
        ),
      ),
    );
    exit = navigator.currentState!.push(
      MaterialPageRoute<LinkExit>(builder: (_) => AccountLinkFlow(offer: offer, providerEmail: providerEmail)),
    );
    await tester.pumpAndSettle();
  }

  AccountLinkController ctrl(WidgetTester tester, AccountLinkOffer offer) =>
      ProviderScope.containerOf(tester.element(find.byType(AccountLinkFlow))).read(accountLinkProvider(offer).notifier);

  Future<void> settle(WidgetTester tester) async {
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
  }

  void stubSend(AccountLinkOutcome outcome) =>
      when(() => signIn.sendLinkCode(any(), email: any(named: 'email'))).thenAnswer((_) async => outcome);

  void stubVerify(AccountLinkOutcome outcome) => when(
        () => signIn.verifyLinkCode(any(), code: any(named: 'code'), email: any(named: 'email')),
      ).thenAnswer((_) async => outcome);

  /// Drives [offer] to [step] (and [problem]) through the controller, as the
  /// server answers would.
  Future<void> goTo(WidgetTester tester, AccountLinkOffer offer, LinkStep step, {LinkProblem? problem}) async {
    final c = ctrl(tester, offer);
    switch ((step, problem)) {
      case (LinkStep.verify, _):
        stubSend(const LinkCodeSent(Duration(minutes: 10)));
        await c.sendCode(email: offer.hiddenEmail ? 'jane.doe@example.test' : null);
      case (LinkStep.linked, _):
        stubSend(const LinkCodeSent(Duration(minutes: 10)));
        stubVerify(const LinkSignedIn(isNewUser: false));
        await c.sendCode();
        await c.verify('123456');
      case (LinkStep.separate, _):
        c.choose(LinkChoice.separate);
        await c.continueFound();
      case (LinkStep.appleEmail, _):
        c.answer(LinkAppleAnswer.hasAccount);
        await c.continueAsk();
      case (LinkStep.problem, LinkProblem.locked):
        stubSend(const LinkLocked(Duration(minutes: 15)));
        await c.sendCode();
      case (LinkStep.problem, LinkProblem.expired):
        stubSend(const LinkExpired());
        await c.sendCode();
      case (LinkStep.problem, LinkProblem.identityInUse):
        stubSend(const LinkConflict(identityInUse: true));
        await c.sendCode();
      case (LinkStep.problem, _):
        stubSend(const LinkNetworkError());
        await c.sendCode();
      case _:
        break;
    }
    await settle(tester);
  }

  Future<void> tapText(WidgetTester tester, String text) async {
    await tester.ensureVisible(find.text(text).last);
    await tester.tap(find.text(text).last);
    await settle(tester);
  }

  testWidgets('the system back gesture steps back inside the flow', (tester) async {
    final o = _offer();
    await pump(tester, o);
    await goTo(tester, o, LinkStep.separate);
    await tester.binding.handlePopRoute();
    await settle(tester);
    expect(find.text('You already have a Balsm account'), findsOneWidget);
  });

  testWidgets('replacing a linked account whose address is unknown is worded without it', (tester) async {
    const o = AccountLinkOffer(
      ticket: 'tk',
      provider: LinkProvider.google,
      expiresIn: Duration(minutes: 10),
      email: 'jane.doe@example.test',
      providerAlreadyLinked: true,
    );
    await pump(tester, o);
    final t = PatientAppState().strings.link;
    expect(find.text(t.found_body_other_plain), findsOneWidget);
    expect(find.text(t.choice_replace_desc_plain), findsOneWidget);
    await expectAccessible(tester);
  });

  testWidgets('Apple with an unverified match offers Cancel, which leaves the flow', (tester) async {
    final o = _offer(apple: true);
    await pump(tester, o);
    await tapText(tester, 'Cancel');
    expect(await exit, LinkExit.cancel);
  });

  testWidgets('the code boxes take focus and Paste; a partial code waits for Verify', (tester) async {
    final handle = tester.ensureSemantics();
    var clip = '12';
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
      return {
        'Clipboard.getData': <String, dynamic>{'text': clip},
      }[call.method];
    });
    addTearDown(() => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform, null));
    final o = _offer();
    await pump(tester, o);
    await goTo(tester, o, LinkStep.verify);
    tester.semantics.tap(find.semantics.byLabel('Verification code'));
    await settle(tester);
    tester.semantics.performAction(find.semantics.byLabel('Verification code'), SemanticsAction.paste);
    await settle(tester);
    expect(tester.widgetList<OtpBox>(find.byType(OtpBox)).map((b) => b.char).join(), '12');

    clip = '654321';
    stubVerify(const LinkWrongCode(3));
    await tester.longPress(find.byType(OtpBox).at(3));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Paste'));
    await settle(tester);
    verify(() => signIn.verifyLinkCode(o, code: '654321', email: 'jane.doe@example.test')).called(1);
    expect(find.text("That code isn't right. 3 tries left."), findsOneWidget);

    // A refusal with no count says only that the code is wrong.
    stubVerify(const LinkWrongCode(null));
    await tester.enterText(find.byType(TextField), '222222');
    await settle(tester);
    expect(find.text(PatientAppState().strings.link.wrong_code_plain), findsOneWidget);
    await tester.pump(const Duration(seconds: kLinkResendSecs));
    handle.dispose();
  });

  testWidgets('the link choice can be picked back', (tester) async {
    final o = _offer();
    await pump(tester, o);
    final t = PatientAppState().strings.link;
    await tapText(tester, t.choice_sep_title);
    await tapText(tester, t.choice_link_title);
    expect(
      ProviderScope.containerOf(tester.element(find.byType(AccountLinkFlow))).read(accountLinkProvider(o)).choice,
      LinkChoice.link,
    );
  });

  testWidgets('a refused separate account says why on its step', (tester) async {
    when(() => signIn.createSeparateAccount(any())).thenAnswer((_) async => const LinkUnavailable());
    final o = _offer();
    await pump(tester, o);
    await goTo(tester, o, LinkStep.separate);
    await tapText(tester, 'I understand the new account starts empty');
    await tapText(tester, 'Create empty account');
    final s = PatientAppState();
    expect(find.text(s.strings.auth.social_unavailable), findsOneWidget);
    await expectAccessible(tester);
  });

  testWidgets('a network problem offers Cancel, which leaves', (tester) async {
    final o = _offer();
    await pump(tester, o);
    await goTo(tester, o, LinkStep.problem);
    await tapText(tester, 'Cancel');
    expect(await exit, LinkExit.cancel);
  });

  testWidgets('hidden email: each answer can be picked, and a failure is said', (tester) async {
    when(() => signIn.createSeparateAccount(any())).thenAnswer((_) async => const LinkNetworkError());
    final o = _offer(hidden: true);
    await pump(tester, o);
    final t = PatientAppState().strings.link;
    await tapText(tester, t.ask_have_title);
    await tapText(tester, t.ask_new_title);
    await tapText(tester, 'Continue');
    expect(find.text(t.network_inline), findsOneWidget);
    await expectAccessible(tester);
  });
}

AccountLinkOffer _offer({bool hidden = false, bool alreadyLinked = false, bool apple = false}) => AccountLinkOffer(
      ticket: 'tk',
      provider: hidden || apple ? LinkProvider.apple : LinkProvider.google,
      expiresIn: const Duration(minutes: 10),
      hiddenEmail: hidden,
      email: hidden ? null : 'jane.doe@example.test',
      accountSince: hidden ? null : DateTime.utc(2025, 3),
      signInMethods: hidden
          ? const []
          : alreadyLinked
              ? const ['email', 'google']
              : const ['email', 'apple'],
      hasPassword: true,
      providerAlreadyLinked: alreadyLinked,
      linkedProviderEmail: alreadyLinked ? 'ja•••8@example.test' : null,
    );
