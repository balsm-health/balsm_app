import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:cryptography/cryptography.dart';
import 'package:sentry_flutter/sentry_flutter.dart';
import '../telemetry/fire_and_forget.dart';

import 'dev_log_buffer.dart';

/// Export helpers for the Dev Config Logs/Report tabs. Every path that lets a
/// log leave the device first runs [redactLine]; the encrypted path adds
/// AES-256-GCM on top. Log text is never returned to the UI.
abstract final class DevDiagnostics {
  // ── Redaction ──────────────────────────────────────────────────────────────
  // Defence-in-depth before any egress. PHI/PII/secret shapes → placeholders.
  static final _email = RegExp(r'[\w.+-]+@[\w-]+\.[\w.-]+');
  static final _phone = RegExp(r'\+?\d[\d\s-]{7,}\d');
  static final _date = RegExp(r'\b\d{4}-\d{2}-\d{2}\b');
  static final _token = RegExp(r'\b(?:eyJ[\w-]+\.[\w-]+\.[\w-]+|[A-Fa-f0-9]{24,}|Bearer\s+[\w.-]+)\b');

  static String redactLine(String line) => line
      .replaceAll(_email, '[email]')
      .replaceAll(_token, '[token]')
      // Dates before phones: the phone shape also matches `2026-01-31`.
      .replaceAll(_date, '[date]')
      .replaceAll(_phone, '[phone]');

  static List<Map<String, String>> _redactedLogs(List<DevLogEntry> entries) => entries
      .map(
        (e) => {
          'level': e.level,
          'msg': redactLine(e.message),
          'ts': e.ts.toUtc().toIso8601String(),
        },
      )
      .toList();

  // ── Encrypted bundle (AES-256-GCM) — mirrors devconfig.jsx saveEncryptedLogs ──
  static Future<String> buildEncryptedBundle({
    required List<DevLogEntry> entries,
    required String envLabel,
    required String envUrl,
    required String keyHex,
  }) async {
    final payload = <String, dynamic>{
      'meta': {
        'ts': DateTime.now().toUtc().toIso8601String(),
        'env': envLabel,
        'url': envUrl,
      },
      'logs': _redactedLogs(entries),
    };

    // Match the design's key derivation: UTF-8 of the hex string, padded/sliced
    // to 32 bytes.
    final keyBytes = utf8.encode(keyHex.padRight(32, '0').substring(0, 32));
    final algo = AesGcm.with256bits();
    final secretKey = await algo.newSecretKeyFromBytes(keyBytes);
    final box = await algo.encrypt(
      utf8.encode(jsonEncode(payload)),
      secretKey: secretKey,
    );

    final bundle = {
      'v': 1,
      'alg': 'AES-256-GCM',
      'iv': base64.encode(box.nonce),
      // ciphertext ‖ tag, matching WebCrypto's appended-GCM-tag layout.
      'data': base64.encode([...box.cipherText, ...box.mac.bytes]),
      'key_hint': '${keyHex.substring(0, keyHex.length < 8 ? keyHex.length : 8)}…',
    };
    return const JsonEncoder.withIndent('  ').convert(bundle);
  }

  // ── Sentry egress — replaces the design's POST /api/dev/logs ────────────────
  /// Sends a redacted diagnostic bundle to Sentry as a single event. Returns
  /// `false` (no-op) when Sentry has no DSN configured — the capture yields an
  /// empty id.
  static Future<bool> sendToSentry({
    required List<DevLogEntry> entries,
    required String envLabel,
    required String envUrl,
  }) async {
    final logs = _redactedLogs(entries);
    final id = await Sentry.captureMessage(
      '[DevConfig] diagnostic bundle · $envLabel',
      withScope: (scope) {
        fireAndForget(
          scope.setContexts('dev_diagnostics', {
            'env': envLabel,
            'url': envUrl,
            'total': entries.length,
            'errors': entries.where((e) => e.level == 'error').length,
            // Cap the payload; Sentry truncates large contexts anyway.
            'recent': logs.length > 100 ? logs.sublist(logs.length - 100) : logs,
          }),
        );
      },
    );
    return id != const SentryId.empty();
  }

  /// Sentry level for a Report bug severity.
  static SentryLevel levelFor(String severity) => switch (severity) {
        'low' => SentryLevel.info,
        'high' => SentryLevel.error,
        'critical' => SentryLevel.fatal,
        _ => SentryLevel.warning,
      };

  /// Sends a Report bug submission to Sentry as its own issue: the title as the
  /// message, severity as the level, steps and the redacted recent logs as
  /// context, and [screenshot] (PNG) as an attachment. Returns `false` when
  /// Sentry has no DSN (the capture yields an empty id).
  ///
  /// The title and steps are the reporter's own text and the screenshot is the
  /// screen as it was — both can show health data. The caller only offers this
  /// in dev/staging builds.
  static Future<bool> sendBugReport({
    required String title,
    required String steps,
    required String severity,
    required List<DevLogEntry> entries,
    required String envLabel,
    required String envUrl,
    required String viewport,
    Uint8List? screenshot,
  }) async {
    final logs = _redactedLogs(entries);
    final heading = title.trim().isEmpty ? '(untitled)' : title.trim();
    final id = await Sentry.captureMessage(
      '[Bug report] $heading',
      level: levelFor(severity),
      withScope: (scope) {
        // One issue per report title, not one pile for every report.
        scope.fingerprint = ['dev-bug-report', heading];
        unawaited(scope.setTag('bug.severity', severity));
        unawaited(scope.setTag('bug.screenshot', screenshot == null ? 'no' : 'yes'));
        fireAndForget(
          scope.setContexts('bug_report', {
            'severity': severity,
            'steps': steps.trim().isEmpty ? '(none)' : steps.trim(),
            'env': envLabel,
            'url': envUrl,
            'viewport': viewport,
            'log_total': entries.length,
            'recent': logs.length > 50 ? logs.sublist(logs.length - 50) : logs,
          }),
        );
        if (screenshot != null) {
          scope.addAttachment(
            SentryAttachment.fromUint8List(
              screenshot,
              'screenshot.png',
              contentType: 'image/png',
            ),
          );
        }
      },
    );
    return id != const SentryId.empty();
  }

  // ── Bug report text — mirrors devconfig.jsx copyReport ──────────────────────
  static String buildBugReport({
    required String title,
    required String steps,
    required String severity,
    required String envLabel,
    required String envUrl,
    required List<DevLogEntry> entries,
    required String viewport,
  }) {
    final recent = entries.length > 20 ? entries.sublist(entries.length - 20) : entries;
    return [
      '# Bug Report — Balsm Patient App',
      'Date:     ${DateTime.now().toUtc().toIso8601String()}',
      'Env:      $envLabel ($envUrl)',
      'Severity: $severity',
      'Title:    ${title.isEmpty ? '(untitled)' : title}',
      '',
      '## Steps to reproduce',
      if (steps.isEmpty) '(none)' else steps,
      '',
      '## Last 20 log entries (redacted)',
      ...recent.map((e) => '[${e.level.toUpperCase().padRight(5)}] ${redactLine(e.message)}'),
      '',
      '## Context',
      'Viewport: $viewport',
    ].join('\n');
  }
}
