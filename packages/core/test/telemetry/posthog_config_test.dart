import 'package:core/core.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:posthog_flutter/posthog_flutter.dart';

/// Session replay is for support only. The native recorder starts AT setup
/// when `sessionReplay` is true, before any Dart code can stop it, so the SDK
/// config is the gate and these tests pin it.
void main() {
  PostHogConfig build({required bool analytics, bool supportReplay = false}) => buildPostHogConfig(
        token: 'phc_test',
        host: 'https://eu.i.posthog.com',
        analyticsEnabled: analytics,
        supportReplay: supportReplay,
      );

  test('replay is off by default', () {
    final c = buildPostHogConfig(token: 'phc_test', host: 'https://eu.i.posthog.com', analyticsEnabled: true);
    expect(c.sessionReplay, isFalse);
    expect(c.toMap()['sessionReplay'], isFalse);
    expect(c.preloadFeatureFlags, isFalse);
  });

  test('replay is on only with the support consent and analytics consent', () {
    final c = build(analytics: true, supportReplay: true);
    expect(c.sessionReplay, isTrue);
    expect(c.toMap()['sessionReplay'], isTrue);
    // Preloaded so the native SDK waits for the linked flag on launch.
    expect(c.preloadFeatureFlags, isTrue);
  });

  test('replay stays off when analytics consent is off, whatever the support consent', () {
    final c = build(analytics: false, supportReplay: true);
    expect(c.sessionReplay, isFalse);
    expect(c.optOut, isTrue);
    expect(c.preloadFeatureFlags, isFalse);
  });

  test('when on, everything is masked and touches are not captured', () {
    final r = build(analytics: true, supportReplay: true).sessionReplayConfig;
    expect(r.maskAllTexts, isTrue);
    expect(r.maskAllImages, isTrue);
    expect(r.maskCustomPaint, isTrue);
    expect(r.maskAllPlatformViews, isTrue);
    expect(r.captureNativeScreens, isFalse);
    expect(r.captureTouches, isFalse);
  });

  test('the recording lasts at most 7 days', () {
    expect(kSupportReplayDuration, const Duration(days: 7));
  });
}
