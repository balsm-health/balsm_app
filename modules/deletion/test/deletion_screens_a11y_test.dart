import 'package:balsm_api/balsm_api.dart';
import 'package:core/core.dart';
import 'package:deletion/deletion.dart';
import 'package:deletion/src/i18n/strings.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'support/fake_deletion_api.dart';
import 'support/screen_harness.dart';

/// Every deletion screen, empty and with data: the four accessibility
/// guidelines, what each control is called, and where it leads.
const _m = Messages();

class _Reauth implements ReauthPort {
  @override
  Future<AppResult<void>> requestChallenge(ReauthChannel channel, String identifier) async => AppResult.success(null);

  @override
  Future<AppResult<void>> verify(ReauthCredentials credentials) async => AppResult.success(null);
}

class _NoDate extends FakeDeletion {
  @override
  Future<DeletionLinkConfirmResponse> confirmByLink(String token, {CancelToken? cancelToken}) async =>
      const DeletionLinkConfirmResponse();
}

void main() {
  DeletionStatusResponse scheduled([DateTime? until]) => DeletionStatusResponse(state: 'scheduled', graceUntil: until);
  Finder back() => find.bySemanticsLabel('Back');

  group('explainer', () {
    testWidgets('nothing pending: the button leads to the confirmation', (tester) async {
      await pumpRoute(tester, '/deletion/request', overrides: [deletionApiProvider.overrideWithValue(FakeDeletion())]);

      await expectAccessible(tester);
      expect(find.bySemanticsLabel(_m.requestDeletion), findsOneWidget);
      await tester.tap(find.text(_m.requestDeletion));
      await tester.pumpAndSettle();
      expect(find.text(_m.areYouSure), findsOneWidget);
    });

    testWidgets('a pending request is offered for viewing, and back leaves', (tester) async {
      await pumpRoute(
        tester,
        '/deletion/request',
        overrides: [deletionApiProvider.overrideWithValue(FakeDeletion(status: scheduled()))],
      );

      await expectAccessible(tester);
      expect(find.text(_m.viewRequest), findsOneWidget);
      await tester.tap(back());
      await tester.pumpAndSettle();
      expect(find.text('home'), findsOneWidget);
    });
  });

  group('confirmation', () {
    Future<void> open(WidgetTester tester, FakeDeletion api) =>
        pumpRoute(tester, '/deletion/confirm', overrides: [deletionApiProvider.overrideWithValue(api)]);

    testWidgets('nothing pending', (tester) async {
      await open(tester, FakeDeletion());

      await expectAccessible(tester);
      await tester.tap(back());
      await tester.pumpAndSettle();
      expect(find.text('home'), findsOneWidget);
    });

    testWidgets('scheduled: a countdown in words, and Done goes home', (tester) async {
      final until = DateTime.now().toUtc().add(const Duration(days: 3, hours: 2, minutes: 30));
      await open(tester, FakeDeletion(status: scheduled(until)));

      await expectAccessible(tester);
      expect(find.text(_m.remainingDays(3, 2)), findsOneWidget);
      await tester.pump(const Duration(seconds: 1));
      await tester.tap(find.text('Done'));
      await tester.pumpAndSettle();
      expect(find.text('home'), findsOneWidget);
    });

    testWidgets('under a day left is counted in hours', (tester) async {
      await open(tester, FakeDeletion(status: scheduled(DateTime.now().toUtc().add(const Duration(hours: 5)))));

      expect(find.textContaining('4h 59m'), findsOneWidget);
    });

    testWidgets('a passed deadline says the grace period ended', (tester) async {
      await open(tester, FakeDeletion(status: scheduled(DateTime.utc(2000))));

      expect(find.text(_m.graceEnded), findsOneWidget);
    });

    testWidgets('scheduled without a date can still be cancelled', (tester) async {
      await open(tester, FakeDeletion(status: scheduled()));

      await expectAccessible(tester);
      expect(find.text(_m.scheduledDateUnknown), findsOneWidget);
      await tester.tap(find.text(_m.publicCancelAction));
      await tester.pumpAndSettle();
      expect(find.text(_m.safeBody), findsOneWidget);
      expect(find.text(_m.returnHome), findsOneWidget);
    });

    testWidgets('waiting for the email: resend cools down, Done goes home', (tester) async {
      final api = FakeDeletion(status: const DeletionStatusResponse(state: 'awaiting_email_confirmation'));
      await open(tester, api);

      await expectAccessible(tester);
      expect(find.text(_m.checkEmailBody), findsOneWidget);
      await tester.tap(find.text(_m.resendEmail));
      await tester.pumpAndSettle();
      expect(find.text(_m.resendIn('1:00')), findsOneWidget);
      expect(find.text(_m.resendSent), findsOneWidget);
      await tester.tap(find.text('Done'));
      await tester.pumpAndSettle();
      expect(find.text('home'), findsOneWidget);
    });
  });

  testWidgets('cancelled: says nothing was deleted and returns home', (tester) async {
    await pumpRoute(tester, '/deletion/cancelled');

    await expectAccessible(tester);
    expect(find.text(_m.cancelled), findsOneWidget);
    await tester.tap(find.text(_m.returnHome));
    await tester.pumpAndSettle();
    expect(find.text('home'), findsOneWidget);
  });

  group('public delete', () {
    testWidgets('the form, before anything is typed', (tester) async {
      await pumpRoute(tester, '/account/delete', overrides: [reauthPortProvider.overrideWithValue(_Reauth())]);

      await expectAccessible(tester);
    });

    testWidgets('verified by link: a failure offers retry, success without a date says soon', (tester) async {
      final api = FakeDeletion(requireReauth: false, intakeError: httpError(500));
      await pumpScreen(
        tester,
        const PublicDeleteScreen(alreadyVerified: true),
        overrides: [deletionApiProvider.overrideWithValue(api)],
      );
      await tester.tap(find.text(_m.requestDeletion));
      await tester.pumpAndSettle();
      expect(find.text(_m.genericError), findsOneWidget);
      await expectAccessible(tester);

      api
        ..intakeError = null
        ..intake = const DeletionIntakeResponse(graceUntil: null);
      await tester.tap(find.text('Retry'));
      await tester.pumpAndSettle();
      expect(find.text(_m.deletedOn(_m.soon)), findsOneWidget);
      await expectAccessible(tester);
    });
  });

  testWidgets('public cancel: a verified code cancels, and says nothing was deleted', (tester) async {
    await pumpRoute(
      tester,
      '/account/delete-cancelled',
      overrides: [
        reauthPortProvider.overrideWithValue(_Reauth()),
        deletionApiProvider.overrideWithValue(FakeDeletion()),
      ],
    );
    await expectAccessible(tester);

    await tester.enterText(find.byType(TextField).first, 'someone');
    await tester.pump();
    await tester.tap(find.text(_m.sendCode));
    await tester.pump();
    await tester.enterText(find.byType(TextField).last, '123456');
    await tester.pump();
    await tester.tap(find.text(_m.publicCancelAction));
    await tester.pumpAndSettle();

    expect(find.text(_m.safeBody), findsOneWidget);
    await expectAccessible(tester);
  });

  group('signed in while scheduled', () {
    Future<void> open(WidgetTester tester, FakeDeletion api, {DateTime? graceUntil}) => pumpScreen(
          tester,
          PostDeletionLoginScreen(graceUntil: graceUntil),
          overrides: [deletionApiProvider.overrideWithValue(api)],
        );

    testWidgets('without a date it says soon, and back leaves', (tester) async {
      await open(tester, FakeDeletion());

      expect(find.text(_m.scheduledOn(_m.soon)), findsOneWidget);
      await expectAccessible(tester);
      await tester.tap(back());
      await tester.pumpAndSettle();
      expect(find.text('home'), findsOneWidget);
    });

    testWidgets('with a date it names the day', (tester) async {
      await open(tester, FakeDeletion(), graceUntil: DateTime.utc(2030, 1, 15, 12));

      expect(find.text(_m.scheduledOn('January 15, 2030')), findsOneWidget);
      await expectAccessible(tester);
    });

    testWidgets('a failed cancel is shown, and cancelling leads to the cancelled screen', (tester) async {
      final api = FakeDeletion()..cancelError = httpError(409);
      await open(tester, api);

      await tester.tap(find.text(_m.publicCancelAction));
      await tester.pumpAndSettle();
      expect(find.byType(BalsmErrorBanner), findsOneWidget);
      await expectAccessible(tester);

      api.cancelError = null;
      await tester.tap(find.text(_m.publicCancelAction));
      await tester.pumpAndSettle();
      expect(find.text(_m.returnHome), findsOneWidget);
    });
  });

  group('emailed link', () {
    Future<void> open(WidgetTester tester, FakeDeletion api, Widget screen) =>
        pumpScreen(tester, screen, overrides: [deletionApiProvider.overrideWithValue(api)]);

    testWidgets('confirming: asks, confirms, and Done closes', (tester) async {
      await open(tester, FakeDeletion(), const DeletionLinkScreen(action: DeletionLinkAction.confirm, token: 't'));
      await expectAccessible(tester);

      await tester.tap(find.widgetWithText(PButton, _m.confirm));
      await tester.pumpAndSettle();
      expect(find.text(_m.linkConfirmedTitle), findsOneWidget);
      await expectAccessible(tester);

      await tester.tap(find.text('Done'));
      await tester.pumpAndSettle();
      expect(find.text('home'), findsOneWidget);
    });

    testWidgets('a confirmed link without a date still says it is scheduled', (tester) async {
      await open(tester, _NoDate(), const DeletionLinkScreen(action: DeletionLinkAction.confirm, token: 't'));

      await tester.tap(find.widgetWithText(PButton, _m.confirm));
      await tester.pumpAndSettle();

      expect(find.text(_m.scheduledBody), findsOneWidget);
    });

    testWidgets('a failure offers the browser; back closes', (tester) async {
      var opened = 0;
      await open(
        tester,
        FakeDeletion(confirmError: httpError(500)),
        DeletionLinkScreen(action: DeletionLinkAction.cancel, token: 't', onOpenInBrowser: () => opened++),
      );

      await tester.tap(find.text(_m.keepAccount));
      await tester.pumpAndSettle();
      expect(find.text(_m.linkFailed), findsOneWidget);
      await expectAccessible(tester);
      await tester.tap(find.text(_m.openInBrowser));
      expect(opened, 1);

      await tester.tap(back());
      await tester.pumpAndSettle();
      expect(find.text('home'), findsOneWidget);
    });

    testWidgets('a host that closes its own screen is asked to', (tester) async {
      var closed = 0;
      await open(
        tester,
        FakeDeletion(),
        DeletionLinkScreen(action: DeletionLinkAction.cancel, token: 't', onClose: () => closed++),
      );

      await tester.tap(back());
      expect(closed, 1);
    });
  });

  testWidgets('re-auth sheet: password, providers and an emailed code, each named', (tester) async {
    await pumpRoute(
      tester,
      '/deletion/confirm',
      overrides: [
        deletionApiProvider
            .overrideWithValue(FakeDeletion(reauthMethods: ['password', 'apple', 'google', 'email_code'])),
        deletionReauthPortProvider.overrideWithValue(FakeReauthPort(providers: DeletionReauthProvider.values)),
      ],
    );
    await tester.tap(find.text(_m.confirmAction));
    await tester.pumpAndSettle();
    await expectAccessible(tester);

    final semantics = tester.ensureSemantics();
    tester.semantics.tap(find.semantics.byLabel(_m.reauthShowPassword));
    await tester.pumpAndSettle();
    expect(find.bySemanticsLabel(_m.reauthHidePassword), findsOneWidget);
    await tester.tap(find.bySemanticsLabel(_m.reauthHidePassword));
    await tester.pumpAndSettle();
    expect(find.bySemanticsLabel(_m.reauthShowPassword), findsOneWidget);
    semantics.dispose();

    await tester.tap(find.text(_m.reauthEmailCode));
    await tester.pumpAndSettle();
    await expectAccessible(tester);
  });
}
