import 'dart:async';

import 'package:balsm_api/balsm_api.dart' show DeletionReauth;
import 'package:core/core.dart';
import 'package:flutter/foundation.dart' show immutable;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show NotifierProviderFamily;

import '../../application/ports/deletion_reauth_port.dart';
import '../../application/ports/reauth_port.dart';
import '../../application/use_cases/cancel_deletion_use_case.dart';
import '../../application/use_cases/delete_account_now_use_case.dart';
import '../../application/use_cases/deletion_failures.dart';
import '../../application/use_cases/deletion_status_use_cases.dart';
import '../../application/use_cases/request_deletion_use_case.dart';
import '../../domain/value_objects/deletion_status.dart';
import '../../i18n/strings.dart';

/// How long Resend stays disabled after an email goes out.
const kResendCooldown = Duration(seconds: 60);

/// Where the person entered the deletion flow. Each entry opens on its own
/// stage and decides what a verified code unlocks.
enum DeletionEntry {
  /// `/account/delete`: verify, then confirm the request.
  publicDelete,

  /// `/account/delete` opened from the emailed link, already redeemed for a
  /// session: the confirmation step, no form.
  publicDeleteVerified,

  /// `/account/delete-cancelled`: verify, then cancel at once.
  publicCancel,

  /// The signed-in "Are you sure?" screen.
  confirm,

  /// Signed in to an account that is already scheduled for deletion.
  postLogin,
}

/// The step the flow is on.
enum DeletionStage {
  /// Waiting for the one-time code.
  reauth,

  /// Identity proven (or a session exists); the request has not been sent.
  /// On the signed-in confirm screen this also covers a request that waits
  /// for its emailed link ([DeletionFlow.awaitingEmail]).
  preconfirm,

  /// The server has scheduled the deletion.
  scheduled,

  /// The pending deletion was cancelled.
  cancelled,
}

/// A line of news after an action, shown under the title.
enum DeletionNotice {
  /// Resend sent a new link.
  resendSent,

  /// Cancel request dropped a request whose link was never opened.
  pendingCancelled,
}

/// The server asked for a recent sign-in (403 `ReauthRequired`) before it
/// would act. [methods] is what it listed for this account; null when it
/// listed nothing (an older server).
@immutable
final class DeletionReauthRequest {
  const DeletionReauthRequest(this.methods);

  final Set<DeletionReauthMethod>? methods;
}

/// What a deletion screen shows: the step, the chosen re-auth channel, whether
/// a request is in flight, the last failure, and the server's grace deadline.
///
/// Holds no credentials: the identifier and the code pass through
/// [DeletionFlowNotifier.verify] and are never kept; a re-auth proof passes
/// through [DeletionFlowNotifier.requestDeletion] once.
@immutable
class DeletionFlow {
  const DeletionFlow({
    required this.stage,
    this.channel = ReauthChannel.email,
    this.submitting = false,
    this.failure,
    this.graceUntil,
    this.status,
    this.notice,
    this.resendLeft = 0,
    this.deletedNow = false,
  });

  final DeletionStage stage;
  final ReauthChannel channel;
  final bool submitting;

  /// The last failure from the port or a use case; its message is shown.
  final AppFailure? failure;

  /// When the server will purge the account, once it has been scheduled.
  /// Null while scheduled means the server sent no readable date.
  final DateTime? graceUntil;

  /// The server's answer (`GET /account/deletion/status`, or what an action
  /// returned). Null until one arrives, or when this server has no status
  /// endpoint: then this session's own answer decides.
  final DeletionStatus? status;

  /// News from the last action, cleared by the next one.
  final DeletionNotice? notice;

  /// Seconds before Resend works again.
  final int resendLeft;

  /// "Delete now (dev)" erased the account: the host signs out.
  final bool deletedNow;

  /// A request waits for its emailed link, as the server last reported it.
  bool get awaitingEmail => status?.state == DeletionStatusState.awaitingEmailConfirmation;

