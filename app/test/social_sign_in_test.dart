import 'dart:async';

import 'package:app/balsm_app/app_state.dart';
import 'package:app/balsm_app/auth/server_social_providers.dart';
import 'package:app/balsm_app/flags.dart';
import 'package:app/balsm_app/routes.dart';
import 'package:app/balsm_app/screens/auth_flow.dart';
import 'package:app/balsm_app/widgets/link_dialog.dart';
import 'package:auth/auth.dart';
import 'package:core/core.dart';
import 'package:disclosure/disclosure.dart'
    show DisclosureAcceptance, DisclosureDao, DisclosureId, disclosureDaoProvider;
import 'package:flutter/foundation.dart' show TargetPlatform, debugDefaultTargetPlatformOverride;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mocktail/mocktail.dart';

import 'support/flag_overrides.dart';
import 'support/server_providers.dart';

/// Sign in with Apple and Google, per the Auth Flow design: the providers sit
/// above "Create an account" on Welcome and above the email field on the
/// sign-up / sign-in screens, Apple first. Which providers show is
/// `availableSocialProviders` (Apple on iOS only; Google on Android, macOS and
/// iOS with an iOS client id). A new social account enters the app directly;
/// the Profile tab's gaps card owns completion and everything DOB-gated stays
/// fail-closed until Personal details is saved.
class _MockSignInUseCase extends Mock implements SignInUseCase {}

class _MockDisclosureDao extends Mock implements DisclosureDao {}

/// Returns a fixed result instead of touching the platform SDK.
class _StubCredentials implements SocialCredentialsPort {
  _StubCredentials(this.result);
  final SocialCredentialsResult result;
  int calls = 0;

  @override
  Future<SocialCredentialsResult> obtain() async {
    calls++;
    return result;
  }
}

/// Holds the provider sheet open until the test completes it.
class _PendingCredentials implements SocialCredentialsPort {
  final completer = Completer<SocialCredentialsResult>();

  @override
  Future<SocialCredentialsResult> obtain() => completer.future;
}

const _appleTokens = SocialCredentials(
  idToken: 'apple-id-token',
  authorizationCode: 'apple-code',
  nonce: 'raw-n',
  givenName: 'Layla',
  familyName: 'Hassan',
);

const _googleTokens = SocialCredentials(
  idToken: 'google-id-token',
  email: 'layla@example.com',
  givenName: 'Layla',
  familyName: 'Hassan',
);

