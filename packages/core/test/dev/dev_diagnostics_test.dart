// Sentry's test mode (no native SDK, errors rethrown) has no public switch.
// ignore_for_file: invalid_use_of_internal_member

import 'dart:convert';
import 'dart:typed_data';

import 'package:core/src/dev/dev_diagnostics.dart';
import 'package:core/src/dev/dev_log_buffer.dart';
import 'package:cryptography/cryptography.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sentry_flutter/sentry_flutter.dart';

// Shapes only, no real person: an address, a number, a date and two token forms.
const _secret = 'to a.b@example.com tel +00 0000 0000 on 2000-01-31 Bearer abc.def 0123456789abcdef01234567';
const _redacted = 'to [email] tel [phone] on [date] [token] [token]';

List<DevLogEntry> _entries(int n) => [
      for (var i = 0; i < n; i++) DevLogEntry(i.isEven ? 'error' : 'log', 'n$i $_secret', DateTime.utc(2026)),
    ];

class _Transport implements Transport {
  final items = <SentryEnvelopeItem>[];
  Iterable<String> get attachments => items.map((i) => i.header.fileName).nonNulls;

  @override
  Future<SentryId?> send(SentryEnvelope envelope) async {
    items.addAll(envelope.items);
    return envelope.header.eventId;
  }
}

void main() {
  test('every secret shape is replaced, each with its own placeholder', () {
    expect(DevDiagnostics.redactLine(_secret), _redacted);
  });

  test('the encrypted bundle opens with the key and holds only redacted lines', () async {
    for (final key in ['abc', 'f' * 40]) {
      final bundle = jsonDecode(
        await DevDiagnostics.buildEncryptedBundle(
          entries: _entries(1),
          envLabel: 'Local',
          envUrl: 'http://x',
          keyHex: key,
        ),
      ) as Map<String, dynamic>;
      final data = base64.decode(bundle['data'] as String);
      final clear = await AesGcm.with256bits().decrypt(
        SecretBox(
          data.sublist(0, data.length - 16),
          nonce: base64.decode(bundle['iv'] as String),
          mac: Mac(data.sublist(data.length - 16)),
        ),
        secretKey: SecretKey(utf8.encode(key.padRight(32, '0').substring(0, 32))),
      );
      final payload = jsonDecode(utf8.decode(clear)) as Map<String, dynamic>;
      expect((payload['logs'] as List).single, {
        'level': 'error',
        'msg': 'n0 $_redacted',
        'ts': '2026-01-01T00:00:00.000Z',
      });
      expect((payload['meta'] as Map)['env'], 'Local');
      expect((bundle['key_hint'] as String).length, lessThanOrEqualTo(9));
    }
  });

  test('severity maps to a Sentry level', () {
    expect(
      ['low', 'medium', 'high', 'critical'].map(DevDiagnostics.levelFor),
      [SentryLevel.info, SentryLevel.warning, SentryLevel.error, SentryLevel.fatal],
    );
  });

  test('the copied report keeps the last 20 entries, redacted', () {
    String report(String title, String steps) => DevDiagnostics.buildBugReport(
          title: title,
          steps: steps,
          severity: 'low',
          envLabel: 'Local',
          envUrl: 'http://x',
          entries: _entries(25),
          viewport: '1×2',
        );
    final empty = report('', '');
    expect(empty, contains('Title:    (untitled)'));
    expect(empty, contains('(none)'));
    expect(empty, isNot(contains('n4 ')));
    expect(empty, contains('[ERROR] n24 $_redacted'));
    expect(empty, isNot(contains('example.com')));
    expect(report('T', 'S'), allOf(contains('Title:    T'), contains('\nS\n'), contains('Viewport: 1×2')));
  });

  group('without a DSN', () {
    test('sending reports failure', () async {
      expect(await DevDiagnostics.sendToSentry(entries: _entries(1), envLabel: 'l', envUrl: 'u'), isFalse);
    });
  });

  group('with Sentry configured', () {
    final events = <SentryEvent>[];
    final transport = _Transport();
    setUp(() async {
      events.clear();
      transport.items.clear();
      await Sentry.init((o) {
        o
          ..dsn = 'https://key@sentry.invalid/1'
          ..automatedTestMode = true
          ..transport = transport
          ..beforeSend = (event, hint) {
            events.add(event);
            return event;
          };
      });
    });
    tearDown(Sentry.close);

    Map<String, dynamic> context(String name) => (events.single.contexts[name] as Map).cast<String, dynamic>();

    test('the diagnostic bundle carries counts and at most 100 redacted lines', () async {
      await DevDiagnostics.sendToSentry(entries: _entries(101), envLabel: 'Local', envUrl: 'http://x');
      final sent = context('dev_diagnostics');
      expect((sent['total'], sent['errors'], (sent['recent'] as List).length), (101, 51, 100));
      expect(jsonEncode(sent), isNot(contains('example.com')));
    });

    test('a bug report is its own issue, with level, context and screenshot', () async {
      await DevDiagnostics.sendBugReport(
        title: ' Broken ',
        steps: ' one ',
        severity: 'critical',
        entries: _entries(51),
        envLabel: 'Local',
        envUrl: 'http://x',
        viewport: 'v',
        screenshot: Uint8List(3),
      );
      final event = events.single;
      expect(event.message!.formatted, '[Bug report] Broken');
      expect(event.level, SentryLevel.fatal);
      expect(event.fingerprint, ['dev-bug-report', 'Broken']);
      expect(event.tags, containsPair('bug.screenshot', 'yes'));
      expect(context('bug_report')['steps'], 'one');
      expect((context('bug_report')['recent'] as List).length, 50);
      expect(transport.attachments, ['screenshot.png']);
    });

    test('an empty report says so and attaches nothing', () async {
      await DevDiagnostics.sendBugReport(
        title: ' ',
        steps: '',
        severity: 'medium',
        entries: const [],
        envLabel: 'Local',
        envUrl: 'http://x',
        viewport: 'v',
      );
      expect(events.single.message!.formatted, '[Bug report] (untitled)');
      expect(events.single.tags, containsPair('bug.screenshot', 'no'));
      expect(context('bug_report')['steps'], '(none)');
      expect(transport.attachments, isEmpty);
    });
  });
}