  DeletionFlow copyWith({
    DeletionStage? stage,
    ReauthChannel? channel,
    bool? submitting,
    DateTime? graceUntil,
    int? resendLeft,
    DeletionNotice? notice,
    bool? deletedNow,
  }) =>
      DeletionFlow(
        stage: stage ?? this.stage,
        channel: channel ?? this.channel,
        submitting: submitting ?? this.submitting,
        failure: failure,
        graceUntil: graceUntil ?? this.graceUntil,
        status: status,
        notice: notice ?? this.notice,
        resendLeft: resendLeft ?? this.resendLeft,
        deletedNow: deletedNow ?? this.deletedNow,
      );

  /// The server reported [s]: the stage, the deadline and the status follow it.
  /// Scheduled with or without a readable date is never "Are you sure?" again.
  DeletionFlow withStatus(DeletionStatus s) {
    final scheduled = s.state == DeletionStatusState.scheduled;
    return DeletionFlow(
      stage: scheduled ? DeletionStage.scheduled : DeletionStage.preconfirm,
      channel: channel,
      submitting: submitting,
      failure: failure,
      graceUntil: scheduled ? s.graceUntil : null,
      status: s,
      notice: notice,
      resendLeft: resendLeft,
      deletedNow: deletedNow,
    );
  }

  /// A request starts: in flight, previous failure and notice cleared.
  DeletionFlow started() => DeletionFlow(
        stage: stage,
        channel: channel,
        submitting: true,
        graceUntil: graceUntil,
        status: status,
        resendLeft: resendLeft,
        deletedNow: deletedNow,
      );

  /// A request failed: back to idle on the same step, showing [f].
  DeletionFlow failed(AppFailure f) => DeletionFlow(
        stage: stage,
        channel: channel,
        failure: f,
        graceUntil: graceUntil,
        status: status,
        resendLeft: resendLeft,
        deletedNow: deletedNow,
      );

  /// A failure that lands while another request is still running (a code that
  /// failed to send while the form is verifying): shown, but that request is
  /// unfinished, so [submitting] stays and Submit stays disabled.
  DeletionFlow withFailure(AppFailure f) => DeletionFlow(
        stage: stage,
        channel: channel,
        submitting: submitting,
        failure: f,
        graceUntil: graceUntil,
        status: status,
        notice: notice,
        resendLeft: resendLeft,
        deletedNow: deletedNow,
      );

  DeletionFlow withoutFailure() => DeletionFlow(
        stage: stage,
        channel: channel,
        submitting: submitting,
        graceUntil: graceUntil,
        status: status,
        notice: notice,
        resendLeft: resendLeft,
        deletedNow: deletedNow,
      );

  @override
  bool operator ==(Object other) =>
      other is DeletionFlow &&
      other.stage == stage &&
      other.channel == channel &&
      other.submitting == submitting &&
      other.failure == failure &&
      other.graceUntil == graceUntil &&
      other.status == status &&
      other.notice == notice &&
      other.resendLeft == resendLeft &&
      other.deletedNow == deletedNow;

  @override
  int get hashCode =>
      Object.hash(stage, channel, submitting, failure, graceUntil, status, notice, resendLeft, deletedNow);
}

/// The request / verify / cancel flow shared by the deletion screens.
///
/// Every method checks `ref.mounted` after its await: the screen can be left
/// mid-request, and an auto-disposed notifier must not be written to.
class DeletionFlowNotifier extends Notifier<DeletionFlow> {
  DeletionFlowNotifier(this.entry);

  final DeletionEntry entry;

  /// Bumped by every status read and every action: a read whose number is no
  /// longer current lands after something newer and is dropped.
  int _statusGeneration = 0;

  /// Counts [DeletionFlow.resendLeft] down once a second while it is above 0.
  Timer? _cooldown;

  @override
  DeletionFlow build() {
    ref.onDispose(() {
      _cooldown?.cancel();
      _cooldown = null;
    });
    return DeletionFlow(
      stage: switch (entry) {
        DeletionEntry.publicDelete || DeletionEntry.publicCancel => DeletionStage.reauth,
        DeletionEntry.publicDeleteVerified || DeletionEntry.confirm => DeletionStage.preconfirm,
        DeletionEntry.postLogin => DeletionStage.scheduled,
      },
    );
  }

  void selectChannel(ReauthChannel channel) => state = state.copyWith(channel: channel);

