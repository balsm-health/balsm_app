import 'dart:async';

import 'package:flutter/foundation.dart' show visibleForTesting;

import '../telemetry/analytics_logger.dart';
import 'sentry_init.dart';

/// Sends one error; completes once it has left the phone.
typedef SendError = Future<void> Function(Object error, StackTrace? stackTrace, Map<String, Object?>? context);

/// The logger of a background isolate: errors go to crash reporting, product
/// events nowhere (that engine has no analytics backend).
///
/// Crash reporting starts with the first error, so a run without one pays
/// nothing. [flush] must be awaited before the isolate ends.
class BackgroundErrorLogger extends NoopAnalyticsLogger {
  BackgroundErrorLogger({
    @visibleForTesting SendError send = sendBackgroundError,
    Duration limit = const Duration(seconds: 5),
  })  : _send = send,
        _limit = limit;

  final SendError _send;
  final Duration _limit;
  final _sending = <Future<void>>[];

  @override
  void logError(
    Object error, {
    StackTrace? stackTrace,
    String? message,
    Map<String, Object?>? context,
    bool fatal = false,
  }) =>
      _sending.add(_quietly(error, stackTrace, context));

  Future<void> _quietly(Object error, StackTrace? stackTrace, Map<String, Object?>? context) async {
    try {
      await _send(error, stackTrace, context);
    } on Object {
      // Not reported: the background work matters more.
    }
  }

  @override
  Future<void> flush() => Future.wait(_sending).timeout(_limit, onTimeout: () => const []);
}
