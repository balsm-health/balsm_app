import 'package:core/core.dart';
import 'package:core/own_sync.dart';

import '../storage_target.dart';
import 'own_sync.dart';
import 'own_sync_keys.dart';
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
  const OwnSyncRunner({required this.db, required this.engine, required this.ports, required this.userId});

  final GeneratedDatabase db;
  final OwnSyncEngine engine;
  final OwnSyncPorts ports;
  final String userId;

  OwnSyncOwed get owed => OwnSyncOwed(ports, db);
  OwnSyncKeys get keys => OwnSyncKeys(ports, db, userId);

  /// The key of the copy in use in [cloud], as far as it is this account's.
  Future<SyncKeys?> keysIn(StorageTarget cloud, String setId) =>
      keys.ofCopyInUse(setId, copies: () => withStore(cloud, findSyncedCopies));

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
    await leaveOtherClouds();
    final copies = await this.copies();
    if (!onAnyNetwork && !await ports.mayUseNetwork()) {
      await _finishLook(waits: waits);
      return Map.fromEntries(await Future.wait(copies.keys.map((c) async => MapEntry(c, await _waiting(c)))));
    }
    try {
      return await alone(waits: waits, () async {
        await owed.dropInUse();
        return _relay(copies, watch, mayTransfer: onAnyNetwork ? _always : ports.mayUseNetwork);
      });
    } on OwnSyncBusyException {
      return null;
    }
  }

  /// Runs in each cloud, and again in those that ran before another one
  /// brought something: it goes on to them now, not at the next run.
  Future<Map<StorageTarget, SyncRunResult>> _relay(
    Map<StorageTarget, OwnSyncCopy> copies,
    SyncWatch Function(StorageTarget cloud) watch, {
    required Future<bool> Function() mayTransfer,
  }) async {
    final results = <StorageTarget, SyncRunResult>{};
    Future<void> pass(Iterable<StorageTarget> clouds, int left) async {
      final behind = <StorageTarget>{};
      await Future.forEach(clouds, (cloud) async {
        final result = await _runIn(copies[cloud]!, watch(cloud), mayTransfer);
        final hadNews = results[cloud]?.hasNews ?? false;
        results[cloud] = hadNews ? result.withNews() : result;
        behind.remove(cloud);
        if (result.hasNews) behind.addAll(copies.keys.where((c) => c != cloud));
      });
      final again = behind.where((c) => results[c] != null && !_isOutOfReach(results[c]!.state));
      if (again.isNotEmpty && left > 0) await pass(again.toList(), left - 1);
    }

    await pass(copies.keys, _passes);
    return results;
  }

  /// More than two clouds bring news in turn only when something is changed
  /// meanwhile; that can wait for the next run.
  static const _passes = 2;

  /// What stops a whole cloud is not over a moment later.
  static bool _isOutOfReach(OwnSyncState state) => state.index <= OwnSyncState.failed.index;

  /// What needs no network is not put off.
  Future<void> _finishLook({required bool waits}) async {
    try {
      await alone(engine.finishLook, waits: waits);
    } on OwnSyncBusyException {
      // Whatever is running does it, or the next run.
    }
  }

  /// Once a day: deletes the files no record has used for a while
  /// ([LeftFiles]), whether anything syncs or not.
  Future<void> tidyFiles() async {
    final last = await ports.prefs.tidiedAt();
    final now = ports.now();
    if (last != null && now.difference(last).abs() < const Duration(days: 1)) return;
    try {
      await alone(() => LeftFiles(db, ports.files).tidy(now), waits: false);
      await ports.prefs.setTidied(now);
    } on OwnSyncBusyException {
      // The next time Balsm is opened.
    }
  }

  static Future<bool> _always() async => true;

  static SyncWatch _unwatched(StorageTarget _) => const SyncWatch();

  /// A backup of an iPhone, restored on an Android phone, brings a copy in a
  /// cloud that this phone does not have. It is left to the other phones.
  Future<void> leaveOtherClouds() async {
    final others = (await copies()).values.where((c) => !ownSyncClouds.contains(c.cloud));
    await Future.forEach(others, (copy) async {
      await engine.stopHere(copy.cloud.id);
      await owed.leave(copy.setId);
    });
  }

  /// The copies this phone uses.
  Future<Map<StorageTarget, OwnSyncCopy>> copies() async => (await engine.copies()).map((id, copy) {
        final cloud = StorageTarget.tryFromId(id)!;
        return MapEntry(cloud, (cloud: cloud, setId: copy.setId, account: copy.account));
      });

  Future<SyncRunResult> _runIn(OwnSyncCopy copy, SyncWatch watch, Future<bool> Function() mayTransfer) =>
      withStore(copy.cloud, (store) async {
        final result = await engine.run(
          cloud: copy.cloud.id,
          store: store,
          keys: await keys.ofCopyInUse(copy.setId, copies: () => findSyncedCopies(store)),
          watch: watch,
          mayTransfer: mayTransfer,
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
    OwnSyncState.someNotStored,
    OwnSyncState.notSyncedYet,
    OwnSyncState.filesUploading,
    OwnSyncState.filesNotHere,
    OwnSyncState.synced,
    OwnSyncState.off,
  };

  Future<void> _settle(StorageTarget cloud, String setId, SyncStore store) async {
    try {
      await owed.settle(engine, setId, store, cloud: cloud.id, ownerTag: await backupOwnerTag(userId));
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
