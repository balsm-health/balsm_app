import 'package:auth/auth.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show NotifierProviderFamily;

import 'auth_flow_controllers.dart' show Countdown;

/// The screens of "existing account found" (linking.jsx `LnFlow`).
enum LinkStep {
  /// The email has an account: link it (recommended) or start a separate one.
  found,

  /// Apple's Hide My Email: "Have you used Balsm before?"
  appleAsk,

  /// Hide My Email, has an account: which email it uses.
  appleEmail,

  /// The emailed six-digit code.
  verify,

  /// Linked and signed in.
  linked,

  /// Confirm a separate, empty account.
  separate,

  /// Linking cannot go ahead ([AccountLinkState.problem] says why).
  problem,
}

/// Why linking stopped. Each one says nothing was changed.
enum LinkProblem {
  /// This provider account signs in to another Balsm account (or an older
  /// server refused to replace the account's other one of this provider).
  identityInUse,

  /// Three wrong codes: linking paused for a while.
  locked,

  /// The ten minutes ran out.
  expired,

  /// The code could not be sent.
  network,
}

/// Why Found asks before linking, which sets its copy (linking.jsx `lnReason`).
enum LinkReason {
  /// Google with an address it cannot vouch for (not Gmail or Workspace).
  unverified,

  /// Apple with a shared address.
  apple,

  /// The account already has a different Google: linking replaces it.
  other;

  static LinkReason of(AccountLinkOffer offer) => offer.provider == LinkProvider.apple
      ? apple
      : offer.providerAlreadyLinked
          ? other
          : unverified;
}

/// What to do on Found.
enum LinkChoice { link, separate }

/// The answer to "Have you used Balsm before?".
enum LinkAppleAnswer { newHere, hasAccount }

/// A refusal shown on the step itself rather than on the problem screen.
enum LinkInlineError { network, invalidEmail, unavailable }

/// How the flow ended; the flow screen pops with it.
enum LinkExit {
  /// Linked and signed in to the existing account.
  linked,

  /// A separate account was created and signed in.
  separate,

  /// Backed out: nothing changed.
  cancel,

  /// Start over with the provider (expired, or another provider account).
  restart,

  /// Sign in with email and password instead.
  passwordSignIn,
}

/// The server allows one code per 30 seconds.
const kLinkResendSecs = 30;

/// Marks a `copyWith` argument that was not passed, so a nullable field can
/// still be set to null on purpose.
const Object _unset = Object();

@immutable
class AccountLinkState {
  const AccountLinkState({
    required this.offer,
    required this.step,
    this.problem,
    this.choice = LinkChoice.link,
    this.appleAnswer,
    this.ack = false,
    this.busy = false,
    this.codeEmail,
    this.wrongCode = false,
    this.attemptsLeft,
    this.resendSecs = 0,
    this.resent = false,
    this.lockSecs = 0,
    this.inlineError,
    this.exit,
  });

  /// Where the flow opens: a hidden email asks first; anything else shows the
  /// account found (also when it has a different Google, which linking replaces).
  factory AccountLinkState.start(AccountLinkOffer offer) =>
      AccountLinkState(offer: offer, step: offer.hiddenEmail ? LinkStep.appleAsk : LinkStep.found);

  final AccountLinkOffer offer;
  final LinkStep step;
  final LinkProblem? problem;
  final LinkChoice choice;
  final LinkAppleAnswer? appleAnswer;

  /// "I understand the new account starts empty" — Create waits for it.
  final bool ack;

  /// A call is running; every action waits.
  final bool busy;

  /// Where the code went: the account's email, or the one typed for a hidden
  /// email (which may have no account; the copy stays neutral).
  final String? codeEmail;

  /// The last code was wrong.
  final bool wrongCode;

  /// Tries left after a wrong code, when the server said.
  final int? attemptsLeft;

  /// Seconds before Resend is offered.
  final int resendSecs;

  /// A new code was sent from the Verify screen.
  final bool resent;

  /// Seconds left of a lock.
  final int lockSecs;
  final LinkInlineError? inlineError;

  /// Set when the flow finished on its own (a separate account was created).
  final LinkExit? exit;

  AccountLinkState copyWith({
    LinkStep? step,
    Object? problem = _unset,
    LinkChoice? choice,
    Object? appleAnswer = _unset,
    bool? ack,
    bool? busy,
    Object? codeEmail = _unset,
    bool? wrongCode,
    Object? attemptsLeft = _unset,
    int? resendSecs,
    bool? resent,
    int? lockSecs,
    Object? inlineError = _unset,
    Object? exit = _unset,
  }) =>
      AccountLinkState(
        offer: offer,
        step: step ?? this.step,
        problem: identical(problem, _unset) ? this.problem : problem as LinkProblem?,
        choice: choice ?? this.choice,
        appleAnswer: identical(appleAnswer, _unset) ? this.appleAnswer : appleAnswer as LinkAppleAnswer?,
        ack: ack ?? this.ack,
        busy: busy ?? this.busy,
        codeEmail: identical(codeEmail, _unset) ? this.codeEmail : codeEmail as String?,
        wrongCode: wrongCode ?? this.wrongCode,
        attemptsLeft: identical(attemptsLeft, _unset) ? this.attemptsLeft : attemptsLeft as int?,
        resendSecs: resendSecs ?? this.resendSecs,
        resent: resent ?? this.resent,
        lockSecs: lockSecs ?? this.lockSecs,
        inlineError: identical(inlineError, _unset) ? this.inlineError : inlineError as LinkInlineError?,
        exit: identical(exit, _unset) ? this.exit : exit as LinkExit?,
      );

