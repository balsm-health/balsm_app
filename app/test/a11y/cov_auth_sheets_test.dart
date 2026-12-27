import 'package:app/balsm_app/app_state.dart';
import 'package:app/balsm_app/auth/go_online_controller.dart';
import 'package:app/balsm_app/auth/server_social_providers.dart';
import 'package:app/balsm_app/flags.dart';
import 'package:app/balsm_app/screens/add_email_password_sheet.dart';
import 'package:app/balsm_app/screens/go_online_sheet.dart';
import 'package:app/balsm_app/screens/sign_in_methods_section.dart';
import 'package:app/balsm_app/widgets/auth_fields.dart' show OtpBox;
import 'package:auth/auth.dart';
import 'package:core/core.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mocktail/mocktail.dart';

import '../support/cov_auth_harness.dart';
import '../support/flag_overrides.dart';
import '../support/server_providers.dart';

class _Methods extends Mock implements SignInMethodsUseCase {}

class _GoOnline extends Mock implements GoOnlineController {}

class _Offline extends Mock implements OfflineAccountService {}

class _Credentials extends Mock implements SocialCredentialsPort {}

/// The add-email, go-online and sign-in-methods sheets: the paths the other
/// suites do not reach, and the guidelines on each step. Synthetic values only.
void main() {
  late _Methods methods;
  late _GoOnline goOnline;
  late _Offline offline;

  setUp(() {
    FlavorConfig.init(
      brand: AppBrand.balsm,
      flavor: Flavor.dev,
      servers: const [ServerPreset(label: 'Local', apiBaseUrl: 'http://localhost:5050')],
      googleServerClientId: 'web-client.apps.googleusercontent.com',
      googleIosClientId: 'ios-client.apps.googleusercontent.com',
    );
    methods = _Methods();
    goOnline = _GoOnline();
    offline = _Offline();
    when(() => offline.pendingCredentials())
        .thenAnswer((_) async => (email: 'jane@example.test', password: 'correct-horse'));
    when(() => goOnline.sendCode(any())).thenAnswer((_) async => AppResult.success(null));
  });

  /// Puts [text] on the clipboard for Paste.
  void clipboard(WidgetTester tester, String text) {
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
      return {
        'Clipboard.getData': <String, dynamic>{'text': text},
      }[call.method];
    });
    addTearDown(() => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform, null));
  }

  Future<void> tapText(WidgetTester tester, String text) async {
    await tester.tap(find.text(text).last);
    await tester.pumpAndSettle();
  }

  /// Reads the boxes' own actions: focus them, then long-press Paste.
  Future<void> useCodeBoxes(WidgetTester tester, PatientAppState s) async {
    final node = find.semantics.byLabel(s.strings.common.a11y_code_field);
    tester.semantics.tap(node);
    await tester.pumpAndSettle();
    await tester.longPress(find.byType(OtpBox).at(2));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Paste'));
    await tester.pumpAndSettle();
  }

  group('add email and password', () {
    Future<PatientAppState> open(WidgetTester tester) => pumpOpener(
          tester,
          showAddEmailPasswordSheet,
          overrides: [signInMethodsUseCaseProvider.overrideWithValue(methods)],
        );

    Future<void> toCode(WidgetTester tester, PatientAppState s) async {
      await tester.enterText(find.byType(TextField), 'jane@example.test');
      await tester.pump();
      await tapText(tester, s.strings.privacy.pv_email_add_send);
    }

    testWidgets('paste fills the boxes; after the countdown the code can be resent', (tester) async {
      final handle = tester.ensureSemantics();
      when(() => methods.startEmail(any())).thenAnswer((_) async => AppResult.success(null));
      final s = await open(tester);
      await expectGuidelines(tester);
      await toCode(tester, s);
      await expectGuidelines(tester);
      clipboard(tester, '654321');
      await useCodeBoxes(tester, s);
      expect(tester.widgetList<OtpBox>(find.byType(OtpBox)).map((b) => b.char).join(), '654321');

      await tester.pump(const Duration(seconds: 30));
      await expectGuidelines(tester);
      await tapText(tester, s.strings.privacy.pv_email_add_resend);
      verify(() => methods.startEmail('jane@example.test')).called(2);
      expect(tester.widgetList<OtpBox>(find.byType(OtpBox)).map((b) => b.char).join(), isEmpty);
      await tester.pump(const Duration(seconds: 30));
      handle.dispose();
    });

    testWidgets('the password can be shown; an unexpected failure says it was not added', (tester) async {
      when(() => methods.startEmail(any())).thenAnswer((_) async => AppResult.success(null));
      when(
        () => methods.completeEmail(
          email: any(named: 'email'),
          code: any(named: 'code'),
          password: any(named: 'password'),
        ),
      ).thenAnswer((_) async => AppResult.failure(const NetworkFailure('raw server text')));
      final s = await open(tester);
      await toCode(tester, s);
      await tester.enterText(find.byType(TextField), '123456');
      await tester.pump();
      await tapText(tester, s.strings.common.continue_);
      await tester.enterText(find.byType(TextField), 'long-enough-pw');
      await tester.pump();
      await tester.tap(find.byIcon(LucideIcons.eye));
      await tester.pump();
      expect(tester.widget<TextField>(find.byType(TextField)).obscureText, isFalse);
      await expectGuidelines(tester);
      await tapText(tester, s.strings.privacy.pv_email_add_save);
      expect(find.text(s.strings.privacy.pv_email_add_failed), findsOne);
      expect(find.text('raw server text'), findsNothing);
    });
  });

  group('go online', () {
    Future<PatientAppState> open(WidgetTester tester) => pumpOpener(
          tester,
          showGoOnlineSheet,
          state: PatientAppState()..setAccountMode(AccountMode.deviceOnly),
          overrides: [
            goOnlineControllerProvider.overrideWithValue(goOnline),
            offlineAccountServiceProvider.overrideWithValue(offline),
          ],
        );

    void verifies(Future<AppResult<GoOnlineOutcome>> Function() answer) =>
        when(() => goOnline.verify(email: any(named: 'email'), code: any(named: 'code'))).thenAnswer((_) => answer());

    testWidgets('paste submits a whole code; an unexpected failure empties the boxes', (tester) async {
      final handle = tester.ensureSemantics();
      verifies(() async => throw StateError('keychain'));
      when(() => offline.mode()).thenAnswer((_) async => AccountMode.deviceOnly);
      final s = await open(tester);
      await tapText(tester, s.strings.offline.go_send);
      clipboard(tester, '654321');
      await useCodeBoxes(tester, s);
      verify(() => goOnline.verify(email: 'jane@example.test', code: '654321')).called(1);
      expect(find.text(s.strings.offline.go_failed(s.gender)), findsOne);
      expect(tester.widgetList<OtpBox>(find.byType(OtpBox)).map((b) => b.char).join(), isEmpty);
      await expectGuidelines(tester);

      await tester.pump(const Duration(seconds: 61));
      await expectGuidelines(tester);
      await tapText(tester, s.strings.auth.otp_resend);
      verify(() => goOnline.sendCode('jane@example.test')).called(2);
      await tester.pump(const Duration(seconds: 61));
      handle.dispose();
    });
  });

  group('connected accounts', () {
    late _Credentials google;
    setUp(() => google = _Credentials());

    Future<PatientAppState> open(WidgetTester tester) async {
      final state = PatientAppState()
        ..attachFlags(flagsWith({AppFlags.signInGoogle: true, AppFlags.signInApple: true}));
      final overrides = <Override>[
        signInMethodsUseCaseProvider.overrideWithValue(methods),
        serverSocialProvidersProvider.overrideWith(FixedServerSocialProviders.new),
        googleCredentialsPortProvider.overrideWithValue(google),
      ];
      return pumpScreen(
        tester,
        const SignInMethodsSection(title: Text('Sign-in methods')),
        state: state,
        overrides: overrides,
      );
    }

    const emailOnly = SignInMethod(provider: SignInMethodProvider.email, canDisconnect: false);

    testWidgets('a list that fails to load offers a retry', (tester) async {
      var answers = 0;
      when(() => methods.list()).thenAnswer(
        (_) async => [
          () => throw StateError('no api'),
          () => AppResult.failure<List<SignInMethod>>(const NetworkFailure()),
          () => AppResult.success(const [emailOnly]),
        ][answers++](),
      );
      final s = await open(tester);
      final retry = s.strings.privacy.pv_signin_load_failed;
      await expectGuidelines(tester);
      await tapText(tester, retry);
      expect(find.text(retry), findsOne);
      await tapText(tester, retry);
      expect(find.text(retry), findsNothing);
      await expectGuidelines(tester);
    });

    testWidgets('a provider sheet that fails, or a platform fault, says so without its text', (tester) async {
      when(() => methods.list()).thenAnswer((_) async => AppResult.success(const [emailOnly]));
      var answers = 0;
      when(() => google.obtain()).thenAnswer(
        (_) async => [
          () => const SocialCredentialsFailure(),
          () => throw StateError('plugin'),
        ][answers++](),
      );
      final s = await open(tester);
      await tapText(tester, s.strings.profile.conn_connect);
      expect(find.text(s.strings.auth.social_failed), findsOne);
      await tapText(tester, s.strings.profile.conn_connect);
      expect(find.text(s.strings.auth.social_failed), findsOne);
      await expectGuidelines(tester);
    });
  });
}
