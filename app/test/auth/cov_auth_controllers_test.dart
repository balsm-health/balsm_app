import 'package:account/account.dart';
import 'package:app/balsm_app/app_state.dart';
import 'package:app/balsm_app/auth/account_link_controller.dart';
import 'package:app/balsm_app/auth/auth_flow_controllers.dart';
import 'package:app/balsm_app/auth/boot_session.dart';
import 'package:app/balsm_app/auth/device_account_remover.dart';
import 'package:app/balsm_app/auth/go_online_controller.dart';
import 'package:app/balsm_app/auth/handle_check_controller.dart';
import 'package:app/balsm_app/auth/profile_setup_draft.dart';
import 'package:app/balsm_app/auth/server_social_providers.dart';
import 'package:app/balsm_app/auth/set_password_controller.dart';
import 'package:app/balsm_app/prefs.dart';
import 'package:app/balsm_app/screens/profile_edit_draft.dart';
import 'package:app/balsm_app/storage_target.dart';
import 'package:auth/auth.dart';
import 'package:balsm_api/balsm_api.dart';
import 'package:core/core.dart';
import 'package:disclosure/disclosure.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show ProviderListenable;
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';

class _Google extends Mock implements SocialCredentialsPort {}

class _GoOnline extends Mock implements GoOnlineController {}

class _SignIn extends Mock implements SignInUseCase {}

class _Offline extends Mock implements OfflineAccountService {}

class _Api extends Mock implements AccountApi {}

class _Disclosure extends Mock implements AcceptDisclosureUseCase {}

class _Profile extends Mock implements AccountProfileUseCase {}

class _Files extends Mock implements UserFileStore {}

class _Db extends Mock implements AppDatabase {}

class _Storage extends SecureStorageWrapper {
  final Map<String, String> data = {};
  @override
  Future<String?> readToken(String key) async => data[key];
  @override
  Future<void> writeToken(String key, String value) async => data[key] = value;
  @override
  Future<void> deleteToken(String key) async => data.remove(key);
}

