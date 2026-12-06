import 'package:core/core.dart';
import 'package:deletion/deletion.dart';
import 'package:deletion/src/i18n/messages.i69n.dart';
import 'package:deletion/src/i18n/messages_ar.i69n.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'support/fake_backup_erasure.dart';
import 'support/fake_deletion_api.dart';

/// The re-auth sheet is built from what the server says this account can use
/// (the 403 `methods` list), narrowed to what this device can run. Accounts
/// with any email on file can always get a 6-digit code by email.
void main() {
  const passwordField = ValueKey('deletion-reauth-password');
  const codeField = ValueKey('deletion-reauth-code');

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

  /// Not pumpAndSettle: the resend countdown ticks every second, and settling
  /// would run it out.
  Future<void> settle(WidgetTester tester) async {
    await tester.pump();
    await tester.pump();
  }

  const both = [DeletionReauthProvider.apple, DeletionReauthProvider.google];

  group('the sheet follows the server methods', () {
    testWidgets('no password on the account: no password field', (tester) async {
      await pump(tester, FakeDeletion(reauthMethods: ['google', 'email_code']), FakeReauthPort(providers: both));

      expect(find.text("Confirm it's you"), findsOneWidget);
      expect(find.byKey(passwordField), findsNothing);
      expect(find.text('Continue with Google'), findsOneWidget);
      expect(find.text('Continue with Apple'), findsNothing);
      expect(find.text('Email me a code'), findsOneWidget);
    });

    testWidgets('a provider the account has but this device cannot run is not offered', (tester) async {
      await pump(
        tester,
        FakeDeletion(reauthMethods: ['apple', 'email_code']),
        FakeReauthPort(providers: const [DeletionReauthProvider.google]),
      );

      expect(find.text('Continue with Apple'), findsNothing);
      expect(find.text('Continue with Google'), findsNothing);
      expect(find.text('Email me a code'), findsOneWidget);
    });

    testWidgets('password only', (tester) async {
      await pump(tester, FakeDeletion(reauthMethods: ['password']), FakeReauthPort(providers: both));

      expect(find.byKey(passwordField), findsOneWidget);
      expect(find.text('Continue with Apple'), findsNothing);
      expect(find.text('Continue with Google'), findsNothing);
      expect(find.text('Email me a code'), findsNothing);
      expect(find.text('or'), findsNothing);
    });

    testWidgets('nothing this device can use says so instead of an empty sheet', (tester) async {
      await pump(tester, FakeDeletion(reauthMethods: ['apple']), FakeReauthPort());

      expect(
        find.text("This device can't confirm your sign-in. Try on the device you use to sign in."),
        findsOneWidget,
      );
    });
  });

  group('email me a code', () {
    testWidgets('sends, takes the 6 digits, and sends the request with the code', (tester) async {
      final api = FakeDeletion(reauthMethods: ['email_code']);
      await pump(tester, api, FakeReauthPort());

      await tester.tap(find.text('Email me a code'));
      await settle(tester);

      expect(api.codeCalls, 1);
      expect(find.textContaining('m***@p***.com'), findsOneWidget);
      expect(find.text('Resend code in 1:00'), findsOneWidget);

      await tester.enterText(find.byKey(codeField), '12345');
      await tester.pump();
      final continueButton = find.widgetWithText(PButton, 'Continue');
      expect(tester.widget<PButton>(continueButton).onTap, isNull);

      await tester.enterText(find.byKey(codeField), '123456');
      await tester.pump();
      await tester.tap(continueButton);
      await tester.pumpAndSettle();

      expect(api.intakeProofs.last?.toJson(), {'method': 'email_code', 'code': '123456'});
      expect(find.text('Check your email to confirm deleting your account'), findsOneWidget);
    });

    testWidgets('resend works once the countdown ends', (tester) async {
      final api = FakeDeletion(reauthMethods: ['email_code']);
      await pump(tester, api, FakeReauthPort());

      await tester.tap(find.text('Email me a code'));
      await settle(tester);
      await tester.pump(const Duration(seconds: 30));
      expect(find.text('Resend code in 0:30'), findsOneWidget);

      await tester.pump(const Duration(seconds: 31));
      await tester.tap(find.text('Resend code'));
      await settle(tester);

      expect(api.codeCalls, 2);
      expect(find.text('Resend code in 1:00'), findsOneWidget);
      await tester.pump(const Duration(seconds: 61));
    });

    testWidgets('429 says to wait and holds resend for Retry-After', (tester) async {
      final api = FakeDeletion(reauthMethods: ['email_code'], codeError: httpError(429, retryAfter: 120));
      await pump(tester, api, FakeReauthPort());

      await tester.tap(find.text('Email me a code'));
      await settle(tester);

      expect(find.text('Too many attempts. Wait a few minutes and try again.'), findsOneWidget);
      await tester.pump(const Duration(seconds: 121));
    });

    testWidgets('no email on file says so', (tester) async {
      final api = FakeDeletion(reauthMethods: ['email_code'], codeError: httpError(404, code: 'NoEmailOnFile'));
      await pump(tester, api, FakeReauthPort());

      await tester.tap(find.text('Email me a code'));
      await settle(tester);

      expect(find.text("There's no email address on this account to send a code to."), findsOneWidget);
      expect(find.byKey(codeField), findsNothing);
    });
  });

  group('re-auth is recognised by its code, not its text', () {
    test('403 ReauthRequired becomes a typed failure carrying the methods', () async {
      final api = FakeDeletion(reauthMethods: ['password', 'email_code']);
      final result = await RequestDeletionUseCase(api, EventBus(), FakeBackupErasure(), () => null).call();
      final failure = (result as AppFailureResult).failure;

      expect(failure, isA<ReauthRequiredFailure>());
      expect(isReauthRequired(failure), isTrue);
      expect(reauthMethodsOf(failure), {DeletionReauthMethod.password, DeletionReauthMethod.emailCode});
    });

    test('a failure that merely reads the same is not a re-auth request', () {
      expect(isReauthRequired(UnauthorizedFailure(const Messages().reauthRequired)), isFalse);
    });

    test('unknown methods are ignored', () {
      expect(
        reauthMethodsOf(const ReauthRequiredFailure('x', methods: ['password', 'passkey'])),
        {DeletionReauthMethod.password},
      );
    });
  });

  test('every new string has an Arabic translation', () {
    const en = Messages();
    const ar = Messages_ar();
    final pairs = <(String, String)>[
      (en.reauthEmailCode, ar.reauthEmailCode),
      (en.reauthCodeSentTo('x'), ar.reauthCodeSentTo('x')),
      (en.reauthCodeSent, ar.reauthCodeSent),
      (en.reauthCodeLabel, ar.reauthCodeLabel),
      (en.reauthResendCode, ar.reauthResendCode),
      (en.reauthResendCodeIn('0:30'), ar.reauthResendCodeIn('0:30')),
      (en.reauthNoEmail, ar.reauthNoEmail),
      (en.reauthUnavailable, ar.reauthUnavailable),
      (en.scheduledDateUnknown, ar.scheduledDateUnknown),
    ];
    for (final (e, a) in pairs) {
      expect(a, isNot(e));
      expect(a, matches(RegExp('[؀-ۿ]')));
    }
  });

  group('design system', () {
    testWidgets('the sheet is drawn with the sign-in parts, not stock Material', (tester) async {
      await pump(
        tester,
        FakeDeletion(reauthMethods: ['password', 'apple', 'google', 'email_code']),
        FakeReauthPort(providers: both),
      );

      // Fields: the sign-in AuthInput, with a show/hide toggle on the password.
      expect(find.ancestor(of: find.byKey(passwordField), matching: find.byType(AuthInput)), findsOneWidget);
      expect(find.bySemanticsLabel('Show password'), findsOneWidget);
      // Buttons: PButton for actions, the shared SocialButton (real marks) for providers.
      expect(find.widgetWithText(PButton, 'Continue'), findsOneWidget);
      expect(find.widgetWithText(PButton, 'Email me a code'), findsOneWidget);
      expect(find.byType(SocialButton), findsNWidgets(2));
      expect(
        tester.widgetList<SocialButton>(find.byType(SocialButton)).map((b) => b.brand),
        [SocialBrand.apple, SocialBrand.google],
      );
      expect(find.byType(OrDivider), findsOneWidget);
      expect(find.byType(SheetGrab), findsOneWidget);

      // None of the stock Material controls the sheet used to show.
      expect(find.byType(BalsmButton), findsNothing);
      expect(find.byType(BalsmTextField), findsNothing);
      expect(find.byType(ElevatedButton), findsNothing);
      expect(find.byType(OutlinedButton), findsNothing);
      expect(find.byType(TextFormField), findsNothing);
      expect(find.byType(Divider), findsNothing);
      expect(find.byIcon(Icons.account_circle_outlined), findsNothing);
    });

    testWidgets('the password toggle shows and hides the password', (tester) async {
      await pump(tester, FakeDeletion(reauthMethods: ['password']), FakeReauthPort(providers: both));

      bool obscured() => tester.widget<TextField>(find.byKey(passwordField)).obscureText;
      expect(obscured(), isTrue);
      await tester.tap(find.bySemanticsLabel('Show password'));
      await tester.pump();
      expect(obscured(), isFalse);
      await tester.tap(find.bySemanticsLabel('Hide password'));
      await tester.pump();
      expect(obscured(), isTrue);
    });
  });
}
