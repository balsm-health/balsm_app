import 'dart:async';

import 'package:account/account.dart';
import 'package:app/balsm_app/app_state.dart';
import 'package:app/balsm_app/dev/shake_to_dev_config.dart';
import 'package:app/balsm_app/routes.dart';
import 'package:app/balsm_app/screens/auth_flow.dart';
import 'package:app/balsm_app/widgets/auth_fields.dart' show OtpBox;
import 'package:app/balsm_app/widgets/language_pill.dart';
import 'package:auth/auth.dart';
import 'package:balsm_api/balsm_api.dart';
import 'package:core/core.dart';
import 'package:disclosure/disclosure.dart'
    show
        AcceptDisclosureUseCase,
        DisclosureAcceptance,
        DisclosureDao,
        DisclosureId,
        acceptDisclosureUseCaseProvider,
        disclosureDaoProvider;
import 'package:flutter/semantics.dart';
import 'package:flutter/services.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mocktail/mocktail.dart';

import '../support/app_fonts.dart';
import '../support/cov_auth_harness.dart';

class _SignIn extends Mock implements SignInUseCase {}

class _SignUp extends Mock implements SignUpUseCase {}

class _Dao extends Mock implements DisclosureDao {}

class _Accept extends Mock implements AcceptDisclosureUseCase {}

class _Profile extends Mock implements AccountProfileUseCase {}

class _Claim extends Mock implements ClaimHandleUseCase {}

class _Api extends Mock implements AccountApi {}

class _Accounts extends Mock implements ReadAccountRepository {}

