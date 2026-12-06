import 'package:core/core.dart';
import 'package:device_info_plus/device_info_plus.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

/// Answered natively: `AppDelegate.swift` (iOS) and `MainActivity.kt` (Android).
const _channel = MethodChannel('health.balsm.app/install_source');

/// Whether product analytics may send events from this build on this device:
/// see `postHogCaptureAllowed`. Only Android and iOS builds can; a check that
/// fails counts as a test install, so a fault sends nothing rather than
/// testers' events.
Future<bool> postHogCaptureAllowedHere(Flavor flavor) async {
  if (kIsWeb || flavor != Flavor.prod) return false;
  try {
    final physicalDevice = switch (defaultTargetPlatform) {
      TargetPlatform.android => (await DeviceInfoPlugin().androidInfo).isPhysicalDevice,
      TargetPlatform.iOS => (await DeviceInfoPlugin().iosInfo).isPhysicalDevice,
      _ => false,
    };
    final testDistribution = await _channel.invokeMethod<bool>('isTestDistribution') ?? true;
    return postHogCaptureAllowed(flavor: flavor, physicalDevice: physicalDevice, testDistribution: testDistribution);
  } on Object {
    return false;
  }
}