  /// Sends the one-time code. The form stays usable meanwhile, so this does not
  /// mark the flow as submitting.
  Future<void> sendCode(String identifier) async {
    state = state.withoutFailure();
    final sent = await ref.read(reauthPortProvider).requestChallenge(state.channel, identifier);
    if (!ref.mounted) return;
    if (sent case AppFailureResult(:final failure)) state = state.withFailure(failure);
  }

  /// Verifies the code. Nothing here trusts the form: the only way past this
  /// step is a success from [ReauthPort], whose default implementation refuses.
  /// The public delete entry then asks for confirmation; the public cancel
  /// entry cancels at once, since cancelling another person's deletion takes
  /// the same proof.
  Future<void> verify(ReauthCredentials credentials) async {
    if (state.submitting) return;
    state = state.started();
    final proof = await ref.read(reauthPortProvider).verify(credentials);
    if (!ref.mounted) return;
    if (proof case AppFailureResult(:final failure)) {
      state = state.failed(failure);
      return;
    }
    // A send-code failure that landed during the verify is about the step
    // being left, so it must not follow the flow into the next one.
    state = state.withoutFailure();
    if (entry == DeletionEntry.publicCancel) {
      await _cancel();
    } else {
      state = state.copyWith(stage: DeletionStage.preconfirm, submitting: false);
    }
  }

  /// Reads `GET /account/deletion/status` (the signed-in confirm screen, on
  /// open and on resume). A failed read changes nothing: the screen keeps what
  /// it already knows.
  Future<void> loadStatus() async {
    // A request in flight decides the state when it answers; a read now would
    // race it.
    if (state.submitting) return;
    final generation = ++_statusGeneration;
    final result = await ref.read(loadDeletionStatusUseCaseProvider).call();
    // Stale: an action (or a later read) happened while this one was out.
    if (!ref.mounted || generation != _statusGeneration) return;
    if (result case AppSuccess(:final value)) _apply(value);
  }

  void _apply(DeletionStatus status) {
    final awaiting = ref.read(deletionAwaitingEmailProvider.notifier);
    if (status.state == DeletionStatusState.awaitingEmailConfirmation) {
      awaiting.markAwaiting();
    } else {
      awaiting.clear();
    }
    state = state.withStatus(status);
  }

  void _begin() {
    // Whatever a read still out would say is older than this action's answer.
    _statusGeneration++;
    state = state.started();
  }

  /// `POST /deletion/intake`. Without [proof] the request goes unproven first:
  /// accounts the server exempts go straight through.
  ///
  /// On the signed-in confirm screen a 403 `ReauthRequired` returns what the
  /// server asked for, with the flow idle again, so the screen can open the
  /// re-auth sheet and call this once more with the proof. Device-only
  /// accounts (no identity to prove) and the public entries show it as a
  /// failure instead.
  ///
  /// On success the flow holds the grace deadline; on the confirm screen an
  /// emailed confirmation link shows "Check your email" and starts the Resend
  /// cooldown.
  Future<DeletionReauthRequest?> requestDeletion({DeletionReauth? proof}) async {
    if (state.submitting) return null;
    _begin();
    final result = await ref.read(requestDeletionUseCaseProvider).call(reauth: proof);
    if (!ref.mounted) return null;
    switch (result) {
      case AppFailureResult(:final failure):
        if (_asksForReauth(failure, proof)) {
          state = state.copyWith(submitting: false);
          return DeletionReauthRequest(reauthMethodsOf(failure));
        }
        state = state.failed(failure);
      case AppSuccess(value: final intake) when entry != DeletionEntry.confirm:
        state = state.copyWith(stage: DeletionStage.scheduled, submitting: false, graceUntil: intake.graceUntil);
      case AppSuccess(value: final intake) when intake.awaitsEmailConfirmation:
        ref.read(deletionAwaitingEmailProvider.notifier).markAwaiting();
        state = state
            .withStatus(const DeletionStatus(state: DeletionStatusState.awaitingEmailConfirmation))
            .copyWith(submitting: false);
        _startCooldown();
        // Picks up the masked address the email went to.
        unawaited(loadStatus());
      case AppSuccess(value: final intake):
        state = state
            .withStatus(DeletionStatus(state: DeletionStatusState.scheduled, graceUntil: intake.graceUntil))
            .copyWith(submitting: false);
    }
    return null;
  }