  @override
  bool operator ==(Object other) =>
      other is AccountLinkState &&
      identical(other.offer, offer) &&
      other.step == step &&
      other.problem == problem &&
      other.choice == choice &&
      other.appleAnswer == appleAnswer &&
      other.ack == ack &&
      other.busy == busy &&
      other.codeEmail == codeEmail &&
      other.wrongCode == wrongCode &&
      other.attemptsLeft == attemptsLeft &&
      other.resendSecs == resendSecs &&
      other.resent == resent &&
      other.lockSecs == lockSecs &&
      other.inlineError == inlineError &&
      other.exit == exit;

  @override
  int get hashCode => Object.hash(
        offer,
        step,
        problem,
        choice,
        appleAnswer,
        ack,
        busy,
        codeEmail,
        wrongCode,
        attemptsLeft,
        resendSecs,
        resent,
        lockSecs,
        inlineError,
        exit,
      );
}

/// Drives "existing account found": the choice, the emailed code, a separate
/// account, and every refusal on the way. The session is stored by the use
/// case; the screens only show [AccountLinkState] and navigate on [LinkExit].
class AccountLinkController extends Notifier<AccountLinkState> {
  AccountLinkController(this.offer);
  final AccountLinkOffer offer;

  late final Countdown _resend = Countdown((secs) => state = state.copyWith(resendSecs: secs));
  late final Countdown _lock = Countdown((secs) => state = state.copyWith(lockSecs: secs));

  /// The address typed for a hidden email, kept for Resend and Try again.
  String? _typedEmail;

  @override
  AccountLinkState build() {
    ref.onDispose(() {
      _resend.cancel();
      _lock.cancel();
    });
    return AccountLinkState.start(offer);
  }

  SignInUseCase get _useCase => ref.read(signInUseCaseProvider);

  void choose(LinkChoice choice) => state = state.copyWith(choice: choice);

  void answer(LinkAppleAnswer answer) => state = state.copyWith(appleAnswer: answer);

  void setAck({required bool ack}) => state = state.copyWith(ack: ack);

  /// Clears an inline error once the person edits what it was about.
  void clearInlineError() {
    if (state.inlineError != null) state = state.copyWith(inlineError: null);
  }

  /// Found → Continue: send the code, or explain the separate account first.
  Future<void> continueFound() async {
    if (state.choice == LinkChoice.separate) {
      state = state.copyWith(step: LinkStep.separate, inlineError: null);
      return;
    }
    await sendCode();
  }

  /// "Have you used Balsm before?" → Continue.
  Future<void> continueAsk() async {
    switch (state.appleAnswer) {
      case null:
        return;
      case LinkAppleAnswer.newHere:
        await createSeparate();
      case LinkAppleAnswer.hasAccount:
        state = state.copyWith(step: LinkStep.appleEmail, inlineError: null);
    }
  }

  /// Separate → "Link to my current account instead".
  Future<void> linkInstead() async {
    state = state.copyWith(choice: LinkChoice.link);
    await sendCode();
  }

  /// Emails the code: to the account's address, or to [email] for a hidden
  /// email. Goes to Verify on success — and also when the server says a code
  /// was sent moments ago (429), since that code still works.
  Future<void> sendCode({String? email}) async {
    if (state.busy) return;
    if (email != null) _typedEmail = email;
    state = state.copyWith(busy: true, inlineError: null);
    final outcome = await _useCase.sendLinkCode(offer, email: _typedEmail);
    if (!ref.mounted) return;
    final codeEmail = offer.hiddenEmail ? _typedEmail : offer.email;
    switch (outcome) {
      case LinkCodeSent():
        _toVerify(codeEmail, kLinkResendSecs);
      case LinkRateLimited(:final retryAfter):
        _toVerify(codeEmail, retryAfter.inSeconds);
      case LinkInvalidEmail():
        state = state.copyWith(busy: false, inlineError: LinkInlineError.invalidEmail);
      case LinkNetworkError() || LinkUnavailable() || LinkWrongCode() || LinkSignedIn():
        _toProblem(LinkProblem.network);
      case LinkLocked() || LinkExpired() || LinkConflict():
        _stop(outcome);
    }
  }

