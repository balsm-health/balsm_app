import 'package:auth/auth.dart';
import 'package:auth/src/i18n/strings.dart';
import 'package:auth/src/infrastructure/api/balsm_auth_adapter.dart';
import 'package:core/core.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/recording_auth_api.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  ProviderContainer container(FakeSecureStorage storage) {
    final c = ProviderContainer(
      overrides: [
        secureStorageProvider.overrideWithValue(storage),
        authApiProvider.overrideWithValue(RecordingAuthApi()),
      ],
    );
    addTearDown(c.dispose);
    return c;
  }

  Future<void> flush() => Future<void>.delayed(const Duration(milliseconds: 10));

  test('every use case is wired from the app providers', () {
    FlavorConfig.init(brand: AppBrand.balsm, flavor: Flavor.dev, googleServerClientId: 'server');
    final c = container(FakeSecureStorage());

    expect(c.read(balsmAuthAdapterProvider), isA<BalsmAuthAdapter>());
    expect(c.read(offlineAccountServiceProvider), isA<OfflineAccountService>());
    expect(c.read(ageGateUseCaseProvider), isA<AgeGateUseCase>());
    expect(c.read(signUpUseCaseProvider), isA<SignUpUseCase>());
    expect(c.read(signInUseCaseProvider), isA<SignInUseCase>());
    expect(c.read(signInMethodsUseCaseProvider), isA<SignInMethodsUseCase>());
    expect(c.read(signOutUseCaseProvider), isA<SignOutUseCase>());
    expect(c.read(recoveryClaimUseCaseProvider), isA<RecoveryClaimUseCase>());
    expect(c.read(googleCredentialsPortProvider), isA<SocialCredentialsPort>());
    expect(c.read(appleCredentialsPortProvider), isA<SocialCredentialsPort>());
  });

  test('the session follows storage: signed out until all three tokens exist', () async {
    final storage = FakeSecureStorage();
    final c = container(storage)..listen(authSessionProvider, (_, __) {});
    expect(await c.read(authSessionProvider.future), isA<Unauthenticated>());

    await storage.writeToken('balsm.access_token', 'at');
    await storage.writeToken('balsm.user_id', 'u1');
    c.read(eventBusProvider).publish(const UserSignedOut(userId: UserId.value('u1')));
    await flush();
    expect(c.read(authSessionProvider).value, isA<Unauthenticated>());

    await storage.writeToken('balsm.refresh_token', 'rt');
    c.read(eventBusProvider).publish(const UserSignedOut(userId: UserId.value('u1')));
    await flush();
    final session = c.read(authSessionProvider).value! as Authenticated;
    expect((session.userId.value, session.accessToken, session.refreshToken), ('u1', 'at', 'rt'));
  });

  test('copyWith changes only what it is given', () {
    const session = Authenticated(
      userId: UserId.value('u1'),
      email: 'e',
      provider: 'email',
      accessToken: 'at',
      refreshToken: 'rt',
    );

    final same = session.copyWith();
    final other = session.copyWith(
      userId: const UserId.value('u2'),
      email: 'e2',
      provider: 'google',
      accessToken: 'at2',
      refreshToken: 'rt2',
    );

    expect((same.userId.value, same.accessToken, same.provider), ('u1', 'at', 'email'));
    expect(
      (other.userId.value, other.email, other.provider, other.accessToken, other.refreshToken),
      ('u2', 'e2', 'google', 'at2', 'rt2'),
    );
  });

  test('events log no user id, email or lockout identifier', () {
    const id = UserId.value('secret-id');
    final until = DateTime.utc(2030);
    final events = <AppEvent>[
      const UserSignedIn(userId: id, email: 'secret', provider: 'email', linkOutcome: SignInLinkOutcome.separate),
      const UserSignedUp(userId: id, email: 'secret', provider: 'google', countryCode: 'EG'),
      const UserSignedOut(userId: id),
      LockoutTriggered(identifier: 'secret', lockedUntil: until),
    ];

    expect(events.map((e) => (e.eventName, e.toJson().toString())), [
      ('user_signed_in', '{provider: email, link_outcome: separate}'),
      ('user_signed_up', '{provider: google, country_code: EG}'),
      ('user_signed_out', '{}'),
      ('lockout_triggered', '{locked_until: ${until.toIso8601String()}}'),
    ]);
  });

  test('a provider name from the wire reads as Google unless it is Apple', () {
    expect(['apple', 'google', 'other'].map(LinkProvider.fromWire).map((p) => p.displayName), [
      'Apple',
      'Google',
      'Google',
    ]);
  });

  test('messages resolve by locale', () async {
    await authStrings.load();

    expect(authMessagesOf('en-US').errorServer, authStrings.current.errorServer);
  });
}
