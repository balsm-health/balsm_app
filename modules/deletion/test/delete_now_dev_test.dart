import 'package:core/core.dart';
import 'package:deletion/deletion.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'support/fake_deletion_api.dart';

/// "Delete now (dev)": a dev-flavor-only shortcut that erases the account at
/// once via `POST /deletion/immediate`. The server decides whether it is
/// offered (404 when not); staging and prod builds never show it. It goes
/// through the same re-authentication as a normal request.
void main() {
  Future<void> pump(
    WidgetTester tester, {
    required Flavor flavor,
    required FakeDeletion api,
    Future<void> Function()? onDeletedNow,
    bool flagOn = true,
  }) async {
    FlavorConfig.init(brand: AppBrand.balsm, flavor: flavor);
    await tester.pumpWidget(
      ProviderScope(
        retry: noProviderRetry,
        overrides: [deletionApiProvider.overrideWithValue(api)],
        child: MaterialApp(home: DeletionConfirmScreen(onDeletedNow: onDeletedNow, deleteNowEnabled: flagOn)),
      ),
    );
    await tester.pumpAndSettle();
  }

  Future<void> tapDeleteNowAndConfirm(WidgetTester tester) async {
    await tester.ensureVisible(find.text('Delete now (dev)'));
    await tester.tap(find.text('Delete now (dev)'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Delete now'));
    await tester.pumpAndSettle();
  }

  Future<void> reauthWithPassword(WidgetTester tester) async {
    await tester.enterText(find.byKey(const ValueKey('deletion-reauth-password')), 'correct-horse');
    await tester.pump();
    await tester.tap(find.text('Continue'));
    // Not pumpAndSettle: after a 204 the screen keeps its spinner until the
    // host's sign-out navigates away.
    await tester.pump();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
  }

  testWidgets('dev flavor shows the Delete now (dev) action', (tester) async {
    await pump(tester, flavor: Flavor.dev, api: FakeDeletion());

    expect(find.text('Delete now (dev)'), findsOneWidget);
  });

  testWidgets('dev flavor with the account_delete_now flag off hides it', (tester) async {
    await pump(tester, flavor: Flavor.dev, api: FakeDeletion(), flagOn: false);

    expect(find.text('Delete now (dev)'), findsNothing);
  });

  void neverShownCase(Flavor flavor) {
    testWidgets('${flavor.name} flavor never shows it, even with the flag on', (tester) async {
      await pump(tester, flavor: flavor, api: FakeDeletion());

      expect(find.text('Delete now (dev)'), findsNothing);
    });
  }

  [Flavor.staging, Flavor.prod].forEach(neverShownCase);

  testWidgets('cancelling the confirm dialog calls nothing', (tester) async {
    final api = FakeDeletion();
    await pump(tester, flavor: Flavor.dev, api: api);

    await tester.tap(find.text('Delete now (dev)'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();

    expect(api.immediateProofs, isEmpty);
    expect(find.text("Confirm it's you"), findsNothing);
  });

  testWidgets('dismissing the re-auth sheet calls nothing and says nothing', (tester) async {
    final api = FakeDeletion();
    await pump(tester, flavor: Flavor.dev, api: api);

    await tapDeleteNowAndConfirm(tester);
    expect(find.text("Confirm it's you"), findsOneWidget);
    await tester.tapAt(const Offset(10, 10)); // the barrier above the sheet
    await tester.pumpAndSettle();

    // Only the unproven first try, which the server refused.
    expect(api.immediateProofs, [null]);
    expect(find.byType(BalsmErrorBanner), findsNothing);
  });

  testWidgets('204 after re-auth sends the password proof and signs out', (tester) async {
    var signedOut = false;
    final api = FakeDeletion();
    await pump(tester, flavor: Flavor.dev, api: api, onDeletedNow: () async => signedOut = true);

    await tapDeleteNowAndConfirm(tester);
    await reauthWithPassword(tester);

    expect(signedOut, isTrue);
    expect(api.immediateProofs.length, 2);
    expect(api.immediateProofs.last?.toJson(), {'method': 'password', 'password': 'correct-horse'});
  });

  testWidgets('404 says the server does not allow it and stays signed in', (tester) async {
    var signedOut = false;
    await pump(
      tester,
      flavor: Flavor.dev,
      api: FakeDeletion(immediateError: httpError(404)),
      onDeletedNow: () async => signedOut = true,
    );

    await tapDeleteNowAndConfirm(tester);
    await reauthWithPassword(tester);
    await tester.pumpAndSettle();

    expect(find.text("This server doesn't allow immediate deletion"), findsOneWidget);
    expect(signedOut, isFalse);
  });

  testWidgets('an account the server exempts goes straight through, no sheet', (tester) async {
    var signedOut = false;
    final api = FakeDeletion(requireReauth: false);
    await pump(tester, flavor: Flavor.dev, api: api, onDeletedNow: () async => signedOut = true);

    await tester.tap(find.text('Delete now (dev)'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Delete now'));
    // The spinner stays until the host's sign-out navigates away.
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));

    expect(find.text("Confirm it's you"), findsNothing);
    expect(api.immediateProofs, [null]);
    expect(signedOut, isTrue);
  });

  testWidgets('a wrong password is refused with a localized message', (tester) async {
    var signedOut = false;
    await pump(
      tester,
      flavor: Flavor.dev,
      api: FakeDeletion(immediateError: httpError(403, code: 'ReauthFailed')),
      onDeletedNow: () async => signedOut = true,
    );

    await tapDeleteNowAndConfirm(tester);
    await reauthWithPassword(tester);
    await tester.pumpAndSettle();

    expect(find.textContaining("That didn't match your account"), findsOneWidget);
    expect(signedOut, isFalse);
  });
}
