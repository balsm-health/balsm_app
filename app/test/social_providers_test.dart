import 'package:app/balsm_app/auth/server_social_providers.dart';
import 'package:app/balsm_app/screens/social_providers.dart';
import 'package:core/core.dart';
import 'package:flutter/foundation.dart' show TargetPlatform;
import 'package:flutter_test/flutter_test.dart';

void main() {
  void init({String server = 'server-id', String ios = 'ios-id'}) {
    FlavorConfig.init(
      brand: AppBrand.balsm,
      flavor: Flavor.dev,
      servers: const [ServerPreset(label: 'Local', apiBaseUrl: 'http://localhost:5050')],
      googleServerClientId: server,
      googleIosClientId: ios,
    );
  }

  group('availableSocialProviders (platform rules)', () {
    List<SocialProvider> available(TargetPlatform platform, {bool isWeb = false}) =>
        availableSocialProviders(config: FlavorConfig.current, platform: platform, isWeb: isWeb);

    test('ios_withAllIds_returnsAppleThenGoogle', () {
      init();
      expect(available(TargetPlatform.iOS), [SocialProvider.apple, SocialProvider.google]);
    });

    test('ios_withoutIosClientId_returnsAppleOnly', () {
      init(ios: '');
      expect(available(TargetPlatform.iOS), [SocialProvider.apple]);
    });

    test('android_returnsGoogleOnly', () {
      init();
      expect(available(TargetPlatform.android), [SocialProvider.google]);
    });

    test('macos_returnsGoogleOnly', () {
      init();
      expect(available(TargetPlatform.macOS), [SocialProvider.google]);
    });

    test('web_returnsEmpty', () {
      init();
      expect(available(TargetPlatform.iOS, isWeb: true), isEmpty);
    });

    test('android_withoutServerClientId_returnsEmpty', () {
      init(server: '');
      expect(available(TargetPlatform.android), isEmpty);
    });

    test('windows_returnsEmpty', () {
      init();
      expect(available(TargetPlatform.windows), isEmpty);
    });
  });

  group('offeredSocialProviders (platform + server switch + flag brake)', () {
    const both = ServerProvidersKnown(apple: true, google: true);

    List<SocialProvider> offered(
      TargetPlatform platform, {
      ServerSocialProviders server = both,
      bool? apple = true,
      bool? google = true,
    }) =>
        offeredSocialProviders(
          config: FlavorConfig.current,
          platform: platform,
          isWeb: false,
          server: server,
          appleFlag: apple,
          googleFlag: google,
        );

    test('server on, flags on: both on iOS', () {
      init();
      expect(offered(TargetPlatform.iOS), [SocialProvider.apple, SocialProvider.google]);
    });

    test('never answered by the server: nothing', () {
      init();
      expect(offered(TargetPlatform.iOS, server: const ServerProvidersUnknown()), isEmpty);
      expect(offered(TargetPlatform.android, server: const ServerProvidersUnknown()), isEmpty);
    });

    test('server switch off hides the provider whatever its flag says', () {
      init();
      expect(
        offered(TargetPlatform.android, server: const ServerProvidersKnown(apple: true, google: false)),
        isEmpty,
      );
    });

    test('an unreadable flag (opted out, not loaded) follows the server switch', () {
      init();
      expect(offered(TargetPlatform.iOS, apple: null, google: null), [SocialProvider.apple, SocialProvider.google]);
    });

    test('a flag explicitly off is a brake', () {
      init();
      expect(offered(TargetPlatform.android, google: false), isEmpty);
    });

    test('an older server (404) falls back to the flag alone', () {
      init();
      const legacy = ServerProvidersUnsupported();
      expect(offered(TargetPlatform.android, server: legacy), [SocialProvider.google]);
      expect(offered(TargetPlatform.android, server: legacy, google: null), isEmpty);
      expect(offered(TargetPlatform.android, server: legacy, google: false), isEmpty);
    });

    // App Review 4.8: an app offering a third-party login on iOS must offer
    // Sign in with Apple too.
    test('iOS offers Google only alongside Apple', () {
      init();
      expect(offered(TargetPlatform.iOS, server: const ServerProvidersKnown(apple: false, google: true)), isEmpty);
      expect(offered(TargetPlatform.iOS, apple: false), isEmpty);
      expect(
        offered(TargetPlatform.android, server: const ServerProvidersKnown(apple: false, google: true)),
        [SocialProvider.google],
      );
    });

    test('platform rules still apply first', () {
      init(ios: '');
      expect(offered(TargetPlatform.iOS), [SocialProvider.apple]);
      expect(offered(TargetPlatform.android), [SocialProvider.google]);
    });
  });

  group('flagAnswer', () {
    const flag = FeatureFlag('sign_in_test', fallback: false, label: 'test');

    test('null when no source or override has answered', () {
      expect(flagAnswer(FeatureFlags(flags: const [flag]), flag), isNull);
    });

    test('the value when one has', () async {
      final flags = FeatureFlags(flags: const [flag], allowOverrides: true);
      await flags.setOverride(flag, false);
      expect(flagAnswer(flags, flag), isFalse);
      await flags.setOverride(flag, true);
      expect(flagAnswer(flags, flag), isTrue);
    });
  });
}
