import 'package:core/core.dart';
import 'package:deletion/deletion.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'support/fake_deletion_api.dart';

/// The emailed confirm / cancel links open an in-app screen that follows the
/// link through the JSON endpoints, and falls back to the browser.
void main() {
  Future<void> pump(
    WidgetTester tester,
    FakeDeletion api,
    DeletionLinkAction action, {
    VoidCallback? onOpenInBrowser,
  }) async {
    await tester.pumpWidget(
      ProviderScope(
        retry: noProviderRetry,
        overrides: [deletionApiProvider.overrideWithValue(api)],
        child: MaterialApp(
          home: DeletionLinkScreen(action: action, token: 'tok-1', onOpenInBrowser: onOpenInBrowser),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  testWidgets('opening the link changes nothing until the button is tapped', (tester) async {
    final api = FakeDeletion();
    await pump(tester, api, DeletionLinkAction.confirm);

    expect(find.text('Confirm account deletion'), findsOneWidget);
    expect(api.confirmedTokens, isEmpty);
  });

  testWidgets('confirm sends the token and shows when the account goes', (tester) async {
    final api = FakeDeletion();
    await pump(tester, api, DeletionLinkAction.confirm);

    await tester.tap(find.text('Confirm deletion'));
    await tester.pumpAndSettle();

    expect(api.confirmedTokens, ['tok-1']);
    expect(find.text('Deletion confirmed'), findsOneWidget);
    expect(find.textContaining('Your account will be permanently deleted on'), findsOneWidget);
  });

  testWidgets('cancel sends the token and says the account is safe', (tester) async {
    final api = FakeDeletion();
    await pump(tester, api, DeletionLinkAction.cancel);

    expect(find.text('Keep your account?'), findsOneWidget);
    await tester.tap(find.text('Keep my account'));
    await tester.pumpAndSettle();

    expect(api.cancelledTokens, ['tok-1']);
    expect(find.text('Your account is safe. Nothing was deleted.'), findsOneWidget);
  });

  testWidgets('410 says the link expired or was used, no browser offer', (tester) async {
    await pump(
      tester,
      FakeDeletion(confirmError: httpError(410, code: 'LinkExpired')),
      DeletionLinkAction.confirm,
      onOpenInBrowser: () {},
    );

    await tester.tap(find.text('Confirm deletion'));
    await tester.pumpAndSettle();

    expect(find.textContaining('This link has expired or was already used.'), findsOneWidget);
    expect(find.text('Open in browser'), findsNothing);
  });

  testWidgets('any other failure offers the browser', (tester) async {
    var opened = 0;
    await pump(
      tester,
      FakeDeletion(confirmError: httpError(500)),
      DeletionLinkAction.cancel,
      onOpenInBrowser: () => opened++,
    );

    await tester.tap(find.text('Keep my account'));
    await tester.pumpAndSettle();
    expect(find.text("We couldn't confirm here. You can finish in your browser."), findsOneWidget);
    await tester.tap(find.text('Open in browser'));

    expect(opened, 1);
  });

  testWidgets('rate limited (429) says to wait', (tester) async {
    await pump(tester, FakeDeletion(confirmError: httpError(429)), DeletionLinkAction.confirm, onOpenInBrowser: () {});

    await tester.tap(find.text('Confirm deletion'));
    await tester.pumpAndSettle();

    expect(find.text('Too many attempts. Wait a few minutes and try again.'), findsOneWidget);
  });
}
