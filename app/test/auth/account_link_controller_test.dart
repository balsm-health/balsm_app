import 'package:app/balsm_app/auth/account_link_controller.dart';
import 'package:auth/auth.dart';
import 'package:core/core.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';

class _MockSignIn extends Mock implements SignInUseCase {}

/// "Existing account found" as state transitions: which step each answer from
/// the server leads to. Emails are synthetic (`example.test`).
void main() {
  setUpAll(() => registerFallbackValue(_offer()));

  late _MockSignIn signIn;
  late ProviderContainer container;

  setUp(() {
    signIn = _MockSignIn();
    container = ProviderContainer(retry: noProviderRetry, overrides: [signInUseCaseProvider.overrideWithValue(signIn)]);
    addTearDown(container.dispose);
  });

  AccountLinkController ctrl(AccountLinkOffer o) {
    container.listen(accountLinkProvider(o), (_, __) {});
    return container.read(accountLinkProvider(o).notifier);
  }

  AccountLinkState st(AccountLinkOffer o) => container.read(accountLinkProvider(o));

  void stubSend(AccountLinkOutcome outcome) =>
      when(() => signIn.sendLinkCode(any(), email: any(named: 'email'))).thenAnswer((_) async => outcome);

  void stubVerify(AccountLinkOutcome outcome) => when(
        () => signIn.verifyLinkCode(any(), code: any(named: 'code'), email: any(named: 'email')),
      ).thenAnswer((_) async => outcome);

  void stubSeparate(AccountLinkOutcome outcome) =>
      when(() => signIn.createSeparateAccount(any())).thenAnswer((_) async => outcome);

  group('where the flow opens', () {
    test('email match → Found, link preselected', () {
      final o = _offer();
      ctrl(o);
      expect(st(o).step, LinkStep.found);
      expect(st(o).choice, LinkChoice.link);
    });

    test('hidden email → "Have you used Balsm before?"', () {
      final o = _offer(hidden: true);
      ctrl(o);
      expect(st(o).step, LinkStep.appleAsk);
    });

    test('a different Google already linked → Found, to replace it (no dead end)', () {
      final o = _offer(alreadyLinked: true);
      ctrl(o);
      expect(st(o).step, LinkStep.found);
      expect(LinkReason.of(o), LinkReason.other);
      expect(LinkReason.of(_offer()), LinkReason.unverified);
      expect(LinkReason.of(_offer(hidden: true)), LinkReason.apple);
    });
  });

  group('Found', () {
    test('Continue with Link sends the code and opens Verify with the resend countdown', () async {
      final o = _offer();
      stubSend(const LinkCodeSent(Duration(minutes: 10)));
      await ctrl(o).continueFound();
      expect(st(o).step, LinkStep.verify);
      expect(st(o).codeEmail, 'jane.doe@example.test');
      expect(st(o).resendSecs, kLinkResendSecs);
      expect(st(o).busy, isFalse);
    });

    test('Continue with Separate explains first; nothing is sent', () async {
      final o = _offer();
      final c = ctrl(o)..choose(LinkChoice.separate);
      await c.continueFound();
      expect(st(o).step, LinkStep.separate);
      verifyNever(() => signIn.sendLinkCode(any(), email: any(named: 'email')));
    });

    test('no connection → the network problem; Try again resends; Back returns to Found', () async {
      final o = _offer();
      stubSend(const LinkNetworkError());
      final c = ctrl(o);
      await c.continueFound();
      expect(st(o).problem, LinkProblem.network);
      c.back();
      expect(st(o).step, LinkStep.found);

      stubSend(const LinkCodeSent(Duration(minutes: 10)));
      await c.retry();
      expect(st(o).step, LinkStep.verify);
    });

    test('a code sent moments ago (429) still opens Verify, counting down Retry-After', () async {
      final o = _offer();
      stubSend(const LinkRateLimited(Duration(seconds: 18)));
      await ctrl(o).continueFound();
      expect(st(o).step, LinkStep.verify);
      expect(st(o).resendSecs, 18);
    });

    test('Back cancels the flow', () {
      final o = _offer();
      ctrl(o).back();
      expect(st(o).exit, LinkExit.cancel);
    });
  });

  group('Verify', () {
    Future<AccountLinkController> atVerify(AccountLinkOffer o) async {
      stubSend(const LinkCodeSent(Duration(minutes: 10)));
      final c = ctrl(o);
      await c.continueFound();
      return c;
    }

    test('the right code → Linked', () async {
      final o = _offer();
      final c = await atVerify(o);
      stubVerify(const LinkSignedIn(isNewUser: false));
      expect(await c.verify('123456'), isTrue);
      expect(st(o).step, LinkStep.linked);
    });

    test('a wrong code stays on Verify with the tries left', () async {
      final o = _offer();
      final c = await atVerify(o);
      stubVerify(const LinkWrongCode(2));
      expect(await c.verify('000000'), isFalse);
      expect(st(o).step, LinkStep.verify);
      expect(st(o).wrongCode, isTrue);
      expect(st(o).attemptsLeft, 2);
    });

    test('the third wrong code (423) → paused, counting down Retry-After', () async {
      final o = _offer();
      final c = await atVerify(o);
      stubVerify(const LinkLocked(Duration(minutes: 15)));
      await c.verify('000000');
      expect(st(o).problem, LinkProblem.locked);
      expect(st(o).lockSecs, 900);
    });

    test('410 → expired; 409 → the conflict problems', () async {
      final o = _offer();
      final c = await atVerify(o);
      stubVerify(const LinkExpired());
      await c.verify('123456');
      expect(st(o).problem, LinkProblem.expired);

      final o2 = _offer();
      final c2 = await atVerify(o2);
      stubVerify(const LinkConflict(identityInUse: true));
      await c2.verify('123456');
      expect(st(o2).problem, LinkProblem.identityInUse);
    });

    test('a different Google: the right code replaces it and opens Linked', () async {
      final o = _offer(alreadyLinked: true);
      final c = await atVerify(o);
      stubVerify(const LinkSignedIn(isNewUser: false));
      expect(await c.verify('123456'), isTrue);
      expect(st(o).step, LinkStep.linked);
    });

    test('an older server refusing with ProviderAlreadyLinked → the in-use problem', () async {
      final o = _offer(alreadyLinked: true);
      final c = await atVerify(o);
      stubVerify(const LinkConflict(identityInUse: false));
      await c.verify('123456');
      expect(st(o).problem, LinkProblem.identityInUse);
    });

    test('no connection stays on Verify with an inline error', () async {
      final o = _offer();
      final c = await atVerify(o);
      stubVerify(const LinkNetworkError());
      await c.verify('123456');
      expect(st(o).step, LinkStep.verify);
      expect(st(o).inlineError, LinkInlineError.network);
    });

    test('Resend waits for the countdown, then says a new code was sent', () async {
      final o = _offer();
      final c = await atVerify(o);
      await c.resend();
      verify(() => signIn.sendLinkCode(any(), email: any(named: 'email'))).called(1);

      // As if the 30 seconds had passed.
      container.read(accountLinkProvider(o).notifier).state = st(o).copyWith(resendSecs: 0);
      await c.resend();
      expect(st(o).resent, isTrue);
      expect(st(o).resendSecs, kLinkResendSecs);
    });

    test('Back returns to Found', () async {
      final o = _offer();
      final c = await atVerify(o);
      c.back();
      expect(st(o).step, LinkStep.found);
    });
  });

  group('Separate', () {
    test('Create exits with separate; Link instead sends the code', () async {
      final o = _offer();
      stubSeparate(const LinkSignedIn(isNewUser: true));
      final c = ctrl(o)..choose(LinkChoice.separate);
      await c.continueFound();
      c.setAck(ack: true);
      await c.createSeparate();
      expect(st(o).exit, LinkExit.separate);

      final o2 = _offer();
      stubSend(const LinkCodeSent(Duration(minutes: 10)));
      final c2 = ctrl(o2)..choose(LinkChoice.separate);
      await c2.continueFound();
      await c2.linkInstead();
      expect(st(o2).step, LinkStep.verify);
      expect(st(o2).choice, LinkChoice.link);
    });

    test('404 says unavailable on the step', () async {
      final o = _offer();
      stubSeparate(const LinkUnavailable());
      await ctrl(o).createSeparate();
      expect(st(o).inlineError, LinkInlineError.unavailable);
      expect(st(o).exit, isNull);
    });
  });

  group('Hide My Email', () {
    test('new → a separate account at once', () async {
      final o = _offer(hidden: true);
      stubSeparate(const LinkSignedIn(isNewUser: true));
      final c = ctrl(o)..answer(LinkAppleAnswer.newHere);
      await c.continueAsk();
      expect(st(o).exit, LinkExit.separate);
    });

    test('has an account → the email; the code goes to the typed address and Verify opens', () async {
      final o = _offer(hidden: true);
      stubSend(const LinkCodeSent(Duration(minutes: 10)));
      final c = ctrl(o)..answer(LinkAppleAnswer.hasAccount);
      await c.continueAsk();
      expect(st(o).step, LinkStep.appleEmail);

      await c.sendCode(email: 'jane.doe@example.test');
      verify(() => signIn.sendLinkCode(o, email: 'jane.doe@example.test')).called(1);
      expect(st(o).step, LinkStep.verify);
      expect(st(o).codeEmail, 'jane.doe@example.test');

      c.back();
      expect(st(o).step, LinkStep.appleEmail);
      c.back();
      expect(st(o).step, LinkStep.appleAsk);
    });

    test('400 InvalidEmail stays on the email step', () async {
      final o = _offer(hidden: true);
      stubSend(const LinkInvalidEmail());
      final c = ctrl(o)..answer(LinkAppleAnswer.hasAccount);
      await c.continueAsk();
      await c.sendCode(email: 'not-an-email');
      expect(st(o).step, LinkStep.appleEmail);
      expect(st(o).inlineError, LinkInlineError.invalidEmail);
      c.clearInlineError();
      expect(st(o).inlineError, isNull);
    });
  });
}

AccountLinkOffer _offer({bool hidden = false, bool alreadyLinked = false}) => AccountLinkOffer(
      ticket: 'tk',
      provider: hidden ? LinkProvider.apple : LinkProvider.google,
      expiresIn: const Duration(minutes: 10),
      hiddenEmail: hidden,
      email: hidden ? null : 'jane.doe@example.test',
      accountSince: DateTime.utc(2025, 3),
      signInMethods: const ['email'],
      hasPassword: true,
      providerAlreadyLinked: alreadyLinked,
      linkedProviderEmail: alreadyLinked ? 'ja•••8@example.test' : null,
    );
