import 'package:auth/auth.dart';
import 'package:balsm_api/balsm_api.dart' show AppleReauth, GoogleReauth;
import 'package:core/core.dart';
import 'package:deletion/deletion.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'app_state.dart';
import 'screens/social_providers.dart';

/// Binds `deletion`'s [DeletionReauthPort] to the sign-in credential ports.
/// It reports the providers this device can run (the sign-in platform and
/// config rules); the sheet offers one only when the server's 403 `methods`
/// also lists it for this account. The sign-in flags do not apply: they gate
/// new sign-ins, and an account that already has an Apple or Google identity
/// must be able to prove it. Apple gets a fresh raw nonce per attempt.
///
/// Tokens pass straight through to the request: nothing here logs them.
class AppDeletionReauthPort implements DeletionReauthPort {
  AppDeletionReauthPort(this._ref, {TargetPlatform? platform, bool? isWeb})
      : _platform = platform,
        _isWeb = isWeb;

  final Ref _ref;
  final TargetPlatform? _platform;
  final bool? _isWeb;

  PatientAppState get _state => _ref.read(patientAppStateProvider);

  /// Device-only accounts have no identity on the server to prove.
  @override
  bool get isRequired => _state.accountMode != AccountMode.deviceOnly;

  @override
  List<DeletionReauthProvider> get providers => [
        for (final p in availableSocialProviders(
          config: FlavorConfig.current,
          platform: _platform ?? defaultTargetPlatform,
          isWeb: _isWeb ?? kIsWeb,
          appleEnabled: true,
          googleEnabled: true,
        ))
          switch (p) {
            SocialProvider.apple => DeletionReauthProvider.apple,
            SocialProvider.google => DeletionReauthProvider.google,
          },
      ];

  @override
  Future<SocialReauthResult> obtain(DeletionReauthProvider provider) async {
    final port = switch (provider) {
      DeletionReauthProvider.apple => _ref.read(appleCredentialsPortProvider),
      DeletionReauthProvider.google => _ref.read(googleCredentialsPortProvider),
    };
    return switch (await port.obtain()) {
      SocialCredentialsCancelled() => const SocialReauthCancelled(),
      SocialCredentialsFailure() => const SocialReauthFailed(),
      SocialCredentials(:final idToken, :final nonce) => SocialReauthProof(
          switch (provider) {
            DeletionReauthProvider.apple => AppleReauth(idToken: idToken, nonce: nonce),
            DeletionReauthProvider.google => GoogleReauth(idToken: idToken),
          },
        ),
    };
  }
}
