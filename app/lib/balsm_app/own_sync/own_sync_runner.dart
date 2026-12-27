import 'package:core/core.dart';
import 'package:core/own_sync.dart';

import '../storage_target.dart';
import 'own_sync_owed.dart';
import 'own_sync_ports.dart';

/// The app, the background task or a restore is using the clouds or the
/// database just now.
class OwnSyncBusyException implements Exception {
  const OwnSyncBusyException();
}

/// Runs sync for one account over all its clouds. Used by the app and by the
/// background task.
class OwnSyncRunner {
  const OwnSyncRunner({required this.engine, required this.ports, required this.userId});

  final OwnSyncEngine engine;
  final OwnSyncPorts ports;
  final String userId;

  OwnSyncOwed get _owed => OwnSyncOwed(ports);

  /// Does [body] with nothing else sending, receiving or restoring.
  Future<T> alone<T>(Future<T> Function() body, {bool waits = true}) async {
    if (await ports.isRestoring()) throw const OwnSyncBusyException();
    final lock = ports.lock();
    if (!await (waits ? lock.acquire() : lock.tryAcquire())) throw const OwnSyncBusyException();
    final giveBackTime = await ports.extraTime();
    try {
      return await body();
    } finally {
      giveBackTime();
      await lock.release();
    }
  }

  Future<T> withStore<T>(StorageTarget cloud, Future<T> Function(SyncStore store) body) async {
    final open = ports.openStore(cloud);
    try {
      return await body(open.store);
    } finally {
      await open.close();
    }
  }

  /// One run in each cloud. [byHand]: "Sync now", on any network, and waiting
  /// for a run of the background task to end. Null when something else is
  /// using the clouds.
  Future<Map<StorageTarget, SyncRunResult>?> run({
    required bool byHand,
    SyncWatch Function(StorageTarget cloud) watch = _unwatched,
  }) async {
    final copies = await this.copies();
    if (!byHand && !await ports.mayUseNetwork()) {
      return Map.fromEntries(await Future.wait(copies.keys.map((c) async => MapEntry(c, await _waiting(c)))));
    }
    try {
      return await alone(waits: byHand, () async {
        final results = <StorageTarget, SyncRunResult>{};
        await Future.forEach(copies.entries, (c) async => results[c.key] = await _runIn(c.key, c.value, watch(c.key)));
        return results;
      });
    } on OwnSyncBusyException {
      return null;
    }
  }

  static SyncWatch _unwatched(StorageTarget _) => const SyncWatch();

  /// The copies this phone uses: cloud to set id.
  Future<Map<StorageTarget, String>> copies() async => (await engine.copies()).map(
        (cloud, setId) => MapEntry(StorageTarget.tryFromId(cloud)!, setId),
      );

  Future<SyncRunResult> _runIn(StorageTarget cloud, String setId, SyncWatch watch) => withStore(cloud, (store) async {
        final result = await engine.run(
          cloud: cloud.id,
          store: store,
          keys: await ports.vault.read(setId),
          watch: watch,
        );
        if (result.state.index > OwnSyncState.failed.index) await _settle(cloud, setId, store);
        if (result.syncedAt != null) await ports.prefs.setSynced(setId, ports.now());
        return result;
      });

  Future<void> _settle(StorageTarget cloud, String setId, SyncStore store) async {
    try {
      await _owed.settle(engine, setId, store, cloud: cloud.id, ownerTag: await backupOwnerTag(userId));
    } on SyncStoreException {
      // At the next run.
    }
  }

  Future<SyncRunResult> _waiting(StorageTarget cloud) async => SyncRunResult(
        state: OwnSyncState.waitingForWifi,
        scopes: ((await engine.policyOf(cloud.id))?.scopes ?? const <SyncScope>{})
            .map(
              (s) => ScopeStatus(
                cloud: cloud.id,
                kind: s.kind,
                profile: s.profile,
                state: OwnSyncState.waitingForWifi,
              ),
            )
            .toList(),
      );
}
