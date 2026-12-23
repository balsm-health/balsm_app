import 'dart:async';

import 'package:balsm_api/balsm_api.dart';
import 'package:deletion/deletion.dart';

ApiException httpError(int status, {String? code, int? retryAfter, List<String>? methods}) => ApiException(
      code: code ?? ApiException.codeForStatus(status),
      statusCode: status,
      retryAfterSeconds: retryAfter,
      methods: methods,
    );

/// Scriptable [DeletionApi]: set what each call answers, read what it was sent.
class FakeDeletion implements DeletionApi {
  FakeDeletion({
    this.intake = const DeletionIntakeResponse(graceUntil: null, confirmation: 'email'),
    this.intakeError,
    this.immediateError,
    DeletionStatusResponse? status,
    this.statusError,
    this.resendError,
    this.confirmError,
    this.requireReauth = true,
    this.reauthMethods,
    this.codeError,
  }) : statusResponse = status ?? const DeletionStatusResponse(state: 'none');

  DeletionIntakeResponse intake;
  ApiException? intakeError;
  ApiException? immediateError;
  DeletionStatusResponse statusResponse;
  ApiException? statusError;
  ApiException? resendError;
  ApiException? confirmError;

  /// Like the server for an account with a password or a provider identity:
  /// a request without proof is answered 403 `ReauthRequired`.
  bool requireReauth;

  /// What the 403 `ReauthRequired` lists; null like an older server.
  List<String>? reauthMethods;

  ApiException? codeError;
  ApiException? cancelError;
  ApiException? cancelPendingError;
  int codeCalls = 0;

  /// When set, `status()` waits for it: a test decides when a read lands.
  Completer<void>? statusGate;

  /// When set, `cancelPending()` waits for it: keeps a request in flight.
  Completer<void>? cancelPendingGate;

  final intakeProofs = <DeletionReauth?>[];
  final immediateProofs = <DeletionReauth?>[];
  final confirmedTokens = <String>[];
  final cancelledTokens = <String>[];
  int statusCalls = 0;
  int resendCalls = 0;
  int cancelPendingCalls = 0;

  @override
  Future<DeletionIntakeResponse> requestIntake({DeletionReauth? reauth, CancelToken? cancelToken}) async {
    intakeProofs.add(reauth);
    if (requireReauth && reauth == null) throw httpError(403, code: 'ReauthRequired', methods: reauthMethods);
    if (intakeError case final e?) throw e;
    // Like the server: the request now shows up in the status.
    statusResponse = intake.awaitsEmailConfirmation
        ? const DeletionStatusResponse(state: 'awaiting_email_confirmation', emailSentTo: 'm***@g***.com')
        : DeletionStatusResponse(state: 'scheduled', graceUntil: intake.graceUntil);
    return intake;
  }

  @override
  Future<DeletionCancelResponse> cancel({CancelToken? cancelToken}) async {
    if (cancelError case final e?) throw e;
    return const DeletionCancelResponse(deletionState: 'DELETION_CANCELLED');
  }

  @override
  Future<void> deleteImmediately({DeletionReauth? reauth, CancelToken? cancelToken}) async {
    immediateProofs.add(reauth);
    if (requireReauth && reauth == null) throw httpError(403, code: 'ReauthRequired', methods: reauthMethods);
    if (immediateError case final e?) throw e;
  }

  @override
  Future<DeletionStatusResponse> status({CancelToken? cancelToken}) async {
    statusCalls++;
    // What the server says now, delivered whenever the gate opens.
    final answer = statusResponse;
    if (statusGate case final gate?) await gate.future;
    if (statusError case final e?) throw e;
    return answer;
  }

  @override
  Future<DeletionStatusResponse> resendConfirmation({CancelToken? cancelToken}) async {
    resendCalls++;
    if (resendError case final e?) throw e;
    return statusResponse;
  }

  @override
  Future<DeletionStatusResponse> cancelPending({CancelToken? cancelToken}) async {
    cancelPendingCalls++;
    if (cancelPendingGate case final gate?) await gate.future;
    if (cancelPendingError case final e?) throw e;
    return statusResponse = const DeletionStatusResponse(state: 'none');
  }

  @override
  Future<DeletionReauthCodeResponse> sendReauthCode({CancelToken? cancelToken}) async {
    codeCalls++;
    if (codeError case final e?) throw e;
    return const DeletionReauthCodeResponse(sentTo: 'm***@p***.com', expiresIn: Duration(minutes: 10));
  }

  @override
  Future<DeletionLinkConfirmResponse> confirmByLink(String token, {CancelToken? cancelToken}) async {
    confirmedTokens.add(token);
    if (confirmError case final e?) throw e;
    return DeletionLinkConfirmResponse(graceUntil: DateTime.utc(2026, 12, 31, 12));
  }

  @override
  Future<DeletionStatusResponse> cancelByLink(String token, {CancelToken? cancelToken}) async {
    cancelledTokens.add(token);
    if (confirmError case final e?) throw e;
    return const DeletionStatusResponse(state: 'none');
  }
}

/// A [DeletionReauthPort] whose providers answer whatever the test says.
class FakeReauthPort implements DeletionReauthPort {
  FakeReauthPort({this.isRequired = true, this.providers = const [], this.answer = const SocialReauthCancelled()});

  @override
  final bool isRequired;

  @override
  final List<DeletionReauthProvider> providers;

  SocialReauthResult answer;
  final asked = <DeletionReauthProvider>[];

  @override
  Future<SocialReauthResult> obtain(DeletionReauthProvider provider) async {
    asked.add(provider);
    return answer;
  }
}
