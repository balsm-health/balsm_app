import 'dart:io';

import 'package:account/account.dart';
import 'package:app/balsm_app/app_state.dart';
import 'package:app/balsm_app/auth/go_online_controller.dart';
import 'package:app/balsm_app/prefs.dart';
import 'package:app/balsm_app/routes.dart';
import 'package:app/balsm_app/shell.dart';
import 'package:app/balsm_app/strings.dart';
import 'package:app/brands/balsm/main_balsm.dart' as balsm;
import 'package:auth/auth.dart';
import 'package:core/core.dart';
import 'package:deletion/deletion.dart';
import 'package:emergency_card/emergency_card.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mocktail/mocktail.dart';
import 'package:profile/profile.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'support/cov_shell_harness.dart';

class _Details extends Mock implements AccountProfileUseCase {}

class _SignIn extends Mock implements SignInUseCase {}

class _Profiles extends Mock implements HealthProfilesDataSource {}

const _user = UserId.value('u-boot');
const _other = UserId.value('u-other');

/// The plugins `bootstrap` needs, over a temp directory and an in-memory
/// keychain. Returns both.
(Directory, Map<String, String>) _device(WidgetTester tester) {
  final dir = Directory.systemTemp.createTempSync('cov_shell_boot');
  addTearDown(() => dir.deleteSync(recursive: true));
  final keys = <String, String>{};
  void mock(String name, Object? Function(MethodCall) answer) {
    final channel = MethodChannel(name);
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(channel, (c) async => answer(c));
    addTearDown(() => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(channel, null));
  }

  mock('plugins.flutter.io/path_provider', (_) => dir.path);
  mock('plugins.it_nomads.com/flutter_secure_storage', (call) {
    final args = (call.arguments as Map?) ?? const {};
    return switch (call.method) {
      'write' => keys[args['key'] as String] = args['value'] as String,
      'delete' => keys.remove(args['key']),
      'readAll' => keys,
      'containsKey' => keys.containsKey(args['key']),
      _ => keys[args['key']],
    };
  });
  mock('dev.fluttercommunity.plus/connectivity', (_) => ['wifi']);
  mock('dev.fluttercommunity.plus/connectivity_status', (_) => null);
  mockShellPlugins(tester);
  SharedPreferences.setMockInitialValues(const {});
  return (dir, keys);
}

/// The framework error handler `bootstrap` installed. The binding's own goes
/// straight back, or a failing expect could not be reported.
late FlutterExceptionHandler _appOnError;

Future<ProviderContainer> _boot(WidgetTester tester, {List<Override> overrides = const []}) async {
  late ProviderContainer container;
  final onError = FlutterError.onError;
  await tester.runAsync(
    () => balsm.bootstrap(
      extraOverrides: overrides,
      onContainerReady: (c) async {
        container = c;
        _appOnError = FlutterError.onError!;
      },
    ),
  );
  FlutterError.onError = onError;
  await tester.pump(const Duration(seconds: 3));
  // `runApp` under `runAsync` starts tickers on the real clock; after an
  // earlier test the fake frame clock is behind it and the ticker asserts.
  expect(tester.takeException(), anyOf(isNull, isAssertionError));
  await frames(tester);
  return container;
}

Future<void> _down(WidgetTester tester, ProviderContainer container) async {
  await tester.pumpWidget(const SizedBox.shrink());
  await tester.pump(const Duration(seconds: 30));
  container.dispose();
  await tester.pump(const Duration(seconds: 30));
}

/// Lets real I/O started by a bus listener finish.
Future<void> _io(WidgetTester tester) async {
  await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 200)));
  await tester.pump();
}

