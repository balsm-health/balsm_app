import 'package:app/balsm_app/app_state.dart';
import 'package:app/balsm_app/auth/account_email.dart';
import 'package:app/balsm_app/screens/profile_subscreens.dart';
import 'package:auth/auth.dart';
import 'package:core/core.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mocktail/mocktail.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _MockSignInMethods extends Mock implements SignInMethodsUseCase {}

SignInMethod _m(SignInMethodProvider p, String? email) => SignInMethod(provider: p, canDisconnect: true, email: email);

/// Privacy & data → Security → "Email" shows the account's email. A social
/// account has no email identity, so it shows the provider's address instead;
/// an email the user set themselves always wins.
void main() {
  group('accountEmailFrom', () {
    test('the email sign-in identity wins over a provider address', () {
      expect(
        accountEmailFrom([
          _m(SignInMethodProvider.google, 'g@example.com'),
          _m(SignInMethodProvider.email, 'own@example.com'),
        ]),
        'own@example.com',
      );
    });

    test('a Google-only account shows the Google address', () {
      expect(accountEmailFrom([_m(SignInMethodProvider.google, 'g@example.com')]), 'g@example.com');
    });

    test('an Apple-only account shows the relay address', () {
      expect(
        accountEmailFrom([_m(SignInMethodProvider.apple, 'x@privaterelay.appleid.com')]),
        'x@privaterelay.appleid.com',
      );
    });

    test('a blank or missing provider address is skipped', () {
      expect(
        accountEmailFrom([_m(SignInMethodProvider.apple, null), _m(SignInMethodProvider.google, ' ')]),
        isNull,
      );
      expect(accountEmailFrom(const []), isNull);
    });
  });

  group('Privacy & data email row', () {
    late PatientAppState state;
    late _MockSignInMethods methods;

    setUp(() {
      state = PatientAppState();
      methods = _MockSignInMethods();
    });

    Future<void> pump(WidgetTester tester) async {
      SharedPreferences.setMockInitialValues(const {});
      final kv = SharedPrefsKVDataSource(await SharedPreferences.getInstance());
      final consent = await AnalyticsConsent.load(kv);
      final replay = await ReplayConsent.load(kv);
      tester.view.physicalSize = const Size(390, 900);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });
      await tester.pumpWidget(
        ProviderScope(
          retry: noProviderRetry,
          overrides: [
            analyticsConsentProvider.overrideWith((ref) => consent),
            replayConsentProvider.overrideWith((ref) => replay),
            signInMethodsUseCaseProvider.overrideWithValue(methods),
          ],
          child: AppScope(state: state, child: MaterialApp(home: PrivacyDataScreen(s: state))),
        ),
      );
      await tester.pumpAndSettle();
    }

    testWidgets('a Google account with no email shows the Google address', (tester) async {
      when(() => methods.list()).thenAnswer(
        (_) async => AppResult.success([_m(SignInMethodProvider.google, 'g@example.com')]),
      );

      await pump(tester);

      expect(find.text('g@example.com'), findsOneWidget);
    });

    testWidgets('an address the user set is never replaced by the provider one', (tester) async {
      when(() => methods.list()).thenAnswer(
        (_) async => AppResult.success([
          _m(SignInMethodProvider.google, 'g@example.com'),
          _m(SignInMethodProvider.email, 'own@example.com'),
        ]),
      );

      await pump(tester);

      expect(find.text('own@example.com'), findsOneWidget);
      expect(find.text('g@example.com'), findsNothing);
    });

    testWidgets('offline, it falls back to the address from this sign-in', (tester) async {
      when(() => methods.list()).thenAnswer((_) async => AppResult.failure(const NetworkFailure()));
      state.adoptProviderEmail('g@example.com');

      await pump(tester);

      expect(find.text('g@example.com'), findsOneWidget);
    });
  });
}