  /// Verify → Resend. A new code makes the old one stop working.
  Future<void> resend() async {
    if (state.busy || state.resendSecs > 0) return;
    state = state.copyWith(busy: true, inlineError: null, resent: false);
    final outcome = await _useCase.sendLinkCode(offer, email: _typedEmail);
    if (!ref.mounted) return;
    switch (outcome) {
      case LinkCodeSent():
        state = state.copyWith(busy: false, resent: true, wrongCode: false, attemptsLeft: null);
        _startResend(kLinkResendSecs);
      case LinkRateLimited(:final retryAfter):
        state = state.copyWith(busy: false);
        _startResend(retryAfter.inSeconds);
      case LinkNetworkError() || LinkUnavailable() || LinkWrongCode() || LinkSignedIn() || LinkInvalidEmail():
        state = state.copyWith(busy: false, inlineError: LinkInlineError.network);
      case LinkLocked() || LinkExpired() || LinkConflict():
        _stop(outcome);
    }
  }

  /// Verify → the six digits. True once linked and signed in.
  Future<bool> verify(String code) async {
    if (state.busy) return false;
    state = state.copyWith(busy: true, inlineError: null, resent: false);
    final outcome = await _useCase.verifyLinkCode(offer, code: code, email: state.codeEmail);
    if (!ref.mounted) return false;
    switch (outcome) {
      case LinkSignedIn():
        _resend.cancel();
        state = state.copyWith(busy: false, step: LinkStep.linked);
        return true;
      case LinkWrongCode(:final attemptsLeft):
        state = state.copyWith(busy: false, wrongCode: true, attemptsLeft: attemptsLeft);
      case LinkNetworkError() || LinkUnavailable() || LinkInvalidEmail() || LinkCodeSent() || LinkRateLimited():
        state = state.copyWith(busy: false, inlineError: LinkInlineError.network);
      case LinkLocked() || LinkExpired() || LinkConflict():
        _stop(outcome);
    }
    return false;
  }

  /// Creates the separate, empty account; the flow then exits with
  /// [LinkExit.separate].
  Future<void> createSeparate() async {
    if (state.busy) return;
    state = state.copyWith(busy: true, inlineError: null);
    final outcome = await _useCase.createSeparateAccount(offer);
    if (!ref.mounted) return;
    switch (outcome) {
      case LinkSignedIn():
        state = state.copyWith(busy: false, exit: LinkExit.separate);
      case LinkUnavailable():
        state = state.copyWith(busy: false, inlineError: LinkInlineError.unavailable);
      case LinkNetworkError() || LinkWrongCode() || LinkInvalidEmail() || LinkCodeSent() || LinkRateLimited():
        state = state.copyWith(busy: false, inlineError: LinkInlineError.network);
      case LinkLocked() || LinkExpired() || LinkConflict():
        _stop(outcome);
    }
  }

  /// Network problem → Try again: the send that failed.
  Future<void> retry() => sendCode();

  /// Back: the step before this one, or out of the flow ([LinkExit.cancel]).
  void back() {
    if (state.busy) return;
    final found = offer.hiddenEmail ? LinkStep.appleEmail : LinkStep.found;
    final previous = switch (state.step) {
      LinkStep.appleEmail => LinkStep.appleAsk,
      LinkStep.verify => found,
      LinkStep.separate => LinkStep.found,
      LinkStep.problem when state.problem == LinkProblem.network => found,
      _ => null,
    };
    state = previous == null
        ? state.copyWith(exit: LinkExit.cancel)
        : state.copyWith(step: previous, problem: null, inlineError: null, wrongCode: false, attemptsLeft: null);
  }

  void _toVerify(String? codeEmail, int resendSecs) {
    state = state.copyWith(
      busy: false,
      step: LinkStep.verify,
      codeEmail: codeEmail,
      wrongCode: false,
      attemptsLeft: null,
      resent: false,
      problem: null,
    );
    _startResend(resendSecs);
  }

  void _startResend(int secs) {
    state = state.copyWith(resendSecs: secs < 0 ? 0 : secs);
    _resend.start(secs);
  }

  void _toProblem(LinkProblem problem) {
    state = state.copyWith(busy: false, step: LinkStep.problem, problem: problem, inlineError: null);
  }

  /// The refusals that end linking: locked, expired, a conflict.
  void _stop(AccountLinkOutcome outcome) {
    switch (outcome) {
      case LinkLocked(:final retryAfter):
        _resend.cancel();
        _toProblem(LinkProblem.locked);
        state = state.copyWith(lockSecs: retryAfter.inSeconds);
        _lock.start(retryAfter.inSeconds);
      case LinkExpired():
        _resend.cancel();
        _toProblem(LinkProblem.expired);
      case LinkConflict():
        // IdentityInUse, or ProviderAlreadyLinked from a server older than
        // replace-on-link: either way this provider account cannot be used here.
        _resend.cancel();
        _toProblem(LinkProblem.identityInUse);
      case LinkCodeSent() ||
            LinkSignedIn() ||
            LinkWrongCode() ||
            LinkRateLimited() ||
            LinkInvalidEmail() ||
            LinkUnavailable() ||
            LinkNetworkError():
        _toProblem(LinkProblem.network);
    }
  }
}

/// One flow per offer; it lives while the flow screen watches it.
final NotifierProviderFamily<AccountLinkController, AccountLinkState, AccountLinkOffer> accountLinkProvider =
    NotifierProvider.autoDispose.family<AccountLinkController, AccountLinkState, AccountLinkOffer>(
  AccountLinkController.new,
);
