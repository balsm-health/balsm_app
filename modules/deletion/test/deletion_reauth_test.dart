import 'package:balsm_api/balsm_api.dart';
import 'package:core/core.dart';
import 'package:deletion/deletion.dart';
import 'package:deletion/src/i18n/messages.i69n.dart';
import 'package:deletion/src/i18n/messages_ar.i69n.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'support/fake_deletion_api.dart';

/// A deletion request goes first without proof. When the server asks for a
/// recent sign-in (403 `ReauthRequired`) the sheet offers the password, or
/// Apple/Google through the sign-in credential ports, and the request goes
/// again with the proof. Exempt accounts never see the sheet. Closing a sheet
/// is never an error.
void main() {
  Future<void> pump(WidgetTester tester, FakeDeletion api, FakeReauthPort port) async {
    FlavorConfig.init(brand: AppBrand.balsm, flavor: Flavor.prod);
    await tester.pumpWidget(
      ProviderScope(
        retry: noProviderRetry,
        overrides: [
          deletionApiProvider.overrideWithValue(api),
          deletionReauthPortProvider.overrideWithValue(port),
        ],
        child: const MaterialApp(home: DeletionConfirmScreen()),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Yes, delete my account'));
    await tester.pumpAndSettle();
  }

  testWidgets('the sheet offers the password and each provider this device has', (tester) async {
    await pump(
      tester,
      FakeDeletion(),
      FakeReauthPort(providers: const [DeletionReauthProvider.apple, DeletionReauthProvider.google]),
    );

    expect(find.text("Confirm it's you"), findsOneWidget);
    expect(find.byKey(const ValueKey('deletion-reauth-password')), findsOneWidget);
    expect(find.text('Continue with Apple'), findsOneWidget);
    expect(find.text('Continue with Google'), findsOneWidget);
  });

  testWidgets('no providers: password only, no "or"', (tester) async {
    await pump(tester, FakeDeletion(), FakeReauthPort());

    expect(find.text('or'), findsNothing);
    expect(find.text('Continue with Apple'), findsNothing);
  });

  testWidgets('Apple sends its token and raw nonce with the request', (tester) async {
    final api = FakeDeletion();
    final port = FakeReauthPort(
      providers: const [DeletionReauthProvider.apple],
      answer: const SocialReauthProof(AppleReauth(idToken: 'apple.jwt', nonce: 'raw')),
    );
    await pump(tester, api, port);

    await tester.tap(find.text('Continue with Apple'));
    await tester.pumpAndSettle();

    expect(port.asked, [DeletionReauthProvider.apple]);
    expect(api.intakeProofs.first, isNull);
    expect(api.intakeProofs.last?.toJson(), {'method': 'apple', 'id_token': 'apple.jwt', 'nonce': 'raw'});
    expect(find.text('Check your email to confirm deleting your account'), findsOneWidget);
  });

  testWidgets('Google sends its token', (tester) async {
    final api = FakeDeletion();
    await pump(
      tester,
      api,
      FakeReauthPort(
        providers: const [DeletionReauthProvider.google],
        answer: const SocialReauthProof(GoogleReauth(idToken: 'google.jwt')),
      ),
    );

    await tester.tap(find.text('Continue with Google'));
    await tester.pumpAndSettle();

    expect(api.intakeProofs.last?.toJson(), {'method': 'google', 'id_token': 'google.jwt'});
  });

  testWidgets('closing the provider sheet stays silent and sends nothing', (tester) async {
    final api = FakeDeletion();
    await pump(tester, api, FakeReauthPort(providers: const [DeletionReauthProvider.apple]));

    await tester.tap(find.text('Continue with Apple'));
    await tester.pumpAndSettle();

    expect(find.text("Confirm it's you"), findsOneWidget);
    expect(find.byType(BalsmErrorBanner), findsNothing);
    expect(api.intakeProofs, [null]);
  });

  testWidgets('a provider failure is said in the sheet', (tester) async {
    final api = FakeDeletion();
    await pump(
      tester,
      api,
      FakeReauthPort(providers: const [DeletionReauthProvider.google], answer: const SocialReauthFailed()),
    );

    await tester.tap(find.text('Continue with Google'));
    await tester.pumpAndSettle();

    expect(find.text("Couldn't confirm your sign-in. Try again."), findsOneWidget);
    expect(api.intakeProofs, [null]);
  });

  testWidgets('an account the server exempts (no password) never sees the sheet', (tester) async {
    final api = FakeDeletion(requireReauth: false);
    await pump(tester, api, FakeReauthPort());

    expect(find.text("Confirm it's you"), findsNothing);
    expect(api.intakeProofs, [null]);
    expect(find.text('Check your email to confirm deleting your account'), findsOneWidget);
  });

  testWidgets('device-only accounts never see the sheet', (tester) async {
    final api = FakeDeletion();
    await pump(tester, api, FakeReauthPort(isRequired: false));

    expect(find.text("Confirm it's you"), findsNothing);
    expect(api.intakeProofs, [null]);
    expect(find.text("Sign in again to confirm it's you."), findsOneWidget);
  });

  void forbiddenCase((String, String) c) {
    final (code, message) = c;
    testWidgets('403 $code shows our own message', (tester) async {
      await pump(tester, FakeDeletion(intakeError: httpError(403, code: code)), FakeReauthPort());
      await tester.enterText(find.byKey(const ValueKey('deletion-reauth-password')), 'pw');
      await tester.pump();
      await tester.tap(find.text('Continue'));
      await tester.pumpAndSettle();

      expect(find.textContaining(message), findsOneWidget);
      expect(find.text('Yes, delete my account'), findsOneWidget);
    });
  }

  [
    ('ReauthFailed', "That didn't match your account"),
    ('ReauthRequired', "Sign in again to confirm it's you."),
  ].forEach(forbiddenCase);

  testWidgets('too many re-auth attempts (429) says to wait', (tester) async {
    await pump(tester, FakeDeletion(intakeError: httpError(429)), FakeReauthPort());
    await tester.enterText(find.byKey(const ValueKey('deletion-reauth-password')), 'pw');
    await tester.pump();
    await tester.tap(find.text('Continue'));
    await tester.pumpAndSettle();

    expect(find.text('Too many attempts. Wait a few minutes and try again.'), findsOneWidget);
  });

  test('every new string has an Arabic translation', () {
    const en = Messages();
    const ar = Messages_ar();
    final pairs = <(String, String)>[
      (en.reauthTitle, ar.reauthTitle),
      (en.reauthBody, ar.reauthBody),
      (en.reauthPasswordLabel, ar.reauthPasswordLabel),
      (en.reauthApple, ar.reauthApple),
      (en.reauthGoogle, ar.reauthGoogle),
      (en.reauthSocialFailed, ar.reauthSocialFailed),
      (en.reauthFailed, ar.reauthFailed),
      (en.reauthRequired, ar.reauthRequired),
      (en.tooManyAttempts, ar.tooManyAttempts),
      (en.checkEmailSentTo('x'), ar.checkEmailSentTo('x')),
      (en.resendEmail, ar.resendEmail),
      (en.resendIn('0:30'), ar.resendIn('0:30')),
      (en.resendSent, ar.resendSent),
      (en.resendLimited, ar.resendLimited),
      (en.cancelRequest, ar.cancelRequest),
      (en.viewRequest, ar.viewRequest),
      (en.linkConfirmTitle, ar.linkConfirmTitle),
      (en.linkConfirmBody, ar.linkConfirmBody),
      (en.linkConfirmedTitle, ar.linkConfirmedTitle),
      (en.linkCancelTitle, ar.linkCancelTitle),
      (en.linkCancelBody, ar.linkCancelBody),
      (en.keepAccount, ar.keepAccount),
      (en.linkExpired, ar.linkExpired),
      (en.linkFailed, ar.linkFailed),
      (en.openInBrowser, ar.openInBrowser),
      (en.genericError, ar.genericError),
      (en.offlineError, ar.offlineError),
    ];
    void hasArabic((String, String) pair) {
      final (e, a) = pair;
      expect(a, isNot(e));
      expect(a, matches(RegExp('[؀-ۿ]')));
    }

    pairs.forEach(hasArabic);
  });
}
