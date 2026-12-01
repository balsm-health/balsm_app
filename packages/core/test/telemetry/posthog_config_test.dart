import 'package:core/core.dart';
import 'package:flutter_test/flutter_test.dart';

/// Session replay must stay OFF: Balsm is a health app and a recording of a
/// screen is not safe to keep, masked or not. A native recorder started by
/// `sessionReplay = true` emits `$snapshot` events before any Dart gate runs.
void main() {
  test('the master switch is off', () {
    expect(kSessionReplayEnabled, isFalse);
  });

  test('the SDK is configured with session replay off', () {
    final c = buildPostHogConfig(token: 'phc_test', host: 'https://eu.i.posthog.com', analyticsEnabled: true);
    expect(c.sessionReplay, isFalse);
    expect(c.toMap()['sessionReplay'], isFalse);
  });

  test('replay stays off when analytics consent is off too', () {
    final c = buildPostHogConfig(token: 't', host: 'h', analyticsEnabled: false);
    expect(c.sessionReplay, isFalse);
    expect(c.optOut, isTrue);
  });
}
