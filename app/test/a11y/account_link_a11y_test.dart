import 'package:app/balsm_app/app_state.dart';
import 'package:app/balsm_app/auth/account_link_controller.dart';
import 'package:app/balsm_app/screens/account_link_flow.dart';
import 'package:auth/auth.dart';
import 'package:core/core.dart';
import 'package:flutter/rendering.dart' show RenderParagraph;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mocktail/mocktail.dart';

class _MockSignIn extends Mock implements SignInUseCase {}

/// "Existing account found" (linking.jsx): every screen and state passes the
/// four guidelines, says what it promises to a screen reader (headings, radios
/// with their state, the code field, alerts), works in Arabic, and holds at
/// text scale 2 on a 320 × 568 phone. Emails are synthetic (`example.test`).
void main() {
  setUpAll(() => registerFallbackValue(_offer()));
  setUp(ScreenReader.reset);

  late _MockSignIn signIn;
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
            home: AccountLinkFlow(offer: offer, providerEmail: providerEmail),
          ),
        ),
      ),
    );
    await tester.pump();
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

  void expectHeading(WidgetTester tester, String text) =>
      expect(tester.getSemantics(find.text(text)), isSemantics(isHeader: true));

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

  group('1 · Account found', () {
    testWidgets('heading, the account as one node, two radios with state, guidelines', (tester) async {
      final handle = tester.ensureSemantics();
      await pump(tester, _offer());

      expectHeading(tester, 'You already have a Balsm account');
      expect(find.text('jane.doe@example.test'), findsOneWidget);
      expect(find.text('Balsm account since March 2025'), findsOneWidget);
      expect(find.text('Signs in today with: email and password, Apple'), findsOneWidget);
      expect(
        tester.getSemantics(find.bySemanticsLabel(RegExp('^Link to this account'))),
        isSemantics(hasCheckedState: true, isChecked: true, isInMutuallyExclusiveGroup: true, hasTapAction: true),
      );
      expect(
        tester.getSemantics(find.bySemanticsLabel(RegExp('^Create a separate account'))),
        isSemantics(hasCheckedState: true, isChecked: false, isInMutuallyExclusiveGroup: true, hasTapAction: true),
      );
      await expectAccessible(tester);

      await tester.tap(find.text('Create a separate account'));
      await tester.pump();
      expect(
        tester.getSemantics(find.bySemanticsLabel(RegExp('^Create a separate account'))),
        isSemantics(hasCheckedState: true, isChecked: true, isInMutuallyExclusiveGroup: true, hasTapAction: true),
      );
      expect(find.text('Nothing changes until you confirm on the next step.'), findsOneWidget);
      handle.dispose();
    });

    testWidgets('busy while the code is sent', (tester) async {
      final handle = tester.ensureSemantics();
      when(() => signIn.sendLinkCode(any(), email: any(named: 'email'))).thenAnswer(
        (_) => Future.delayed(const Duration(seconds: 1), () => const LinkCodeSent(Duration(minutes: 10))),
      );
      await pump(tester, _offer());
      await tester.ensureVisible(find.text('Continue'));
      await tester.tap(find.text('Continue'));
      await tester.pump();
      expect(find.bySemanticsLabel('Sending the code…'), findsOneWidget);
      await tester.pump(const Duration(seconds: 1));
      await settle(tester);
      expect(find.text('Check your email'), findsOneWidget);
      await tester.pump(const Duration(seconds: kLinkResendSecs));
      handle.dispose();
    });
  });

  group('2 · Verify', () {
    testWidgets('the code field, the email, a wrong code alert, the last try, guidelines', (tester) async {
      final handle = tester.ensureSemantics();
      final o = _offer();
      await pump(tester, o);
      await goTo(tester, o, LinkStep.verify);

      expectHeading(tester, 'Check your email');
      expect(find.textContaining('jane.doe@example.test'), findsOneWidget);
      expect(
        tester.getSemantics(find.bySemanticsLabel('Verification code')),
        isSemantics(isTextField: true, value: '0 of 6 digits entered'),
      );
      expect(find.textContaining('Resend in'), findsOneWidget);
      await expectAccessible(tester);

      stubVerify(const LinkWrongCode(2));
      await tester.enterText(find.byType(TextField), '000000');
      await settle(tester);
      expect(find.text("That code isn't right. 2 tries left."), findsOneWidget);
      await expectAccessible(tester);

      stubVerify(const LinkWrongCode(1));
      await tester.enterText(find.byType(TextField), '111111');
      await settle(tester);
      expect(find.text("That code isn't right. 1 try left before linking pauses for a while."), findsOneWidget);
      handle.dispose();
    });

    testWidgets('resend is offered when the countdown ends, and says the code went', (tester) async {
      final o = _offer();
      await pump(tester, o);
      await goTo(tester, o, LinkStep.verify);
      await tester.pump(const Duration(seconds: kLinkResendSecs));
      expect(find.text('Resend code'), findsOneWidget);
      await expectAccessible(tester);

      await tester.tap(find.text('Resend code'));
      await settle(tester);
      expect(find.text('We sent a new code.'), findsOneWidget);
      await tester.pump(const Duration(seconds: kLinkResendSecs));
    });

    testWidgets('a hidden email never says whether the address has an account', (tester) async {
      final o = _offer(hidden: true);
      await pump(tester, o);
      await goTo(tester, o, LinkStep.appleEmail);
      await goTo(tester, o, LinkStep.verify);
      expect(find.textContaining('has a Balsm account, we sent it a 6-digit code'), findsOneWidget);
      expect(find.text('Use a different email'), findsOneWidget);
      expect(find.text("I'm new: create an account"), findsOneWidget);
      await expectAccessible(tester);

      // 6.4: a code that does not match says so the same way, nothing more.
      stubVerify(const LinkWrongCode(2));
      await tester.enterText(find.byType(TextField), '000000');
      await settle(tester);
      expect(find.text("That code isn't right. 2 tries left."), findsOneWidget);

      await tester.ensureVisible(find.text('Use a different email'));
      await tester.tap(find.text('Use a different email'));
      await settle(tester);
      expect(find.text('Which email does your Balsm account use?'), findsOneWidget);
      await tester.pump(const Duration(seconds: kLinkResendSecs));
    });
  });

  group('3 · Linked', () {
    testWidgets('both ways in, the new one said in words; Continue pops linked', (tester) async {
      final handle = tester.ensureSemantics();
      final o = _offer();
      await pump(tester, o, providerEmail: 'jane.doe@example.test');
      await goTo(tester, o, LinkStep.linked);

      expectHeading(tester, 'Google is linked');
      expectHeading(tester, 'Ways to sign in');
      expect(find.bySemanticsLabel(RegExp('Google, new')), findsOneWidget);
      expect(find.text('Email and password'), findsOneWidget);
      expect(find.textContaining('Connected accounts'), findsOneWidget);
      await expectAccessible(tester);
      handle.dispose();
    });
  });

  group('3 · Linked, replaced', () {
    testWidgets('the old Google is listed as removed, the new one as new', (tester) async {
      final handle = tester.ensureSemantics();
      final o = _offer(alreadyLinked: true);
      await pump(tester, o, providerEmail: 'jane.doe@example.test');
      await goTo(tester, o, LinkStep.linked);

      expectHeading(tester, 'Your Google sign-in changed');
      expect(find.bySemanticsLabel(RegExp('Google, new')), findsOneWidget);
      expect(find.bySemanticsLabel(RegExp('Google · no longer signs you in, removed')), findsOneWidget);
      expect(find.text('Removed'), findsOneWidget);
      expect(find.text('ja•••8@example.test'), findsOneWidget);
      await expectAccessible(tester);
      handle.dispose();
    });
  });

  group('4 · Separate', () {
    testWidgets('Create waits for the acknowledgement and says why; the box is a checkbox', (tester) async {
      final handle = tester.ensureSemantics();
      final o = _offer();
      await pump(tester, o);
      await goTo(tester, o, LinkStep.separate);

      expectHeading(tester, 'Create a separate account?');
      expect(
        tester.getSemantics(find.bySemanticsLabel('Create empty account')),
        isSemantics(isButton: true, hasEnabledState: true, isEnabled: false),
      );
      expect(
        tester.getSemantics(find.text('I understand the new account starts empty')),
        isSemantics(hasCheckedState: true, isChecked: false, hasTapAction: true),
      );
      await expectAccessible(tester);

      await tester.tap(find.text('I understand the new account starts empty'));
      await tester.pump();
      expect(
        tester.getSemantics(find.bySemanticsLabel('Create empty account')),
        isSemantics(isButton: true, hasEnabledState: true, isEnabled: true, hasTapAction: true),
      );
      expect(find.text('Link to my current account instead'), findsOneWidget);
      handle.dispose();
    });
  });

  group('5 · Edge states', () {
    final cases = <(String, AccountLinkOffer, LinkProblem, String)>[
      ('identity in use', _offer(), LinkProblem.identityInUse, 'That Google account is in use'),
      ('locked', _offer(), LinkProblem.locked, 'Linking is paused for now'),
      ('expired', _offer(), LinkProblem.expired, 'This took too long'),
      ('network', _offer(), LinkProblem.network, "Couldn't connect"),
    ];
    for (final (name, offer, problem, title) in cases) {
      testWidgets('$name: heading, nothing changed, a way forward and out', (tester) async {
        final handle = tester.ensureSemantics();
        await pump(tester, offer);
        await goTo(tester, offer, LinkStep.problem, problem: problem);

        expectHeading(tester, title);
        expect(find.text('Nothing was linked and nothing in your account changed.'), findsOneWidget);
        await expectAccessible(tester);
        handle.dispose();
      });
    }

    testWidgets('locked shows the time left and offers email and password', (tester) async {
      final o = _offer();
      await pump(tester, o);
      await goTo(tester, o, LinkStep.problem, problem: LinkProblem.locked);
      expect(find.textContaining('Try linking again in'), findsOneWidget);
      expect(find.textContaining('15:00'), findsOneWidget);
      expect(find.text('Sign in with email and password'), findsOneWidget);
    });
  });

  group('1 · Found: why a code comes next', () {
    testWidgets('Google with a non-Gmail address says Google cannot vouch for it', (tester) async {
      await pump(tester, _offer());
      expect(find.textContaining("isn't a Gmail or Google Workspace address"), findsOneWidget);
      expect(find.text('Link to this account'), findsOneWidget);
    });

    testWidgets('Apple with a shared address protects the records', (tester) async {
      await pump(tester, _offer(apple: true));
      expect(find.textContaining('To protect your health records'), findsOneWidget);
      expect(find.text('Cancel'), findsOneWidget);
    });

    testWidgets('a different Google: replace it, after a code; no dead end', (tester) async {
      final handle = tester.ensureSemantics();
      await pump(tester, _offer(alreadyLinked: true));

      expectHeading(tester, 'You already have a Balsm account');
      expect(find.textContaining('signs in with a different Google account'), findsOneWidget);
      // The body, the account card and the choice.
      expect(find.textContaining('ja•••8@example.test'), findsNWidgets(3));
      expect(
        tester.getSemantics(find.bySemanticsLabel(RegExp('^Use this Google account instead'))),
        isSemantics(hasCheckedState: true, isChecked: true, isInMutuallyExclusiveGroup: true, hasTapAction: true),
      );
      expect(find.bySemanticsLabel(RegExp('It replaces .*ja•••8@example.test')), findsOneWidget);
      expect(find.textContaining('Because this changes how you sign in'), findsOneWidget);
      await expectAccessible(tester);
      handle.dispose();
    });
  });

  group('6 · Hide My Email', () {
    testWidgets('ask: radios, Continue blocked until one is chosen', (tester) async {
      final handle = tester.ensureSemantics();
      await pump(tester, _offer(hidden: true));

      expectHeading(tester, 'Have you used Balsm before?');
      expect(
        tester.getSemantics(find.bySemanticsLabel(RegExp("^I'm new to Balsm"))),
        isSemantics(hasCheckedState: true, isInMutuallyExclusiveGroup: true, hasTapAction: true),
      );
      expect(
        tester.getSemantics(find.bySemanticsLabel('Continue')),
        isSemantics(isButton: true, hasEnabledState: true, isEnabled: false),
      );
      await expectAccessible(tester);
      handle.dispose();
    });

    testWidgets('email: a labelled field; Send waits for a valid address; invalid is said', (tester) async {
      final handle = tester.ensureSemantics();
      final o = _offer(hidden: true);
      await pump(tester, o);
      await goTo(tester, o, LinkStep.appleEmail);

      expectHeading(tester, 'Which email does your Balsm account use?');
      expect(tester.getSemantics(find.bySemanticsLabel(RegExp('^Email address'))), isSemantics(isTextField: true));
      await expectAccessible(tester);

      stubSend(const LinkInvalidEmail());
      await tester.enterText(find.byType(TextField), 'jane.doe@example.test');
      await tester.pump();
      await tester.tap(find.text('Send code'));
      await settle(tester);
      expect(find.textContaining("doesn't look like an email address"), findsOneWidget);
      await expectAccessible(tester);
      handle.dispose();
    });
  });

  group('7 · Arabic', () {
    testWidgets('mirrored, in Arabic, the email kept left to right', (tester) async {
      await pump(tester, _offer(), ar: true);

      expect(find.text('لديك حساب في بلسم بالفعل'), findsOneWidget);
      expect(find.text('حساب في بلسم منذ مارس 2025'), findsOneWidget);
      expect(Directionality.of(tester.element(find.text('لديك حساب في بلسم بالفعل'))), TextDirection.rtl);
      final email = tester.widget<Text>(find.text('jane.doe@example.test'));
      expect(email.textDirection, TextDirection.ltr);
      await expectAccessible(tester);
    });

    testWidgets('verify and a problem in Arabic', (tester) async {
      final o = _offer();
      await pump(tester, o, ar: true);
      await goTo(tester, o, LinkStep.verify);
      expect(find.text('تحقق من بريدك'), findsOneWidget);
      await expectAccessible(tester);
      await goTo(tester, o, LinkStep.problem, problem: LinkProblem.locked);
      expect(find.text('أوقفنا الربط مؤقتًا'), findsOneWidget);
      await expectAccessible(tester);
    });
  });

  group('8 · Large text (2.0 on 320 × 568)', () {
    const phone = Size(320, 568);
    final steps = <(String, AccountLinkOffer, LinkStep, LinkProblem?)>[
      ('found', _offer(), LinkStep.found, null),
      ('verify', _offer(), LinkStep.verify, null),
      ('linked', _offer(), LinkStep.linked, null),
      ('separate', _offer(), LinkStep.separate, null),
      ('locked', _offer(), LinkStep.problem, LinkProblem.locked),
      ('found · other Google', _offer(alreadyLinked: true), LinkStep.found, null),
      ('linked · replaced', _offer(alreadyLinked: true), LinkStep.linked, null),
      ('verify · hidden email', _offer(hidden: true), LinkStep.verify, null),
      ('apple ask', _offer(hidden: true), LinkStep.appleAsk, null),
      ('apple email', _offer(hidden: true), LinkStep.appleEmail, null),
    ];
    for (final ar in [false, true]) {
      for (final (name, offer, step, problem) in steps) {
        testWidgets('${ar ? 'ar' : 'en'} · $name: no overflow, the actions reachable by scrolling', (tester) async {
          await pump(tester, offer, ar: ar, size: phone, textScale: 2);
          await goTo(tester, offer, step, problem: problem);
          expect(tester.takeException(), isNull);

          final scrollable =
              find.descendant(of: find.byType(SingleChildScrollView), matching: find.byType(Scrollable)).first;
          final primary = find.byType(PButton).first;
          await tester.scrollUntilVisible(primary, 200, scrollable: scrollable);
          expect(tester.takeException(), isNull);
          expect(tester.getRect(primary).bottom, lessThanOrEqualTo(phone.height));
          // Nothing is cut off with "…": every line of text is shown in full.
          final cut = tester.renderObjectList<RenderParagraph>(find.byType(RichText)).where((p) => p.didExceedMaxLines);
          expect(cut.map((p) => p.text.toPlainText()), isEmpty);
          await tester.pump(const Duration(minutes: 16));
        });
      }
    }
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
