import 'package:auth/auth.dart';
import 'package:core/core.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

@immutable
class SetPasswordState {
  const SetPasswordState({this.busy = false, this.error, this.done = false, this.obscured = true});

  final bool busy;

  /// Why the last request failed; the sheet turns it into text.
  final AppFailure? error;

  /// The password was set; the sheet closes and the card re-reads the list.
  final bool done;

  /// Whether the password fields hide what is typed (the eye toggle).
  final bool obscured;

  SetPasswordState copyWith({bool? busy, AppFailure? error, bool clearError = false, bool? done, bool? obscured}) =>
      SetPasswordState(
        busy: busy ?? this.busy,
        error: clearError ? null : (error ?? this.error),
        done: done ?? this.done,
        obscured: obscured ?? this.obscured,
      );
}

/// Behind the Set password sheet (Account details → Connected accounts), for
/// the passwordless email identity a Google / Apple sign-up has. The sheet
/// keeps the text controllers; this holds the request and the eye toggle.
///
/// PHI constraint: never log the password.
class SetPasswordController extends Notifier<SetPasswordState> {
  @override
  SetPasswordState build() => const SetPasswordState();

  void toggleObscured() => state = state.copyWith(obscured: !state.obscured);

  /// Sets [password] on the account (POST /auth/password).
  Future<void> save(String password) async {
    if (state.busy || state.done) return;
    state = state.copyWith(busy: true, clearError: true);
    final r = await ref.read(signInMethodsUseCaseProvider).setPassword(password);
    if (!ref.mounted) return;
    state = r.fold(
      (_) => state.copyWith(busy: false, done: true),
      (f) => state.copyWith(busy: false, error: f),
    );
  }
}

final NotifierProvider<SetPasswordController, SetPasswordState> setPasswordControllerProvider =
    NotifierProvider.autoDispose<SetPasswordController, SetPasswordState>(SetPasswordController.new);
