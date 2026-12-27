import 'package:balsm_api/balsm_api.dart';
import 'package:core/core.dart';
import 'package:flutter/widgets.dart' show Locale;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sessions/sessions.dart';
import 'package:sessions/src/i18n/strings.dart';

import 'support/fakes.dart';

const _envelope = ApiException(code: 'bad', fromEnvelope: true, serverMessage: 'Server says no');
const _bareEnvelope = ApiException(code: 'bad', fromEnvelope: true);
const _unauthorized = ApiException(code: 'unauthorized', statusCode: 401);
const _missing = ApiException(code: 'missing', statusCode: 404);
const _server = ApiException(code: 'server_error', statusCode: 500);
const _offline = ApiException(code: 'network_error', isOffline: true);

void main() {
  late ScriptedSessionsApi api;
  late ProviderContainer container;
  late List<AppEvent> events;

  setUp(() {
    api = ScriptedSessionsApi();
    final bus = EventBus();
    events = [];
    bus.on<SessionRevoked>().listen(events.add);
    container = ProviderContainer(
      retry: noProviderRetry,
      overrides: [sessionsApiProvider.overrideWithValue(api), eventBusProvider.overrideWithValue(bus)],
    );
    addTearDown(container.dispose);
  });

  group('list', () {
    Future<AppResult<List<ActiveSession>>> run() => container.read(listActiveSessionsUseCaseProvider).call();

    test('maps every field', () async {
      api.sessions = [session('s-1', current: true, location: 'Test City')];
      final got = (await run()).value.single;
      expect(got.id, const SessionId.value('s-1'));
      expect(got.deviceId, const DeviceId.value('dev-s-1'));
      expect(got.deviceLabel, 'Device s-1');
      expect(got.deviceType, 'ios');
      expect(got.firstSeenAt, DateTime.utc(2026));
      expect(got.lastActivityAt, DateTime.utc(2026, 2));
      expect(got.isCurrent, isTrue);
      expect(got.isRevoked, isFalse);
      expect(got.approxLocation, 'Test City');
    });

    for (final (name, error, matcher, message) in [
      ('envelope', _envelope, isA<ValidationFailure>(), 'Server says no'),
      ('envelope without message', _bareEnvelope, isA<ValidationFailure>(), 'Unable to load sessions.'),
      ('401', _unauthorized, isA<UnauthorizedFailure>(), 'Unauthorized'),
      ('500', _server, isA<NetworkFailure>(), 'Network error'),
      ('offline', _offline, isA<OfflineFailure>(), 'No connection'),
    ]) {
      test('$name failure', () async {
        api.error = error;
        final failure = (await run()).error;
        expect(failure, matcher);
        expect(failure.message, message);
      });
    }
  });

  group('revoke', () {
    Future<AppResult<void>> run() => container.read(revokeSessionUseCaseProvider).call(
          sessionId: const SessionId.value('s-1'),
          deviceLabel: 'Device A',
        );

    test('revokes and publishes the event', () async {
      expect((await run()).isSuccess, isTrue);
      await pumpEventQueue();
      expect(api.revoked, ['s-1']);
      expect(events.single.eventName, 'session_revoked');
      expect(events.single.toJson(), {'sessionId': 's-1', 'deviceLabel': 'Device A'});
    });

    for (final (name, error, matcher, message) in [
      ('envelope', _envelope, isA<ValidationFailure>(), 'Server says no'),
      ('envelope without message', _bareEnvelope, isA<ValidationFailure>(), 'Unable to revoke session.'),
      ('401', _unauthorized, isA<UnauthorizedFailure>(), 'Unauthorized'),
      ('404', _missing, isA<NotFoundFailure>(), 'Session not found.'),
      ('500', _server, isA<NetworkFailure>(), 'Network error'),
    ]) {
      test('$name failure publishes nothing', () async {
        api.error = error;
        final failure = (await run()).error;
        await pumpEventQueue();
        expect(failure, matcher);
        expect(failure.message, message);
        expect(events, isEmpty);
      });
    }
  });

  group('sign out everywhere', () {
    Future<AppResult<int>> run() => container.read(signOutEverywhereUseCaseProvider).call();

    test('returns the count and publishes the sentinel event', () async {
      api.revokedCount = 3;
      expect((await run()).value, 3);
      await pumpEventQueue();
      expect(events.single.toJson(), {'sessionId': '*', 'deviceLabel': 'All devices'});
    });

    for (final (name, error, matcher, message) in [
      ('envelope', _envelope, isA<ValidationFailure>(), 'Server says no'),
      ('envelope without message', _bareEnvelope, isA<ValidationFailure>(), 'Unable to sign out everywhere.'),
      ('401', _unauthorized, isA<UnauthorizedFailure>(), 'Unauthorized'),
      ('500', _server, isA<NetworkFailure>(), 'Network error'),
    ]) {
      test('$name failure publishes nothing', () async {
        api.error = error;
        final failure = (await run()).error;
        await pumpEventQueue();
        expect(failure, matcher);
        expect(failure.message, message);
        expect(events, isEmpty);
      });
    }
  });

  group('domain', () {
    test('a session reads from json, revoked and current', () {
      final got = ActiveSession.fromJson(const {
        'id': 's-1',
        'device_id': 'd-1',
        'device_label': 'Device A',
        'device_type': 'web',
        'first_seen_at': '2026-01-01T00:00:00Z',
        'last_activity_at': '2026-01-02T00:00:00Z',
        'revoked_at': '2026-01-03T00:00:00Z',
        'is_current': true,
        'approx_location': 'Test City',
      });
      expect(got.revokedAt, DateTime.utc(2026, 1, 3));
      expect(got.isRevoked, isTrue);
      expect(got.isCurrent, isTrue);
      expect(got.approxLocation, 'Test City');
    });

    test('optional json fields default', () {
      final got = ActiveSession.fromJson(const {
        'id': 's-1',
        'device_id': 'd-1',
        'device_label': 'Device A',
        'device_type': 'web',
        'first_seen_at': '2026-01-01T00:00:00Z',
        'last_activity_at': '2026-01-02T00:00:00Z',
      });
      expect(got.revokedAt, isNull);
      expect(got.isCurrent, isFalse);
      expect(got.approxLocation, isNull);
    });

    test('ids parse or stay null', () {
      expect(SessionId.fromString('a'), const SessionId.value('a'));
      expect(SessionId.fromString(null), isNull);
      expect(const SessionId.empty().value, isEmpty);
      expect(DeviceId.fromString('b'), const DeviceId.value('b'));
      expect(DeviceId.fromString(null), isNull);
      expect(const DeviceId.empty().value, isEmpty);
    });

    test('Arabic strings resolve from a full locale tag', () async {
      await sessionsStrings.loadFor(const Locale('ar'));
      expect(sessionsMessagesOf('ar-EG').title, isNot(sessionsMessagesOf('en').title));
    });
  });
}
