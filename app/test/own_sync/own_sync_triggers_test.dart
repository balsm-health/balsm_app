import 'package:app/balsm_app/own_sync/own_sync_controller.dart';
import 'package:app/balsm_app/own_sync/own_sync_ports.dart';
import 'package:app/balsm_app/own_sync/own_sync_triggers.dart';
import 'package:core/core.dart';
import 'package:core/own_sync.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support/sync_screen.dart';

/// How often sync runs by itself while Balsm is open.
void main() {
  /// The runs in the first [time] after opening, while something always waits
  /// to be sent and every run ends in [state].
  Future<int> runsIn(
    WidgetTester tester,
    Duration time, {
    required OwnSyncState state,
    SyncPolicy? inICloud,
  }) async {
    final sync = _Busy(syncing(careForAll, state: state, inICloud: inICloud));
    final container = ProviderContainer(
      retry: noProviderRetry,
      overrides: [
        ownSyncProvider.overrideWith(() => sync),
        ownSyncPortsProvider.overrideWithValue(null),
        ownSyncTriggersProvider.overrideWith((ref) {
          final triggers = OwnSyncTriggers(ref, online: const Stream.empty());
          ref.onDispose(triggers.dispose);
          return triggers;
        }),
      ],
    )..read(ownSyncTriggersProvider);
    await tester.pump(time);
    container.dispose();
    return sync.runs;
  }

  for (final state in [
    OwnSyncState.pausedDeletions,
    OwnSyncState.copyGone,
    OwnSyncState.needsPassword,
    OwnSyncState.appTooOld,
    OwnSyncState.pausedAccount,
    OwnSyncState.notSyncedYet,
    OwnSyncState.off,
  ]) {
    testWidgets('a run that ends in "${state.name}" is not repeated for two minutes', (tester) async {
      expect(await runsIn(tester, const Duration(seconds: 110), state: state), 1);
    });
  }

  testWidgets('after one that ended in "synced", a change is sent within half a minute', (tester) async {
    expect(await runsIn(tester, const Duration(seconds: 31), state: OwnSyncState.synced), 2);
  });

  testWidgets('one that waits for an answer is tried again later', (tester) async {
    expect(await runsIn(tester, const Duration(minutes: 5), state: OwnSyncState.pausedDeletions), 3);
  });

  testWidgets('coming back, open screens read again what the background task brought', (tester) async {
    final container = ProviderContainer(
      retry: noProviderRetry,
      overrides: [
        ownSyncProvider.overrideWith(() => _Busy(syncing(careForAll))),
        ownSyncPortsProvider.overrideWithValue(null),
        ownSyncTriggersProvider.overrideWith((ref) {
          final triggers = OwnSyncTriggers(ref, online: const Stream.empty());
          ref.onDispose(triggers.dispose);
          return triggers;
        }),
      ],
    )..read(ownSyncTriggersProvider);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    final revision = container.read(dataRevisionProvider);
    container.dispose();
    expect(revision, 1);
  });

  testWidgets('a cloud out of reach is tried less and less often', (tester) async {
    expect(await runsIn(tester, const Duration(minutes: 5), state: OwnSyncState.signedOut), 2);
  });

  testWidgets('but the other cloud does not wait for it', (tester) async {
    expect(
      await runsIn(tester, const Duration(minutes: 5), state: OwnSyncState.signedOut, inICloud: careForAll),
      3,
    );
  });
}

class _Busy extends RecordingSync {
  _Busy(super._shown);

  int runs = 0;

  @override
  Future<bool> hasChanges() async => true;
  @override
  Future<void> syncQuietly() async => runs++;
}
