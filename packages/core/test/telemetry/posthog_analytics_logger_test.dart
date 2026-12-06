import 'package:core/core.dart';
import 'package:flutter_test/flutter_test.dart';

/// Records every call instead of reaching the platform channel.
class _FakePostHogClient implements PostHogClient {
  final captures = <({String event, Map<String, Object>? props})>[];
  final identified = <String>[];
  int resets = 0;
  int enables = 0;
  int disables = 0;
  int flushes = 0;
  int flagTargetings = 0;
  final screens = <String>[];

  /// Identity calls in order: `identify:<id>` or `reset`.
  final identity = <String>[];

  @override
  Future<void> applyFlagTargeting() async => flagTargetings++;

  @override
  Future<void> setScreen(String screen) async => screens.add(screen);

  @override
  Future<void> capture(String eventName, Map<String, Object>? properties) async {
    captures.add((event: eventName, props: properties));
  }

  @override
  Future<void> identify(String userId) async {
    identified.add(userId);
    identity.add('identify:$userId');
  }

  @override
  Future<void> reset() async {
    resets++;
    identity.add('reset');
  }

  @override
  Future<void> enable() async => enables++;

  @override
  Future<void> disable() async => disables++;

  @override
  Future<void> flush() async => flushes++;
}

/// A client whose every call fails — telemetry must never surface an error to
/// the app (an unawaited failure would otherwise reach
/// `platformDispatcher.onError`, which reports through this same logger).
class _ThrowingPostHogClient implements PostHogClient {
  @override
  Future<void> capture(String eventName, Map<String, Object>? properties) async => throw StateError('boom');

  @override
  Future<void> identify(String userId) async => throw StateError('boom');

  @override
  Future<void> reset() async => throw StateError('boom');

  @override
  Future<void> enable() async => throw StateError('boom');

  @override
  Future<void> disable() async => throw StateError('boom');

  @override
  Future<void> flush() async => throw StateError('boom');

  @override
  Future<void> applyFlagTargeting() async => throw StateError('boom');

  @override
  Future<void> setScreen(String screen) async => throw StateError('boom');
}

/// What the app passes as the identity store: survives across loggers, as it
/// does across launches.
class _Store implements KeyValueDataSource {
  final map = <String, Object?>{};

  @override
  Future<T?> get<T>(String key) async => map[key] as T?;
  @override
  Future<bool> exists(String key) async => map.containsKey(key);
  @override
  Future<void> put<T>(String key, T value) async => map[key] = value;
  @override
  Future<void> delete(String key) async => map.remove(key);
  @override
  Future<void> clear() async => map.clear();
}

