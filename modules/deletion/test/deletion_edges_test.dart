import 'package:balsm_api/balsm_api.dart';
import 'package:core/core.dart';
import 'package:deletion/deletion.dart';
import 'package:deletion/src/i18n/strings.dart';
import 'package:deletion/src/presentation/providers/deletion_flow.dart';
import 'package:deletion/src/presentation/providers/deletion_link_flow.dart';
import 'package:deletion/src/presentation/providers/deletion_reauth_sheet_state.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'support/fake_deletion_api.dart';

/// Unbound ports, the failure mapping of each use case, the aggregate and
/// events, and the flow's less-travelled answers.
const _offline = ApiException(code: 'network_error', isOffline: true);

/// Every call here fails, so the backup is never told anything.
class _NoBackup extends Fake implements BackupErasurePort {}

void main() {
  const m = Messages();

  group('unbound ports fail closed', () {
    ProviderContainer container() {
      final c = ProviderContainer();
      addTearDown(c.dispose);
      return c;
    }

    test('the re-auth port refuses both steps', () async {
      final port = container().read(reauthPortProvider);
      const credentials = ReauthCredentials(channel: ReauthChannel.email, identifier: 'someone', secret: '000000');

      expect((await port.requestChallenge(ReauthChannel.email, 'someone')).error, isA<UnauthorizedFailure>());
      expect((await port.verify(credentials)).error, isA<UnauthorizedFailure>());
    });

    test('the deletion re-auth port still requires proof and offers no provider', () async {
      final port = container().read(deletionReauthPortProvider);

      expect(port.isRequired, isTrue);
      expect(port.providers, isEmpty);
      expect(await port.obtain(DeletionReauthProvider.apple), isA<SocialReauthFailed>());
    });

    test('a proof carries what the provider returned', () {
      final proof = [const PasswordReauth('x')].map(SocialReauthProof.new).single;
      expect(proof.proof, isA<PasswordReauth>());
    });

    test('each channel has a label and its keyboard', () {
      expect([for (final c in ReauthChannel.values) c.label], ['Email', 'Phone', 'Handle']);
      expect(
        [for (final c in ReauthChannel.values) c.keyboardType],
        [TextInputType.emailAddress, TextInputType.phone, TextInputType.text],
      );
    });
  });

  group('use cases', () {
    test('cancelling maps each error', () async {
      Future<AppFailure> failureFor(ApiException e) async =>
          (await CancelDeletionUseCase(FakeDeletion()..cancelError = e, EventBus(), _NoBackup(), () => null)()).error;

      expect(await failureFor(_offline), isA<OfflineFailure>());
      expect(await failureFor(httpError(401)), isA<UnauthorizedFailure>());
      expect(await failureFor(httpError(409)), isA<ConflictFailure>());
      expect(await failureFor(httpError(500)), isA<NetworkFailure>());
      expect(
        await failureFor(
          const ApiException(code: 'x', statusCode: 400, fromEnvelope: true, serverMessage: 'Server words'),
        ),
        isA<ValidationFailure>().having((f) => f.message, 'message', 'Server words'),
      );
    });

    test('status, resend and cancel-pending report their failures', () async {
      final api = FakeDeletion(statusError: httpError(404), resendError: httpError(429));

      expect((await LoadDeletionStatusUseCase(api, _NoBackup(), () => null)()).error, isA<NotFoundFailure>());
      api.statusError = httpError(500);
      expect((await LoadDeletionStatusUseCase(api, _NoBackup(), () => null)()).error, isA<NetworkFailure>());
      expect((await ResendDeletionEmailUseCase(api)() as ResendRateLimited).retryAfter, isNull);
      api.resendError = httpError(404);
      expect(await ResendDeletionEmailUseCase(api)(), isA<ResendNothingPending>());
      api.resendError = httpError(500);
      expect((await ResendDeletionEmailUseCase(api)() as ResendFailed).failure, isA<NetworkFailure>());
      api.cancelPendingError = _offline;
      expect((await CancelPendingDeletionUseCase(api)()).error, isA<OfflineFailure>());
    });

    test('a followed link says done, gone, or why not', () async {
      Future<LinkOutcome> follow(ApiException? e, [DeletionLinkAction action = DeletionLinkAction.confirm]) =>
          FollowDeletionLinkUseCase(FakeDeletion(confirmError: e))(action, 't');

      expect((await follow(null) as LinkDone).graceUntil, DateTime.utc(2026, 12, 31, 12));
      expect((await follow(null, DeletionLinkAction.cancel) as LinkDone).graceUntil, isNull);
      expect(await follow(httpError(410)), isA<LinkGone>());
      expect((await follow(_offline) as LinkFailed).message, m.offlineError);
      expect((await follow(httpError(429)) as LinkFailed).message, m.tooManyAttempts);
      expect((await follow(httpError(500)) as LinkFailed).message, m.linkFailed);
    });

    test('a re-auth code reports rate limit, missing email and other failures', () async {
      Future<ReauthCodeOutcome> send(ApiException e) => SendDeletionReauthCodeUseCase(FakeDeletion(codeError: e))();

      expect((await send(httpError(429, retryAfter: 30)) as ReauthCodeRateLimited).retryAfter?.inSeconds, 30);
      expect((await send(httpError(429)) as ReauthCodeRateLimited).retryAfter, isNull);
      expect(await send(httpError(404)), isA<ReauthCodeNoEmail>());
      expect((await send(_offline) as ReauthCodeFailed).failure, isA<OfflineFailure>());
    });
  });

  group('domain', () {
    test('only a requested deletion can be cancelled', () {
      final request = DeletionRequest(userId: const UserId.value('u'), state: DeletionState.deletionRequested)
        ..cancel();

      expect(request.state, DeletionState.deletionCancelled);
      expect(request.cancel, throwsStateError);
    });

    test('events name themselves and carry no PHI', () {
      final until = DateTime.utc(2030);
      final events = <AppEvent>[
        DeletionRequested(graceUntil: until),
        for (final make in [DeletionCancelled.new, DeletionPurged.new]) make(),
      ];

      expect([for (final e in events) e.eventName], ['deletion_requested', 'deletion_cancelled', 'deletion_purged']);
      expect([
        for (final e in events) e.toJson(),
      ], [
        {'graceUntil': until.toIso8601String()},
        <String, dynamic>{},
        <String, dynamic>{},
      ]);
    });

    test('messages resolve by locale code', () {
      expect(deletionMessagesOf('en-US').title, m.title);
    });

    test('screen states compare by value', () {
      final busy = [true].map((b) => DeletionLinkState(busy: b)).single;
      expect(busy, const DeletionLinkState(busy: true));
      expect(busy.hashCode, const DeletionLinkState(busy: true).hashCode);

      final sheet = [true].map((b) => DeletionReauthSheetState(busy: b)).single;
      expect(sheet, const DeletionReauthSheetState(busy: true));
      expect(sheet.hashCode, const DeletionReauthSheetState(busy: true).hashCode);
    });
  });

  group('flow', () {
    Future<(ProviderContainer, FakeDeletion)> awaiting(FakeDeletion api) async {
      final c = ProviderContainer(overrides: [deletionApiProvider.overrideWithValue(api)])
        ..listen(deletionFlowProvider(DeletionEntry.confirm), (_, __) {});
      addTearDown(c.dispose);
      await c.read(deletionFlowProvider(DeletionEntry.confirm).notifier).loadStatus();
      return (c, api);
    }

    FakeDeletion pending() => FakeDeletion(status: const DeletionStatusResponse(state: 'awaiting_email_confirmation'));

    test('a resend that finds nothing pending re-reads the status', () async {
      final (c, api) = await awaiting(pending()..resendError = httpError(404));
      final before = api.statusCalls;

      await c.read(deletionFlowProvider(DeletionEntry.confirm).notifier).resendEmail();

      expect(api.statusCalls, before + 1);
      expect(c.read(deletionFlowProvider(DeletionEntry.confirm)).submitting, isFalse);
    });

    test('a status that cannot be read is nothing known', () async {
      final c = ProviderContainer(
        overrides: [deletionApiProvider.overrideWithValue(FakeDeletion(statusError: httpError(500)))],
      )..listen(deletionStatusProvider, (_, __) {});
      addTearDown(c.dispose);

      expect(await c.read(deletionStatusProvider.future), isNull);
    });

    test('the code wait counts down to zero, so another code can be asked for', () async {
      final api = FakeDeletion(codeError: httpError(429, retryAfter: 1));
      final c = ProviderContainer(overrides: [deletionApiProvider.overrideWithValue(api)])
        ..listen(deletionReauthSheetProvider, (_, __) {});
      addTearDown(c.dispose);

      await c.read(deletionReauthSheetProvider.notifier).sendCode();
      expect(c.read(deletionReauthSheetProvider).codeWait, 1);
      await Future<void>.delayed(const Duration(milliseconds: 1100));

      expect(c.read(deletionReauthSheetProvider).codeWait, 0);
    });

    test('a code that cannot be sent shows why', () async {
      final c = ProviderContainer(
        overrides: [deletionApiProvider.overrideWithValue(FakeDeletion(codeError: _offline))],
      )..listen(deletionReauthSheetProvider, (_, __) {});
      addTearDown(c.dispose);

      await c.read(deletionReauthSheetProvider.notifier).sendCode();

      expect(c.read(deletionReauthSheetProvider).failure, isA<OfflineFailure>());
      expect(c.read(deletionReauthSheetProvider).codeSent, isFalse);
    });

    test('a failed resend or cancel-request shows why', () async {
      final (c, _) = await awaiting(
        pending()
          ..resendError = httpError(500)
          ..cancelPendingError = _offline,
      );
      DeletionFlow flow() => c.read(deletionFlowProvider(DeletionEntry.confirm));

      await c.read(deletionFlowProvider(DeletionEntry.confirm).notifier).resendEmail();
      expect(flow().failure, isA<NetworkFailure>());
      await c.read(deletionFlowProvider(DeletionEntry.confirm).notifier).cancelPending();
      expect(flow().failure, isA<OfflineFailure>());
      expect(flow().awaitingEmail, isTrue);
    });
  });
}
