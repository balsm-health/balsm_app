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

  /// One run in each cloud. [waits] for a run of the background task to end;
  /// [onAnyNetwork] is for "Sync now" alone: everything else keeps to Wi-Fi
  /// unless the patient allows mobile data. Null when something else is using
  /// the clouds.
  Future<Map<StorageTarget, SyncRunResult>?> run({
    bool waits = false,
    bool onAnyNetwork = false,
    SyncWatch Function(StorageTarget cloud) watch = _unwatched,
  }) async {
    final copies = await this.copies();
    if (!onAnyNetwork && !await ports.mayUseNetwork()) {
      await _finishLook(waits: waits);
      return Map.fromEntries(await Future.wait(copies.keys.map((c) async => MapEntry(c, await _waiting(c)))));
    }
    try {
      return await alone(waits: waits, () async {
        final results = <StorageTarget, SyncRunResult>{};
        await Future.forEach(copies.entries, (c) async => results[c.key] = await _runIn(c.value, watch(c.key)));
        return results;
      });
    } on OwnSyncBusyException {
      return null;
    }
  }

  /// What needs no network is not put off.
  Future<void> _finishLook({required bool waits}) async {
    try {
      await alone(engine.finishLook, waits: waits);
    } on OwnSyncBusyException {
      // Whatever is running does it, or the next run.
    }
  }

  static SyncWatch _unwatched(StorageTarget _) => const SyncWatch();

  /// The copies this phone uses.
  Future<Map<StorageTarget, OwnSyncCopy>> copies() async => (await engine.copies()).map((id, copy) {
        final cloud = StorageTarget.tryFromId(id)!;
        return MapEntry(cloud, (cloud: cloud, setId: copy.setId, account: copy.account));
      });

  Future<SyncRunResult> _runIn(OwnSyncCopy copy, SyncWatch watch) => withStore(copy.cloud, (store) async {
        final result = await engine.run(
          cloud: copy.cloud.id,
          store: store,
          keys: await ports.vault.read(copy.setId),
          watch: watch,
        );
        // Sync may have ended here while the run was under way.
        if ((await copies())[copy.cloud]?.setId != copy.setId) return result;
        if (_openedCopy.contains(result.state)) await _settle(copy.cloud, copy.setId, store);
        if (result.syncedAt != null) await ports.prefs.setSynced(copy.setId, ports.now());
        return result;
      });

  /// How a run ends that found the copy and could open it. "Off": nothing is
  /// chosen there.
  static const Set<OwnSyncState> _openedCopy = {
    OwnSyncState.pausedDeletions,
    OwnSyncState.needsAgreement,
    OwnSyncState.notSyncedYet,
    OwnSyncState.filesUploading,
    OwnSyncState.synced,
    OwnSyncState.off,
  };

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