void main() {
  late PatientAppState state;
  late _MockSignInUseCase signIn;
  late _MockDisclosureDao disclosure;
  late FixedServerSocialProviders server;

  setUpAll(() {
    registerFallbackValue(const DisclosureId.value('consolidated'));
    registerFallbackValue(
      const AccountLinkOffer(ticket: 'fallback', provider: LinkProvider.google, expiresIn: Duration.zero),
    );
  });

  setUp(() {
    FlavorConfig.init(
      brand: AppBrand.balsm,
      flavor: Flavor.dev,
      servers: const [ServerPreset(label: 'Local', apiBaseUrl: 'http://localhost:5050')],
      googleServerClientId: 'web-client.apps.googleusercontent.com',
      googleIosClientId: 'ios-client.apps.googleusercontent.com',
    );
    state = PatientAppState()..attachFlags(flagsWith({AppFlags.signInApple: true, AppFlags.signInGoogle: true}));
    signIn = _MockSignInUseCase();
    server = FixedServerSocialProviders();
    disclosure = _MockDisclosureDao();
    when(() => disclosure.watchAcceptance(any(), any())).thenAnswer((_) => Stream<DisclosureAcceptance?>.value(null));
  });

  /// Runs [body] with the target platform overridden.
  ///
  /// The override has to stay set for the whole body — every rebuild re-reads
  /// it to decide whether the Apple button exists — and has to be cleared
  /// before the body returns, because the framework asserts on it there.
  Future<void> onPlatform(TargetPlatform platform, Future<void> Function() body) async {
    debugDefaultTargetPlatformOverride = platform;
    try {
      await body();
    } finally {
      debugDefaultTargetPlatformOverride = null;
    }
  }

  Future<void> pump(
    WidgetTester tester, {
    SocialCredentialsPort? apple,
    SocialCredentialsPort? google,
    Size size = const Size(402, 1400),
  }) async {
    // A tall phone surface by default: the welcome layout overflows the
    // default 800×600, and an overflow exception fails every finder after it.
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(
      ProviderScope(
        retry: noProviderRetry,
        overrides: [
          signInUseCaseProvider.overrideWithValue(signIn),
          disclosureDaoProvider.overrideWithValue(disclosure),
          serverSocialProvidersProvider.overrideWith(() => server),
          if (apple != null) appleCredentialsPortProvider.overrideWithValue(apple),
          if (google != null) googleCredentialsPortProvider.overrideWithValue(google),
        ],
        child: MaterialApp(
          // Profile setup's TextFields need a Material ancestor; the screens
          // paint their own backgrounds, so a transparent one keeps layout
          // identical to the app, where the shell supplies it.
          home: Material(
            type: MaterialType.transparency,
            child: AppScope(state: state, child: const AuthRouter()),
          ),
        ),
      ),
    );
    await tester.pump();
  }

  Finder appleButton() => find.text('Continue with Apple');
  Finder googleButton() => find.text('Continue with Google');
  Finder orEmail() => find.text('or with email');

  void stubGoogle(AppResult<SignInResult> result) {
    when(
      () => signIn.signInWithGoogle(
        idToken: any(named: 'idToken'),
        email: any(named: 'email'),
        countryCode: any(named: 'countryCode'),
      ),
    ).thenAnswer((_) async => result);
  }

  void stubApple(AppResult<SignInResult> result) {
    when(
      () => signIn.signInWithApple(
        idToken: any(named: 'idToken'),
        authCode: any(named: 'authCode'),
        nonce: any(named: 'nonce'),
        email: any(named: 'email'),
        countryCode: any(named: 'countryCode'),
        givenName: any(named: 'givenName'),
        familyName: any(named: 'familyName'),
      ),
    ).thenAnswer((_) async => result);
  }

  /// Taps [button] and lets the awaits in the handler settle.
  Future<void> tapAndSettle(WidgetTester tester, Finder button) async {
    await tester.tap(button);
    await tester.pumpAndSettle();
  }

  void initFlavor({String googleIosClientId = 'ios-client.apps.googleusercontent.com'}) => FlavorConfig.init(
        brand: AppBrand.balsm,
        flavor: Flavor.dev,
        servers: const [ServerPreset(label: 'Local', apiBaseUrl: 'http://localhost:5050')],
        googleServerClientId: 'web-client.apps.googleusercontent.com',
        googleIosClientId: googleIosClientId,
      );

  group('welcome', () {
    testWidgets('welcome_onIos_showsAppleAboveGoogleAboveCreateAccount', (tester) async {
      await onPlatform(TargetPlatform.iOS, () async {
        await pump(tester);

        final apple = tester.getTopLeft(appleButton()).dy;
        final google = tester.getTopLeft(googleButton()).dy;
        final divider = tester.getTopLeft(orEmail()).dy;
        final create = tester.getTopLeft(find.text('Create an account')).dy;
        expect(apple, lessThan(google));
        expect(google, lessThan(divider));
        expect(divider, lessThan(create));
      });
    });

    testWidgets('welcome_onIosWithoutIosClientId_showsAppleOnly', (tester) async {
      initFlavor(googleIosClientId: '');

      await onPlatform(TargetPlatform.iOS, () async {
        await pump(tester);

        expect(appleButton(), findsOneWidget);
        expect(googleButton(), findsNothing);
      });
    });

    testWidgets('welcome_onAndroid_showsGoogleOnly', (tester) async {
      await onPlatform(TargetPlatform.android, () async {
        await pump(tester);

        expect(appleButton(), findsNothing);
        expect(googleButton(), findsOneWidget);
        expect(orEmail(), findsOneWidget);
      });
    });

    testWidgets('welcome_bothFlagsOff_showsNoProviderAndNoDivider', (tester) async {
      // The fallback for a device that has never been online. Both flows stay
      // implemented and tested; the flags decide whether users can reach them.
      state.attachFlags(flagsWith({AppFlags.signInApple: false, AppFlags.signInGoogle: false}));

      await onPlatform(TargetPlatform.iOS, () async {
        await pump(tester);

        expect(appleButton(), findsNothing);
        expect(googleButton(), findsNothing);
        expect(orEmail(), findsNothing);
      });
    });

    testWidgets('welcome_opening_asksTheServerAgain', (tester) async {
      await onPlatform(TargetPlatform.iOS, () async {
        await pump(tester);
        expect(server.refreshes, greaterThan(0));
      });
    });

    testWidgets('welcome_serverSwitchOff_hidesProvidersDespiteFlagsOn', (tester) async {
      server = FixedServerSocialProviders(const ServerProvidersKnown(apple: false, google: false));
      await onPlatform(TargetPlatform.android, () async {
        await pump(tester);
        expect(googleButton(), findsNothing);
        expect(orEmail(), findsNothing);
      });
    });

    testWidgets('welcome_serverNeverAnswered_showsNoProvider', (tester) async {
      server = FixedServerSocialProviders(const ServerProvidersUnknown());
      await onPlatform(TargetPlatform.iOS, () async {
        await pump(tester);
        expect(appleButton(), findsNothing);
        expect(googleButton(), findsNothing);
      });
    });

    testWidgets('welcome_flagsUnreadable_followTheServerSwitch', (tester) async {
      // Analytics opted out: PostHog is never asked, every flag sits at its fallback.
      state.attachFlags(FeatureFlags(flags: AppFlags.all));
      await onPlatform(TargetPlatform.iOS, () async {
        await pump(tester);
        expect(appleButton(), findsOneWidget);
        expect(googleButton(), findsOneWidget);
      });
    });

    testWidgets('welcome_onIosServerGoogleOnly_showsNothing', (tester) async {
      server = FixedServerSocialProviders(const ServerProvidersKnown(apple: false, google: true));
      await onPlatform(TargetPlatform.iOS, () async {
        await pump(tester);
        expect(appleButton(), findsNothing);
        expect(googleButton(), findsNothing);
      });
    });

    // App Review 4.8: on iOS, Google is offered only alongside Apple.
    testWidgets('welcome_appleFlagOffOnIos_hidesGoogleToo', (tester) async {
      state.attachFlags(flagsWith({AppFlags.signInApple: false, AppFlags.signInGoogle: true}));

      await onPlatform(TargetPlatform.iOS, () async {
        await pump(tester);

        expect(appleButton(), findsNothing);
        expect(googleButton(), findsNothing);
        expect(orEmail(), findsNothing);
      });
    });

    testWidgets('welcome_googleFlagOff_hidesGoogle', (tester) async {
      state.attachFlags(flagsWith({AppFlags.signInApple: true, AppFlags.signInGoogle: false}));

      await onPlatform(TargetPlatform.iOS, () async {
        await pump(tester);

        expect(appleButton(), findsOneWidget);
        expect(googleButton(), findsNothing);
      });
    });

    testWidgets('welcome_flagFlippedAtRuntime_showsThenHidesTheBlock', (tester) async {
      final flags = flagsWith({AppFlags.signInApple: false, AppFlags.signInGoogle: false});
      state.attachFlags(flags);

      await onPlatform(TargetPlatform.iOS, () async {
        await pump(tester);
        expect(appleButton(), findsNothing);
        expect(orEmail(), findsNothing);

        await flags.setOverride(AppFlags.signInApple, true);
        await tester.pump();
        expect(appleButton(), findsOneWidget);
        expect(orEmail(), findsOneWidget);

        await flags.setOverride(AppFlags.signInApple, false);
        await tester.pump();
        expect(appleButton(), findsNothing);
        expect(orEmail(), findsNothing);
      });
    });

    for (final (name, size) in [('402x900', const Size(402, 900)), ('a short phone', const Size(360, 700))]) {
      testWidgets('welcome_bothProvidersAndAnError_fitWithoutOverflowOn $name', (tester) async {
        await onPlatform(TargetPlatform.iOS, () async {
          await pump(tester, size: size, google: _StubCredentials(const SocialCredentialsFailure()));
          await tapAndSettle(tester, googleButton());

          expect(tester.takeException(), isNull);
          expect(find.text("Couldn't sign in. Please try again."), findsOneWidget);
        });
      });
    }
  });

  group('email screen', () {
    testWidgets('emailScreen_signIn_showsSocialBlock', (tester) async {
      state
        ..setAuthIntent(AuthIntent.signIn)
        ..go(AppRoutes.phone);

      await onPlatform(TargetPlatform.iOS, () async {
        await pump(tester);

        expect(appleButton(), findsOneWidget);
        expect(googleButton(), findsOneWidget);
        expect(
          tester.getTopLeft(orEmail()).dy,
          lessThan(tester.getTopLeft(find.byType(TextField).first).dy),
          reason: 'the providers sit above the email field',
        );
      });
    });

    testWidgets('emailScreen_signUp_showsSocialBlock', (tester) async {
      state
        ..setAuthIntent(AuthIntent.signUp)
        ..go(AppRoutes.phone);

      await onPlatform(TargetPlatform.android, () async {
        await pump(tester);

        expect(googleButton(), findsOneWidget);
      });
    });

    testWidgets('emailScreen_deviceOnly_hidesSocialBlock', (tester) async {
      state
        ..setAuthIntent(AuthIntent.deviceOnly)
        ..go(AppRoutes.phone);

      await onPlatform(TargetPlatform.iOS, () async {
        await pump(tester);

        expect(appleButton(), findsNothing);
        expect(googleButton(), findsNothing);
        expect(orEmail(), findsNothing);
      });
    });
  });

  group('Apple', () {
    testWidgets('apple_success_newUser_sendsAuthCodeAndPrefillsName', (tester) async {
      stubApple(AppResult.success(const SignInSuccess(isNewUser: true)));
      state.country = CountryCode.fromCode('SA');

      await onPlatform(TargetPlatform.iOS, () async {
        await pump(tester, apple: _StubCredentials(_appleTokens));
        await tapAndSettle(tester, appleButton());
      });

      verify(
        () => signIn.signInWithApple(
          idToken: 'apple-id-token',
          authCode: 'apple-code',
          nonce: 'raw-n',
          email: '',
          countryCode: 'SA',
          // Apple gives the name on the first authorization only: it travels
          // to the server now, which keeps it for the new account.
          givenName: 'Layla',
          familyName: 'Hassan',
        ),
      ).called(1);
      expect(
        find.byWidgetPredicate((w) => w.runtimeType.toString() == '_DisclosureGateScreen'),
        findsOneWidget,
        reason: 'enterAfterSignIn presents the disclosure gate when it is not yet accepted',
      );
      expect(state.route, isNot('profile'), reason: 'profile setup is not part of the social flow');
      expect(state.socialGivenName, 'Layla');
      expect(state.socialFamilyName, 'Hassan');
    });

    testWidgets('apple_firstAuthorization_fillsTheEmptyAccountEmailWithTheRelayAddress', (tester) async {
      stubApple(AppResult.success(const SignInSuccess(isNewUser: true)));

      await onPlatform(TargetPlatform.iOS, () async {
        await pump(
          tester,
          apple: _StubCredentials(
            const SocialCredentials(
              idToken: 'apple-id-token',
              authorizationCode: 'apple-code',
              nonce: 'raw-n',
              email: 'abc123@privaterelay.appleid.com',
            ),
          ),
        );
        await tapAndSettle(tester, appleButton());
      });

      expect(state.authEmail, 'abc123@privaterelay.appleid.com');
    });

    testWidgets('apple_laterAuthorization_withoutEmail_leavesTheEmailEmpty', (tester) async {
      stubApple(AppResult.success(const SignInSuccess()));

      await onPlatform(TargetPlatform.iOS, () async {
        await pump(tester, apple: _StubCredentials(_appleTokens));
        await tapAndSettle(tester, appleButton());
      });

      expect(state.authEmail, isEmpty, reason: 'Apple sends the email on the first authorization only');
    });

    testWidgets('apple_exchange404_showsUnavailable', (tester) async {
      stubApple(AppResult.failure(const NotFoundFailure('x')));

      await onPlatform(TargetPlatform.iOS, () async {
        await pump(tester, apple: _StubCredentials(_appleTokens));
        await tapAndSettle(tester, appleButton());

        expect(find.text('Sign-in is unavailable right now. Use your email instead.'), findsOneWidget);
      });
    });

    testWidgets('apple_exchange401_showsFailed', (tester) async {
      stubApple(AppResult.failure(const UnauthorizedFailure('x')));

      await onPlatform(TargetPlatform.iOS, () async {
        await pump(tester, apple: _StubCredentials(_appleTokens));
        await tapAndSettle(tester, appleButton());

        expect(find.text("Couldn't sign in. Please try again."), findsOneWidget);
      });
    });

    testWidgets('apple_cancelled_showsNoError', (tester) async {
      final port = _StubCredentials(const SocialCredentialsCancelled());

      await onPlatform(TargetPlatform.iOS, () async {
        await pump(tester, apple: port);
        await tapAndSettle(tester, appleButton());

        expect(find.text("Couldn't sign in. Please try again."), findsNothing);
        expect(find.text('Sign-in is unavailable right now. Use your email instead.'), findsNothing);
      });

      expect(port.calls, 1);
      expect(state.route, 'welcome');
      verifyNever(
        () => signIn.signInWithApple(
          idToken: any(named: 'idToken'),
          authCode: any(named: 'authCode'),
          nonce: any(named: 'nonce'),
          email: any(named: 'email'),
          countryCode: any(named: 'countryCode'),
          givenName: any(named: 'givenName'),
          familyName: any(named: 'familyName'),
        ),
      );
    });

    testWidgets('apple_useCaseThrows_clearsBusyAndAllowsRetry', (tester) async {
      when(
        () => signIn.signInWithApple(
          idToken: any(named: 'idToken'),
          authCode: any(named: 'authCode'),
          nonce: any(named: 'nonce'),
          email: any(named: 'email'),
          countryCode: any(named: 'countryCode'),
          givenName: any(named: 'givenName'),
          familyName: any(named: 'familyName'),
        ),
      ).thenThrow(StateError('boom'));

      await onPlatform(TargetPlatform.iOS, () async {
        await pump(tester, apple: _StubCredentials(_appleTokens));
        await tester.tap(appleButton());
        await tester.pumpAndSettle();

        expect(find.text("Couldn't sign in. Please try again."), findsOneWidget);
        expect(find.byType(CircularProgressIndicator), findsNothing, reason: 'the spinner must not stick');
      });
    });

    testWidgets('whileAppleRuns_inactiveGoogleIsDimmedAndAppleAnnouncesLoading', (tester) async {
      final apple = _PendingCredentials();
      final semantics = tester.ensureSemantics();

      await onPlatform(TargetPlatform.iOS, () async {
        await pump(tester, apple: apple, google: _StubCredentials(_googleTokens));
        await tester.tap(appleButton());
        await tester.pump();

        final dimmed = tester.widget<Opacity>(
          find.ancestor(of: googleButton(), matching: find.byType(Opacity)).first,
        );
        expect(dimmed.opacity, 0.4);
        // Name first, then the state, in one label (Android reads a value before the label).
        expect(find.bySemanticsLabel('Continue with Apple, Loading'), findsOneWidget);

        apple.completer.complete(const SocialCredentialsCancelled());
        await tester.pumpAndSettle();
      });
      semantics.dispose();
    });

    testWidgets('whileAppleRuns_googleTapDoesNothing', (tester) async {
      final apple = _PendingCredentials();
      final google = _StubCredentials(_googleTokens);

      await onPlatform(TargetPlatform.iOS, () async {
        await pump(tester, apple: apple, google: google);
        await tester.tap(appleButton());
        await tester.pump();

        await tester.tap(googleButton());
        await tester.pump();
        expect(google.calls, 0, reason: 'both buttons are disabled while one flow runs');
        expect(find.byType(CircularProgressIndicator), findsOneWidget);

        apple.completer.complete(const SocialCredentialsCancelled());
        await tester.pumpAndSettle();

        expect(find.byType(CircularProgressIndicator), findsNothing);
      });
    });
  });

  group('Google', () {
    testWidgets('a returning account goes straight through without a prefill', (tester) async {
      stubGoogle(AppResult.success(const SignInSuccess()));
      when(() => disclosure.watchAcceptance(any(), any())).thenAnswer(
        (_) => Stream.value(
          DisclosureAcceptance(
            disclosureId: const DisclosureId.value('consolidated'),
            version: '1',
            countryCodeAtAccept: 'EG',
            supervisoryAuthorityNameAtAccept: 'x',
            preferredLanguageAtAccept: 'en',
            acceptedAt: DateTime.utc(2026),
          ),
        ),
      );

      await onPlatform(TargetPlatform.android, () async {
        await pump(tester, google: _StubCredentials(_googleTokens));
        await tapAndSettle(tester, googleButton());
      });

      expect(state.route, 'app', reason: 'an accepted disclosure lets enterAfterSignIn enter the app');
      expect(state.socialGivenName, isNull, reason: 'no prefill for an existing account');
    });

    testWidgets('a new account carries the country and prefills the name', (tester) async {
      stubGoogle(AppResult.success(const SignInSuccess(isNewUser: true)));
      state.country = CountryCode.fromCode('SA');

      await onPlatform(TargetPlatform.android, () async {
        await pump(tester, google: _StubCredentials(_googleTokens));
        await tapAndSettle(tester, googleButton());
      });

      verify(
        () => signIn.signInWithGoogle(
          idToken: 'google-id-token',
          email: 'layla@example.com',
          countryCode: 'SA',
        ),
      ).called(1);
      expect(state.socialGivenName, 'Layla');
    });

    testWidgets('google_newUser_fillsTheEmptyAccountEmailFromGoogle', (tester) async {
      stubGoogle(AppResult.success(const SignInSuccess(isNewUser: true)));

      await onPlatform(TargetPlatform.android, () async {
        await pump(tester, google: _StubCredentials(_googleTokens));
        await tapAndSettle(tester, googleButton());
      });

      expect(state.authEmail, 'layla@example.com', reason: 'Google verified this address; the account had none');
    });

    testWidgets('google_returningUser_fillsTheEmptyAccountEmailToo', (tester) async {
      stubGoogle(AppResult.success(const SignInSuccess()));

      await onPlatform(TargetPlatform.android, () async {
        await pump(tester, google: _StubCredentials(_googleTokens));
        await tapAndSettle(tester, googleButton());
      });

      expect(state.authEmail, 'layla@example.com');
    });

    testWidgets('google_signIn_neverOverwritesAnEmailAlreadySet', (tester) async {
      stubGoogle(AppResult.success(const SignInSuccess(isNewUser: true)));
      state.setAuthContact(method: AuthMethod.email, email: 'own@example.com');

      await onPlatform(TargetPlatform.android, () async {
        await pump(tester, google: _StubCredentials(_googleTokens));
        await tapAndSettle(tester, googleButton());
      });

      expect(state.authEmail, 'own@example.com');
    });

    testWidgets('google_failedSignIn_leavesTheEmailEmpty', (tester) async {
      stubGoogle(AppResult.failure(const UnauthorizedFailure('x')));

      await onPlatform(TargetPlatform.android, () async {
        await pump(tester, google: _StubCredentials(_googleTokens));
        await tapAndSettle(tester, googleButton());
      });

      expect(state.authEmail, isEmpty, reason: 'only a signed-in account takes the provider email');
    });

    testWidgets('google_missingToken_showsUnavailable', (tester) async {
      // On Android this is the signature of an unconfigured serverClientId.
      await onPlatform(TargetPlatform.android, () async {
        await pump(tester, google: _StubCredentials(const SocialCredentialsFailure(missingToken: true)));
        await tapAndSettle(tester, googleButton());

        expect(find.text('Sign-in is unavailable right now. Use your email instead.'), findsOneWidget);
      });

      expect(state.route, 'welcome');
    });

    testWidgets('a failed flow shows the retry message', (tester) async {
      await onPlatform(TargetPlatform.android, () async {
        await pump(tester, google: _StubCredentials(const SocialCredentialsFailure()));
        await tapAndSettle(tester, googleButton());

        expect(find.text("Couldn't sign in. Please try again."), findsOneWidget);
      });
    });

    // The exchange's refusals: 404 (not offered — e.g. switched off for new
    // accounts) and 403 CountryDenied say "unavailable, use email"; 401 (the
    // token did not check out) says "failed, try again"; anything else shows
    // the adapter's localized message (429 → rate limited).
    for (final (name, failure, shown) in [
      (
        'google_exchange404_showsUnavailable',
        const NotFoundFailure('x'),
        'Sign-in is unavailable right now. Use your email instead.'
      ),
      ('google_exchange401_showsFailed', const UnauthorizedFailure('x'), "Couldn't sign in. Please try again."),
      (
        'google_exchange403CountryDenied_showsUnavailable',
        const GeofenceFailure('x'),
        'Sign-in is unavailable right now. Use your email instead.'
      ),
      (
        'google_exchange429_showsRateLimitedMessage',
        const NetworkFailure('Too many requests. Please wait before trying again.'),
        'Too many requests. Please wait before trying again.'
      ),
    ]) {
      testWidgets(name, (tester) async {
        stubGoogle(AppResult.failure(failure));

        await onPlatform(TargetPlatform.android, () async {
          await pump(tester, google: _StubCredentials(_googleTokens));
          await tapAndSettle(tester, googleButton());

          expect(find.text(shown), findsOneWidget);
        });

        expect(state.route, 'welcome');
      });
    }

    testWidgets('a lockout surfaces the countdown instead of navigating', (tester) async {
      stubGoogle(
        AppResult.success(
          SignInLockout(
            session: LockedOut(until: DateTime.now().add(const Duration(seconds: 90)), identifier: 'x'),
          ),
        ),
      );

      await onPlatform(TargetPlatform.android, () async {
        await pump(tester, google: _StubCredentials(_googleTokens));
        await tapAndSettle(tester, googleButton());

        expect(find.textContaining('Account temporarily locked'), findsOneWidget);
      });

      expect(state.route, 'welcome');
    });
  });

  group('existing account found', () {
    const offer = AccountLinkOffer(
      ticket: 'tk',
      provider: LinkProvider.google,
      expiresIn: Duration(minutes: 10),
      email: 'jane.doe@example.test',
      signInMethods: ['email'],
      hasPassword: true,
    );

    void acceptedDisclosure() => when(() => disclosure.watchAcceptance(any(), any())).thenAnswer(
          (_) => Stream.value(
            DisclosureAcceptance(
              disclosureId: const DisclosureId.value('consolidated'),
              version: '1',
              countryCodeAtAccept: 'EG',
              supervisoryAuthorityNameAtAccept: 'x',
              preferredLanguageAtAccept: 'en',
              acceptedAt: DateTime.utc(2026),
            ),
          ),
        );

    testWidgets('a Gmail address the server linked on its own is said, and sign-in goes on', (tester) async {
      stubGoogle(AppResult.success(const SignInSuccess(linkedExisting: true)));
      acceptedDisclosure();

      await onPlatform(TargetPlatform.android, () async {
        await pump(tester, google: _StubCredentials(_googleTokens));
        final container = ProviderScope.containerOf(tester.element(find.byType(AuthRouter)));
        await tapAndSettle(tester, googleButton());
        // The shell's LinkDialogHost opens the dialog over the app (link_dialog_a11y_test).
        expect(container.read(linkNoticeProvider)?.email, 'layla@example.com');
        expect(container.read(linkNoticeProvider)?.provider, LinkProvider.google);
      });

      expect(state.route, 'app');
    });

    testWidgets('an address the server linked on its own at Apple sign-in is said too, as Apple', (tester) async {
      stubApple(AppResult.success(const SignInSuccess(linkedExisting: true)));
      acceptedDisclosure();

      await onPlatform(TargetPlatform.iOS, () async {
        await pump(tester, apple: _StubCredentials(_appleTokens));
        final container = ProviderScope.containerOf(tester.element(find.byType(AuthRouter)));
        await tapAndSettle(tester, appleButton());
        final notice = container.read(linkNoticeProvider);
        expect(notice?.provider, LinkProvider.apple);
        // Apple did not share the address this time: the dialog words it without one.
        expect(notice?.email, '');
      });

      expect(state.route, 'app');
    });

    testWidgets('link: the code, then Linked, then into the app as the existing account', (tester) async {
      stubGoogle(AppResult.success(const SignInLinkRequired(offer)));
      acceptedDisclosure();
      when(() => signIn.sendLinkCode(offer, email: any(named: 'email')))
          .thenAnswer((_) async => const LinkCodeSent(Duration(minutes: 10)));
      when(() => signIn.verifyLinkCode(offer, code: '123456', email: 'jane.doe@example.test'))
          .thenAnswer((_) async => const LinkSignedIn(isNewUser: false));

      await onPlatform(TargetPlatform.android, () async {
        await pump(tester, google: _StubCredentials(_googleTokens));
        await tapAndSettle(tester, googleButton());
        expect(find.text('You already have a Balsm account'), findsOneWidget);

        await tester.ensureVisible(find.text('Continue'));
        await tester.tap(find.text('Continue'));
        await tester.pumpAndSettle();
        expect(find.text('Check your email'), findsOneWidget);

        await tester.enterText(find.byType(TextField), '123456');
        await tester.pumpAndSettle();
        expect(find.text('Google is linked'), findsOneWidget);

        await tester.ensureVisible(find.text('Continue to Balsm'));
        await tester.tap(find.text('Continue to Balsm'));
        await tester.pumpAndSettle();
      });

      expect(state.route, 'app');
      expect(state.socialGivenName, isNull, reason: 'an existing account gets no name prefill');
    });

    testWidgets('separate: confirmed, created, and treated like a new Google account', (tester) async {
      stubGoogle(AppResult.success(const SignInLinkRequired(offer)));
      acceptedDisclosure();
      when(() => signIn.createSeparateAccount(offer)).thenAnswer((_) async => const LinkSignedIn(isNewUser: true));

      await onPlatform(TargetPlatform.android, () async {
        await pump(tester, google: _StubCredentials(_googleTokens));
        await tapAndSettle(tester, googleButton());
        await tester.tap(find.text('Create a separate account'));
        await tester.pump();
        await tester.ensureVisible(find.text('Continue'));
        await tester.tap(find.text('Continue'));
        await tester.pumpAndSettle();

        await tester.ensureVisible(find.text('I understand the new account starts empty'));
        await tester.tap(find.text('I understand the new account starts empty'));
        await tester.pump();
        await tester.ensureVisible(find.text('Create empty account'));
        await tester.tap(find.text('Create empty account'));
        await tester.pumpAndSettle();
      });

      verify(() => signIn.createSeparateAccount(offer)).called(1);
      expect(state.route, 'app');
      expect(state.socialGivenName, 'Layla', reason: 'a new account prefills the name, as any new Google account');
    });

    testWidgets('a different Google already linked: a code replaces it, then into the app', (tester) async {
      const other = AccountLinkOffer(
        ticket: 'tk',
        provider: LinkProvider.google,
        expiresIn: Duration(minutes: 10),
        email: 'jane.doe@example.test',
        signInMethods: ['email', 'google'],
        hasPassword: true,
        providerAlreadyLinked: true,
        linkedProviderEmail: 'ja\u2022\u2022\u20228@example.test',
      );
      stubGoogle(AppResult.success(const SignInLinkRequired(other)));
      acceptedDisclosure();
      when(() => signIn.sendLinkCode(other, email: any(named: 'email')))
          .thenAnswer((_) async => const LinkCodeSent(Duration(minutes: 10)));
      when(() => signIn.verifyLinkCode(other, code: '123456', email: 'jane.doe@example.test'))
          .thenAnswer((_) async => const LinkSignedIn(isNewUser: false));

      await onPlatform(TargetPlatform.android, () async {
        await pump(tester, google: _StubCredentials(_googleTokens));
        await tapAndSettle(tester, googleButton());
        expect(find.text('Use this Google account instead'), findsOneWidget);

        await tester.ensureVisible(find.text('Continue'));
        await tester.tap(find.text('Continue'));
        await tester.pumpAndSettle();
        await tester.enterText(find.byType(TextField), '123456');
        await tester.pumpAndSettle();
        expect(find.text('Your Google sign-in changed'), findsOneWidget);

        await tester.ensureVisible(find.text('Continue to Balsm'));
        await tester.tap(find.text('Continue to Balsm'));
        await tester.pumpAndSettle();
      });

      expect(state.route, 'app');
    });

    testWidgets('cancel leaves nothing changed and stays on Welcome', (tester) async {
      stubGoogle(AppResult.success(const SignInLinkRequired(offer)));

      await onPlatform(TargetPlatform.android, () async {
        await pump(tester, google: _StubCredentials(_googleTokens));
        await tapAndSettle(tester, googleButton());
        await tester.tap(find.bySemanticsLabel('Back'));
        await tester.pumpAndSettle();
      });

      expect(find.text('You already have a Balsm account'), findsNothing);
      expect(state.route, 'welcome');
      verifyNever(() => signIn.sendLinkCode(any(), email: any(named: 'email')));
    });
  });
}
