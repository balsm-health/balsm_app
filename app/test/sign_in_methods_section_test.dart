import 'dart:async';

import 'package:app/balsm_app/app_state.dart';
import 'package:app/balsm_app/auth/server_social_providers.dart';
import 'package:app/balsm_app/flags.dart';
import 'package:app/balsm_app/kit.dart' show PButton;
import 'package:app/balsm_app/screens/add_email_password_sheet.dart';
import 'package:app/balsm_app/screens/family/family_kit.dart' show FamilyConfirmSheet;
import 'package:app/balsm_app/screens/set_password_sheet.dart';
import 'package:app/balsm_app/screens/sign_in_methods_section.dart';
import 'package:auth/auth.dart';
import 'package:core/core.dart';
import 'package:flutter/foundation.dart' show TargetPlatform, debugDefaultTargetPlatformOverride;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mocktail/mocktail.dart';

import 'support/flag_overrides.dart';
import 'support/server_providers.dart';

/// Account settings → Sign-in methods: Email (info), Apple (iOS only) and
/// Google rows per `availableSocialProviders`; Connect runs the provider sheet
/// then POSTs; Disconnect confirms then DELETEs; the last method cannot be
/// disconnected.
class _MockUseCase extends Mock implements SignInMethodsUseCase {}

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

const _email = SignInMethod(provider: SignInMethodProvider.email, email: 'layla@example.com', canDisconnect: true);
const _emailOnly = SignInMethod(provider: SignInMethodProvider.email, email: 'layla@example.com', canDisconnect: false);
const _emailNoPw = SignInMethod(
  provider: SignInMethodProvider.email,
  email: 'layla@gmail.com',
  canDisconnect: true,
  hasPassword: false,
);
const _emailWithPw = SignInMethod(
  provider: SignInMethodProvider.email,
  email: 'layla@gmail.com',
  canDisconnect: true,
  hasPassword: true,
);
const _google = SignInMethod(provider: SignInMethodProvider.google, email: 'layla@gmail.com', canDisconnect: true);
const _googleLast = SignInMethod(provider: SignInMethodProvider.google, canDisconnect: false);
const _apple = SignInMethod(provider: SignInMethodProvider.apple, canDisconnect: true);
const _appleLast = SignInMethod(provider: SignInMethodProvider.apple, canDisconnect: false);

const _googleTokens = SocialCredentials(idToken: 'g-token');
const _appleTokens = SocialCredentials(idToken: 'a-token', authorizationCode: 'a-code', nonce: 'raw-n');

AppResult<List<SignInMethod>> _ok(List<SignInMethod> m) => AppResult.success(m);

