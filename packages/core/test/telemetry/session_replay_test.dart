import 'dart:math';

import 'package:core/core.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _Recorder implements ReplayRecorder {
  int stops = 0;
  @override
  Future<void> stop() async => stops++;
}

/// "Share screen recordings" is a support-only consent: off by default, on
/// for 7 days at most, and withdrawing either consent stops a recording now.
void main() {
  var now = DateTime.utc(2026, 12, 1, 9);
  DateTime clock() => now;

  Future<GlobalKVDataSource> kv([Map<String, Object> seed = const {}]) async {
    SharedPreferences.setMockInitialValues(seed);
    return SharedPrefsKVDataSource(await SharedPreferences.getInstance());
  }

  setUp(() => now = DateTime.utc(2026, 12, 1, 9));

  group('ReplayConsent', () {
    test('defaults to off', () async {
      final consent = await ReplayConsent.load(await kv(), clock: clock);
      expect(kReplayConsentDefault, isFalse);
      expect(consent.enabled, isFalse);
      expect(consent.enabledAtLaunch, isFalse);
      expect(consent.until, isNull);
    });

    test('on lasts 7 days from when it was turned on, and persists', () async {
      final store = await kv();
      final consent = await ReplayConsent.load(store, clock: clock);
      await consent.set(true);
      expect(consent.enabled, isTrue);
      expect(consent.until, now.add(const Duration(days: 7)));
      // Turned on mid-launch: this launch's SDK was set up without it.
      expect(consent.enabledAtLaunch, isFalse);

      now = now.add(const Duration(days: 6, hours: 23));
      final next = await ReplayConsent.load(store, clock: clock);
      expect(next.enabled, isTrue);
      expect(next.enabledAtLaunch, isTrue);
    });

    test('a launch after the 7 days finds it off and clears it', () async {
      final store = await kv();
      await (await ReplayConsent.load(store, clock: clock)).set(true);

      now = now.add(const Duration(days: 7));
      final expired = await ReplayConsent.load(store, clock: clock);
      expect(expired.enabled, isFalse);
      expect(expired.enabledAtLaunch, isFalse);
      expect(await TelemetryPrefs(store).supportReplayUntil(), isNull);
    });

    test('it also reads as off once expired within a running launch', () async {
      final consent = await ReplayConsent.load(await kv(), clock: clock);
      await consent.set(true);
      now = now.add(const Duration(days: 8));
      expect(consent.enabled, isFalse);
    });

    test('off clears it', () async {
      final store = await kv();
      final consent = await ReplayConsent.load(store, clock: clock);
      await consent.set(true);
      await consent.set(false);
      expect(consent.enabled, isFalse);
      expect(await TelemetryPrefs(store).supportReplayUntil(), isNull);
    });

    test('the old sign-in-screens yes does not carry over', () async {
      final store = await kv({'telemetry.replayEnabled': true});
      final consent = await ReplayConsent.load(store, clock: clock);
      expect(consent.enabled, isFalse);
      expect(await store.exists('telemetry.replayEnabled'), isFalse);
    });
  });

  group('supportReplayActive', () {
    test('needs analytics consent and an unexpired yes held since launch', () async {
      final store = await kv();
      await (await ReplayConsent.load(store, clock: clock)).set(true);
      final consent = await ReplayConsent.load(store, clock: clock);

      expect(supportReplayActive(analyticsEnabled: true, replay: consent), isTrue);
      expect(supportReplayActive(analyticsEnabled: false, replay: consent), isFalse);

      final fresh = await ReplayConsent.load(await kv(), clock: clock);
      expect(supportReplayActive(analyticsEnabled: true, replay: fresh), isFalse);
    });
  });

  group('SupportReplayStopper', () {
    late ReplayConsent consent;
    late _Recorder rec;
    late SupportReplayStopper stopper;

    setUp(() async {
      final store = await kv();
      await (await ReplayConsent.load(store, clock: clock)).set(true);
      consent = await ReplayConsent.load(store, clock: clock)
        ..markRecording();
      rec = _Recorder();
      stopper = SupportReplayStopper(recorder: rec, replay: consent)..setAnalyticsEnabled(true);
    });

    test('does nothing while both consents hold', () {
      expect(rec.stops, 0);
      expect(consent.recording, isTrue);
    });

    test('switching recordings off stops it at once, and only once', () async {
      await consent.set(false);
      expect(rec.stops, 1);
      expect(stopper.stopped, isTrue);
      expect(consent.recording, isFalse);
      // Back on within the same launch does not restart it.
      await consent.set(true);
      stopper.setAnalyticsEnabled(false);
      expect(rec.stops, 1);
      expect(consent.recording, isFalse);
    });

    test('switching analytics off stops it', () {
      stopper.setAnalyticsEnabled(false);
      expect(rec.stops, 1);
      expect(consent.recording, isFalse);
    });
  });

  group('support metadata', () {
    test('the super properties carry only allowlisted, non-PHI keys', () {
      final props = supportRecordingSuperProperties(until: DateTime.utc(2026, 12, 8, 9), code: 'ABCD2345');
      expect(props.keys.toSet(), kSupportRecordingKeys.toSet());
      void isAllowlisted(String key) =>
          expect(kTelemetryAllowlist, contains(key), reason: '$key must be on kNonPhiAllowlist');
      props.keys.forEach(isAllowlisted);
      expect(props, {
        'support_recording': true,
        'support_recording_expires_at': '2026-12-08T09:00:00.000Z',
        'support_code': 'ABCD2345',
      });
    });

    test('the support code is 8 unambiguous characters, random each time', () {
      final code = newSupportCode(Random(1));
      expect(code, matches(RegExp(r'^[A-HJKMNP-Z2-9]{8}$')));
      expect(newSupportCode(Random(2)), isNot(code));
    });

    test('a code exists exactly while the consent is on, and outlives a restart', () async {
      final store = await kv();
      final consent = await ReplayConsent.load(store, clock: clock);
      expect(consent.supportCode, isNull);
      await consent.set(true);
      final code = consent.supportCode;
      expect(code, isNotNull);
      expect((await ReplayConsent.load(store, clock: clock)).supportCode, code);
      await consent.set(false);
      expect(consent.supportCode, isNull);
      expect(await TelemetryPrefs(store).supportCode(), isNull);
    });

    test('an expired consent drops its code', () async {
      final store = await kv();
      await (await ReplayConsent.load(store, clock: clock)).set(true);
      now = now.add(const Duration(days: 7, seconds: 1));
      expect((await ReplayConsent.load(store, clock: clock)).supportCode, isNull);
      expect(await TelemetryPrefs(store).supportCode(), isNull);
    });
  });
}
