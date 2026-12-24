import 'package:core/core.dart';
import 'package:flutter/foundation.dart' show TargetPlatform;

import '../auth/server_social_providers.dart';

enum SocialProvider { apple, google }

/// The social sign-in providers this build can run on [platform], ordered as
/// drawn: Apple first, then Google.
///
/// Apple is iOS only. Google runs on iOS and Android and needs
/// [FlavorConfig.googleServerClientId]; on iOS it also needs
/// [FlavorConfig.googleIosClientId], whose reversed id must be a real URL
/// scheme. Nothing is offered on macOS, web, Windows or Linux.
List<SocialProvider> availableSocialProviders({
  required FlavorConfig config,
  required TargetPlatform platform,
  required bool isWeb,
}) {
  if (isWeb) return const [];
  final googleOnPlatform = switch (platform) {
    TargetPlatform.android => true,
    // shortcut: off on macOS, which lacks the Keychain Sharing entitlement Google
    // sign-in needs and has no Apple button beside it (App Review 4.8); add
    // macOS back with both. See docs/social-sign-in-setup.md.
    TargetPlatform.iOS => config.googleIosClientId.isNotEmpty,
    _ => false,
  };
  return [
    if (platform == TargetPlatform.iOS) SocialProvider.apple,
    if (config.googleServerClientId.isNotEmpty && googleOnPlatform) SocialProvider.google,
  ];
}

/// The providers to offer — on Welcome, the email screen and Account details
/// alike. A provider shows when all of these hold:
///
/// 1. this build can run it here ([availableSocialProviders]);
/// 2. the server accepts it ([server], `GET /auth/providers`). Never answered
///    on this device: hidden. A server older than the route (404): the flag
///    alone decides, and must be on;
/// 3. its PostHog flag ([appleFlag] / [googleFlag], `sign_in_apple` /
///    `sign_in_google`) is not explicitly off. The flag is a rollout brake
///    only: null — unreadable because analytics is opted out or flags have
///    not loaded — does not hide it;
/// 4. on iOS, Google only alongside Apple (App Review guideline 4.8).
List<SocialProvider> offeredSocialProviders({
  required FlavorConfig config,
  required TargetPlatform platform,
  required bool isWeb,
  required ServerSocialProviders server,
  required bool? appleFlag,
  required bool? googleFlag,
}) {
  bool allowed(bool? flag, bool Function(ServerProvidersKnown) onServer) => switch (server) {
        ServerProvidersUnknown() => false,
        ServerProvidersUnsupported() => flag ?? false,
        final ServerProvidersKnown known => onServer(known) && flag != false,
      };

  final offered = availableSocialProviders(config: config, platform: platform, isWeb: isWeb)
      .where(
        (p) => switch (p) {
          SocialProvider.apple => allowed(appleFlag, (k) => k.apple),
          SocialProvider.google => allowed(googleFlag, (k) => k.google),
        },
      )
      .toList();
  if (platform == TargetPlatform.iOS && !offered.contains(SocialProvider.apple)) return const [];
  return offered;
}

/// [flag]'s value when a source or an override has answered for it, or null
/// when it sits at its fallback (no answer yet, or analytics opted out).
bool? flagAnswer(FeatureFlags flags, FeatureFlag flag) =>
    flags.originOf(flag) == FlagOrigin.fallback ? null : flags.isOn(flag);
