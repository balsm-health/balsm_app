import 'dart:async';

import 'package:core/core.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../flags.dart';
import '../storage_target.dart';
import 'own_sync_controller.dart';

/// Read once at start-up, like the triggers.
final ownSyncPushProvider = Provider<OwnSyncPush>((ref) {
  final push = OwnSyncPush(ref, ref.watch(featureFlagsProvider));
  ref.onDispose(push.dispose);
  return push;
});

/// iCloud tells this iPhone that another phone sent something, and it is
/// fetched at once instead of within two minutes. The message is silent and
/// says nothing about the patient. Behind [AppFlags.ownCloudSyncPush], off:
/// it needs a capability the app does not have (docs/own-cloud-sync-setup.md).
/// Everything works without it. Answered by OwnSyncPushPlugin.swift.
class OwnSyncPush {
  OwnSyncPush(this._ref, this._flags) {
    if (kIsWeb || defaultTargetPlatform != TargetPlatform.iOS) return;
    _channel.setMethodCallHandler(_called);
    _flags.addListener(_look);
    _ref.listen(ownSyncProvider, (_, __) => _look(), fireImmediately: true);
  }

  static const _channel = MethodChannel('balsm/sync_push');

  final Ref _ref;
  final FeatureFlags _flags;
  bool _isListening = false;

  bool get _isWanted {
    if (!_flags.isOn(AppFlags.ownCloudSyncPush)) return false;
    final sync = _ref.read(ownSyncProvider);
    return sync.isAllowed && sync.isReady && sync.clouds.containsKey(StorageTarget.icloud);
  }

  void _look() {
    if (_isWanted == _isListening) return;
    _isListening = !_isListening;
    unawaited(_tell(_isListening ? 'start' : 'stop'));
  }

  /// Without an answer sync goes on as it does without this.
  Future<void> _tell(String what) async {
    try {
      await _channel.invokeMethod<void>(what);
    } on Exception {
      // Asked again the next time Balsm starts.
    }
  }

  /// Answered when the run is over: iOS lets Balsm sleep again then.
  Future<void> _called(MethodCall call) async {
    if (call.method == 'changed' && _isWanted) await _ref.read(ownSyncProvider.notifier).syncQuietly();
  }

  void dispose() => _flags.removeListener(_look);
}
