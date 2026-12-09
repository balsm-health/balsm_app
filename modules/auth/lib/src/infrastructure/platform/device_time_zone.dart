import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_timezone/flutter_timezone.dart';

/// Reads the device's IANA time zone (`Africa/Cairo`) from the platform; null
/// when the platform does not say. Not personal data on its own, but never
/// logged with anything that is.
///
/// Override in tests to avoid the platform channel.
final Provider<Future<String?> Function()> deviceTimeZoneProvider = Provider<Future<String?> Function()>(
  (ref) => () async {
    try {
      return (await FlutterTimezone.getLocalTimezone()).identifier;
    } on Object catch (_) {
      return null;
    }
  },
);
