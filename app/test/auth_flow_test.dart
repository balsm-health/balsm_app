import 'dart:async';

import 'package:app/balsm_app/app_state.dart';
import 'package:app/balsm_app/auth/device_account_remover.dart';
import 'package:app/balsm_app/backup/backup_wiring.dart' show keptBackupIdProvider;
import 'package:app/balsm_app/dev/shake_to_dev_config.dart';
import 'package:app/balsm_app/routes.dart';
import 'package:app/balsm_app/screens/auth_flow.dart';
import 'package:app/balsm_app/widgets/auth_fields.dart' show OtpBox;
import 'package:auth/auth.dart';
import 'package:core/core.dart';
import 'package:disclosure/disclosure.dart'
    show DisclosureAcceptance, DisclosureDao, DisclosureId, disclosureDaoProvider;
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mocktail/mocktail.dart';

class _MockSignInUseCase extends Mock implements SignInUseCase {}

class _MockSignUpUseCase extends Mock implements SignUpUseCase {}

class _MockDisclosureDao extends Mock implements DisclosureDao {}

class _MockOfflineAccountService extends Mock implements OfflineAccountService {}

class _MockRemover extends Mock implements DeviceAccountRemover {}

/// Basic auth (design: auth.jsx). Welcome offers three ways in — create an
/// account, sign in, or use the app on this device only — and the credential
/// screen follows the one that was tapped.
///
/// The screens still never say whether an address has an account. The server
/// answers one uniform failure for "no account", "no password set" and "wrong
/// password", and sends a sign-up code whether or not the address is taken, so
/// nothing on screen can depend on which.
void main() {
  late PatientAppState state;
  late _MockSignInUseCase signIn;
  late _MockSignUpUseCase signUp;
  late _MockDisclosureDao disclosure;
  late _MockOfflineAccountService offline;
  late _MockRemover remover;

  setUpAll(() => registerFallbackValue(const DisclosureId.value('consolidated')));

  setUp(() {
    FlavorConfig.init(
      brand: AppBrand.balsm,
      flavor: Flavor.dev,
      servers: const [ServerPreset(label: 'Local', apiBaseUrl: 'http://localhost:5050')],
    );
    state = PatientAppState();
    signIn = _MockSignInUseCase();
    signUp = _MockSignUpUseCase();
    disclosure = _MockDisclosureDao();
    offline = _MockOfflineAccountService();
    remover = _MockRemover();
    when(() => offline.pendingMerge()).thenAnswer((_) async => false);
    when(() => disclosure.watchAcceptance(any(), any())).thenAnswer((_) => Stream<DisclosureAcceptance?>.value(null));
  });

  Future<void> pump(WidgetTester tester, {bool canShake = false}) async {
    tester.view.physicalSize = const Size(402, 1400);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(
      ProviderScope(
        retry: noProviderRetry,
        overrides: [
          signInUseCaseProvider.overrideWithValue(signIn),
          signUpUseCaseProvider.overrideWithValue(signUp),
          disclosureDaoProvider.overrideWithValue(disclosure),
          offlineAccountServiceProvider.overrideWithValue(offline),
          deviceAccountRemoverProvider.overrideWithValue(remover),
          canShakeProvider.overrideWith((ref) async => canShake),
          // No cloud backup on this phone: removal is not held up by the
          // restore offer (see restore_flow_test.dart).
          keptBackupIdProvider.overrideWithValue(() async => null),
        ],
        child: MaterialApp(
          home: Material(
            type: MaterialType.transparency,
            child: AppScope(state: state, child: const AuthRouter()),
          ),
        ),
      ),
    );
    await tester.pump();
  }

  /// Lands directly on [route] via the state machine — for screens reached
  /// by routing logic (cold-start boot) rather than a tap chain from Welcome.
  Future<void> pumpAtRoute(WidgetTester tester, String route) async {
    state.route = route;
    await pump(tester);
  }

  /// Welcome → the credential screen through [button], with nothing typed.
  Future<void> open(WidgetTester tester, String button) async {
    await pump(tester);
    await tester.tap(find.widgetWithText(PButton, button));
    await tester.pumpAndSettle();
  }

  Future<void> type(
    WidgetTester tester, {
    String email = 'patient@example.test',
    String password = 'a-real-password',
  }) async {
    await tester.enterText(find.byType(TextField).first, email);
    await tester.enterText(find.byType(TextField).last, password);
    await tester.pump();
  }

  void refusePassword() =>
      when(() => signIn.passwordSignIn(email: any(named: 'email'), password: any(named: 'password')))
          .thenAnswer((_) async => AppResult.failure(const NetworkFailure('invalid')));

  void sendCodes() => when(() => signUp.requestEmailOtp(any(), any())).thenAnswer((_) async => AppResult.success(null));

  group('Welcome server pill', () {
    testWidgets('shows on an emulator or simulator, where nothing can shake', (tester) async {
      await pump(tester);
      await tester.pump();

      expect(find.textContaining('localhost:5050'), findsOneWidget);
    });

    testWidgets('is hidden on a real phone or tablet, where a shake opens Dev Config', (tester) async {
      await pump(tester, canShake: true);
      await tester.pump();

      expect(find.textContaining('localhost:5050'), findsNothing);
    });
  });

  testWidgets('welcome offers three ways in', (tester) async {
    await pump(tester);

    expect(find.widgetWithText(PButton, 'Create an account'), findsOneWidget);
    expect(find.widgetWithText(PButton, 'Sign in'), findsOneWidget);
    expect(find.widgetWithText(PButton, 'Use on this device only'), findsOneWidget);
  });

  group('Sign in', () {
    testWidgets('asks for email and password, with recovery', (tester) async {
      await open(tester, 'Sign in');

      expect(find.text('Enter your email and password.'), findsOneWidget);
      expect(find.text('Forgot password?'), findsOneWidget);
      expect(find.textContaining('New to Balsm?', findRichText: true), findsOneWidget);
    });

    testWidgets('a refused password says so, and never sends a code', (tester) async {
      refusePassword();

      await open(tester, 'Sign in');
      await type(tester);
      await tester.tap(find.widgetWithText(PButton, 'Sign in'));
      await tester.pumpAndSettle();

      expect(find.text("Email or password isn't right. Check them and try again."), findsOneWidget);
      verifyNever(() => signUp.requestEmailOtp(any(), any()));
    });

    testWidgets('the refusal does not say whether the account exists', (tester) async {
      refusePassword();

      await open(tester, 'Sign in');
      await type(tester);
      await tester.tap(find.widgetWithText(PButton, 'Sign in'));
      await tester.pumpAndSettle();

      expect(find.textContaining('no account', findRichText: true), findsNothing);
      expect(find.textContaining('already', findRichText: true), findsNothing);
    });

    testWidgets('a lockout shows the wait, and never sends a code', (tester) async {
      when(() => signIn.passwordSignIn(email: any(named: 'email'), password: any(named: 'password'))).thenAnswer(
        (_) async => AppResult.success(
          SignInLockout(
            session: LockedOut(
              until: DateTime.now().toUtc().add(const Duration(minutes: 5)),
              identifier: 'patient@example.test',
            ),
          ),
        ),
      );

      await open(tester, 'Sign in');
      await type(tester);
      await tester.tap(find.widgetWithText(PButton, 'Sign in'));
      await tester.pumpAndSettle();

      verifyNever(() => signUp.requestEmailOtp(any(), any()));
      expect(find.textContaining("Email or password isn't right"), findsNothing);
    });

    testWidgets('a refusal is felt, not only shown', (tester) async {
      // The error line is visible and announced, which covers sight and screen
      // readers. A patient who is deaf and not using one gets neither a sound
      // nor speech, so the phone buzzes: a failure should register without
      // looking at the exact spot the message appears.
      final haptics = <String>[];
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(
        SystemChannels.platform,
        (call) async {
          if (call.method == 'HapticFeedback.vibrate') haptics.add(call.arguments as String? ?? 'vibrate');
          return null;
        },
      );
      addTearDown(
        () => TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
            .setMockMethodCallHandler(SystemChannels.platform, null),
      );
      refusePassword();

      await open(tester, 'Sign in');
      await type(tester);
      await tester.tap(find.widgetWithText(PButton, 'Sign in'));
      await tester.pumpAndSettle();

      expect(haptics, isNotEmpty, reason: 'the refusal should be felt');
    });

    testWidgets('"Create an account" switches to sign-up and keeps what was typed', (tester) async {
      await open(tester, 'Sign in');
      await type(tester);
      await tester.tap(find.text('Create an account'));
      await tester.pumpAndSettle();

      expect(state.authIntent, AuthIntent.signUp);
      expect(find.widgetWithText(PButton, 'Send code'), findsOneWidget);
      expect(find.text('patient@example.test'), findsOneWidget);
    });

    testWidgets('the switch is inert while a sign-in is in flight', (tester) async {
      // A switch mid-sign-in would orphan the in-flight request's UI state.
      final pending = Completer<AppResult<SignInResult>>();
      when(() => signIn.passwordSignIn(email: any(named: 'email'), password: any(named: 'password')))
          .thenAnswer((_) => pending.future);

      await open(tester, 'Sign in');
      await type(tester);
      await tester.tap(find.widgetWithText(PButton, 'Sign in'));
      await tester.pump(); // submitting flips true; passwordSignIn is still pending

      await tester.tap(find.text('Create an account'));
      await tester.pump();

      expect(state.authIntent, AuthIntent.signIn, reason: 'mode must not switch while submitting');
    });
  });

  group('Create an account', () {
    testWidgets('asks for a new password, with no recovery link', (tester) async {
      await open(tester, 'Create an account');

      expect(find.text('Forgot password?'), findsNothing);
      expect(find.textContaining('Have an account?', findRichText: true), findsOneWidget);
    });

    testWidgets('send code asks for the code and never tries the password', (tester) async {
      sendCodes();

      await open(tester, 'Create an account');
      await type(tester);
      await tester.tap(find.widgetWithText(PButton, 'Send code'));
      await tester.pumpAndSettle();

      verify(() => signUp.requestEmailOtp('patient@example.test', any())).called(1);
      verifyNever(() => signIn.passwordSignIn(email: any(named: 'email'), password: any(named: 'password')));
      expect(state.route, AppRoutes.otp);
      expect(state.authPassword, 'a-real-password', reason: 'set once the code proves the address');
    });

    testWidgets('the code step confirms the email and says nothing about whether it was taken', (tester) async {
      sendCodes();

      await open(tester, 'Create an account');
      await type(tester);
      await tester.tap(find.widgetWithText(PButton, 'Send code'));
      await tester.pumpAndSettle();

      expect(find.text('Confirm your email'), findsOneWidget);
      expect(find.textContaining('Enter the 6-digit code we sent to', findRichText: true), findsOneWidget);
      // One note for everyone, so it cannot tell a new address from a known one.
      expect(find.text("If this email already has an account, you'll be signed in to it."), findsOneWidget);
      expect(find.textContaining('no account', findRichText: true), findsNothing);
    });

    testWidgets('an address the server calls registered stays on the screen and points to sign in', (tester) async {
      // Only while the server holds sign-up strict (email quota or abuse).
      when(() => signUp.requestEmailOtp(any(), any()))
          .thenAnswer((_) async => AppResult.failure(const ConflictFailure()));

      await open(tester, 'Create an account');
      await type(tester);
      await tester.tap(find.widgetWithText(PButton, 'Send code'));
      await tester.pumpAndSettle();

      expect(state.route, AppRoutes.phone);
      expect(find.text('This email already has an account. Sign in instead.'), findsOneWidget);
      expect(find.textContaining('Have an account?', findRichText: true), findsOneWidget);
      expect(state.authPassword, isNull);
    });

    testWidgets('backing out of the code step keeps what was typed', (tester) async {
      // The code did not arrive, or it went to the wrong address. Going back to
      // fix one character should not mean retyping an email and a password.
      sendCodes();

      await open(tester, 'Create an account');
      await type(tester);
      await tester.tap(find.widgetWithText(PButton, 'Send code'));
      await tester.pumpAndSettle();
      await tester.tap(find.byIcon(LucideIcons.arrowLeft));
      await tester.pumpAndSettle();

      expect(find.text('patient@example.test'), findsOneWidget);
      final password = tester.widget<TextField>(find.byType(TextField).last);
      expect(password.controller?.text, 'a-real-password');
    });

    testWidgets('a failed send stays on the screen', (tester) async {
      when(() => signUp.requestEmailOtp(any(), any()))
          .thenAnswer((_) async => AppResult.failure(const NetworkFailure('Connection refused')));

      await open(tester, 'Create an account');
      await type(tester);
      await tester.tap(find.widgetWithText(PButton, 'Send code'));
      await tester.pumpAndSettle();

      expect(state.route, AppRoutes.phone);
      expect(state.authPassword, isNull);
    });
  });

  group('Code step keyboard (#98)', () {
    // A fresh input connection, then the keyboard: what the platform needs
    // after it dropped the old connection. A show on its own reaches nothing.
    bool keyboardShown(WidgetTester tester) {
      final methods = tester.testTextInput.log.map((c) => c.method).toList();
      final attached = methods.indexOf('TextInput.setClient');
      return attached >= 0 && methods.indexOf('TextInput.show', attached) > attached;
    }

    Future<void> leaveAndComeBack(WidgetTester tester) async {
      [
        AppLifecycleState.inactive,
        AppLifecycleState.hidden,
        AppLifecycleState.paused,
      ].forEach(tester.binding.handleAppLifecycleStateChanged);
      // Android tears the connection down while the app is away.
      tester.testTextInput.closeConnection();
      tester.testTextInput.log.clear();
      [
        AppLifecycleState.hidden,
        AppLifecycleState.inactive,
        AppLifecycleState.resumed,
      ].forEach(tester.binding.handleAppLifecycleStateChanged);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 1));
    }

    testWidgets('coming back from another app reopens the keyboard', (tester) async {
      await pumpAtRoute(tester, AppRoutes.otp);
      await tester.pump();

      await leaveAndComeBack(tester);

      expect(keyboardShown(tester), isTrue);
    });

    testWidgets('tapping the boxes reopens the keyboard while the field still has focus', (tester) async {
      await pumpAtRoute(tester, AppRoutes.otp);
      await tester.pump();
      tester.testTextInput.closeConnection();
      tester.testTextInput.log.clear();

      await tester.tap(find.byType(OtpBox).first);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 1));

      expect(keyboardShown(tester), isTrue);
    });
  });

  group('Resend code (#116)', () {
    Future<void> waitOutCountdown(WidgetTester tester) async {
      state.setAuthContact(method: AuthMethod.email, email: 'patient@example.test');
      await pumpAtRoute(tester, AppRoutes.otp);
      for (var i = 0; i < 29; i++) {
        await tester.pump(const Duration(seconds: 1));
      }
    }

    testWidgets('asks the server for a new code and restarts the countdown', (tester) async {
      sendCodes();
      await waitOutCountdown(tester);

      await tester.tap(find.widgetWithText(PButton, 'Resend code'));
      await tester.pump();
      await tester.pump();

      verify(() => signUp.requestEmailOtp('patient@example.test', any())).called(1);
      expect(find.widgetWithText(PButton, 'Resend code'), findsNothing);
    });

    testWidgets('a refused resend says why and keeps the button', (tester) async {
      when(() => signUp.requestEmailOtp(any(), any()))
          .thenAnswer((_) async => AppResult.failure(const NetworkFailure('Too many requests. Please wait.')));
      await waitOutCountdown(tester);

      await tester.tap(find.widgetWithText(PButton, 'Resend code'));
      await tester.pump();
      await tester.pump();

      expect(find.text('Too many requests. Please wait.'), findsOneWidget);
      expect(find.widgetWithText(PButton, 'Resend code'), findsOneWidget);
    });
  });

  group('Code step paste (#99)', () {
    void refuseCodes() => when(() => signIn.verifyEmailOtp(email: any(named: 'email'), code: any(named: 'code')))
        .thenAnswer((_) async => AppResult.failure(const NetworkFailure('invalid')));

    testWidgets('the field asks for the one-time code suggestion', (tester) async {
      await pumpAtRoute(tester, AppRoutes.otp);

      expect(tester.widget<TextField>(find.byType(TextField)).autofillHints, contains(AutofillHints.oneTimeCode));
    });

    testWidgets('a pasted message fills in its code and submits it', (tester) async {
      refuseCodes();
      await pumpAtRoute(tester, AppRoutes.otp);

      await tester.enterText(find.byType(TextField), 'Your code is 123 456');
      await tester.pump();

      verify(() => signIn.verifyEmailOtp(email: any(named: 'email'), code: '123456')).called(1);
    });

    testWidgets('long-press on the boxes offers Paste, which submits the copied code', (tester) async {
      refuseCodes();
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
        if (call.method == 'Clipboard.getData') return <String, dynamic>{'text': 'Your Balsm code: 654 321'};
        return null;
      });
      addTearDown(() => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform, null));
      await pumpAtRoute(tester, AppRoutes.otp);

      await tester.longPress(find.byType(OtpBox).at(2));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Paste'));
      await tester.pump();
      await tester.pump();

      verify(() => signIn.verifyEmailOtp(email: any(named: 'email'), code: '654321')).called(1);
      expect(find.text('Paste'), findsNothing);
    });
  });

  testWidgets('a tap between two boxes opens the keyboard', (tester) async {
    await pumpAtRoute(tester, AppRoutes.otp);
    await tester.pump();
    tester.testTextInput.closeConnection();
    tester.testTextInput.log.clear();

    final third = tester.getCenter(find.byType(OtpBox).at(2));
    final fourth = tester.getCenter(find.byType(OtpBox).at(3));
    await tester.tapAt(Offset((third.dx + fourth.dx) / 2, third.dy));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 1));

    expect(tester.testTextInput.log.map((c) => c.method), contains('TextInput.show'));
  });

  testWidgets('six boxes fit a 384dp-wide phone', (tester) async {
    await pumpAtRoute(tester, AppRoutes.otp);
    // SM-A175F: 1080px at 450dpi. The fixed-width row overflowed by 4px.
    tester.view.physicalSize = const Size(1080, 2340);
    tester.view.devicePixelRatio = 450 / 160;
    await tester.pump();

    expect(tester.takeException(), isNull);
    expect(tester.getTopRight(find.byType(OtpBox).last).dx, lessThanOrEqualTo(1080 / (450 / 160)));
  });

  testWidgets('in Arabic the code still fills left to right', (tester) async {
    state.setLang(LanguageCode.ar);
    await pumpAtRoute(tester, AppRoutes.otp);

    await tester.enterText(find.byType(TextField), '12');
    await tester.pump();

    final boxes = tester.widgetList<OtpBox>(find.byType(OtpBox)).toList();
    double left(String c) => tester.getTopLeft(find.byWidget(boxes.firstWhere((b) => b.char == c))).dx;
    expect(left('1'), lessThan(left('2')));
    expect(tester.widget<TextField>(find.byType(TextField)).textDirection, TextDirection.ltr);
  });

  group('Device only', () {
    testWidgets('hides forgot-password and sign-up, shows warning, enforces 8 chars', (tester) async {
      await open(tester, 'Use on this device only');
      expect(find.text('Forgot password?'), findsNothing);
      expect(find.textContaining('New to Balsm?', findRichText: true), findsNothing);
      expect(find.textContaining("can't reset your password"), findsOneWidget);

      await type(tester, email: 'layla@example.com', password: '1234567');
      expect(
        tester.widget<PButton>(find.widgetWithText(PButton, 'Create account on device')).onTap,
        isNull,
      );
    });

    testWidgets('creates the account locally and never calls the API', (tester) async {
      when(() => offline.create(email: any(named: 'email'), password: any(named: 'password')))
          .thenAnswer((_) async => 'off-1');
      await open(tester, 'Use on this device only');
      await type(tester, email: 'layla@example.com', password: 'correct-horse');
      await tester.tap(find.text('Create account on device'));
      await tester.pumpAndSettle();

      verify(() => offline.create(email: 'layla@example.com', password: 'correct-horse')).called(1);
      verifyNever(() => signUp.requestEmailOtp(any(), any()));
      verifyNever(() => signIn.passwordSignIn(email: any(named: 'email'), password: any(named: 'password')));
      expect(state.accountMode, AccountMode.deviceOnly);
    });

    testWidgets('a create failure shows a retry message, never the exception', (tester) async {
      when(() => offline.create(email: any(named: 'email'), password: any(named: 'password')))
          .thenThrow(Exception('secure storage unavailable'));

      await open(tester, 'Use on this device only');
      await type(tester, email: 'layla@example.com', password: 'correct-horse');
      await tester.tap(find.text('Create account on device'));
      await tester.pumpAndSettle();

      expect(find.textContaining("Couldn't create the account on this device"), findsOneWidget);
      expect(
        find.textContaining('secure storage unavailable'),
        findsNothing,
        reason: 'the exception text must never reach the screen',
      );
      expect(state.accountMode, isNot(AccountMode.deviceOnly));
    });
  });

  group('Unlock', () {
    testWidgets('right password enters the app', (tester) async {
      when(() => offline.lockout()).thenAnswer((_) async => null);
      when(() => offline.unlock('correct-horse')).thenAnswer((_) async => const Unlocked());

      await pumpAtRoute(tester, AppRoutes.unlock);
      await tester.enterText(find.byType(TextField), 'correct-horse');
      await tester.pump();
      // Captured before the tap — the screen unmounts once the route moves
      // to 'app', but the controller object itself survives disposal, so
      // this is still how to prove the password didn't linger in it.
      final pwCtrl = tester.widget<TextField>(find.byType(TextField)).controller!;
      await tester.tap(find.text('Unlock'));
      await tester.pumpAndSettle();

      expect(state.route, AppRoutes.app);
      expect(pwCtrl.text, '', reason: 'the password must not linger in the controller after unlocking');
    });

    testWidgets('right password with a merge still pending goes to the merge screen', (tester) async {
      when(() => offline.lockout()).thenAnswer((_) async => null);
      when(() => offline.unlock('correct-horse')).thenAnswer((_) async => const Unlocked());
      when(() => offline.pendingMerge()).thenAnswer((_) async => true);

      await pumpAtRoute(tester, AppRoutes.unlock);
      await tester.enterText(find.byType(TextField), 'correct-horse');
      await tester.pump();
      await tester.tap(find.text('Unlock'));
      await tester.pump();
      await tester.pump();

      expect(state.route, AppRoutes.mergeOrDiscard);
    });

    testWidgets('the title is announced as a heading', (tester) async {
      when(() => offline.lockout()).thenAnswer((_) async => null);
      await pumpAtRoute(tester, AppRoutes.unlock);
      final handle = tester.ensureSemantics();
      expect(tester.getSemantics(find.text('Unlock Balsm')), matchesSemantics(isHeader: true, label: 'Unlock Balsm'));
      handle.dispose();
    });

    testWidgets('forgot password: two confirmations, then the account is removed and Welcome shows', (tester) async {
      when(() => offline.lockout()).thenAnswer((_) async => null);
      when(() => remover.remove()).thenAnswer((_) async {});
      state.setAccountMode(AccountMode.deviceOnly);
      await pumpAtRoute(tester, AppRoutes.unlock);
      final a = state.strings.auth;

      await tester.tap(find.text(a.unlock_forgot));
      await tester.pumpAndSettle();
      expect(find.text(a.unlock_forgot_confirm_body), findsOneWidget);
      verifyNever(() => remover.remove());

      // First confirmation only leads to the second.
      await tester.tap(find.text(a.remove_device_confirm_btn));
      await tester.pumpAndSettle();
      expect(find.text(a.remove_device_confirm_body), findsOneWidget);
      verifyNever(() => remover.remove());

      await tester.tap(find.text(a.remove_device_confirm_btn));
      await tester.pumpAndSettle();
      verify(() => remover.remove()).called(1);
      expect(state.route, AppRoutes.welcome);
      expect(state.accountMode, AccountMode.online);
    });

    testWidgets('forgot password: cancelling either step removes nothing', (tester) async {
      when(() => offline.lockout()).thenAnswer((_) async => null);
      await pumpAtRoute(tester, AppRoutes.unlock);
      final a = state.strings.auth;

      await tester.tap(find.text(a.unlock_forgot));
      await tester.pumpAndSettle();
      await tester.tap(find.text(state.strings.common.cancel));
      await tester.pumpAndSettle();

      await tester.tap(find.text(a.unlock_forgot));
      await tester.pumpAndSettle();
      await tester.tap(find.text(a.remove_device_confirm_btn));
      await tester.pumpAndSettle();
      await tester.tap(find.text(state.strings.common.cancel));
      await tester.pumpAndSettle();

      verifyNever(() => remover.remove());
      expect(state.route, AppRoutes.unlock);
    });

    testWidgets('an unlock failure shows a retry message, never the exception', (tester) async {
      when(() => offline.lockout()).thenAnswer((_) async => null);
      when(() => offline.unlock('correct-horse')).thenThrow(Exception('secure storage unavailable'));

      await pumpAtRoute(tester, AppRoutes.unlock);
      await tester.enterText(find.byType(TextField), 'correct-horse');
      await tester.pump();
      await tester.tap(find.text('Unlock'));
      await tester.pumpAndSettle();

      expect(find.text("Couldn't unlock right now. Try again."), findsOneWidget);
      expect(
        find.textContaining('secure storage unavailable'),
        findsNothing,
        reason: 'the exception text must never reach the screen',
      );
      expect(tester.widget<TextField>(find.byType(TextField)).controller?.text, '');
      expect(state.route, isNot(AppRoutes.app));
    });

    testWidgets('lockout disables the button and counts down', (tester) async {
      final until = DateTime.now().toUtc().add(const Duration(seconds: 30));
      when(() => offline.lockout()).thenAnswer((_) async => LockedUntil(until));

      await pumpAtRoute(tester, AppRoutes.unlock);
      await tester.pump();

      expect(find.textContaining('Try again in'), findsOneWidget);
      expect(
        tester.widget<PButton>(find.widgetWithText(PButton, 'Unlock')).onTap,
        isNull,
      );
    });

    testWidgets('the countdown ticks down once a second', (tester) async {
      final until = DateTime.now().toUtc().add(const Duration(seconds: 3));
      when(() => offline.lockout()).thenAnswer((_) async => LockedUntil(until));

      await pumpAtRoute(tester, AppRoutes.unlock);
      await tester.pump();
      expect(find.textContaining('Try again in 3s'), findsOneWidget);

      await tester.pump(const Duration(seconds: 1));
      expect(find.textContaining('Try again in 2s'), findsOneWidget);

      await tester.pump(const Duration(seconds: 1));
      expect(find.textContaining('Try again in 1s'), findsOneWidget);
    });

    testWidgets('a wrong password shows the retry message and clears the field', (tester) async {
      when(() => offline.lockout()).thenAnswer((_) async => null);
      when(() => offline.unlock('nope')).thenAnswer((_) async => const WrongPassword(1));

      await pumpAtRoute(tester, AppRoutes.unlock);
      await tester.enterText(find.byType(TextField), 'nope');
      await tester.pump();
      await tester.tap(find.text('Unlock'));
      await tester.pumpAndSettle();

      expect(find.text('Wrong password.'), findsOneWidget);
      expect(tester.widget<TextField>(find.byType(TextField)).controller?.text, '');
      expect(state.route, isNot(AppRoutes.app));
    });
  });
}
