import 'package:core/core.dart';
import 'package:flutter_test/flutter_test.dart';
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
}
