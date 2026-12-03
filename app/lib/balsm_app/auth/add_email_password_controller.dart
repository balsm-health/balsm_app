import 'package:auth/auth.dart';
import 'package:core/core.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// The add-email-and-password sheet's steps: the address, the emailed code,
/// the password, then done.
enum AddEmailStep { email, code, password, done }

@immutable
class AddEmailState {
  const AddEmailState({
    this.step = AddEmailStep.email,
    this.email = '',
    this.code = '',
    this.busy = false,
    this.error,
    this.methods,
  });

  final AddEmailStep step;

  /// The address the code went to (trimmed). Never log it.
  final String email;

  /// The code typed on the code step, sent with the password.
  final String code;
  final bool busy;

  /// Why the last request failed; the sheet turns it into text.
  final AppFailure? error;

  /// The account's sign-in methods after the email was added (step done).
  final List<SignInMethod>? methods;
}

/// Step machine behind the add-email-and-password sheet (Account details →
/// Connected accounts). The server checks the code only with the password,
/// so a wrong code comes back from the last step and returns to the code
/// step; an address another account has returns to the first. The sheet
/// keeps its text controllers and the password-visibility toggle.
///
/// PHI constraint: never log the address, code or password.
class AddEmailPasswordController extends Notifier<AddEmailState> {
  @override
  AddEmailState build() => const AddEmailState();

  SignInMethodsUseCase get _useCase => ref.read(signInMethodsUseCaseProvider);

  /// Emails a code to [email] (again, on the code step) and moves to the code step.
  Future<void> sendCode(String email) async {
    if (state.busy) return;
    final address = email.trim();
    final from = state.step;
    state = AddEmailState(step: from, email: state.email, busy: true);
    final r = await _useCase.startEmail(address);
    if (!ref.mounted) return;
    state = r.fold(
      (_) => AddEmailState(step: AddEmailStep.code, email: address),
      (f) => AddEmailState(step: from, email: state.email, error: f),
    );
  }

  /// Takes the six-digit [code] and asks for the password next.
  void enterCode(String code) {
    if (state.busy) return;
    state = AddEmailState(step: AddEmailStep.password, email: state.email, code: code.trim());
  }

  /// Back to the address, to use a different one.
  void editEmail() {
    if (state.busy) return;
    state = AddEmailState(email: state.email);
  }

  /// Adds the email identity with [password]. A wrong or expired code goes
  /// back to the code step, an address another account has (or the server
  /// refuses, `InvalidEmail`) to the first; anything else stays here with its
  /// message.
  Future<void> complete(String password) async {
    if (state.busy || state.step != AddEmailStep.password) return;
    final (email, code) = (state.email, state.code);
    state = AddEmailState(step: AddEmailStep.password, email: email, code: code, busy: true);
    final r = await _useCase.completeEmail(email: email, code: code, password: password);
    if (!ref.mounted) return;
    state = r.fold(
      (methods) => AddEmailState(step: AddEmailStep.done, email: email, methods: methods),
      (f) => switch (f) {
        UnauthorizedFailure() => AddEmailState(step: AddEmailStep.code, email: email, error: f),
        ConflictFailure() || ValidationFailure(code: 'InvalidEmail') => AddEmailState(email: email, error: f),
        _ => AddEmailState(step: AddEmailStep.password, email: email, code: code, error: f),
      },
    );
  }
}

final NotifierProvider<AddEmailPasswordController, AddEmailState> addEmailPasswordControllerProvider =
    NotifierProvider.autoDispose<AddEmailPasswordController, AddEmailState>(AddEmailPasswordController.new);
