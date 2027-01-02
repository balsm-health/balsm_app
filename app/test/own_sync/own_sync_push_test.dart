import 'package:app/balsm_app/flags.dart';
import 'package:app/balsm_app/own_sync/own_sync.dart';
import 'package:app/balsm_app/own_sync/own_sync_controller.dart';
import 'package:app/balsm_app/own_sync/own_sync_ports.dart';
import 'package:app/balsm_app/own_sync/own_sync_push.dart';
import 'package:core/core.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/flag_overrides.dart';
import 'support/sync_screen.dart';

/// iCloud telling this phone that another one sent something, behind a switch
/// of its own that is off.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const channel = MethodChannel('balsm/sync_push');
  final messenger = TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  late List<String> asked;
  late FeatureFlags flags;
  final inICloud = syncing(careForAll, inICloud: careForAll);

  setUp(() {
    asked = [];
    messenger.setMockMethodCallHandler(channel, (call) async => asked.add(call.method));
    debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
  });
  tearDown(() {
    messenger.setMockMethodCallHandler(channel, null);
    debugDefaultTargetPlatformOverride = null;
  });

  Future<RecordingSync> start(OwnSync sync, {bool isPushOn = true}) async {
    flags = flagsWith({AppFlags.cloudBackup: true, AppFlags.ownCloudSync: true, AppFlags.ownCloudSyncPush: isPushOn});
    final recording = RecordingSync(sync);
    final container = ProviderContainer(
      retry: noProviderRetry,
      overrides: [
        featureFlagsProvider.overrideWithValue(flags),
        ownSyncProvider.overrideWith(() => recording),
        ownSyncPortsProvider.overrideWithValue(null),
      ],
    );
    addTearDown(container.dispose);
    container.read(ownSyncPushProvider);
    await pumpEventQueue();
    return recording;
  }

  Future<void> changed() => messenger.handlePlatformMessage(
        channel.name,
        channel.codec.encodeMethodCall(const MethodCall('changed')),
        (_) {},
      );

  test('its switch is off unless somebody turns it on', () {
    expect(AppFlags.ownCloudSyncPush.fallback, isFalse);
  });

  for (final (what, sync, isPushOn) in [
    ('with its switch off', inICloud, false),
    ('without a copy in iCloud', syncing(careForAll), true),
    ('while nothing syncs', notSetUp, true),
  ]) {
    test('$what the phone is asked nothing', () async {
      await start(sync, isPushOn: isPushOn);
      expect(asked, isEmpty);
    });
  }

  test('nor on Android', () async {
    debugDefaultTargetPlatformOverride = TargetPlatform.android;
    await start(inICloud);
    expect(asked, isEmpty);
  });

  test('with a copy in iCloud it listens', () async {
    await start(inICloud);
    expect(asked, ['start']);
  });

  test('and stops when the switch is turned off', () async {
    await start(inICloud);
    await flags.setOverride(AppFlags.ownCloudSyncPush, false);
    await pumpEventQueue();
    expect(asked, ['start', 'stop']);
  });

  test('a change of another phone starts a run', () async {
    final sync = await start(inICloud);
    await changed();
    expect(sync.asked, ['sync quietly']);
  });

  test('not after the switch was turned off', () async {
    final sync = await start(inICloud);
    await flags.setOverride(AppFlags.ownCloudSyncPush, false);
    await changed();
    expect(sync.asked, isEmpty);
  });

  test('a phone that cannot listen syncs as before', () async {
    messenger.setMockMethodCallHandler(channel, (_) async => throw PlatformException(code: 'invented'));
    expect(start(inICloud), completes);
  });
}