class _Kv implements GlobalKVDataSource {
  @override
  Future<T?> get<T>(String key) async => null;
  @override
  Future<bool> exists(String key) async => true;
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

/// The corners of the auth-flow state classes and controllers the screens do
/// not reach. Every value is synthetic.
void main() {
  late _SignIn signIn;
  late _Offline offline;

  setUpAll(() => registerFallbackValue(_offer));

  setUp(() {
    signIn = _SignIn();
    offline = _Offline();
  });

  ProviderContainer container([List<Object?> keep = const []]) {
    final c = ProviderContainer(
      retry: noProviderRetry,
      overrides: [
        signInUseCaseProvider.overrideWithValue(signIn),
        offlineAccountServiceProvider.overrideWithValue(offline),
      ],
    );
    addTearDown(c.dispose);
    for (final p in keep) {
      c.listen(p! as ProviderListenable<Object?>, (_, __) {});
    }
    return c;
  }

  test('equal states hash alike, so Riverpod can drop a repeat', () {
    final pairs = <(Object, Object)>[
      (const AuthError.server('x'), const AuthError.server('x')),
      (const GoogleSignInState(busy: true), const GoogleSignInState(busy: true)),
      (const CredentialsState(submitting: true), const CredentialsState(submitting: true)),
      (const OtpState(secs: 3), const OtpState(secs: 3)),
      (const PasswordResetState(busy: true), const PasswordResetState(busy: true)),
      (const UnlockState(lockSecs: 2), const UnlockState(lockSecs: 2)),
      (const MergeChoiceState(busy: true), const MergeChoiceState(busy: true)),
      (const DisclosureAcceptState(submitting: true), const DisclosureAcceptState(submitting: true)),
      (const GoOnlineSheetState(secs: 4), const GoOnlineSheetState(secs: 4)),
      (
        const AccountLinkState(offer: _offer, step: LinkStep.found),
        const AccountLinkState(offer: _offer, step: LinkStep.found)
      ),
      (const HandleCheck(handle: 'ab'), const HandleCheck(handle: 'ab')),
      (const ProfileSetupDraft(), const ProfileSetupDraft()),
      (const ProfileEditDraft(origHandle: 'ab'), const ProfileEditDraft(origHandle: 'ab')),
      (const ServerProvidersKnown(apple: true, google: false), const ServerProvidersKnown(apple: true, google: false)),
      (GoOnlineLockedOut(DateTime(2025)), GoOnlineLockedOut(DateTime(2025))),
    ];
    for (final (a, b) in pairs) {
      expect(a, b);
      expect(a.hashCode, b.hashCode, reason: '${a.runtimeType}');
    }
    expect(
      const ServerProvidersKnown(apple: true, google: false).toString(),
      'ServerProvidersKnown(apple: true, google: false)',
    );
  });

  test('closed catalogs resolve their stored ids', () {
    expect(DataCategory.tryFromId('vitals'), DataCategory.vitals);
    expect(DataCategory.tryFromId('nope'), isNull);
    expect(StorageTarget.tryFromId('balsm-cloud'), StorageTarget.balsmCloud);
  });

  test('the set-password field toggles between hidden and shown', () {
    final c = container([setPasswordControllerProvider]);
    final before = c.read(setPasswordControllerProvider).obscured;
    c.read(setPasswordControllerProvider.notifier).toggleObscured();
    expect(c.read(setPasswordControllerProvider).obscured, !before);
  });

  test('password sign-in: success clears the form, a link offer is a failure here', () async {
    when(() => signIn.passwordSignIn(email: any(named: 'email'), password: any(named: 'password')))
        .thenAnswer((_) async => AppResult.success(const SignInSuccess()));
    final c = container([credentialsControllerProvider]);
    final ctrl = c.read(credentialsControllerProvider.notifier);
    expect(await ctrl.signIn(email: 'a@example.test', password: 'x'), isTrue);
    expect(c.read(credentialsControllerProvider), const CredentialsState());

    when(() => signIn.passwordSignIn(email: any(named: 'email'), password: any(named: 'password')))
        .thenAnswer((_) async => AppResult.success(const SignInLinkRequired(_offer)));
    expect(await ctrl.signIn(email: 'a@example.test', password: 'x'), isFalse);
    expect(c.read(credentialsControllerProvider).error, const AuthError.failed());
  });

  test('a continue code is requested, and a refusal carries the server text', () async {
    when(() => signIn.requestContinueOtp(any(), any())).thenAnswer((_) async => AppResult.success(null));
    final c = container([credentialsControllerProvider]);
    final ctrl = c.read(credentialsControllerProvider.notifier);
    expect(await ctrl.requestContinueOtp(email: 'a@example.test', countryCode: 'EG'), isTrue);
    when(() => signIn.requestContinueOtp(any(), any()))
        .thenAnswer((_) async => AppResult.failure(const NetworkFailure('Try later')));
    expect(await ctrl.requestContinueOtp(email: 'a@example.test', countryCode: 'EG'), isFalse);
    expect(c.read(credentialsControllerProvider).error, const AuthError.server('Try later'));
  });

  test('a code that finds an account to link is refused here', () async {
    when(() => signIn.verifyEmailOtp(email: any(named: 'email'), code: any(named: 'code')))
        .thenAnswer((_) async => AppResult.success(const SignInLinkRequired(_offer)));
    final c = container([otpControllerProvider]);
    expect(await c.read(otpControllerProvider.notifier).verify(email: 'a@example.test', code: '123456'), isNull);
    expect(c.read(otpControllerProvider).error, const AuthError.failed());
  });

  test('a refused new password stays on the code step', () async {
    when(
      () => signIn.resetPassword(
        email: any(named: 'email'),
        code: any(named: 'code'),
        newPassword: any(named: 'newPassword'),
      ),
    ).thenAnswer((_) async => AppResult.failure(const NetworkFailure('Bad code')));
    final c = container([passwordResetControllerProvider]);
    await c
        .read(passwordResetControllerProvider.notifier)
        .reset(email: 'a@example.test', code: '1', newPassword: 'long-enough');
    expect(c.read(passwordResetControllerProvider).step, ResetStep.code);
    expect(c.read(passwordResetControllerProvider).error, const AuthError.server('Bad code'));
  });

  test('a wrong password that locks the account starts the countdown', () async {
    when(() => offline.lockout()).thenAnswer((_) async => null);
    when(() => offline.unlock(any()))
        .thenAnswer((_) async => LockedUntil(DateTime.now().toUtc().add(const Duration(seconds: 30))));
    final c = container([unlockControllerProvider]);
    expect(await c.read(unlockControllerProvider.notifier).unlock('pw'), UnlockOutcome.refused);
    expect(c.read(unlockControllerProvider).lockSecs, inInclusiveRange(29, 30));
  });

  test('a handle that cannot be checked is left unmarked, never "available"', () async {
    final api = _Api();
    when(() => api.checkHandleAvailability(any())).thenThrow(StateError('offline'));
    final c = ProviderContainer(retry: noProviderRetry, overrides: [accountApiProvider.overrideWithValue(api)]);
    addTearDown(c.dispose);
    final key = (form: Object(), required: true);
    c.listen(handleCheckProvider(key), (_, __) {});
    c.read(handleCheckProvider(key).notifier).changed('jane_doe');
    await Future<void>.delayed(HandleCheckController.debounce * 2);
    expect(c.read(handleCheckProvider(key)).status, UsernameStatus.idle);
  });

  test('the go-online and remover providers wire their collaborators', () async {
    final db = _Db();
    final c = ProviderContainer(
      retry: noProviderRetry,
      overrides: [
        signInUseCaseProvider.overrideWithValue(signIn),
        offlineAccountServiceProvider.overrideWithValue(offline),
        acceptDisclosureUseCaseProvider.overrideWithValue(_Disclosure()),
        appDatabaseProvider.overrideWithValue(db),
        userFileStoreProvider.overrideWithValue(_Files()),
        secureStorageProvider.overrideWithValue(_Storage()),
        eventBusProvider.overrideWithValue(EventBus()),
        accountProfileUseCaseProvider.overrideWithValue(_Profile()),
      ],
    );
    addTearDown(c.dispose);
    when(() => offline.pendingCredentials()).thenAnswer((_) async => null);
    when(() => offline.mode()).thenAnswer((_) async => AccountMode.online);
    final goOnline = c.read(goOnlineControllerProvider);
    final refused = await goOnline.verify(email: 'a@example.test', code: '1');
    expect(refused.isFailure, isTrue);
    // An online account is never removed this way.
    await expectLater(c.read(deviceAccountRemoverProvider).remove(), throwsStateError);
  });

  testWidgets('every resend answer is shown on the code step, never silently dropped', (tester) async {
    Future<AccountLinkState> resendWith(AccountLinkOutcome outcome, String ticket) async {
      final offer = AccountLinkOffer(
        ticket: ticket,
        provider: LinkProvider.google,
        expiresIn: const Duration(minutes: 5),
        email: 'a@example.test',
      );
      final answers = <AccountLinkOutcome>[const LinkCodeSent(Duration(minutes: 5)), outcome].iterator;
      when(() => signIn.sendLinkCode(any(), email: any(named: 'email')))
          .thenAnswer((_) async => (answers..moveNext()).current);
      final c = container([accountLinkProvider(offer)]);
      final ctrl = c.read(accountLinkProvider(offer).notifier);
      await ctrl.continueFound();
      await tester.pump(const Duration(seconds: kLinkResendSecs));
      await ctrl.resend();
      final state = c.read(accountLinkProvider(offer));
      c.dispose();
      return state;
    }

    expect((await resendWith(const LinkRateLimited(Duration(seconds: 9)), 'a')).resendSecs, 9);
    expect((await resendWith(const LinkNetworkError(), 'b')).inlineError, LinkInlineError.network);
    expect((await resendWith(const LinkLocked(Duration(seconds: 9)), 'c')).problem, LinkProblem.locked);
  });

  test('a separate account that cannot be made says why, or ends the flow', () async {
    Future<AccountLinkState> createWith(AccountLinkOutcome outcome) async {
      when(() => signIn.createSeparateAccount(any())).thenAnswer((_) async => outcome);
      final c = container([accountLinkProvider(_offer)]);
      await c.read(accountLinkProvider(_offer).notifier).createSeparate();
      return c.read(accountLinkProvider(_offer));
    }

    expect((await createWith(const LinkNetworkError())).inlineError, LinkInlineError.network);
    expect((await createWith(const LinkExpired())).problem, LinkProblem.expired);
  });

  test('Google sign-in hands a link offer to the screen, and keeps a failure', () async {
    final google = _Google();
    when(google.obtain).thenAnswer((_) async => const SocialCredentials(idToken: 't', email: 'a@example.test'));
    final answers = [
      AppResult.success<SignInResult>(const SignInLinkRequired(_offer)),
      AppResult.failure<SignInResult>(const NetworkFailure('Try later')),
    ].iterator;
    when(
      () => signIn.signInWithGoogle(
        idToken: any(named: 'idToken'),
        email: any(named: 'email'),
        countryCode: any(named: 'countryCode'),
      ),
    ).thenAnswer((_) async => (answers..moveNext()).current);
    final c = ProviderContainer(
      retry: noProviderRetry,
      overrides: [
        signInUseCaseProvider.overrideWithValue(signIn),
        googleCredentialsPortProvider.overrideWithValue(google),
      ],
    );
    addTearDown(c.dispose);
    c.listen(googleSignInControllerProvider, (_, __) {});
    final ctrl = c.read(googleSignInControllerProvider.notifier);
    expect(await ctrl.signIn(countryCode: 'EG'), isNull);
    expect(c.read(googleSignInControllerProvider).linkOffer, _offer);
    expect(await ctrl.signIn(countryCode: 'EG'), isNull);
    expect(c.read(googleSignInControllerProvider).error, const AuthError.server('Try later'));
  });

  test('going online asks for the code with the country chosen in the app', () async {
    final c = ProviderContainer(
      retry: noProviderRetry,
      overrides: [
        signInUseCaseProvider.overrideWithValue(signIn),
        offlineAccountServiceProvider.overrideWithValue(offline),
        acceptDisclosureUseCaseProvider.overrideWithValue(_Disclosure()),
        appDatabaseProvider.overrideWithValue(_Db()),
        userFileStoreProvider.overrideWithValue(_Files()),
        secureStorageProvider.overrideWithValue(_Storage()),
        eventBusProvider.overrideWithValue(EventBus()),
        accountProfileUseCaseProvider.overrideWithValue(_Profile()),
        patientAppStateProvider.overrideWith((ref) => PatientAppState()),
      ],
    );
    addTearDown(c.dispose);
    when(() => signIn.requestContinueOtp(any(), any())).thenAnswer((_) async => AppResult.success(null));
    await c.read(goOnlineControllerProvider).sendCode('a@example.test');
    verify(() => signIn.requestContinueOtp('a@example.test', PatientAppState().country.value)).called(1);
  });

  test('a refused go-online code shows the server text, or a plain failure', () async {
    final goOnline = _GoOnline();
    final answers = <AppResult<GoOnlineOutcome>>[
      AppResult.failure(const NetworkFailure('Code expired')),
      AppResult.failure(const StorageFailure()),
    ].iterator;
    when(() => goOnline.verify(email: any(named: 'email'), code: any(named: 'code')))
        .thenAnswer((_) async => (answers..moveNext()).current);
    when(() => offline.pendingCredentials()).thenAnswer((_) async => null);
    final c = ProviderContainer(
      retry: noProviderRetry,
      overrides: [
        goOnlineControllerProvider.overrideWithValue(goOnline),
        offlineAccountServiceProvider.overrideWithValue(offline),
      ],
    );
    addTearDown(c.dispose);
    c.listen(goOnlineSheetControllerProvider, (_, __) {});
    final ctrl = c.read(goOnlineSheetControllerProvider.notifier);
    expect(await ctrl.verify(email: 'a@example.test', code: '1'), GoOnlineVerifyResult.refused);
    expect(c.read(goOnlineSheetControllerProvider).error, const AuthError.server('Code expired'));
    expect(await ctrl.verify(email: 'a@example.test', code: '2'), GoOnlineVerifyResult.refused);
    expect(c.read(goOnlineSheetControllerProvider).error, const AuthError.failed());
  });

  test('a profile draft opened after the profile loaded starts from it', () async {
    final c = ProviderContainer(
      retry: noProviderRetry,
      overrides: [profileDetailsProvider.overrideWith((ref) async => const ProfileDetails())],
    );
    addTearDown(c.dispose);
    c.listen(profileDetailsProvider, (_, __) {});
    await c.read(profileDetailsProvider.future);
    final form = Object();
    c.listen(profileEditDraftProvider(form), (_, __) {});
    expect(c.read(profileEditDraftProvider(form)).loaded, isTrue);
  });

  test('an online id with no refresh token is cleared at boot', () async {
    final storage = _Storage()..data[OfflineAccountService.kUserId] = 'u-1';
    when(() => offline.discardIncompleteCreate()).thenAnswer((_) async {});
    when(() => offline.pendingMerge()).thenAnswer((_) async => false);
    final boot = await resolveBootSession(storage: storage, prefs: PatientAppPrefs(_Kv()), offline: offline);
    expect(boot.sessionUserId, isNull);
    expect(storage.data, isEmpty);
  });
}

const _offer = AccountLinkOffer(ticket: 't', provider: LinkProvider.google, expiresIn: Duration(minutes: 5));