void main() {
  testWidgets('signed out on a phone: the app starts and binds its ports', (tester) async {
    _device(tester);
    final print = debugPrint;
    final details = _Details();
    final signIn = _SignIn();
    final profiles = _Profiles();
    final container = await _boot(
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
    _appOnError(FlutterErrorDetails(exception: StateError('framework'), context: ErrorDescription('here')));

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
    bus.publish(const UserSignedIn(userId: _user, email: 'a@example.test', provider: 'email'));
    await _io(tester);
    expect(container.read(currentUserIdProvider), _user);
    bus.publish(const UserSignedIn(userId: _other, email: 'b@example.test', provider: 'email'));
    await _io(tester);
    expect(container.read(currentUserIdProvider), _other);
    bus.publish(const CountryChanged(userId: _other, oldCountry: 'EG', newCountry: 'SA'));
    await _io(tester);
    when(() => profiles.getProfile(_other)).thenAnswer((_) async => null);
    expect(await snapshot.readSnapshot(), isNull);
    state.go(AppRoutes.app);
    bus.publish(const SessionExpired());
    await _io(tester);
    expect(state.route, AppRoutes.welcome);
    expect(container.read(currentUserIdProvider), isNull);
    bus.publish(const UserSignedIn(userId: _user, email: 'a@example.test', provider: 'device'));
    await _io(tester);
    bus.publish(const UserSignedOut(userId: _user));
    await _io(tester);
    expect(container.read(currentUserIdProvider), isNull);

    await _down(tester, container);
    debugPrint = print;
  });

  testWidgets(
    'a restored online session is picked up, with the edge-to-edge bar on Android',
    (tester) async {
      final (_, keys) = _device(tester);
      final print = debugPrint;
      keys[OfflineAccountService.kUserId] = _user.value;
      keys[kAccountModeKey] = AccountMode.online.wire;
      keys[OfflineAccountService.kRefreshToken] = 'refresh';
      keys[GoOnlineController.kLocalId] = _user.value;
      await tester.runAsync(() async {
        await PatientAppPrefs(await SharedPrefsKVDataSource.create()).setSignedIn(true);
      });
      final profiles = _Profiles();
      when(() => profiles.getProfile(_user)).thenAnswer(
        (_) async => HealthProfile.createMember(
          id: const HealthProfileId.value('hp-boot'),
          userId: _user,
          kind: ProfileKind.dependent,
          displayName: 'x',
          now: DateTime(2026),
          relationship: Relationship.child,
          dateOfBirth: DateTime(2020),
          sex: Sex.female,
        ).value,
      );
      final container = await _boot(tester, overrides: [profileDataSourceProvider.overrideWithValue(profiles)]);
      expect(container.read(currentUserIdProvider), _user);
      await tester.runAsync(() async {
        final card = await container.read(emergencySnapshotReaderProvider).readSnapshot();
        expect(card?.allergyNames, isEmpty);
        await container.read(careTeamSyncServiceProvider).sync(covSelf);
      });
      await _io(tester);
      await _down(tester, container);
      debugPrint = print;
    },
    variant: const TargetPlatformVariant({TargetPlatform.android}),
  );

  testWidgets('a database whose key is gone is set aside before the app starts', (tester) async {
    final (dir, _) = _device(tester);
    final print = debugPrint;
    final file = File('${dir.path}/balsm.db')..writeAsBytesSync(List.generate(4096, (i) => (i * 37) % 256));
    late Future<void> booting;
    late ProviderContainer container;
    final onError = FlutterError.onError;
    await tester.runAsync(() async {
      booting = balsm.bootstrap(onContainerReady: (c) async => container = c);
      await Future<void>.delayed(const Duration(seconds: 1));
    });
    await tester.pumpAndSettle();
    final strings = stringsFor('en').boot;
    await tester.tap(find.text(strings.lost_start));
    await tester.pumpAndSettle();
    await tester.tap(find.text(strings.lost_confirm_yes));
    await tester.runAsync(() => booting);
    FlutterError.onError = onError;
    await tester.pump(const Duration(seconds: 3));
    await frames(tester);
    expect(find.byType(PatientApp), findsOneWidget);
    expect(dir.listSync().where((f) => f.path.startsWith('${file.path}.lost-')), hasLength(1));
    await _down(tester, container);
    debugPrint = print;
  });
}
