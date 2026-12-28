import 'dart:async';
import 'dart:math';

import 'package:core/core.dart';
import 'package:core/own_sync.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'own_sync.dart';
import 'own_sync_controller.dart';
import 'own_sync_owed.dart';
import 'own_sync_ports.dart';

/// Read once at start-up; tests that do not read it have no timers.
final ownSyncTriggersProvider = Provider<OwnSyncTriggers>((ref) {
  final triggers = OwnSyncTriggers(ref, online: connectivityOnlineStream());
  ref.onDispose(triggers.dispose);
  return triggers;
});

/// Decides when sync runs by itself while Balsm is open: on opening it and
/// coming back, soon after a change, when the phone is online again, when
/// Balsm is left with something unsent, and every few minutes for what the
/// other phones sent.
class OwnSyncTriggers with WidgetsBindingObserver {
  OwnSyncTriggers(this._ref, {required Stream<bool> online, Random? random}) : _random = random ?? Random() {
    WidgetsBinding.instance.addObserver(this);
    _online = online.listen((isOnline) => isOnline ? unawaited(_now()) : null);
    _isOn = _ref.listen(ownSyncProvider.select((s) => s.isReady && s.isOn), (_, isOn) => _watch(isOn: isOn));
    _watch(isOn: _isOn.read());
    unawaited(_retryOwed());
    unawaited(_sync.tidyFiles());
  }

  final Ref _ref;
  final Random _random;
  late final StreamSubscription<bool> _online;
  late final ProviderSubscription<bool> _isOn;
  Timer? _tick;
  int _failures = 0;
  Duration _untilPull = Duration.zero;
  Duration _untilRetry = Duration.zero;

  /// How often changes are looked for; a change is sent within this.
  static const every = Duration(seconds: 30);

  /// Google counts the requests of all Balsm patients together, so checks for
  /// what the other phones sent are rare, and spread by chance.
  static const _pullEvery = Duration(minutes: 2);
  static const _longestWait = Duration(minutes: 30);

  void _watch({required bool isOn}) {
    _tick?.cancel();
    _tick = isOn ? Timer.periodic(every, (_) => unawaited(_look())) : null;
    if (isOn) unawaited(_now());
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      // The background task may have brought something, unseen by any open screen.
      if (_isOn.read()) _ref.read(dataRevisionProvider.notifier).dataChanged();
      _watch(isOn: _isOn.read());
      unawaited(_retryOwed());
      unawaited(_sync.tidyFiles());
    }
    if (state != AppLifecycleState.paused) return;
    _tick?.cancel();
    _tick = null;
    unawaited(_sendBeforeLeaving());
  }

  OwnSyncController get _sync => _ref.read(ownSyncProvider.notifier);

  Future<void> _sendBeforeLeaving() async {
    if (_isOn.read() && await _sync.hasChanges()) await _sync.syncQuietly();
  }

  Future<void> _look() async {
    _untilPull -= every;
    _untilRetry -= every;
    if (_ref.read(ownSyncProvider).runningIn != null || _untilRetry > Duration.zero) return;
    if (_untilPull <= Duration.zero || await _sync.hasChanges()) await _now();
  }

  Future<void> _now() async {
    if (!_isOn.read()) return;
    await _sync.syncQuietly();
    if (!_ref.mounted) return;
    final clouds = _ref.read(ownSyncProvider).clouds.values;
    // One cloud out of reach does not hold up the other.
    final hasFailed = clouds.isNotEmpty && clouds.every(_mustWait);
    final isDone = clouds.every((c) => c.result?.state == OwnSyncState.synced);
    _failures = hasFailed ? _failures + 1 : 0;
    // Whatever keeps a run from ending in "synced", such as a question nobody
    // has answered, is still there half a minute later.
    _untilRetry = hasFailed ? _waitAfter(_failures) : (isDone ? Duration.zero : _pullEvery);
    _untilPull = _pullEvery + Duration(seconds: _random.nextInt(60));
  }

  static bool _mustWait(OwnSyncCloud cloud) => const {
        OwnSyncState.failed,
        OwnSyncState.offline,
        OwnSyncState.cloudFull,
        OwnSyncState.signedOut,
        OwnSyncState.otherAccount,
        OwnSyncState.notFoundHere,
        OwnSyncState.notAnswering,
      }.contains(cloud.result?.state);

  /// 2, 4, 8… minutes.
  static Duration _waitAfter(int failures) {
    final wait = Duration(minutes: 1 << min(failures, 5));
    return wait < _longestWait ? wait : _longestWait;
  }

  /// Copies of an account that was deleted while their cloud was out of
  /// reach.
  Future<void> _retryOwed() async {
    final ports = _ref.read(ownSyncPortsProvider);
    if (ports == null) return;
    try {
      await OwnSyncOwed(ports, _ref.read(appDatabaseProvider)).retryAlone();
    } on Object {
      // At the next start.
    }
  }

  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _tick?.cancel();
    _isOn.close();
    unawaited(_online.cancel());
  }
}
