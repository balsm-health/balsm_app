import 'package:core/core.dart';
import 'package:flutter/foundation.dart' show TargetPlatform;

enum SocialProvider { apple, google }

/// The social sign-in providers this build offers on [platform], ordered as
/// drawn: Apple first, then Google.
///
/// [appleEnabled] and [googleEnabled] are the PostHog flags `sign_in_apple`
/// and `sign_in_google` (`AppFlags`). Apple is iOS only. Google runs on iOS,
/// Android and macOS and needs [FlavorConfig.googleServerClientId]; on iOS it
/// also needs [FlavorConfig.googleIosClientId], whose reversed id must be a
/// real URL scheme. Nothing is offered on web.
List<SocialProvider> availableSocialProviders({
  required FlavorConfig config,
  required TargetPlatform platform,
  required bool isWeb,
  required bool appleEnabled,
  required bool googleEnabled,
}) {
  if (isWeb) return const [];
  final googleOnPlatform = switch (platform) {
    TargetPlatform.android || TargetPlatform.macOS => true,
    TargetPlatform.iOS => config.googleIosClientId.isNotEmpty,
    _ => false,
  };
  return [
    if (appleEnabled && platform == TargetPlatform.iOS) SocialProvider.apple,
    if (googleEnabled && config.googleServerClientId.isNotEmpty && googleOnPlatform) SocialProvider.google,
  ];
}
