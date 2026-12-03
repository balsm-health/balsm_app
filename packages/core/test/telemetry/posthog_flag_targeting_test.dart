import 'package:core/core.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:posthog_flutter/posthog_flutter.dart' show PostHogConfig;
import 'package:posthog_flutter/src/posthog_flutter_platform_interface.dart';

/// Records the platform calls instead of reaching a native channel.
class _FakePlatform extends PosthogFlutterPlatformInterface {
  final calls = <String>[];
  final flagProps = <Map<String, Object>>[];

  @override
  Future<void> reset() async => calls.add('reset');

  @override
  Future<void> setPersonPropertiesForFlags(Map<String, Object> userProperties) async {
    calls.add('setPersonPropertiesForFlags');
    flagProps.add(userProperties);
  }

  @override
  Future<void> reloadFeatureFlags() async => calls.add('reloadFeatureFlags');

  @override
  Future<void> setup(PostHogConfig config) async => calls.add('setup');

  @override
  Future<void> stopSessionRecording() async {}

  @override
  Future<void> register(String key, Object value) async {}
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late _FakePlatform platform;

  setUp(() {
    platform = _FakePlatform();
    PosthogFlutterPlatformInterface.instance = platform;
    FlavorConfig.init(brand: AppBrand.balsm_pro, flavor: Flavor.staging);
  });

  test('sends brand + flavor only, then reloads flags', () async {
    await applyFlagTargetingProperties();
    expect(platform.flagProps, [
      {'brand': 'balsm_pro', 'flavor': 'staging'},
    ]);
    expect(platform.calls, ['setPersonPropertiesForFlags', 'reloadFeatureFlags']);
  });

  test('re-applies the properties after a reset', () async {
    await const LivePostHogClient().reset();
    expect(platform.calls, ['reset', 'setPersonPropertiesForFlags', 'reloadFeatureFlags']);
    expect(platform.flagProps.single, {'brand': 'balsm_pro', 'flavor': 'staging'});
  });

  test('without a reload, only sets the properties', () async {
    await applyFlagTargetingProperties(reloadFeatureFlags: false);
    expect(platform.calls, ['setPersonPropertiesForFlags']);
  });

  // The app's flag sync (PostHogFlagSource.refresh) is the one fetch at start;
  // init must set the properties before it without fetching itself.
  test('initPostHog sets the targeting properties without fetching flags', () async {
    FlavorConfig.init(brand: AppBrand.balsm_pro, flavor: Flavor.staging, posthogApiKey: 'phc_test');
    await initPostHog(analyticsEnabled: true);
    expect(platform.calls, ['setup', 'setPersonPropertiesForFlags']);
    expect(platform.flagProps.single, {'brand': 'balsm_pro', 'flavor': 'staging'});
  });
}