void main() {
  group('scrubPostHogProperties', () {
    test('allowlisted keys survive, unknown keys are redacted', () {
      final out = scrubPostHogProperties({
        'route': '/meds',
        'utm_campaign': 'ramadan-2026',
        'email': 'a@b.c',
        'medication': 'metformin',
      });
      expect(out['route'], '/meds');
      expect(out['utm_campaign'], 'ramadan-2026');
      expect(out['email'], '[redacted]');
      expect(out['medication'], '[redacted]');
    });

    test(r'$screen_name passes through as a route; an id in it is masked', () {
      expect(scrubPostHogProperties({r'$screen_name': '/medications'})[r'$screen_name'], '/medications');
      final masked = scrubPostHogProperties({r'$screen_name': '/medications/3f2a9c1e-77b0-4d2b-9e0a-5c1d2e3f4a5b'});
      expect(masked[r'$screen_name'], isNot(contains('3f2a9c1e')));
    });

    test(r'every other $ key is dropped — $set would write onto the person', () {
      final out = scrubPostHogProperties({
        r'$set': {'email': 'patient@example.com', 'dob': '1990-01-01'},
        r'$set_once': {'condition': 'diabetes'},
        r'$app_version': '1.2.0',
        'count': 1,
      });
      expect(out, {'count': 1});
    });

    test('null values are dropped, not redacted to null', () {
      final out = scrubPostHogProperties({'count': null, r'$screen_name': null, 'route': '/home'});
      expect(out.containsKey('count'), isFalse);
      expect(out.containsKey(r'$screen_name'), isFalse);
      expect(out['route'], '/home');
    });

    test('a non-allowlisted key redacts its whole nested value', () {
      final out = scrubPostHogProperties({
        'profile': {'email': 'a@b.c', 'dob': '1990-01-01'},
      });
      expect(out['profile'], '[redacted]');
    });

    test('null / empty tolerated', () {
      expect(scrubPostHogProperties(null), isEmpty);
      expect(scrubPostHogProperties(const {}), isEmpty);
    });
  });

  group('PostHogAnalyticsLogger', () {
    test('logEvent captures with scrubbed props, ignoring the key flag', () async {
      final client = _FakePostHogClient();
      PostHogAnalyticsLogger(client: client)
        ..logEvent('dose_taken', props: {'count': 2, 'medication': 'metformin'})
        ..logEvent('emergency_qr_token_minted', key: true);
      await pumpEventQueue();

      expect(client.captures.map((c) => c.event), ['dose_taken', 'emergency_qr_token_minted']);
      expect(client.captures.first.props, {'count': 2, 'medication': '[redacted]'});
    });

    test('debug/info logs are dropped; warning/error become one app_log event', () async {
      final client = _FakePostHogClient();
      PostHogAnalyticsLogger(client: client)
        ..log('cache miss', level: LogLevel.debug)
        ..log('cache miss')
        ..log('retry exhausted', level: LogLevel.warning);
      await pumpEventQueue();

      expect(client.captures, hasLength(1));
      expect(client.captures.single.event, kPostHogLogEvent);
      expect(client.captures.single.props, {'log_message': 'retry exhausted', 'level': 'warning'});
    });

    test('logError carries the exception TYPE, never its text or the caller message', () async {
      final client = _FakePostHogClient();
      PostHogAnalyticsLogger(client: client).logError(
        const FormatException('patient dob 1990-01-01 is invalid'),
        // What FlutterError.onError passes: the failing widget, key included.
        message: "building QuickLogRow-[<'pain_migraine_true'>]",
        fatal: true,
      );
      await pumpEventQueue();

      final props = client.captures.single.props!;
      expect(client.captures.single.event, kPostHogErrorEvent);
      expect(props, {'type': 'FormatException', 'level': 'fatal'});
    });

    test('setUser identifies with the opaque id; null (sign-out) resets', () async {
      final client = _FakePostHogClient();
      PostHogAnalyticsLogger(client: client)
        ..setUser('usr_123')
        ..setUser(null);
      await pumpEventQueue();

      expect(client.identity, ['identify:usr_123', 'reset']);
    });

    group('identity', () {
      test('an anonymous device is identified without a reset, keeping its sign-up journey', () async {
        final client = _FakePostHogClient();
        PostHogAnalyticsLogger(client: client, identityStore: _Store()).setUser('usr_a');
        await pumpEventQueue();

        expect(client.identity, ['identify:usr_a']);
      });

      test('the same account signing in again is not reset', () async {
        final client = _FakePostHogClient();
        PostHogAnalyticsLogger(client: client, identityStore: _Store())
          ..setUser('usr_a')
          ..setUser('usr_a');
        await pumpEventQueue();

        expect(client.identity, ['identify:usr_a']);
      });

      // The native SDK ignores identify() while another id is identified.
      test('a different account resets first, then identifies', () async {
        final client = _FakePostHogClient();
        PostHogAnalyticsLogger(client: client, identityStore: _Store())
          ..setUser('usr_a')
          ..setUser('usr_b');
        await pumpEventQueue();

        expect(client.identity, ['identify:usr_a', 'reset', 'identify:usr_b']);
      });

      test('a later launch remembers who was identified (session expired, no sign-out)', () async {
        final store = _Store();
        PostHogAnalyticsLogger(client: _FakePostHogClient(), identityStore: store).setUser('usr_a');
        await pumpEventQueue();

        final sameAccount = _FakePostHogClient();
        PostHogAnalyticsLogger(client: sameAccount, identityStore: store).setUser('usr_a');
        await pumpEventQueue();
        expect(sameAccount.identity, isEmpty);

        final otherAccount = _FakePostHogClient();
        PostHogAnalyticsLogger(client: otherAccount, identityStore: store).setUser('usr_b');
        await pumpEventQueue();
        expect(otherAccount.identity, ['reset', 'identify:usr_b']);
      });

      test('signing out of an anonymous device does not reset it', () async {
        final client = _FakePostHogClient();
        PostHogAnalyticsLogger(client: client, identityStore: _Store()).setUser(null);
        await pumpEventQueue();

        expect(client.identity, isEmpty);
      });

      test('after a sign-out the next account is identified without another reset', () async {
        final client = _FakePostHogClient();
        PostHogAnalyticsLogger(client: client, identityStore: _Store())
          ..setUser('usr_a')
          ..setUser(null)
          ..setUser('usr_b');
        await pumpEventQueue();

        expect(client.identity, ['identify:usr_a', 'reset', 'identify:usr_b']);
      });

      test('a sign-in while consent is off is identified when consent comes back', () async {
        final client = _FakePostHogClient();
        PostHogAnalyticsLogger(client: client, enabled: false, identityStore: _Store())
          ..setUser('usr_a')
          ..setAnalyticsEnabled(true);
        await pumpEventQueue();

        expect(client.identity, ['identify:usr_a']);
      });
    });

    test('a screen_view names the screen on show for later events', () async {
      final client = _FakePostHogClient();
      final logger = PostHogAnalyticsLogger(client: client);
      logScreenView(logger, 'app/meds', action: 'switch');
      logger.logEvent('dose_taken', props: {'route': 'app/meds'});
      await pumpEventQueue();

      expect(client.screens, ['app/meds']);
      expect(client.captures.map((c) => c.event), [kScreenViewEvent, 'dose_taken']);
    });

    test('captureEvents false: nothing is captured, identified or reset; consent still reaches the SDK', () async {
      final client = _FakePostHogClient();
      final logger = PostHogAnalyticsLogger(client: client, captureEvents: false)
        ..logEvent('dose_taken')
        ..log('retry exhausted', level: LogLevel.error)
        ..logError(StateError('x'))
        ..setUser('usr_123')
        ..setUser(null);
      logScreenView(logger, 'app/home', action: 'switch');
      logger
        ..setAnalyticsEnabled(false)
        ..setAnalyticsEnabled(true);
      await logger.flush();
      await pumpEventQueue();

      expect(logger.enabled, isFalse);
      expect(client.captures, isEmpty);
      expect(client.identity, isEmpty);
      expect(client.screens, isEmpty);
      expect(client.flushes, 0);
      // Flags need the SDK's consent state, so it is still kept in step.
      expect(client.disables, 1);
      expect(client.enables, 1);
    });

    test('disabled: every call is a no-op AND the SDK is opted out', () async {
      final client = _FakePostHogClient();
      final logger = PostHogAnalyticsLogger(client: client)
        ..setAnalyticsEnabled(false)
        ..logEvent('dose_taken')
        ..log('retry exhausted', level: LogLevel.error)
        ..logError(StateError('x'))
        ..setUser('usr_123');
      await logger.flush();
      await pumpEventQueue();

      expect(client.disables, 1);
      expect(client.captures, isEmpty);
      expect(client.identified, isEmpty);
      expect(client.resets, 0);
      expect(client.flushes, 0);
    });

    test('re-enabling opts the SDK back in and resumes capture', () async {
      final client = _FakePostHogClient();
      final logger = PostHogAnalyticsLogger(client: client, enabled: false)
        ..setAnalyticsEnabled(true)
        ..logEvent('dose_taken');
      await pumpEventQueue();

      expect(client.enables, 1);
      expect(logger.enabled, isTrue);
      expect(client.captures, hasLength(1));
    });

    // An opted-out launch skipped them in initPostHog; flags are then fetched
    // once, by the app's flag refresh that follows the consent change.
    test('opting back in sets the flag targeting properties', () async {
      final client = _FakePostHogClient();
      PostHogAnalyticsLogger(client: client, enabled: false).setAnalyticsEnabled(true);
      await pumpEventQueue();

      expect(client.flagTargetings, 1);
    });

    test('opting out does not touch the flag targeting properties', () async {
      final client = _FakePostHogClient();
      PostHogAnalyticsLogger(client: client).setAnalyticsEnabled(false);
      await pumpEventQueue();

      expect(client.flagTargetings, 0);
    });

    test('an unchanged consent value does not re-toggle the SDK', () async {
      final client = _FakePostHogClient();
      PostHogAnalyticsLogger(client: client).setAnalyticsEnabled(true);
      await pumpEventQueue();

      expect(client.enables, 0);
      expect(client.disables, 0);
    });

    test('a failing backend never surfaces an error to the caller', () async {
      final logger = PostHogAnalyticsLogger(client: _ThrowingPostHogClient())
        ..logEvent('dose_taken')
        ..log('boom', level: LogLevel.error)
        ..logError(StateError('x'))
        ..setUser('usr_123')
        ..setAnalyticsEnabled(false);
      await expectLater(logger.flush(), completes);
      await pumpEventQueue();
    });
  });
}
