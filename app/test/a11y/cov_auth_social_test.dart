import 'package:app/balsm_app/app_state.dart';
import 'package:app/balsm_app/auth/account_link_controller.dart' show LinkExit;
import 'package:app/balsm_app/auth/server_social_providers.dart';
import 'package:app/balsm_app/flags.dart';
import 'package:app/balsm_app/routes.dart';
import 'package:app/balsm_app/screens/account_link_flow.dart';
import 'package:app/balsm_app/screens/social_sign_in_block.dart';
import 'package:auth/auth.dart';
import 'package:core/core.dart';
import 'package:flutter/foundation.dart' show TargetPlatform, debugDefaultTargetPlatformOverride;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mocktail/mocktail.dart';

import '../support/cov_auth_harness.dart';
import '../support/flag_overrides.dart';
import '../support/server_providers.dart';

class _SignIn extends Mock implements SignInUseCase {}

class _Google extends Mock implements SocialCredentialsPort {}

/// Where the linking flow's "start over" and "use my password" exits lead from
/// the social buttons. Every value is synthetic.
void main() {
  setUp(() {
    FlavorConfig.init(
      brand: AppBrand.balsm,
      flavor: Flavor.dev,
      servers: const [ServerPreset(label: 'Local', apiBaseUrl: 'http://localhost:5050')],
      googleServerClientId: 'web-client.apps.googleusercontent.com',
      googleIosClientId: 'ios-client.apps.googleusercontent.com',
    );
  });

  testWidgets('start over asks the provider again; password sign-in opens the sign-in screen', (tester) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.android;
    final signIn = _SignIn();
    final google = _Google();
    const offer = AccountLinkOffer(
      ticket: 't',
      provider: LinkProvider.google,
      expiresIn: Duration(minutes: 5),
      email: 'jane.doe@example.test',
    );
    when(google.obtain).thenAnswer((_) async => const SocialCredentials(idToken: 'id', email: 'jane.doe@example.test'));
    when(
      () => signIn.signInWithGoogle(
        idToken: any(named: 'idToken'),
        email: any(named: 'email'),
        countryCode: any(named: 'countryCode'),
      ),
    ).thenAnswer((_) async => AppResult.success<SignInResult>(const SignInLinkRequired(offer)));
    final state = PatientAppState()..attachFlags(flagsWith({AppFlags.signInGoogle: true}));
    final s = await pumpScreen(
      tester,
      const SocialSignInBlock(compact: false),
      state: state,
      overrides: [
        signInUseCaseProvider.overrideWithValue(signIn),
        googleCredentialsPortProvider.overrideWithValue(google),
        serverSocialProvidersProvider.overrideWith(FixedServerSocialProviders.new),
      ],
    );
    await expectGuidelines(tester);

    // The button spins behind the flow, so nothing ever "settles".
    Future<void> frames() async {
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));
    }

    Future<void> leaveFlow(LinkExit exit) async {
      Navigator.of(tester.element(find.byType(AccountLinkFlow))).pop(exit);
      await frames();
    }

    await tester.tap(find.text(s.strings.onboarding.w_google));
    await frames();
    await leaveFlow(LinkExit.restart);
    verify(google.obtain).called(2);
    await leaveFlow(LinkExit.passwordSignIn);
    expect(s.route, AppRoutes.phone);
    expect(s.authIntent, AuthIntent.signIn);
    debugDefaultTargetPlatformOverride = null;
  });
}
