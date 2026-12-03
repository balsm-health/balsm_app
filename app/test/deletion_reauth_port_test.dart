import 'package:app/balsm_app/app_state.dart';
import 'package:app/balsm_app/deletion_reauth.dart';
import 'package:app/balsm_app/flags.dart';
import 'package:auth/auth.dart';
import 'package:core/core.dart';
import 'package:deletion/deletion.dart';
import 'package:flutter/foundation.dart' show TargetPlatform;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

class _Port implements SocialCredentialsPort {
  _Port(this.result);
  final SocialCredentialsResult result;
  int calls = 0;

  @override
  Future<SocialCredentialsResult> obtain() async {
    calls++;
    return result;
  }
}

/// Re-auth before deletion offers what the sign-in screen offers, and turns a
/// provider's answer into the proof the deletion request carries.
void main() {
  setUp(
    () => FlavorConfig.init(
      brand: AppBrand.balsm,
      flavor: Flavor.dev,
      servers: const [ServerPreset(label: 'Local', apiBaseUrl: 'http://localhost:5050')],
      googleServerClientId: 'server-id',
      googleIosClientId: 'ios-id',
    ),
  );

  Future<(DeletionReauthPort, PatientAppState)> make({
    bool apple = true,
    bool google = true,
    TargetPlatform platform = TargetPlatform.iOS,
    SocialCredentialsResult appleAnswer = const SocialCredentialsCancelled(),
    SocialCredentialsResult googleAnswer = const SocialCredentialsCancelled(),
  }) async {
    final flags = FeatureFlags(flags: AppFlags.all, allowOverrides: true);
    await flags.setOverride(AppFlags.signInApple, apple);
    await flags.setOverride(AppFlags.signInGoogle, google);
    final state = PatientAppState()..attachFlags(flags);
    final container = ProviderContainer(
      overrides: [
        patientAppStateProvider.overrideWith((ref) => state),
        appleCredentialsPortProvider.overrideWithValue(_Port(appleAnswer)),
        googleCredentialsPortProvider.overrideWithValue(_Port(googleAnswer)),
        deletionReauthPortProvider.overrideWith((ref) => AppDeletionReauthPort(ref, platform: platform, isWeb: false)),
      ],
    );
    addTearDown(container.dispose);
    return (container.read(deletionReauthPortProvider), state);
  }

  test('offers the providers sign-in offers, Apple first', () async {
    final (port, _) = await make();
    expect(port.providers, [DeletionReauthProvider.apple, DeletionReauthProvider.google]);
  });

  test('follows the platform rules, not the sign-in flags', () async {
    // An account with an Apple or Google identity must be able to prove it,
    // even where new sign-ins with that provider are switched off.
    expect(
      (await make(apple: false, google: false)).$1.providers,
      [DeletionReauthProvider.apple, DeletionReauthProvider.google],
    );
    expect((await make(platform: TargetPlatform.android)).$1.providers, [DeletionReauthProvider.google]);
    expect((await make(platform: TargetPlatform.windows)).$1.providers, isEmpty);
  });

  test('required for online accounts, skipped for device-only ones', () async {
    final (port, state) = await make();
    expect(port.isRequired, isTrue);
    state.accountMode = AccountMode.deviceOnly;
    expect(port.isRequired, isFalse);
  });

  test('Apple credentials become an Apple proof with the raw nonce', () async {
    final (port, _) = await make(
      appleAnswer: const SocialCredentials(idToken: 'apple.jwt', authorizationCode: 'code', nonce: 'raw'),
    );
    final result = await port.obtain(DeletionReauthProvider.apple);
    expect(
      (result as SocialReauthProof).proof.toJson(),
      {'method': 'apple', 'id_token': 'apple.jwt', 'nonce': 'raw'},
    );
  });

  test('Google credentials become a Google proof', () async {
    final (port, _) = await make(googleAnswer: const SocialCredentials(idToken: 'google.jwt'));
    final result = await port.obtain(DeletionReauthProvider.google);
    expect((result as SocialReauthProof).proof.toJson(), {'method': 'google', 'id_token': 'google.jwt'});
  });

  test('cancel stays a cancel; a failure stays a failure', () async {
    final (port, _) = await make(googleAnswer: const SocialCredentialsFailure());
    expect(await port.obtain(DeletionReauthProvider.apple), isA<SocialReauthCancelled>());
    expect(await port.obtain(DeletionReauthProvider.google), isA<SocialReauthFailed>());
  });
}
