import 'dart:convert';

import 'package:core/core.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sentry_flutter/sentry_flutter.dart';

class _Transport implements Transport {
  final envelopes = <String>[];

  @override
  Future<SentryId?> send(SentryEnvelope envelope) async {
    final bytes = <int>[];
    // The only way to serialise an envelope outside the SDK.
    // ignore: invalid_use_of_internal_member
    await envelope.envelopeStream(SentryOptions.empty()).forEach(bytes.addAll);
    envelopes.add(utf8.decode(bytes, allowMalformed: true));
    return envelope.header.eventId;
  }
}

// Constructed without const, so that the constructors run.
// ignore_for_file: prefer_const_constructors
void main() {
  final transport = _Transport();
  late Scope lastScope;

  setUpAll(() async {
    await Sentry.init((options) {
      options
        ..dsn = 'https://key@example.invalid/1'
        // Stops the SDK refusing a fake DSN and transport under test.
        // ignore: invalid_use_of_internal_member
        ..automatedTestMode = true
        ..transport = transport;
    });
  });
  setUp(() async {
    await pumpEventQueue();
    transport.envelopes.clear();
  });
  tearDownAll(Sentry.close);

  Future<String> sent() async {
    await pumpEventQueue();
    // A copy, so later calls do not change what was read.
    // ignore: invalid_use_of_internal_member
    await Sentry.configureScope((scope) => lastScope = scope.clone());
    return transport.envelopes.join('\n');
  }

  test('actions become breadcrumbs, key ones and warnings become events, all scrubbed', () async {
    final logger = SentryAnalyticsLogger();
    const props = {'secretField': 'SENSITIVE', 'count': 2};

    logger
      ..setUser('opaque-id')
      ..logEvent('plain_event', props: props)
      ..log('debug_line', level: LogLevel.debug, props: props)
      ..log('info_line');
    await sent();
    expect(transport.envelopes, isEmpty);
    expect(lastScope.user?.id, 'opaque-id');
    expect(lastScope.breadcrumbs.map((b) => b.message), ['plain_event', 'debug_line', 'info_line']);
    expect(lastScope.breadcrumbs.first.data, {'secretField': kTelemetryRedacted, 'count': 2});

    logger
      ..logEvent('key_event', props: props, key: true)
      ..log('warn_line', level: LogLevel.warning, props: props)
      ..log('error_line', level: LogLevel.error)
      ..logError(StateError('boom_one'), stackTrace: StackTrace.current, message: 'context_message', context: props)
      ..logError(StateError('boom_fatal'), fatal: true);
    await logger.flush();

    final out = await sent();
    for (final marker in ['key_event', 'warn_line', 'error_line', 'boom_one', 'context_message', 'boom_fatal']) {
      expect(out, contains(marker));
    }
    expect(out, contains('"level":"fatal"'));
    expect(out, contains(kTelemetryRedacted));
    expect(out, isNot(contains('SENSITIVE')));

    logger.setUser(null);
    await sent();
    expect(lastScope.user, isNull);
  });

  test('a rating reaches Sentry as feedback with its topics', () async {
    final ok =
        await SentryFeedbackReporter().send(const UserFeedback(rating: 4, topics: ['ui', 'speed'], note: ' ok '));
    expect(ok, isTrue);
    final out = await sent();
    expect(out, contains('"feedback.rating":"4"'));
    expect(out, contains('"feedback.topics":"ui,speed"'));
  });

  test('a rating with no note is sent as a dash, and names the given user', () {
    final built = SentryFeedbackReporter.build(const UserFeedback(rating: 1, note: '  '), userId: 'u');
    expect(built.message, SentryFeedbackReporter.ratingOnly);
    expect(built.name, 'u');
  });
}