void main() {
  late PatientAppState s;
  late _SignIn signIn;
  late _SignUp signUp;
  late _Dao dao;
  late _Accept accept;
  late _Profile profile;
  late _Claim claim;
  late _Api api;
  late _Accounts accounts;

  setUpAll(() async {
    await loadSolidFonts();
    registerFallbackValue(const DisclosureId.value('consolidated'));
    registerFallbackValue(const UpdateProfileInput());
  });

  setUp(() {
    FlutterSecureStorage.setMockInitialValues({});
    FlavorConfig.init(
      brand: AppBrand.balsm,
      flavor: Flavor.dev,
      servers: const [ServerPreset(label: 'Local', apiBaseUrl: 'http://localhost:5050')],
    );
    s = PatientAppState();
    signIn = _SignIn();
    signUp = _SignUp();
    dao = _Dao();
    accept = _Accept();
    profile = _Profile();
    claim = _Claim();
    api = _Api();
    accounts = _Accounts();
    when(() => dao.watchAcceptance(any(), any())).thenAnswer((_) => Stream<DisclosureAcceptance?>.value(null));
    when(() => profile.update(any())).thenAnswer((_) async => AppResult.success(null));
    when(() => claim.execute(any())).thenAnswer((_) async => AppResult.success('jane'));
    when(() => accounts.refresh('self')).thenAnswer((_) async {});
    when(() => api.checkHandleAvailability(any()))
        .thenAnswer((_) async => const HandleAvailabilityResponse(available: true));
  });

  Future<void> pump(WidgetTester tester, String route, {Size size = const Size(402, 1400)}) async {
    s.route = route;
    await pumpScreen(
      tester,
      const AuthRouter(),
      state: s,
      size: size,
      overrides: [
        signInUseCaseProvider.overrideWithValue(signIn),
        signUpUseCaseProvider.overrideWithValue(signUp),
        disclosureDaoProvider.overrideWithValue(dao),
        acceptDisclosureUseCaseProvider.overrideWithValue(accept),
        accountProfileUseCaseProvider.overrideWithValue(profile),
        claimHandleUseCaseProvider.overrideWithValue(claim),
        accountApiProvider.overrideWithValue(api),
        readAccountRepositoryProvider.overrideWithValue(accounts),
        serviceStatusProvider.overrideWith((ref) async => throw StateError('offline')),
        canShakeProvider.overrideWith((ref) async => false),
        balsmApiControllerProvider
            .overrideWith((ref) => balsmApiControllerFor(ref, storage: const FlutterSecureStorage())),
        eventBusProvider.overrideWithValue(EventBus()),
      ],
    );
  }

  Future<void> tapText(WidgetTester tester, String text) async {
    await tester.tap(find.text(text).last);
    await tester.pumpAndSettle();
  }

  Finder field(String label) => find.descendant(
        of: find.byWidgetPredicate((w) => w is Semantics && w.properties.label == label),
        matching: find.byType(TextField),
      );

  Finder button(String text) => find.widgetWithText(PButton, text);

  /// Opens the profile-setup date picker and picks 15 of the current month,
  /// [yearsAgo] years back.
  Future<void> pickDob(WidgetTester tester, {required int yearsAgo}) async {
    await tester.tap(field(s.strings.onboarding.pf_dob), warnIfMissed: false);
    await tester.pumpAndSettle();
    final now = DateTime.now();
    await tester.tap(find.textContaining('${now.year}').last);
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('${now.year - yearsAgo}'));
    await tester.pumpAndSettle();
    await tapText(tester, '${now.year - yearsAgo}');
    await tapText(tester, '15');
    await tapText(tester, s.strings.onboarding.dob_confirm);
  }

  group('forgot password', () {
    Future<void> openSheet(WidgetTester tester) async {
      s.setAuthIntent(AuthIntent.signIn);
      await pump(tester, AppRoutes.phone);
      await tapText(tester, s.strings.auth.forgot_pw);
    }

    testWidgets('emails a code, sets a new password and closes', (tester) async {
      when(() => signIn.requestEmailOtp(any(), any())).thenAnswer((_) async => AppResult.success(null));
      when(
        () => signIn.resetPassword(
          email: any(named: 'email'),
          code: any(named: 'code'),
          newPassword: any(named: 'newPassword'),
        ),
      ).thenAnswer((_) async => AppResult.success(null));
      await openSheet(tester);
      await expectGuidelines(tester);
      await tester.enterText(field(s.strings.emergency.em_label).last, 'jane@example.test');
      await tester.pump();
      await tapText(tester, s.strings.auth.fp_send);
      await expectGuidelines(tester);
      await tester.enterText(field(s.strings.auth.fp_code_label), '123456');
      await tester.enterText(field(s.strings.auth.fp_new_pw), 'long-enough-pw');
      await tester.pump();
      await tester.tap(find.byIcon(LucideIcons.eye).last);
      await tester.pump();
      expect(tester.widget<TextField>(field(s.strings.auth.fp_new_pw)).obscureText, isFalse);
      await tapText(tester, s.strings.auth.fp_reset);
      verify(() => signIn.resetPassword(email: 'jane@example.test', code: '123456', newPassword: 'long-enough-pw'))
          .called(1);
      expect(find.text(s.strings.auth.fp_success), findsOne);
      await expectGuidelines(tester);
      await tapText(tester, s.strings.auth.fp_done);
      expect(find.text(s.strings.auth.fp_success), findsNothing);
    });

    testWidgets('a refused code or address says why and stays on its step', (tester) async {
      when(() => signIn.requestEmailOtp(any(), any()))
          .thenAnswer((_) async => AppResult.failure(const NetworkFailure('No mail today')));
      await openSheet(tester);
      await tester.enterText(field(s.strings.emergency.em_label).last, 'jane@example.test');
      await tester.pump();
      await tapText(tester, s.strings.auth.fp_send);
      expect(find.text('No mail today'), findsOne);
      expect(find.text(s.strings.auth.fp_send), findsOne);
    });
  });

  group('code step', () {
    void verifies(AppResult<SignInResult> result) => when(
          () => signIn.verifyEmailOtp(email: any(named: 'email'), code: any(named: 'code')),
        ).thenAnswer((_) async => result);

    Future<void> code(WidgetTester tester) async {
      await tester.enterText(find.byType(TextField), '123456');
      await tester.pumpAndSettle();
    }

    testWidgets('empty and typed pass the guidelines; back returns to the address', (tester) async {
      await pump(tester, AppRoutes.otp);
      expect(find.textContaining(s.strings.auth.otp_your_email, findRichText: true), findsWidgets);
      await expectGuidelines(tester);
      await tester.enterText(find.byType(TextField), '12');
      await tester.pump();
      await expectGuidelines(tester);
      await tester.tap(find.bySemanticsLabel(s.strings.common.a11y_back));
      expect(s.route, AppRoutes.phone);
    });

    testWidgets('a new account keeps the typed password, accepts the notice and enters', (tester) async {
      s
        ..authEmail = 'jane@example.test'
        ..authPassword = 'typed-before';
      verifies(AppResult.success(const SignInSuccess(isNewUser: true)));
      when(() => signIn.setPassword(password: any(named: 'password'))).thenAnswer((_) async => AppResult.success(null));
      when(
        () => accept.execute(
          disclosureId: any(named: 'disclosureId'),
          version: any(named: 'version'),
          countryCode: any(named: 'countryCode'),
          supervisoryAuthority: any(named: 'supervisoryAuthority'),
          preferredLanguage: any(named: 'preferredLanguage'),
        ),
      ).thenAnswer((_) async => AppResult.success(null));
      await pump(tester, AppRoutes.otp, size: const Size(402, 700));
      await code(tester);
      verify(() => signIn.setPassword(password: 'typed-before')).called(1);
      expect(s.authPassword, isNull);
      expect(find.text(s.strings.privacy.pv_title), findsOne);

      // The CTA waits for the notice to be read to the end.
      expect(find.text(s.strings.privacy.pv_scroll_hint), findsOne);
      expect(tester.widget<PButton>(button(s.strings.privacy.pv_agree)).onTap, isNull);
      await tester.drag(find.byType(SingleChildScrollView).last, const Offset(0, -3000));
      await tester.pumpAndSettle();
      expect(find.text(s.strings.privacy.pv_scroll_hint), findsNothing);
      await expectGuidelines(tester);
      await tapText(tester, s.strings.privacy.pv_agree);
      expect(s.route, AppRoutes.app);
    });

    testWidgets('a refused acceptance says why and grants nothing', (tester) async {
      verifies(AppResult.success(const SignInSuccess()));
      when(
        () => accept.execute(
          disclosureId: any(named: 'disclosureId'),
          version: any(named: 'version'),
          countryCode: any(named: 'countryCode'),
          supervisoryAuthority: any(named: 'supervisoryAuthority'),
          preferredLanguage: any(named: 'preferredLanguage'),
        ),
      ).thenAnswer((_) async => AppResult.failure(const NetworkFailure('Disk full')));
      await pump(tester, AppRoutes.otp, size: const Size(402, 3000));
      await code(tester);
      await tester.drag(find.byType(SingleChildScrollView).last, const Offset(0, -3000));
      await tester.pumpAndSettle();
      await tapText(tester, s.strings.privacy.pv_agree);
      expect(find.text('Disk full'), findsOne);
      await expectGuidelines(tester);
      await tester.tap(find.bySemanticsLabel(s.strings.common.a11y_back).last);
      await tester.pumpAndSettle();
      expect(s.route, AppRoutes.otp);
    });

    testWidgets('a notice that fits needs no scrolling', (tester) async {
      verifies(AppResult.success(const SignInSuccess()));
      tester.platformDispatcher.textScaleFactorTestValue = 0.3;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      await pump(tester, AppRoutes.otp, size: const Size(402, 3000));
      await code(tester);
      expect(find.text(s.strings.privacy.pv_scroll_hint), findsNothing);
      expect(tester.widget<PButton>(button(s.strings.privacy.pv_agree)).onTap, isNotNull);
    });

    testWidgets('an accepted user goes straight in', (tester) async {
      when(() => dao.watchAcceptance(any(), any()))
          .thenAnswer((_) => Stream<DisclosureAcceptance?>.value(_FakeAcceptance()));
      verifies(AppResult.success(const SignInSuccess()));
      await pump(tester, AppRoutes.otp);
      await code(tester);
      expect(s.route, AppRoutes.app);
    });

    testWidgets('a database that cannot answer says so and stays out', (tester) async {
      when(() => dao.watchAcceptance(any(), any())).thenAnswer((_) => Stream.error(StateError('locked')));
      verifies(AppResult.success(const SignInSuccess()));
      await pump(tester, AppRoutes.otp);
      await code(tester);
      expect(find.text(s.strings.boot.lost_unavailable), findsOne);
      expect(s.route, AppRoutes.otp);
    });

    /// Signs an existing account in with a typed password, then answers the
    /// adopt question with [answer].
    Future<void> adopt(WidgetTester tester, String Function() answer) async {
      when(() => signIn.setPassword(password: any(named: 'password')))
          .thenAnswer((_) async => AppResult.failure(const NetworkFailure()));
      verifies(AppResult.success(const SignInSuccess()));
      s.authPassword = 'typed-before';
      await pump(tester, AppRoutes.otp);
      await code(tester);
      expect(find.text(s.strings.emergency.em_adopt_title), findsOne);
      await expectGuidelines(tester);
      await tapText(tester, answer());
    }

    testWidgets('an existing account is asked before its password is replaced', (tester) async {
      await adopt(tester, () => s.strings.emergency.em_adopt_yes);
      verify(() => signIn.setPassword(password: 'typed-before')).called(1);
    });

    testWidgets('keeping the old password changes nothing', (tester) async {
      await adopt(tester, () => s.strings.emergency.em_adopt_no);
      verifyNever(() => signIn.setPassword(password: any(named: 'password')));
    });

    testWidgets('a refused code says why and empties the boxes', (tester) async {
      verifies(
        AppResult.success(
          SignInLockout(
            session: LockedOut(until: DateTime.now().toUtc().add(const Duration(minutes: 5)), identifier: 'x'),
          ),
        ),
      );
      await pump(tester, AppRoutes.otp);
      await code(tester);
      expect(find.textContaining(RegExp(r'\d')), findsWidgets);
      expect(tester.widget<TextField>(find.byType(TextField)).controller!.text, isEmpty);
      verifies(AppResult.failure(const NetworkFailure('Wrong code')));
      await code(tester);
      expect(find.text('Wrong code'), findsOne);
      await expectGuidelines(tester);
    });

    testWidgets('resend appears after the countdown; a taken address says so', (tester) async {
      when(() => signUp.requestEmailOtp(any(), any())).thenAnswer((_) async => AppResult.success(null));
      await pump(tester, AppRoutes.otp);
      await tester.enterText(find.byType(TextField), '12');
      await tester.pump(const Duration(seconds: 61));
      await tapText(tester, s.strings.auth.otp_resend);
      expect(tester.widget<TextField>(find.byType(TextField)).controller!.text, isEmpty);
      when(() => signUp.requestEmailOtp(any(), any()))
          .thenAnswer((_) async => AppResult.failure(const ConflictFailure('taken')));
      await tester.pump(const Duration(seconds: 61));
      await tapText(tester, s.strings.auth.otp_resend);
      expect(find.text(s.strings.auth.signup_email_registered), findsOne);
    });

    testWidgets('the Verify button submits, and coming back reopens the keyboard', (tester) async {
      final gate = Completer<AppResult<SignInResult>>();
      when(() => signIn.verifyEmailOtp(email: any(named: 'email'), code: any(named: 'code')))
          .thenAnswer((_) => gate.future);
      await pump(tester, AppRoutes.otp);
      tester.testTextInput.log.clear();
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pumpAndSettle();
      expect(tester.testTextInput.log.map((c) => c.method), contains('TextInput.show'));
      // A whole code still in the boxes (the field did not report it) can be sent by hand.
      tester.widget<TextField>(find.byType(TextField)).controller!.text = '123456';
      s.setGender(Gender.male);
      await tester.pump();
      await tester.tap(button(s.strings.auth.verify));
      await tester.pump();
      expect(find.text(s.strings.auth.otp_verifying), findsOne);
      gate.complete(AppResult.failure(const NetworkFailure('no')));
      await tester.pumpAndSettle();
    });

    testWidgets('a screen reader can focus and paste into the boxes', (tester) async {
      final handle = tester.ensureSemantics();
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
        return {
          'Clipboard.getData': <String, dynamic>{'text': '12'},
        }[call.method];
      });
      addTearDown(() => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform, null));
      await pump(tester, AppRoutes.otp);
      final node = find.semantics.byLabel(s.strings.common.a11y_code_field);
      tester.semantics.performAction(node, SemanticsAction.paste);
      await tester.pumpAndSettle();
      expect(tester.widgetList<OtpBox>(find.byType(OtpBox)).map((b) => b.char).join(), '12');
      tester.semantics.tap(node);
      await tester.pumpAndSettle();
      handle.dispose();
    });
  });

  group('profile setup', () {
    Future<void> fill(WidgetTester tester) async {
      await tester.enterText(field(s.strings.onboarding.pf_fname), 'Jane');
      await tester.enterText(field(s.strings.onboarding.pf_lname), 'Doe');
      await tester.pump();
    }

    testWidgets('empty: Create is held back and back returns to the code', (tester) async {
      await pump(tester, AppRoutes.profileSetup);
      expect(tester.widget<PButton>(button(s.strings.onboarding.pf_create)).onTap, isNull);
      await expectGuidelines(tester);
      await tester.tap(find.bySemanticsLabel(s.strings.common.a11y_back));
      expect(s.route, AppRoutes.otp);
    });

    testWidgets('names are checked and the handle shows its status', (tester) async {
      await pump(tester, AppRoutes.profileSetup);
      await tester.enterText(field(s.strings.onboarding.pf_fname), 'x' * 200);
      await tester.pump();
      expect(find.text(s.strings.onboarding.pf_name_long(s.gender)), findsOne);
      await tester.enterText(field(s.strings.onboarding.pf_fname), 'J1');
      await tester.pump();
      expect(find.text(s.strings.onboarding.pf_name_bad(s.gender)), findsOne);
      await expectGuidelines(tester);
      await fill(tester);

      final handle = field(s.strings.auth.un_label);
      await tester.enterText(handle, 'AB');
      await tester.pumpAndSettle();
      expect(find.text(s.strings.auth.un_invalid(s.gender)), findsOne);
      await tester.enterText(handle, 'jane_d');
      await tester.pump(const Duration(milliseconds: 50));
      expect(find.text(s.strings.auth.un_checking), findsOne);
      await tester.pump(const Duration(seconds: 1));
      await tester.pumpAndSettle();
      expect(find.text(s.strings.auth.un_avail), findsOne);
      await expectGuidelines(tester);
      when(() => api.checkHandleAvailability(any())).thenAnswer((_) async => const HandleAvailabilityResponse());
      await tester.enterText(handle, 'taken_one');
      await tester.pump(const Duration(seconds: 1));
      await tester.pumpAndSettle();
      expect(find.text(s.strings.auth.un_taken(s.gender)), findsOne);
    });

    testWidgets('an adult account saves name, gender, date and handle', (tester) async {
      await pump(tester, AppRoutes.profileSetup);
      await fill(tester);
      await tester.tap(find.bySemanticsLabel(s.strings.onboarding.pf_female));
      await tester.tap(find.bySemanticsLabel(s.strings.onboarding.pf_male));
      await pickDob(tester, yearsAgo: 25);
      await tester.enterText(field(s.strings.auth.un_label), 'jane');
      await tester.pump(const Duration(seconds: 1));
      await tester.pumpAndSettle();
      await tapText(tester, s.strings.onboarding.pf_create);
      final input = verify(() => profile.update(captureAny())).captured.single as UpdateProfileInput;
      expect((input.firstName, input.lastName, input.gender), ('Jane', 'Doe', Gender.male));
      expect(input.dateOfBirth, matches(RegExp(r'^\d{4}-\d{2}-\d{2}$')));
      verify(() => claim.execute('jane')).called(1);
      verify(() => accounts.refresh('self')).called(1);
      // On through the disclosure gate.
      expect(find.text(s.strings.privacy.pv_title), findsOne);
    });
  });

  testWidgets('an under-18 date of birth blocks sign-up and offers support', (tester) async {
    await pump(tester, AppRoutes.profileSetup);
    await tester.enterText(field(s.strings.onboarding.pf_fname), 'Jane');
    await tester.enterText(field(s.strings.onboarding.pf_lname), 'Doe');
    await pickDob(tester, yearsAgo: 5);
    await tapText(tester, s.strings.onboarding.pf_create);
    verifyNever(() => profile.update(any()));
    expect(find.text(s.strings.settings.na_not_available), findsOne);
    await expectGuidelines(tester);
    await tapText(tester, s.strings.settings.na_status_support);
    expect(find.byType(StatusScreen), findsOne);
    await tester.pageBack();
    await tester.pumpAndSettle();
    await tapText(tester, s.strings.settings.na_notify_me);
    expect(find.text(s.strings.settings.na_not_available), findsNothing);
    await tapText(tester, s.strings.onboarding.pf_create);
    await tester.tap(find.bySemanticsLabel(s.strings.common.a11y_back).last);
    await tester.pumpAndSettle();
    expect(find.text(s.strings.settings.na_not_available), findsNothing);
  });

  group('welcome and email screen corners', () {
    testWidgets('large text moves the language switch into the column', (tester) async {
      tester.platformDispatcher.textScaleFactorTestValue = 2;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      await pump(tester, AppRoutes.welcome, size: const Size(402, 2600));
      expect(find.byType(LanguagePill), findsOne);
      expect(find.ancestor(of: find.byType(LanguagePill), matching: find.byType(PositionedDirectional)), findsNothing);
    });

    testWidgets('the server pill opens Dev Config and reads the address again after', (tester) async {
      await pump(tester, AppRoutes.welcome);
      await tester.tap(find.textContaining('localhost:5050'));
      await tester.pumpAndSettle();
      expect(find.byType(ServerSelectorScreen), findsOne);
      tester.state<NavigatorState>(find.byType(Navigator).first).pop();
      await tester.pumpAndSettle();
      expect(find.byType(ServerSelectorScreen), findsNothing);
    });

    testWidgets('sign up can switch to sign in; the password can be shown', (tester) async {
      s.setAuthIntent(AuthIntent.signUp);
      await pump(tester, AppRoutes.phone);
      await tester.tap(find.byIcon(LucideIcons.eye));
      await tester.pump();
      expect(find.bySemanticsLabel(s.strings.common.a11y_hide_pw), findsOne);
      await tester.tapOnText(find.textRange.ofSubstring(s.strings.auth.pw_signin));
      await tester.pumpAndSettle();
      expect(s.authIntent, AuthIntent.signIn);
    });

    testWidgets('large text puts the password rule under the field', (tester) async {
      tester.platformDispatcher.textScaleFactorTestValue = 2;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      s.setAuthIntent(AuthIntent.signUp);
      await pump(tester, AppRoutes.phone, size: const Size(402, 2600));
      expect(find.byKey(const Key('passwordRule')), findsOne);
    });

    testWidgets('a good password signs in', (tester) async {
      when(() => signIn.passwordSignIn(email: any(named: 'email'), password: any(named: 'password')))
          .thenAnswer((_) async => AppResult.success(const SignInSuccess()));
      when(() => dao.watchAcceptance(any(), any()))
          .thenAnswer((_) => Stream<DisclosureAcceptance?>.value(_FakeAcceptance()));
      s.setAuthIntent(AuthIntent.signIn);
      await pump(tester, AppRoutes.phone);
      await tester.enterText(find.byType(TextField).first, 'jane@example.test');
      await tester.enterText(find.byType(TextField).last, 'a-real-password');
      await tester.pump();
      await tester.tap(button(s.strings.auth.pw_signin));
      await tester.pumpAndSettle();
      expect(s.authEmail, 'jane@example.test');
      expect(s.route, AppRoutes.app);
    });

    testWidgets('unlock can show the password', (tester) async {
      await pump(tester, AppRoutes.unlock);
      await tester.tap(find.byIcon(LucideIcons.eye));
      await tester.pump();
      expect(find.bySemanticsLabel(s.strings.common.a11y_hide_pw), findsOne);
    });
  });
}

class _FakeAcceptance extends Fake implements DisclosureAcceptance {}