  /// "Delete now (dev)": `POST /deletion/immediate`, behind the same re-auth
  /// as [requestDeletion]. On 204 the flow marks [DeletionFlow.deletedNow] and
  /// stays submitting until the host's sign-out navigates away; on 404 it says
  /// this server does not allow it.
  Future<DeletionReauthRequest?> deleteNow({DeletionReauth? proof}) async {
    if (state.submitting) return null;
    _begin();
    final result = await ref.read(deleteAccountNowUseCaseProvider).call(reauth: proof);
    if (!ref.mounted) return null;
    switch (result) {
      case AppFailureResult(:final failure):
        if (_asksForReauth(failure, proof)) {
          state = state.copyWith(submitting: false);
          return DeletionReauthRequest(reauthMethodsOf(failure));
        }
        state = state.failed(failure);
      case AppSuccess(value: true):
        // The account is gone: nothing about its deletion is pending.
        ref.read(deletionAwaitingEmailProvider.notifier).clear();
        state = state.copyWith(deletedNow: true);
      case AppSuccess(value: false):
        state = state.failed(ValidationFailure(deletionStrings.current.deleteNowUnavailable));
    }
    return null;
  }

  /// Only the signed-in confirm screen can show the sheet, only before a proof
  /// was sent, and only for an account with an identity to prove.
  bool _asksForReauth(AppFailure failure, DeletionReauth? proof) =>
      entry == DeletionEntry.confirm &&
      proof == null &&
      isReauthRequired(failure) &&
      ref.read(deletionReauthPortProvider).isRequired;

  /// `POST /account/deletion/resend`: a new link, the old one stops working.
  Future<void> resendEmail() async {
    if (state.submitting) return;
    _begin();
    final outcome = await ref.read(resendDeletionEmailUseCaseProvider).call();
    if (!ref.mounted) return;
    switch (outcome) {
      case ResendSent(:final status):
        _apply(status);
        state = state.copyWith(submitting: false, notice: DeletionNotice.resendSent);
        _startCooldown();
      case ResendRateLimited(:final retryAfter):
        state = state.failed(ValidationFailure(deletionStrings.current.resendLimited));
        _startCooldown(retryAfter);
      case ResendNothingPending():
        state = state.copyWith(submitting: false);
        await loadStatus();
      case ResendFailed(:final failure):
        state = state.failed(failure);
    }
  }

  /// `POST /account/deletion/cancel-pending`: drops a request whose link was
  /// never opened, back to "Are you sure?".
  Future<void> cancelPending() async {
    if (state.submitting) return;
    _begin();
    final result = await ref.read(cancelPendingDeletionUseCaseProvider).call();
    if (!ref.mounted) return;
    switch (result) {
      case AppSuccess(value: final status):
        _cooldown?.cancel();
        _cooldown = null;
        _apply(status);
        state = state.copyWith(submitting: false, resendLeft: 0, notice: DeletionNotice.pendingCancelled);
      case AppFailureResult(:final failure):
        state = state.failed(failure);
    }
  }

  void _startCooldown([Duration? wait]) {
    state = state.copyWith(resendLeft: (wait ?? kResendCooldown).inSeconds);
    _cooldown ??= Timer.periodic(const Duration(seconds: 1), (_) {
      if (!ref.mounted) return;
      final left = state.resendLeft - 1;
      state = state.copyWith(resendLeft: left < 0 ? 0 : left);
      if (left <= 0) {
        _cooldown?.cancel();
        _cooldown = null;
      }
    });
  }

  /// `POST /deletion/cancel` for a scheduled deletion.
  Future<void> cancelDeletion() async {
    if (state.submitting) return;
    _begin();
    await _cancel();
  }

  Future<void> _cancel() async {
    final result = await ref.read(cancelDeletionUseCaseProvider).call();
    if (!ref.mounted) return;
    state = result.fold(
      (_) => state.copyWith(stage: DeletionStage.cancelled, submitting: false),
      state.failed,
    );
  }
}

/// One flow per entry point, dropped when its screen closes.
final NotifierProviderFamily<DeletionFlowNotifier, DeletionFlow, DeletionEntry> deletionFlowProvider =
    NotifierProvider.autoDispose.family<DeletionFlowNotifier, DeletionFlow, DeletionEntry>(DeletionFlowNotifier.new);
