import 'package:account/account.dart';
import 'package:app/balsm_app/app_state.dart';
import 'package:app/balsm_app/routes.dart';
import 'package:app/balsm_app/shell.dart';
import 'package:auth/auth.dart';
import 'package:core/core.dart';
import 'package:deletion/deletion.dart';
import 'package:emergency_card/emergency_card.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mocktail/mocktail.dart';
import 'package:profile/profile.dart';

import 'support/cov_shell_boot.dart';
import 'support/cov_shell_harness.dart';

void main() {
  testWidgets('signed out on a phone: the app starts and binds its ports', (tester) async {
    bootDevice(tester);
    final print = debugPrint;
    final details = BootDetails();
    final signIn = BootSignIn();
    final profiles = BootProfiles();
    final container = await boot(
      tester,
      overrides: [
        accountProfileUseCaseProvider.overrideWithValue(details),
        signInUseCaseProvider.overrideWithValue(signIn),
        profileDataSourceProvider.overrideWithValue(profiles),
      ],
    );
    expect(find.byType(PatientApp), findsOneWidget);
    expect(container.read(currentUserIdProvider), isNull);
    expect(container.read(apiLanguageProvider)(), 'en');

    // The QR identity comes from the account, and is empty when it can't load.
    final identity = container.read(profileIdentityReaderProvider);
    final answers = <Future<ProfileDetails?> Function()>[
      () async => const ProfileDetails(firstName: 'Test', lastName: 'Person'),
      () async => const ProfileDetails(),
      () async => null,
      () async => throw StateError('offline'),
    ];
    when(details.load).thenAnswer((_) => answers.removeAt(0)());
    final names = <String?>[];
    await tester.runAsync(() async {
      for (var i = 0; i < 4; i++) {
        names.add((await identity.readIdentity()).name);
      }
    });
    expect(names, ['Test Person', null, null, null]);

    // No session, no emergency snapshot.
    final snapshot = container.read(emergencySnapshotReaderProvider);
    expect(await snapshot.readSnapshot(), isNull);

    // Deletion re-auth is by account email only.
    final reauth = container.read(reauthPortProvider);
    expect((await reauth.requestChallenge(ReauthChannel.phone, 'x')).isFailure, isTrue);
    expect(
      (await reauth.verify(const ReauthCredentials(channel: ReauthChannel.phone, identifier: 'x', secret: 'y')))
          .isFailure,
      isTrue,
    );
    when(() => signIn.requestDeletionOtp(any(), any())).thenAnswer((_) async => AppResult.success(null));
    expect((await reauth.requestChallenge(ReauthChannel.email, 'a@example.test')).isSuccess, isTrue);
    const email = ReauthCredentials(channel: ReauthChannel.email, identifier: 'a@example.test', secret: '1');
    final verdicts = <AppResult<SignInResult>>[
      AppResult.failure(const ValidationFailure('wrong code')),
    ];
    when(() => signIn.verifyEmailOtp(email: any(named: 'email'), code: any(named: 'code')))
        .thenAnswer((_) async => verdicts.removeAt(0));
    expect((await reauth.verify(email)).isFailure, isTrue);
    expect(container.read(deletionReauthPortProvider), isNotNull);

    await tester.runAsync(() async {
      // No network in tests: the port passes the failure on.
      await expectLater(container.read(deniedCountriesPortProvider).isDenied('EG'), throwsA(anything));
    });
    expect(container.read(backupServiceProvider), isNotNull);
    expect(container.read(restoreServiceProvider), isNotNull);

    // A framework error reaches telemetry without throwing. The platform
    // handler can't be called here: the test dispatcher drops the setter.
    bootOnError(FlutterErrorDetails(exception: StateError('framework'), context: ErrorDescription('here')));

    // Screen changes inside the shell are logged once each.
    final state = container.read(patientAppStateProvider);
    // Separate steps of the scenario.
    // ignore: cascade_invocations
    state.go(AppRoutes.welcome);
    state.setLang(LanguageCode.ar);
    await frames(tester);

    // Sign-in and sign-out move the session without a restart.
    final bus = container.read(eventBusProvider);
    // Separate steps of the scenario.
    // ignore: cascade_invocations
    bus.publish(const UserSignedIn(userId: bootUser, email: 'a@example.test', provider: 'email'));
    await bootIo(tester);
    expect(container.read(currentUserIdProvider), bootUser);
    bus.publish(const UserSignedIn(userId: bootOther, email: 'b@example.test', provider: 'email'));
    await bootIo(tester);
    expect(container.read(currentUserIdProvider), bootOther);
    bus.publish(const CountryChanged(userId: bootOther, oldCountry: 'EG', newCountry: 'SA'));
    await bootIo(tester);
    when(() => profiles.getProfile(bootOther)).thenAnswer((_) async => null);
    expect(await snapshot.readSnapshot(), isNull);
    state.go(AppRoutes.app);
    bus.publish(const SessionExpired());
    await bootIo(tester);
    expect(state.route, AppRoutes.welcome);
    expect(container.read(currentUserIdProvider), isNull);
    bus.publish(const UserSignedIn(userId: bootUser, email: 'a@example.test', provider: 'device'));
    await bootIo(tester);
    bus.publish(const UserSignedOut(userId: bootUser));
    await bootIo(tester);
    expect(container.read(currentUserIdProvider), isNull);

    await bootDown(tester, container);
    debugPrint = print;
  });
}
