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

  @override
  Future<void> stopSessionRecording() async => calls.add('stopSessionRecording');

  @override
  Future<void> unregister(String key) async => calls.add('unregister:$key');
}

/// Flags (including the session-replay linked flag) are evaluated on brand,
/// flavor and `replay_support_consent` — build metadata and the switch only.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late _FakePlatform platform;

  setUp(() {
    platform = _FakePlatform();
    PosthogFlutterPlatformInterface.instance = platform;
    FlavorConfig.init(brand: AppBrand.balsm_pro, flavor: Flavor.staging);
  });

  test('sends brand, flavor and the support-recording switch, then reloads flags', () async {
    await applyFlagTargetingProperties(replaySupportConsent: true);
    expect(platform.flagProps, [
      {'brand': 'balsm_pro', 'flavor': 'staging', 'replay_support_consent': true},
    ]);
    expect(platform.calls, ['setPersonPropertiesForFlags', 'reloadFeatureFlags']);
  });

  test('re-applies the last values after a reset', () async {
    await applyFlagTargetingProperties(replaySupportConsent: false);
    platform.calls.clear();
    platform.flagProps.clear();
    await const LivePostHogClient().reset();
    expect(platform.calls, ['reset', 'setPersonPropertiesForFlags', 'reloadFeatureFlags']);
    expect(platform.flagProps.single, {'brand': 'balsm_pro', 'flavor': 'staging', 'replay_support_consent': false});
  });

  test('stopping a support recording also drops its super properties', () async {
    await const PostHogReplayRecorder().stop();
    expect(platform.calls, [
      'stopSessionRecording',
      'unregister:support_recording',
      'unregister:support_recording_expires_at',
      'unregister:support_code',
    ]);
  });
}
