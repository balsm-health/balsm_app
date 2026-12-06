import 'dart:async';

import 'package:balsm_api/balsm_api.dart';
import 'package:core/core.dart';
import 'package:deletion/deletion.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'support/fake_deletion_api.dart';

/// Production servers confirm a deletion request by emailed link: intake
/// answers `confirmation: "email"` and no grace period starts until then. The
/// screen follows `GET /account/deletion/status`, read on open and on resume.
void main() {
  const checkEmail = 'Check your email to confirm deleting your account';
  const awaiting = DeletionStatusResponse(
    state: 'awaiting_email_confirmation',
    emailSentTo: 'm***@g***.com',
  );

  test('intake JSON with confirmation email and null grace parses', () {
    final res = DeletionIntakeResponse.fromJson({'grace_until': null, 'confirmation': 'email'});

    expect((res.graceUntil, res.confirmation), (null, 'email'));
  });

  test('an unknown server state reads as nothing pending', () {
    expect(DeletionStatusState.fromWire('something_new'), DeletionStatusState.none);
  });

  Future<ProviderContainer> pump(WidgetTester tester, FakeDeletion api) async {
    FlavorConfig.init(brand: AppBrand.balsm, flavor: Flavor.prod);
    final container = ProviderContainer(
      retry: noProviderRetry,
      overrides: [deletionApiProvider.overrideWithValue(api)],
    );
    addTearDown(container.dispose);
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: const MaterialApp(home: DeletionConfirmScreen()),
      ),
    );
    await tester.pumpAndSettle();
    return container;
  }

  Future<void> requestWithPassword(WidgetTester tester) async {
    await tester.tap(find.text('Yes, delete my account'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const ValueKey('deletion-reauth-password')), 'pw');
    await tester.pump();
    await tester.tap(find.text('Continue'));
    await tester.pump();
    await tester.pump();
  }

  Future<void> resume(WidgetTester tester) async {
    [
      AppLifecycleState.inactive,
      AppLifecycleState.hidden,
      AppLifecycleState.paused,
      AppLifecycleState.hidden,
      AppLifecycleState.inactive,
      AppLifecycleState.resumed,
    ].forEach(tester.binding.handleAppLifecycleStateChanged);
    await tester.pump();
    await tester.pump();
  }

  testWidgets('emailed confirmation shows Check your email, not a countdown', (tester) async {
    await pump(tester, FakeDeletion());

    await requestWithPassword(tester);

    expect(find.text(checkEmail), findsOneWidget);
    expect(find.text('Deletion scheduled for'), findsNothing);
    // Just sent: Resend waits out its cooldown.
    expect(find.text('Resend in 1:00'), findsOneWidget);
  });

  testWidgets('reopening the screen still shows the pending confirmation', (tester) async {
    final api = FakeDeletion();
    final container = await pump(tester, api);
    await requestWithPassword(tester);
    api.statusResponse = awaiting;

    await tester.pumpWidget(const SizedBox());
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: const MaterialApp(home: DeletionConfirmScreen()),
      ),
    );
    await tester.pump();
    await tester.pump();

    expect(find.text(checkEmail), findsOneWidget);
  });

  testWidgets('without a status endpoint the session still remembers the pending email', (tester) async {
    final api = FakeDeletion(statusError: httpError(404));
    final container = await pump(tester, api);
    await requestWithPassword(tester);

    await tester.pumpWidget(const SizedBox());
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: const MaterialApp(home: DeletionConfirmScreen()),
      ),
    );
    await tester.pump();
    await tester.pump();

    expect(find.text(checkEmail), findsOneWidget);
  });

  testWidgets('opens on the server status: masked address, Resend, Cancel request', (tester) async {
    await pump(tester, FakeDeletion(status: awaiting));

    expect(find.text(checkEmail), findsOneWidget);
    expect(find.textContaining('m***@g***.com'), findsOneWidget);
    expect(find.text('Resend email'), findsOneWidget);
    expect(find.text('Cancel request'), findsOneWidget);
    expect(find.text('Yes, delete my account'), findsNothing);
  });

  testWidgets('Resend sends a new link and starts the cooldown', (tester) async {
    final api = FakeDeletion(status: awaiting);
    await pump(tester, api);

    await tester.tap(find.text('Resend email'));
    await tester.pump();
    await tester.pump();

    expect(api.resendCalls, 1);
    expect(find.text('We sent a new link. The previous one no longer works.'), findsOneWidget);
    expect(find.text('Resend in 1:00'), findsOneWidget);

    await tester.pump(const Duration(seconds: 61));
    expect(find.text('Resend email'), findsOneWidget);
  });

  testWidgets('Resend over the limit says so and waits out Retry-After', (tester) async {
    final api = FakeDeletion(status: awaiting, resendError: httpError(429, retryAfter: 1200));
    await pump(tester, api);

    await tester.tap(find.text('Resend email'));
    await tester.pump();
    await tester.pump();

    expect(find.text("You've asked for several emails. Try again later."), findsOneWidget);
    expect(find.text('Resend in 20:00'), findsOneWidget);
    await tester.pump(const Duration(minutes: 21));
  });

  testWidgets('Cancel request drops it and returns to the first step', (tester) async {
    final api = FakeDeletion(status: awaiting);
    final container = await pump(tester, api);

    await tester.tap(find.text('Cancel request'));
    await tester.pumpAndSettle();

    expect(api.cancelPendingCalls, 1);
    expect(find.text('Are you sure?'), findsOneWidget);
    expect(find.text('Your account is safe. Nothing was deleted.'), findsOneWidget);
    expect(container.read(deletionAwaitingEmailProvider), isFalse);
  });

  testWidgets('a scheduled deletion opens on the countdown', (tester) async {
    await pump(
      tester,
      FakeDeletion(
        status: DeletionStatusResponse(
          state: 'scheduled',
          graceUntil: DateTime.now().toUtc().add(const Duration(days: 3)),
        ),
      ),
    );
    await tester.pump(const Duration(seconds: 1));

    expect(find.text('Deletion scheduled for'), findsOneWidget);
    expect(find.text('Cancel deletion'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('coming back to the app re-reads the status', (tester) async {
    final api = FakeDeletion(status: awaiting);
    await pump(tester, api);
    expect(api.statusCalls, 1);

    // Confirmed in the email meanwhile.
    api.statusResponse = DeletionStatusResponse(
      state: 'scheduled',
      graceUntil: DateTime.now().toUtc().add(const Duration(days: 30)),
    );
    await resume(tester);

    expect(api.statusCalls, 2);
    expect(find.text('Deletion scheduled'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
  });

  void explainerButtonCase((String, String) c) {
    final (state, label) = c;
    testWidgets('explainer button with status $state reads "$label"', (tester) async {
      await tester.pumpWidget(
        ProviderScope(
          retry: noProviderRetry,
          overrides: [
            deletionApiProvider.overrideWithValue(FakeDeletion(status: DeletionStatusResponse(state: state))),
          ],
          child: const MaterialApp(home: DeleteAccountScreen()),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text(label), findsOneWidget);
    });
  }

  [
    ('none', 'Request account deletion'),
    ('awaiting_email_confirmation', 'View deletion request'),
    ('scheduled', 'View deletion request'),
  ].forEach(explainerButtonCase);

  group('scheduled without a usable grace date', () {
    testWidgets('status scheduled with no grace_until still shows the scheduled state', (tester) async {
      await pump(tester, FakeDeletion(status: const DeletionStatusResponse(state: 'scheduled')));

      expect(find.text('Deletion scheduled'), findsOneWidget);
      expect(find.text('Cancel deletion'), findsOneWidget);
      expect(find.text('Your account will be deleted when the grace period ends.'), findsOneWidget);
      expect(find.text('Are you sure?'), findsNothing);
      expect(find.text('Yes, delete my account'), findsNothing);
    });

    testWidgets('an intake that starts the grace period without a date shows the scheduled state', (tester) async {
      final api = FakeDeletion(intake: const DeletionIntakeResponse(graceUntil: null, confirmation: 'none'));
      await pump(tester, api);

      await requestWithPassword(tester);
      await tester.pump();

      expect(find.text('Deletion scheduled'), findsOneWidget);
      expect(find.text('Cancel deletion'), findsOneWidget);
      expect(find.text(checkEmail), findsNothing);
    });
  });

  group('stale status reads', () {
    testWidgets("an older status read can't overwrite a newer request result", (tester) async {
      final gate = Completer<void>();
      // The first read is slow and will answer "nothing pending".
      final api = FakeDeletion()..statusGate = gate;
      FlavorConfig.init(brand: AppBrand.balsm, flavor: Flavor.prod);
      await tester.pumpWidget(
        ProviderScope(
          retry: noProviderRetry,
          overrides: [deletionApiProvider.overrideWithValue(api)],
          child: const MaterialApp(home: DeletionConfirmScreen()),
        ),
      );
      await tester.pump();
      // Later reads answer at once; only the first one is held.
      api.statusGate = null;

      await requestWithPassword(tester);
      expect(find.text(checkEmail), findsOneWidget);

      // The first read lands last, with its old "nothing pending".
      gate.complete();
      await tester.pump();
      await tester.pump();

      expect(find.text(checkEmail), findsOneWidget);
      expect(find.text('Are you sure?'), findsNothing);
      await tester.pumpWidget(const SizedBox());
    });

    testWidgets('coming back while a request is in flight does not re-read', (tester) async {
      final gate = Completer<void>();
      final api = FakeDeletion(status: awaiting)..cancelPendingGate = gate;
      await pump(tester, api);
      expect(api.statusCalls, 1);

      await tester.tap(find.text('Cancel request'));
      // In flight: resume arrives before the answer.
      await resume(tester);

      expect(api.statusCalls, 1);
      gate.complete();
      await tester.pumpAndSettle();
    });
  });
}
