import 'dart:async';

import 'package:balsm_api/balsm_api.dart' show DeletionReauth;
import 'package:core/core.dart';
import 'package:flutter/foundation.dart' show immutable;
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../application/ports/deletion_reauth_port.dart';
import '../../application/use_cases/send_reauth_code_use_case.dart';
import '../../i18n/strings.dart';

/// How long "Resend code" stays disabled after a code goes out.
const kReauthCodeCooldown = Duration(seconds: 60);

/// What the re-auth sheet shows besides its text fields: a provider or code
/// request in flight, the last failure, whether a code went out (and the
/// masked address it went to), and the resend cooldown.
///
/// Holds no secret: the password and the code stay in the sheet's text fields
/// and leave only as the proof the sheet returns.
@immutable
class DeletionReauthSheetState {
  const DeletionReauthSheetState({
    this.busy = false,
    this.failure,
    this.codeSent = false,
    this.codeSentTo,
    this.codeWait = 0,
  });

  final bool busy;
  final AppFailure? failure;

  /// Set once a code went out: the sheet then asks for it.
  final bool codeSent;

  /// Masked by the server (`m***@p***.com`).
  final String? codeSentTo;

  /// Seconds before another code can be asked for.
  final int codeWait;

  DeletionReauthSheetState _copy({
    bool? busy,
    AppFailure? failure,
    bool clearFailure = false,
    bool? codeSent,
    String? codeSentTo,
    int? codeWait,
  }) =>
      DeletionReauthSheetState(
        busy: busy ?? this.busy,
        failure: clearFailure ? null : failure ?? this.failure,
        codeSent: codeSent ?? this.codeSent,
        codeSentTo: codeSentTo ?? this.codeSentTo,
        codeWait: codeWait ?? this.codeWait,
      );

  @override
  bool operator ==(Object other) =>
      other is DeletionReauthSheetState &&
      other.busy == busy &&
      other.failure == failure &&
      other.codeSent == codeSent &&
      other.codeSentTo == codeSentTo &&
      other.codeWait == codeWait;

  @override
  int get hashCode => Object.hash(busy, failure, codeSent, codeSentTo, codeWait);
}

/// The open re-auth sheet's requests: a fresh provider sign-in, or an emailed
/// code. Dropped when the sheet closes, so the next sheet starts clean.
class DeletionReauthSheetNotifier extends Notifier<DeletionReauthSheetState> {
  Timer? _cooldown;

  @override
  DeletionReauthSheetState build() {
    ref.onDispose(() {
      _cooldown?.cancel();
      _cooldown = null;
    });
    return const DeletionReauthSheetState();
  }

  /// Asks [port] for a fresh [provider] sign-in. Returns the proof, or null
  /// when there is none: closing the provider sheet says nothing, a failure
  /// is shown.
  Future<DeletionReauth?> social(DeletionReauthPort port, DeletionReauthProvider provider) async {
    if (state.busy) return null;
    state = state._copy(busy: true, clearFailure: true);
    final result = await port.obtain(provider);
    if (!ref.mounted) return null;
    switch (result) {
      case SocialReauthProof(:final proof):
        state = state._copy(busy: false);
        return proof;
      case SocialReauthCancelled():
        // The person backed out of the provider sheet: stay here, say nothing.
        state = state._copy(busy: false);
      case SocialReauthFailed():
        state = state._copy(busy: false, failure: ValidationFailure(deletionStrings.current.reauthSocialFailed));
    }
    return null;
  }

  /// `POST /account/deletion/reauth-code`: emails a 6-digit code.
  Future<void> sendCode() async {
    if (state.busy) return;
    state = state._copy(busy: true, clearFailure: true);
    final outcome = await ref.read(sendDeletionReauthCodeUseCaseProvider).call();
    if (!ref.mounted) return;
    final m = deletionStrings.current;
    switch (outcome) {
      case ReauthCodeSent(:final sentTo):
        state = state._copy(busy: false, codeSent: true, codeSentTo: sentTo);
        _startCooldown(kReauthCodeCooldown);
      case ReauthCodeRateLimited(:final retryAfter):
        state = state._copy(busy: false, failure: ValidationFailure(m.tooManyAttempts));
        _startCooldown(retryAfter ?? kReauthCodeCooldown);
      case ReauthCodeNoEmail():
        state = state._copy(busy: false, failure: ValidationFailure(m.reauthNoEmail));
      case ReauthCodeFailed(:final failure):
        state = state._copy(busy: false, failure: failure);
    }
  }

  void _startCooldown(Duration wait) {
    _cooldown?.cancel();
    state = state._copy(codeWait: wait.inSeconds);
    _cooldown = Timer.periodic(const Duration(seconds: 1), (t) {
      if (!ref.mounted) return t.cancel();
      final left = state.codeWait - 1;
      state = state._copy(codeWait: left < 0 ? 0 : left);
      if (left <= 0) {
        t.cancel();
        _cooldown = null;
      }
    });
  }
}

final NotifierProvider<DeletionReauthSheetNotifier, DeletionReauthSheetState> deletionReauthSheetProvider =
    NotifierProvider.autoDispose<DeletionReauthSheetNotifier, DeletionReauthSheetState>(
  DeletionReauthSheetNotifier.new,
);