void main() {
  late PatientAppState state;
  late _MockUseCase useCase;
  late FixedServerSocialProviders server;

  setUpAll(() => registerFallbackValue(SignInMethodProvider.email));

  setUp(() {
    FlavorConfig.init(
      brand: AppBrand.balsm,
      flavor: Flavor.dev,
      servers: const [ServerPreset(label: 'Local', apiBaseUrl: 'http://localhost:5050')],
      googleServerClientId: 'web-client.apps.googleusercontent.com',
      googleIosClientId: 'ios-client.apps.googleusercontent.com',
    );
    state = PatientAppState()..attachFlags(flagsWith({AppFlags.signInApple: true, AppFlags.signInGoogle: true}));
    useCase = _MockUseCase();
    server = FixedServerSocialProviders();
    when(() => useCase.list()).thenAnswer((_) async => _ok([_emailOnly]));
  });

  Future<void> onPlatform(TargetPlatform platform, Future<void> Function() body) async {
    debugDefaultTargetPlatformOverride = platform;
    try {
      await body();
    } finally {
      debugDefaultTargetPlatformOverride = null;
    }
  }

  Future<void> pump(WidgetTester tester, {SocialCredentialsPort? apple, SocialCredentialsPort? google}) async {
    await tester.pumpWidget(
      ProviderScope(
        retry: noProviderRetry,
        overrides: [
          signInMethodsUseCaseProvider.overrideWithValue(useCase),
          serverSocialProvidersProvider.overrideWith(() => server),
          if (apple != null) appleCredentialsPortProvider.overrideWithValue(apple),
          if (google != null) googleCredentialsPortProvider.overrideWithValue(google),
        ],
        // The scope is also above the Navigator, as in the app, so pushed sheets can read it.
        child: AppScope(
          state: state,
          child: MaterialApp(
            home: Scaffold(
              body: AppScope(
                state: state,
                child: const SignInMethodsSection(title: Text('Sign-in methods')),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  testWidgets('iOS shows Email, Apple and Google rows; Android has no Apple', (tester) async {
    await onPlatform(TargetPlatform.iOS, () async {
      await pump(tester);
      // Email & password first, then Apple and Google.
      expect(find.text('Email & password'), findsOneWidget);
      expect(find.text('Apple ID'), findsOneWidget);
      expect(find.text('Google account'), findsOneWidget);
      expect(find.text('Connect'), findsNWidgets(2));
    });
    await onPlatform(TargetPlatform.android, () async {
      await pump(tester);
      expect(find.text('Apple ID'), findsNothing);
      expect(find.text('Google account'), findsOneWidget);
    });
  });

  testWidgets('flags off: the section draws nothing', (tester) async {
    state.attachFlags(flagsWith({AppFlags.signInApple: false, AppFlags.signInGoogle: false}));
    await onPlatform(TargetPlatform.iOS, () async {
      await pump(tester);
      expect(find.text('Sign-in methods'), findsNothing);
      expect(find.text('Email'), findsNothing);
    });
  });

  testWidgets('opening asks the server which providers it accepts', (tester) async {
    await onPlatform(TargetPlatform.android, () async {
      await pump(tester);
      expect(server.refreshes, 1);
    });
  });

  // The same rule as the sign-in screens (offeredSocialProviders): on iOS a
  // server that accepts Google but not Apple offers neither.
  testWidgets('server switch: iOS with Google only on the server offers nothing', (tester) async {
    server = FixedServerSocialProviders(const ServerProvidersKnown(apple: false, google: true));
    await onPlatform(TargetPlatform.iOS, () async {
      await pump(tester);
      expect(find.text('Sign-in methods'), findsNothing);
      verifyNever(() => useCase.list());
    });
  });

  testWidgets('flags unreadable: rows follow the server switch', (tester) async {
    state.attachFlags(FeatureFlags(flags: AppFlags.all));
    await onPlatform(TargetPlatform.iOS, () async {
      await pump(tester);
      expect(find.text('Apple ID'), findsOneWidget);
      expect(find.text('Google account'), findsOneWidget);
    });
  });

  testWidgets('the list is read once a provider comes on offer', (tester) async {
    server = FixedServerSocialProviders(const ServerProvidersUnknown());
    await onPlatform(TargetPlatform.android, () async {
      await pump(tester);
      verifyNever(() => useCase.list());
    });
  });

  testWidgets('connect Google: sheet, POST, refreshed list', (tester) async {
    final google = _StubCredentials(_googleTokens);
    when(() => useCase.connectGoogle(idToken: 'g-token')).thenAnswer((_) async => _ok([_email, _google]));
    await onPlatform(TargetPlatform.android, () async {
      await pump(tester, google: google);
      await tester.tap(find.text('Connect'));
      await tester.pumpAndSettle();

      expect(google.calls, 1);
      verify(() => useCase.connectGoogle(idToken: 'g-token')).called(1);
      expect(find.text('Connected'), findsNWidgets(2)); // email and Google
      expect(find.text('Remove'), findsNWidgets(2));
    });
  });

  testWidgets('connect Apple sends the raw nonce and code', (tester) async {
    when(() => useCase.connectApple(idToken: 'a-token', authorizationCode: 'a-code', nonce: 'raw-n'))
        .thenAnswer((_) async => _ok([_email, _apple]));
    await onPlatform(TargetPlatform.iOS, () async {
      await pump(tester, apple: _StubCredentials(_appleTokens));
      await tester.tap(find.text('Connect').first);
      await tester.pumpAndSettle();

      verify(() => useCase.connectApple(idToken: 'a-token', authorizationCode: 'a-code', nonce: 'raw-n')).called(1);
      expect(find.text('Remove'), findsNWidgets(2));
    });
  });

  testWidgets('IdentityInUse shows its message', (tester) async {
    const msg = 'This account is already used by another Balsm account.';
    when(() => useCase.connectGoogle(idToken: any(named: 'idToken')))
        .thenAnswer((_) async => AppResult.failure(const ConflictFailure(msg)));
    await onPlatform(TargetPlatform.android, () async {
      await pump(tester, google: _StubCredentials(_googleTokens));
      await tester.tap(find.text('Connect'));
      await tester.pumpAndSettle();

      expect(find.text(msg), findsOneWidget);
      expect(find.text('Connect'), findsOneWidget); // still not connected
    });
  });

  testWidgets('cancelling the provider sheet says nothing and calls no API', (tester) async {
    await onPlatform(TargetPlatform.android, () async {
      await pump(tester, google: _StubCredentials(const SocialCredentialsCancelled()));
      await tester.tap(find.text('Connect'));
      await tester.pumpAndSettle();

      verifyNever(() => useCase.connectGoogle(idToken: any(named: 'idToken')));
      // title + Email & password + its "only way" line + Google account + Connect
      expect(find.byType(Text), findsNWidgets(5));
    });
  });

  testWidgets('the row button is inert while its request runs', (tester) async {
    final pending = Completer<AppResult<List<SignInMethod>>>();
    final google = _StubCredentials(_googleTokens);
    when(() => useCase.connectGoogle(idToken: any(named: 'idToken'))).thenAnswer((_) => pending.future);
    await onPlatform(TargetPlatform.android, () async {
      await pump(tester, google: google);
      await tester.tap(find.text('Connect'));
      await tester.pump();

      expect(find.text('Connect'), findsNothing); // replaced by a spinner
      expect(find.byType(CircularProgressIndicator), findsOneWidget);
      pending.complete(_ok([_email, _google]));
      await tester.pumpAndSettle();
      expect(find.text('Remove'), findsNWidgets(2));
    });
  });

  testWidgets('disconnect asks first; cancel keeps it, confirm DELETEs and refreshes', (tester) async {
    when(() => useCase.list()).thenAnswer((_) async => _ok([_email, _google]));
    when(() => useCase.disconnect(SignInMethodProvider.google)).thenAnswer((_) async => _ok([_emailOnly]));
    await onPlatform(TargetPlatform.android, () async {
      await pump(tester);

      await tester.tap(find.text('Remove').last);
      await tester.pumpAndSettle();
      expect(find.text('Disconnect Google account?'), findsOneWidget);
      expect(find.byType(FamilyConfirmSheet), findsOneWidget);
      expect(find.byType(AlertDialog), findsNothing);
      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();
      verifyNever(() => useCase.disconnect(any()));

      await tester.tap(find.text('Remove').last);
      await tester.pumpAndSettle();
      await tester.tap(find.descendant(of: find.byType(FamilyConfirmSheet), matching: find.text('Remove')));
      await tester.pumpAndSettle();

      verify(() => useCase.disconnect(SignInMethodProvider.google)).called(1);
      expect(find.text('Connect'), findsOneWidget);
    });
  });

  testWidgets('the last sign-in method has no Disconnect, only why', (tester) async {
    when(() => useCase.list()).thenAnswer((_) async => _ok([_googleLast]));
    await onPlatform(TargetPlatform.android, () async {
      await pump(tester);

      expect(find.text('Remove'), findsNothing);
      expect(find.textContaining('only way to sign in'), findsOneWidget);
    });
  });

  testWidgets('LastSignInMethod from the server shows its message', (tester) async {
    const msg = "You can't disconnect your only way to sign in.";
    when(() => useCase.list()).thenAnswer((_) async => _ok([_email, _google]));
    when(() => useCase.disconnect(any())).thenAnswer((_) async => AppResult.failure(const ConflictFailure(msg)));
    await onPlatform(TargetPlatform.android, () async {
      await pump(tester);
      await tester.tap(find.text('Remove').last);
      await tester.pumpAndSettle();
      await tester.tap(find.descendant(of: find.byType(FamilyConfirmSheet), matching: find.text('Remove')));
      await tester.pumpAndSettle();

      expect(find.text(msg), findsOneWidget);
    });
  });

  testWidgets('a device-only account shows no section and makes no request', (tester) async {
    state.accountMode = AccountMode.deviceOnly;
    await onPlatform(TargetPlatform.iOS, () async {
      await pump(tester);
      expect(find.text('Sign-in methods'), findsNothing);
      verifyNever(() => useCase.list());
    });
  });

  testWidgets('a generic failure shows the localized failed message, not its own text', (tester) async {
    when(() => useCase.connectGoogle(idToken: any(named: 'idToken')))
        .thenAnswer((_) async => AppResult.failure(const NetworkFailure()));
    await onPlatform(TargetPlatform.android, () async {
      await pump(tester, google: _StubCredentials(_googleTokens));
      await tester.tap(find.text('Connect'));
      await tester.pumpAndSettle();

      expect(find.text('Network error'), findsNothing);
      expect(find.text(state.strings.auth.social_failed), findsOneWidget);
    });
  });

  testWidgets('a bad provider token (InvalidProviderToken) says sign-in failed', (tester) async {
    when(() => useCase.connectGoogle(idToken: any(named: 'idToken')))
        .thenAnswer((_) async => AppResult.failure(const UnauthorizedFailure('Authentication required.')));
    await onPlatform(TargetPlatform.android, () async {
      await pump(tester, google: _StubCredentials(_googleTokens));
      await tester.tap(find.text('Connect'));
      await tester.pumpAndSettle();

      expect(find.text(state.strings.auth.social_failed), findsOneWidget);
    });
  });

  testWidgets('Apple connected, viewed on Android: Apple row with Disconnect, no Connect', (tester) async {
    when(() => useCase.list()).thenAnswer((_) async => _ok([_email, _apple]));
    await onPlatform(TargetPlatform.android, () async {
      await pump(tester);

      expect(find.text('Apple ID'), findsOneWidget);
      expect(find.text('Remove'), findsNWidgets(2)); // email and Apple
      expect(find.text('Connect'), findsOneWidget); // Google only
    });
  });

  testWidgets('nothing offered: no section and no GET', (tester) async {
    state.attachFlags(flagsWith({AppFlags.signInApple: false, AppFlags.signInGoogle: false}));
    await onPlatform(TargetPlatform.android, () async {
      await pump(tester);
      verifyNever(() => useCase.list());
      expect(find.text('Sign-in methods'), findsNothing);
    });
  });

  testWidgets('row buttons and the spinner announce the provider', (tester) async {
    final handle = tester.ensureSemantics();
    final pending = Completer<AppResult<List<SignInMethod>>>();
    when(() => useCase.connectGoogle(idToken: any(named: 'idToken'))).thenAnswer((_) => pending.future);
    await onPlatform(TargetPlatform.android, () async {
      await pump(tester, google: _StubCredentials(_googleTokens));
      expect(find.bySemanticsLabel('Connect Google account'), findsOneWidget);

      await tester.tap(find.text('Connect'));
      await tester.pump();
      expect(find.bySemanticsLabel(RegExp('Updating Google account')), findsOneWidget);
      pending.complete(_ok([_email, _google]));
      await tester.pumpAndSettle();
      expect(find.bySemanticsLabel('Disconnect Google account'), findsOneWidget);
    });
    handle.dispose();
  });

  group('Email & password', () {
    testWidgets('an Apple-only account offers Add, not Remove, on the email row', (tester) async {
      when(() => useCase.list()).thenAnswer((_) async => _ok([_appleLast]));
      await onPlatform(TargetPlatform.iOS, () async {
        await pump(tester);

        expect(find.text('Email & password'), findsOneWidget);
        expect(find.text('Add'), findsOneWidget);
        expect(find.bySemanticsLabel('Add email and password'), findsOneWidget);
      });
    });

    testWidgets('Add runs address → code → password and redraws from the answer', (tester) async {
      when(() => useCase.list()).thenAnswer((_) async => _ok([_appleLast]));
      when(() => useCase.startEmail('layla@example.com')).thenAnswer((_) async => AppResult.success(null));
      when(() => useCase.completeEmail(email: 'layla@example.com', code: '123456', password: 'correct horse'))
          .thenAnswer((_) async => _ok([_email, _apple]));
      await onPlatform(TargetPlatform.iOS, () async {
        await pump(tester);
        await tester.tap(find.text('Add'));
        await tester.pumpAndSettle();

        expect(find.text('Add email & password'), findsWidgets);
        await tester.enterText(find.byKey(const Key('addEmailField')), 'layla@example.com');
        await tester.pump();
        await tester.tap(find.text('Send code'));
        await tester.pumpAndSettle();

        expect(find.textContaining('6-digit code', findRichText: true), findsOneWidget);
        await tester.enterText(find.byKey(const Key('addEmailCodeField')), '123456');
        await tester.pump();
        await tester.tap(find.text('Continue'));
        await tester.pumpAndSettle();

        await tester.enterText(find.byKey(const Key('addEmailPasswordField')), 'correct horse');
        await tester.pump();
        await tester.tap(find.widgetWithText(PButton, 'Add email & password'));
        await tester.pumpAndSettle();

        verify(() => useCase.completeEmail(email: 'layla@example.com', code: '123456', password: 'correct horse'))
            .called(1);
        expect(find.byType(AddEmailPasswordSheet), findsNothing);
        expect(find.text('Add'), findsNothing);
        expect(find.text('Remove'), findsNWidgets(2)); // email and Apple
      });
    });

    testWidgets('a short password keeps Save disabled', (tester) async {
      when(() => useCase.list()).thenAnswer((_) async => _ok([_appleLast]));
      when(() => useCase.startEmail(any())).thenAnswer((_) async => AppResult.success(null));
      await onPlatform(TargetPlatform.iOS, () async {
        await pump(tester);
        await tester.tap(find.text('Add'));
        await tester.pumpAndSettle();
        await tester.enterText(find.byKey(const Key('addEmailField')), 'layla@example.com');
        await tester.pump();
        await tester.tap(find.text('Send code'));
        await tester.pumpAndSettle();
        await tester.enterText(find.byKey(const Key('addEmailCodeField')), '123456');
        await tester.pump();
        await tester.tap(find.text('Continue'));
        await tester.pumpAndSettle();

        await tester.enterText(find.byKey(const Key('addEmailPasswordField')), 'short');
        await tester.pump();
        await tester.tap(find.widgetWithText(PButton, 'Add email & password'));
        await tester.pumpAndSettle();

        expect(find.text('At least 8 characters'), findsOneWidget);
        verifyNever(
          () => useCase.completeEmail(
            email: any(named: 'email'),
            code: any(named: 'code'),
            password: any(named: 'password'),
          ),
        );
      });
    });

    testWidgets('an address another account has shows the use case message on the email step', (tester) async {
      const msg = 'This email already signs in to another Balsm account.';
      when(() => useCase.list()).thenAnswer((_) async => _ok([_appleLast]));
      when(() => useCase.startEmail(any())).thenAnswer((_) async => AppResult.failure(const ConflictFailure(msg)));
      await onPlatform(TargetPlatform.iOS, () async {
        await pump(tester);
        await tester.tap(find.text('Add'));
        await tester.pumpAndSettle();
        await tester.enterText(find.byKey(const Key('addEmailField')), 'layla@example.com');
        await tester.pump();
        await tester.tap(find.text('Send code'));
        await tester.pumpAndSettle();

        expect(find.text(msg), findsOneWidget);
        expect(find.byKey(const Key('addEmailField')), findsOneWidget);
      });
    });

    testWidgets('a wrong code from the last step returns to the code step with its message', (tester) async {
      const msg = 'That code is wrong or has expired.';
      when(() => useCase.list()).thenAnswer((_) async => _ok([_appleLast]));
      when(() => useCase.startEmail(any())).thenAnswer((_) async => AppResult.success(null));
      when(
        () => useCase.completeEmail(
          email: any(named: 'email'),
          code: any(named: 'code'),
          password: any(named: 'password'),
        ),
      ).thenAnswer((_) async => AppResult.failure(const UnauthorizedFailure(msg)));
      await onPlatform(TargetPlatform.iOS, () async {
        await pump(tester);
        await tester.tap(find.text('Add'));
        await tester.pumpAndSettle();
        await tester.enterText(find.byKey(const Key('addEmailField')), 'layla@example.com');
        await tester.pump();
        await tester.tap(find.text('Send code'));
        await tester.pumpAndSettle();
        await tester.enterText(find.byKey(const Key('addEmailCodeField')), '000000');
        await tester.pump();
        await tester.tap(find.text('Continue'));
        await tester.pumpAndSettle();
        await tester.enterText(find.byKey(const Key('addEmailPasswordField')), 'correct horse');
        await tester.pump();
        await tester.tap(find.widgetWithText(PButton, 'Add email & password'));
        await tester.pumpAndSettle();

        expect(find.text(msg), findsOneWidget);
        expect(find.textContaining('6-digit code', findRichText: true), findsOneWidget);
      });
    });

    testWidgets('tapping the address on the code step goes back to change it', (tester) async {
      final handle = tester.ensureSemantics();
      when(() => useCase.list()).thenAnswer((_) async => _ok([_appleLast]));
      when(() => useCase.startEmail(any())).thenAnswer((_) async => AppResult.success(null));
      await onPlatform(TargetPlatform.iOS, () async {
        await pump(tester);
        await tester.tap(find.text('Add'));
        await tester.pumpAndSettle();
        await tester.enterText(find.byKey(const Key('addEmailField')), 'layla@example.com');
        await tester.pump();
        await tester.tap(find.text('Send code'));
        await tester.pumpAndSettle();

        // Announced as a button that changes the address.
        expect(find.semantics.byHint('Change email'), findsOne);
        await tester.tap(find.textContaining('layla@example.com', findRichText: true));
        await tester.pumpAndSettle();

        expect(find.byKey(const Key('addEmailField')), findsOneWidget);
        expect(find.text('Send code'), findsOneWidget);
      });
      handle.dispose();
    });

    testWidgets('the email row disconnects like the others', (tester) async {
      when(() => useCase.list()).thenAnswer((_) async => _ok([_email, _apple]));
      when(() => useCase.disconnect(SignInMethodProvider.email)).thenAnswer((_) async => _ok([_appleLast]));
      await onPlatform(TargetPlatform.iOS, () async {
        await pump(tester);
        await tester.tap(find.text('Remove').first);
        await tester.pumpAndSettle();
        expect(find.text('Disconnect Email & password?'), findsOneWidget);
        await tester.tap(find.descendant(of: find.byType(FamilyConfirmSheet), matching: find.text('Remove')));
        await tester.pumpAndSettle();

        verify(() => useCase.disconnect(SignInMethodProvider.email)).called(1);
        expect(find.text('Add'), findsOneWidget);
      });
    });

    testWidgets('Arabic: the email row and sheet read in Arabic', (tester) async {
      state.setLang(LanguageCode.ar);
      when(() => useCase.list()).thenAnswer((_) async => _ok([_appleLast]));
      await onPlatform(TargetPlatform.iOS, () async {
        await pump(tester);
        expect(find.text('البريد الإلكتروني وكلمة المرور'), findsOneWidget);
        await tester.tap(find.text('إضافة'));
        await tester.pumpAndSettle();
        expect(find.text('إضافة بريد إلكتروني وكلمة مرور'), findsWidgets);
      });
    });
  });

  group('Set password', () {
    Future<void> fill(WidgetTester tester, String password, [String? confirm]) async {
      await tester.enterText(find.byKey(const Key('setPasswordField')), password);
      await tester.enterText(find.byKey(const Key('setPasswordConfirmField')), confirm ?? password);
      await tester.pump();
    }

    PButton saveButton(WidgetTester tester) =>
        tester.widget<PButton>(find.descendant(of: find.byType(SetPasswordSheet), matching: find.byType(PButton)));

    testWidgets('offered only when email is connected without a password', (tester) async {
      await onPlatform(TargetPlatform.android, () async {
        when(() => useCase.list()).thenAnswer((_) async => _ok([_emailNoPw, _google]));
        await pump(tester);
        expect(find.text('Set password'), findsOneWidget);

        when(() => useCase.list()).thenAnswer((_) async => _ok([_emailWithPw, _google]));
        // A fresh section (and a fresh server notifier) reads the list again.
        await tester.pumpWidget(const SizedBox());
        server = FixedServerSocialProviders();
        await pump(tester);
        expect(find.text('Set password'), findsNothing);

        // An older server leaves has_password out: unknown, today's row.
        when(() => useCase.list()).thenAnswer((_) async => _ok([_email, _google]));
        // A fresh section (and a fresh server notifier) reads the list again.
        await tester.pumpWidget(const SizedBox());
        server = FixedServerSocialProviders();
        await pump(tester);
        expect(find.text('Set password'), findsNothing);

        // No email identity at all: Add, not Set password.
        when(() => useCase.list()).thenAnswer((_) async => _ok([_googleLast]));
        // A fresh section (and a fresh server notifier) reads the list again.
        await tester.pumpWidget(const SizedBox());
        server = FixedServerSocialProviders();
        await pump(tester);
        expect(find.text('Set password'), findsNothing);
        expect(find.text('Add'), findsOneWidget);
      });
    });

    testWidgets('the sheet needs 8 characters and a matching confirmation', (tester) async {
      await onPlatform(TargetPlatform.android, () async {
        when(() => useCase.list()).thenAnswer((_) async => _ok([_emailNoPw, _google]));
        await pump(tester);
        await tester.tap(find.text('Set password'));
        await tester.pumpAndSettle();

        expect(find.byType(SetPasswordSheet), findsOneWidget);
        expect(find.text('At least 8 characters'), findsOneWidget);
        expect(saveButton(tester).onTap, isNull);

        await fill(tester, 'short');
        expect(saveButton(tester).onTap, isNull);

        await fill(tester, 'correct-horse', 'correct-hors');
        expect(saveButton(tester).onTap, isNull);
        expect(find.text("The passwords don't match"), findsOneWidget);

        await fill(tester, 'correct-horse');
        expect(saveButton(tester).onTap, isNotNull);
        verifyNever(() => useCase.setPassword(any()));
      });
    });

    testWidgets('success closes the sheet, confirms and redraws from a fresh list', (tester) async {
      await onPlatform(TargetPlatform.android, () async {
        when(() => useCase.list()).thenAnswer((_) async => _ok([_emailNoPw, _google]));
        when(() => useCase.setPassword(any())).thenAnswer((_) async => AppResult.success(null));
        await pump(tester);
        await tester.tap(find.text('Set password'));
        await tester.pumpAndSettle();
        await fill(tester, 'correct-horse');

        when(() => useCase.list()).thenAnswer((_) async => _ok([_emailWithPw, _google]));
        saveButton(tester).onTap!();
        await tester.pumpAndSettle();

        verify(() => useCase.setPassword('correct-horse')).called(1);
        verify(() => useCase.list()).called(2);
        expect(find.byType(SetPasswordSheet), findsNothing);
        expect(find.text('Password set. You can now sign in with your email.'), findsOneWidget);
        expect(find.text('Set password'), findsNothing);
        // Now an ordinary connected email row.
        expect(find.text('Remove'), findsNWidgets(2));
      });
    });

    testWidgets('a refused password stays in the sheet with its message', (tester) async {
      await onPlatform(TargetPlatform.android, () async {
        when(() => useCase.list()).thenAnswer((_) async => _ok([_emailNoPw, _google]));
        when(() => useCase.setPassword(any()))
            .thenAnswer((_) async => AppResult.failure(const ValidationFailure('Too weak', code: 'WeakPassword')));
        await pump(tester);
        await tester.tap(find.text('Set password'));
        await tester.pumpAndSettle();
        await fill(tester, 'correct-horse');
        saveButton(tester).onTap!();
        await tester.pumpAndSettle();

        expect(find.byType(SetPasswordSheet), findsOneWidget);
        expect(find.text('Too weak'), findsOneWidget);

        when(() => useCase.setPassword(any())).thenAnswer((_) async => AppResult.failure(const NetworkFailure()));
        saveButton(tester).onTap!();
        await tester.pumpAndSettle();
        expect(find.text("Couldn't set your password. Please try again."), findsOneWidget);

        when(() => useCase.setPassword(any())).thenAnswer((_) async => AppResult.failure(const NotFoundFailure()));
        saveButton(tester).onTap!();
        await tester.pumpAndSettle();
        expect(find.textContaining('no email sign-in yet'), findsOneWidget);

        when(() => useCase.setPassword(any())).thenAnswer((_) async => AppResult.failure(const UnauthorizedFailure()));
        saveButton(tester).onTap!();
        await tester.pumpAndSettle();
        expect(find.textContaining('session has ended'), findsOneWidget);
      });
    });
  });
}
