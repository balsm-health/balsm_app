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
  Future<void> stopSessionRecording() async => calls.add('stopSessionRecording');

  @override
  Future<void> unregister(String key) async => calls.add('unregister:$key');

  @override
  Future<void> setup(PostHogConfig config) async => calls.add('setup');

  @override
  Future<void> register(String key, Object value) async {}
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

  test('without a reload, only sets the properties', () async {
    await applyFlagTargetingProperties(reloadFeatureFlags: false);
    expect(platform.calls, ['setPersonPropertiesForFlags']);
  });

  // The app's flag sync (PostHogFlagSource.refresh) is the one fetch at start;
  // without support recording, init sets the properties and does not fetch.
  test('initPostHog without support recording sets the properties without fetching flags', () async {
    FlavorConfig.init(brand: AppBrand.balsm_pro, flavor: Flavor.staging, posthogApiKey: 'phc_test');
    await initPostHog(analyticsEnabled: true);
    expect(platform.calls.where((c) => !c.startsWith('unregister:')), ['setup', 'setPersonPropertiesForFlags']);
    expect(platform.flagProps.single, {'brand': 'balsm_pro', 'flavor': 'staging', 'replay_support_consent': false});
  });

  // With support recording on, flags are fetched with the consent property at
  // once so the session-replay linked flag can answer before the recorder decides.
  test('initPostHog with support recording fetches flags with the consent property', () async {
    FlavorConfig.init(brand: AppBrand.balsm_pro, flavor: Flavor.staging, posthogApiKey: 'phc_test');
    await initPostHog(analyticsEnabled: true, supportReplay: true);
    expect(platform.calls, containsAllInOrder(['setup', 'setPersonPropertiesForFlags', 'reloadFeatureFlags']));
    expect(platform.flagProps.single['replay_support_consent'], true);
  });
}
