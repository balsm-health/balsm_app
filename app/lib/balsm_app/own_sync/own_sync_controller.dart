import 'dart:async';

import 'package:core/core.dart';
import 'package:core/own_sync.dart';
import 'package:flutter/foundation.dart' show setEquals;
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../flags.dart';
import '../storage_target.dart';
import 'adult_agreement.dart';
import 'own_sync.dart';
import 'own_sync_choices.dart';
import 'own_sync_move.dart';
import 'own_sync_owed.dart';
import 'own_sync_ports.dart';
import 'own_sync_runner.dart';

final ownSyncProvider = NotifierProvider<OwnSyncController, OwnSync>(OwnSyncController.new);

/// A synced copy found in the patient's cloud that this phone may join.
typedef OwnSyncFound = ({
  /// This account's own, or for a device-only account one it may say is its.
  FoundCopy? copy,

  /// Whether [copy] carries this account's mark.
  bool isMine,

  /// Another Balsm account syncs in the same cloud.
  bool hasOthers,

  /// Another phone began to set up a copy and broke off: there is nothing to
  /// join yet.
  bool isUnfinished,
});

extension OwnSyncFoundPassword on OwnSyncFound {
  /// Whether a password opens it. On an iPhone it may have none: then only
  /// iCloud Keychain brings the key here.
  bool get hasPassword => copy?.header?.password != null;
}

/// The item is not any more as the question about it showed it: something
/// newer came, or was changed here. Nothing was decided, and what is asked now
/// is in [OwnSync.reviews].
class OwnSyncChangedMeanwhileException implements Exception {
  const OwnSyncChangedMeanwhileException();
}

/// What is asked for would lose files that this phone does not have and only
/// this cloud can still give, or perhaps something that could not be read
/// there. Nothing was done.
class OwnSyncOnlyThereException implements Exception {
  const OwnSyncOnlyThereException({this.files = 0, this.isAllRead = true});

  final int files;
  final bool isAllRead;

  @override
  String toString() => 'OwnSyncOnlyThereException';
}

/// The signed-in account's sync, while it is signed in.
class _Work {
  _Work(this.runner, this.db);

  final OwnSyncRunner runner;
  final GeneratedDatabase db;

  /// Signed out, or the database was replaced: nothing more may be done.
  bool isEnded = false;

  /// The patient said stop.
  bool isStopped = false;

  OwnSyncEngine get engine => runner.engine;
  OwnSyncPorts get ports => runner.ports;
  OwnSyncOwed get owed => runner.owed;
  OwnSyncMoves get moves => OwnSyncMoves(ports.tokens, runner.userId);
}

/// Everything the screens can do with own-cloud sync, and what it is doing.
///
/// Work in a cloud throws a [SyncStoreException] when the cloud cannot be
/// used and [OwnSyncBusyException] when a backup restore is in the way; the
/// screens put both in words.
class OwnSyncController extends Notifier<OwnSync> {
  _Work? _work;
  Future<void> _last = Future.value();

  @override
  OwnSync build() {
    final ports = ref.watch(ownSyncPortsProvider);
    final userId = ref.watch(currentUserIdProvider)?.value;
    final flags = ref.watch(featureFlagsProvider);
    ref.onDispose(() => flags.removeListener(_flagsChanged));
    flags.addListener(_flagsChanged);
    if (ports == null || userId == null) {
      _work = null;
      return const OwnSync();
    }
    final db = ref.watch(appDatabaseProvider);
    final engine = ownSyncEngineFor(
      db,
      userId: userId,
      allowed: () => ownSyncOn(flags),
      files: ports.filePlace,
      now: ports.now,
      storage: ports.tokens,
    );
    final work = _work = _Work(OwnSyncRunner(db: db, engine: engine, ports: ports, userId: userId), db);
    ref.onDispose(() => work.isEnded = true);
    scheduleMicrotask(() => _quietly(refresh));
    return OwnSync(isAllowed: ownSyncOn(flags));
  }

  void _flagsChanged() {
    final isAllowed = ownSyncOn(ref.read(featureFlagsProvider));
    if (_work != null && state.isAllowed != isAllowed) state = state.copyWith(isAllowed: isAllowed);
  }

  /// For work nobody waits for. Says what kind of error it was, never more: a
  /// database error quotes the values it was given.
  Future<void> _quietly(Future<void> Function() body) async {
    // Read first: the account may be gone when it fails.
    final logger = ref.read(analyticsLoggerProvider);
    try {
      await body();
    } on Object catch (e) {
      logger.log(
        'Own-cloud sync failed',
        level: LogLevel.warning,
        props: {'error': '${e.runtimeType}'},
      );
    }
  }

  _Work get _mustWork => _work ?? (throw StateError('nobody is signed in'));

  /// One thing at a time.
  Future<T> _alone<T>(Future<T> Function() body) {
    final result = _last.then((_) => body());
    _last = result.then((_) {}, onError: (_) {});
    return result;
  }

  Future<void> _lastChoice = Future.value();

  /// How often the patient chose where something syncs.
  int _choices = 0;

  /// Choices one after the other, each with the notes of the moves it changes:
  /// a move that ends must see what the patient chose meanwhile.
  Future<T> _inTurn<T>(Future<T> Function() body) {
    final result = _lastChoice.then((_) => body());
    _lastChoice = result.then((_) {}, onError: (_) {});
    return result;
  }

  /// Reads everything the screens show again. Sends nothing.
  Future<void> refresh() async {
    final work = _work;
    if (work == null || work.isEnded) return;
    final engine = work.engine;
    await work.runner.leaveOtherClouds();
    final copies = await work.runner.copies();
    final clouds = await Future.wait(
      copies.entries.map((c) async {
        final synced = await work.ports.prefs.synced(c.value.setId);
        final policy = await engine.policyOf(c.key.id);
        return MapEntry(c.key, (setId: c.value.setId, policy: policy, synced: synced));
      }),
    );
    final profileIds = await engine.profileIds();
    final agreements = await engine.agreements();
    final paused = await engine.pausedDeletions();
    final reviews = await engine.reviews();
    final setAside = await engine.setAside();
    final unknown = copies.isEmpty ? const <UnknownProfile>[] : await engine.unknownProfiles();
    final hasStopped = await engine.hasStopped();
    final hasChanges = await engine.hasChanges();
    final owed = (await work.owed.copiesToDelete()).map((c) => c.cloud).toSet();
    final leftBehind = await work.owed.copiesToAskAbout();
    final mayDelete = await _mayDelete(work, leftBehind, clouds.map((c) => c.value));
    final addsNewProfiles = await work.ports.prefs.addsNewProfiles();
    final moves = await work.moves.all();
    if (!ref.mounted || work.isEnded) return;
    state = OwnSync(
      isAllowed: ownSyncOn(ref.read(featureFlagsProvider)),
      isReady: true,
      clouds: Map.fromEntries(
        clouds.map(
          (c) => MapEntry(
            c.key,
            OwnSyncCloud(
              setId: c.value.setId,
              policy: c.value.policy,
              result: state.clouds[c.key]?.setId == c.value.setId ? state.clouds[c.key]?.result : null,
              syncedAt: c.value.synced.at,
              isDue: c.value.synced.isDue,
            ),
          ),
        ),
      ),
      profileIds: profileIds,
      agreements: agreements,
      paused: paused,
      reviews: reviews,
      setAside: setAside,
      unknownProfiles: unknown,
      owed: owed,
      leftBehind: leftBehind.where((c) => ownSyncClouds.contains(c.cloud)).toList(),
      mayDelete: mayDelete,
      moves: moves,
      addsNewProfiles: addsNewProfiles,
      hasStopped: hasStopped,
      hasChanges: hasChanges,
      isStopped: work.isStopped,
      runningIn: state.runningIn,
      progress: state.progress,
    );
  }

  /// Which of [left], from before a reinstall, may be deleted: one of them may
  /// be the only good copy. All of them once this phone has what another copy
  /// holds; before that, those the patient has looked into.
  Future<Set<String>> _mayDelete(
    _Work work,
    List<OwnSyncCopy> left,
    Iterable<({String setId, SyncPolicy? policy, ({DateTime? at, bool isDue}) synced})> inUse,
  ) async {
    if (left.isEmpty) return const {};
    final prefs = work.ports.prefs;
    final joined = await Future.wait(inUse.where((c) => c.synced.at != null).map((c) => prefs.isJoined(c.setId)));
    if (joined.contains(true)) return left.map((c) => c.setId).toSet();
    final seen = await Future.wait(left.map((c) async => await prefs.isSeen(c.setId) ? c.setId : null));
    return seen.nonNulls.toSet();
  }

  /// Files no record uses any more. Nothing on a screen changes.
  Future<void> tidyFiles() => _quietly(() async {
        final work = _work;
        if (work != null && !work.isEnded && ownSyncOn(ref.read(featureFlagsProvider))) await work.runner.tidyFiles();
      });

  // Setting up.

  /// Asks for access to [cloud]; false when the patient said no. With
  /// [otherAccount] they choose the account again.
  Future<bool> connect(StorageTarget cloud, {bool otherAccount = false}) =>
      _mustWork.ports.connect(cloud, otherAccount: otherAccount);

  /// Whether a synced copy is already in [cloud].
  Future<OwnSyncFound> find(StorageTarget cloud, {required bool isDeviceOnly}) async {
    final work = _mustWork;
    final tag = await backupOwnerTag(work.runner.userId);
    return work.runner.withStore(cloud, (store) async {
      final copies = await findSyncedCopies(store);
      // What this phone itself began and is about to delete is nobody else's.
      final owed = (await work.owed.copiesToDelete()).map((c) => c.setId).toSet();
      final others = copies.where((c) => !owed.contains(c.setId)).toList();
      final mine = await pickSyncedCopy(store, others.where((c) => c.isOf(tag)));
      final maybe = await pickSyncedCopy(
        store,
        mine.copy == null && isDeviceOnly ? others.where((c) => c.header != null) : const [],
      );
      final copy = mine.copy ?? maybe.copy;
      return (
        copy: copy,
        isMine: mine.copy != null,
        hasOthers: others.any((c) => c != copy && !c.isOf(tag)),
        isUnfinished: copy == null && (mine.isUnfinished || maybe.isUnfinished),
      );
    });
  }

  /// The key of [copy] when this phone can already open it; null when the
  /// password has to be asked for.
  Future<SyncKeys?> keysOf(FoundCopy copy) async {
    final keys = await _mustWork.runner.keys.ofFound(copy);
    return keys != null && (await copy.header?.isOpenedBy(keys) ?? false) ? keys : null;
  }

  Future<JoinPreview?> preview(StorageTarget cloud, FoundCopy copy, SyncKeys keys) async {
    final work = _mustWork;
    final preview = await work.runner.withStore(
      cloud,
      (store) => work.engine.preview(store: store, setId: copy.setId, keys: keys),
    );
    if (preview != null) {
      await work.ports.prefs.setSeen(copy.setId);
      await refresh();
    }
    return preview;
  }

  /// Turns sync on with a new, empty copy in [cloud]. The patient has agreed;
  /// that is recorded with the date. Nothing syncs until a kind is chosen.
  Future<void> turnOn(StorageTarget cloud, {String? password}) => _working(cloud, (work, watch) async {
        await work.engine.agree(SyncPolicy.selfProfile);
        final people = await _mayTakePart(work);
        final addsNew = await work.ports.prefs.addsNewProfiles();
        await _startCopy(
          work,
          cloud,
          password: password,
          watch: watch,
          choices: (policy, edits) => policy.withPeople(edits, people, addsNew: addsNew),
        );
      });

  Future<void> _startCopy(
    _Work work,
    StorageTarget cloud, {
    required String? password,
    required SyncWatch watch,
    required SyncPolicy Function(SyncPolicy policy, PolicyEdits edits) choices,
    OwnSyncCopy? former,
    bool keepsKeyHere = false,
  }) async {
    final ownerTag = await backupOwnerTag(work.runner.userId);
    try {
      await work.runner.withStore(
        cloud,
        (store) => work.engine.startNew(
          cloud: cloud.id,
          store: store,
          ownerTag: ownerTag,
          password: password,
          watch: watch,
          choices: choices,
          replaces: former != null,
          keepsKeyHere: keepsKeyHere,
          keep: (setId, keys, account) async {
            await work.runner.keys.keep(setId, keys, onlyHere: keepsKeyHere);
            await work.owed.keepOwner(setId, ownerTag);
            // Both, wherever this breaks off: the one that is in use after it
            // stays, and the other goes. A former one that was never found
            // again may serve other phones.
            await work.owed.owe([
              (cloud: cloud, setId: setId, account: account),
              if (former?.account != null) former!,
            ]);
          },
        ),
      );
    } on SyncNotAnsweringException {
      // Tidied up later: now it would only be waited for again.
      rethrow;
    } on Object {
      await work.owed.retry();
      rethrow;
    }
    await work.owed.retry();
  }

  /// Whose data may sync, by their id in the cloud: everyone but the adults
  /// whose agreement was not confirmed. Whatever a screen asks for, nobody
  /// else is ever brought in.
  Future<Set<String>> _mayTakePart(_Work work) async {
    final agreed = (await work.engine.agreements()).keys.toSet();
    final ids = await work.engine.profileIds();
    final allowed = await Future.wait(
      ids.entries.map(
        (p) async => await mayOwnSync(work.db, p.key, agreed, now: work.ports.now()) ? p.value : null,
      ),
    );
    return allowed.nonNulls.toSet();
  }

  /// Joins [copy], after the patient said it is theirs and saw what will
  /// arrive and be sent. Without [waits] it is over once the copy is joined,
  /// and its first sync goes on by itself.
  Future<void> join(StorageTarget cloud, FoundCopy copy, SyncKeys keys, {bool waits = true}) async {
    await _working(cloud, (work, watch) async {
      await work.engine.agree(SyncPolicy.selfProfile);
      await work.runner.keys.keep(copy.setId, keys, onlyHere: copy.header?.keepsKeyHere);
      await work.owed.keepOwner(copy.setId, await backupOwnerTag(work.runner.userId));
      await work.engine.join(cloud: cloud.id, setId: copy.setId, account: copy.account, watch: watch);
      await work.ports.prefs.setJoined(copy.setId);
    });
    if (state.isStopped) return;
    if (waits) return syncOnWifi();
    unawaited(_quietly(syncOnWifi));
  }

  /// This phone lost the key, or never had it: [keys] opened the copy.
  Future<void> unlock(StorageTarget cloud, SyncKeys keys) async {
    final onlyHere = await _keepsKeyHere(cloud);
    await _mustWork.runner.keys.keep(state.clouds[cloud]!.setId, keys, onlyHere: onlyHere);
    await syncOnWifi();
  }

  /// Whether the key of the copy in use stays on each device; null when that
  /// cannot be told now.
  Future<bool?> _keepsKeyHere(StorageTarget cloud) async {
    try {
      return (await copyInUse(cloud))?.header?.keepsKeyHere;
    } on SyncStoreException {
      return null;
    }
  }

  /// A code that lets the patient's other phone open the copy in [cloud], for
  /// [kJoinCodeLasts]. Waits for a sync under way.
  Future<JoinCode> offerJoin(StorageTarget cloud) => _alone(() async {
        final work = _mustWork;
        final keys = await work.runner.keysIn(cloud, state.clouds[cloud]!.setId);
        if (keys == null) throw const SyncWrongKeyException();
        return work.runner.alone(
          () => work.runner.withStore(
            cloud,
            (store) => work.engine.offerJoin(cloud: cloud.id, store: store, keys: keys),
          ),
        );
      });

  /// The code that was shown opens nothing any more. False when that cannot be
  /// done now: Balsm refuses it once it is too old, and a later sync takes it
  /// out of the cloud.
  Future<bool> withdrawJoin(StorageTarget cloud) async {
    var isDone = false;
    await _quietly(
      () => _alone(() async {
        final work = _mustWork;
        await work.runner.alone(
          () => work.runner.withStore(cloud, (store) => work.engine.withdrawJoin(cloud: cloud.id, store: store)),
        );
        isDone = true;
      }),
    );
    return isDone;
  }

  /// The key of the copy [setId], from the [code] that the other phone shows.
  Future<SyncKeys> openWithCode(StorageTarget cloud, String setId, JoinCode code) =>
      _mustWork.runner.withStore(cloud, (store) => takeJoinOffer(store, setId: setId, code: code));

  /// The first object of the copy in use, to try a password on; null when it
  /// cannot be read now.
  Future<FoundCopy?> copyInUse(StorageTarget cloud) async {
    final setId = state.clouds[cloud]?.setId;
    final copies = await _mustWork.runner.withStore(cloud, findSyncedCopies);
    return copies.where((c) => c.setId == setId).firstOrNull;
  }

  /// "Start again": a new copy with a new key and the choices as they were.
  /// The former one stays in use until the new one is in the cloud; then it is
  /// deleted, now or as soon as the cloud can be reached. What only it has is
  /// brought here before; what cannot be is an [OwnSyncOnlyThereException],
  /// unless the patient said that it may go ([losesFiles]).
  ///
  /// [keepsKeyHere]: someone else may have one of the devices, so the new key
  /// is not shared through the patient's Apple or Google account. The others
  /// join with the password or a code. Once so, it stays so for the copies
  /// that take its place.
  Future<void> startAgain(
    StorageTarget cloud, {
    String? password,
    bool losesFiles = false,
    bool keepsKeyHere = false,
  }) async {
    if (!losesFiles) await _bringHere(cloud);
    await _working(cloud, (work, watch) async {
      final chosen = await work.engine.policyOf(cloud.id);
      final former = (await work.runner.copies())[cloud];
      final people = await _mayTakePart(work);
      final addsNew = await work.ports.prefs.addsNewProfiles();
      final wasOnlyHere = former != null && await work.ports.vault.isOnlyHere(former.setId);
      await _startCopy(
        work,
        cloud,
        password: password,
        watch: watch,
        former: former,
        keepsKeyHere: keepsKeyHere || wasOnlyHere,
        choices: (policy, edits) =>
            chosen == null ? policy.withPeople(edits, people, addsNew: addsNew) : policy.like(chosen, edits),
      );
      if (former == null) return;
      final now = (await work.runner.copies())[cloud]!.setId;
      await _inTurn(
        () async => work.moves.keep((await work.moves.all()).map((m) => m.renaming(former.setId, now))),
      );
      await work.owed.forget(former.setId, everywhere: true);
    });
    if (!state.isStopped) await syncOnWifi();
  }

  /// Long work that can be followed and stopped, with the clouds and the
  /// database to itself.
  Future<void> _working(StorageTarget cloud, Future<void> Function(_Work work, SyncWatch watch) body) =>
      _alone(() async {
        final work = _mustWork..isStopped = false;
        state = state.copyWith(isStopped: false).working(cloud);
        try {
          await work.runner.alone(() => body(work, _watchOf(work, cloud)));
        } finally {
          if (ref.mounted && !work.isEnded) {
            state = state.copyWith(isStopped: work.isStopped).working(null);
            await _keepSwitch(work);
            await refresh();
          }
        }
      });

  SyncWatch _watchOf(_Work work, StorageTarget cloud) => SyncWatch(
        isStopped: () => work.isStopped,
        isEnded: () => work.isEnded,
        onProgress: (progress) {
          if (ref.mounted && !work.isEnded) state = state.working(cloud, progress);
        },
        // Open screens show it now, not once every cloud is done.
        onNews: () {
          if (ref.mounted && !work.isEnded) ref.read(dataRevisionProvider.notifier).dataChanged();
        },
      );

  // Running.

  /// "Sync now", on any network. Also carries on after a stop.
  Future<void> syncNow() => _sync(isAsked: true, onAnyNetwork: true);

  /// After the patient chose or answered something: carries on after a stop,
  /// but on Wi-Fi unless mobile data is allowed.
  Future<void> syncOnWifi() => _sync(isAsked: true);

  /// A run of its own accord: on Wi-Fi unless mobile data is allowed, and not
  /// after the patient stopped it.
  Future<void> syncQuietly() => _quietly(() => _sync(isAsked: false));

  Future<void> _sync({required bool isAsked, bool onAnyNetwork = false}) => _alone(() async {
        final work = _work;
        if (work == null || work.isEnded || !state.isAllowed) return;
        if (work.isStopped && !isAsked) return;
        work.isStopped = false;
        state = state.copyWith(isStopped: false);
        Future<bool> run() => _run(work, waits: isAsked, onAnyNetwork: onAnyNetwork);
        // What was taken off a cloud is deleted there right away.
        if (!await run()) return;
        await _keepInOneCloud(work);
        if (await _finishMoves(work)) await run();
      });

  /// Gives whether it ran to its end.
  Future<bool> _run(_Work work, {required bool waits, required bool onAnyNetwork}) async {
    final results = await work.runner.run(
      waits: waits,
      onAnyNetwork: onAnyNetwork,
      watch: (cloud) => _watchOf(work, cloud),
    );
    if (!ref.mounted || work.isEnded) return false;
    state = state.working(null).copyWith(
          isStopped: work.isStopped,
          clouds: state.clouds.map((t, c) => MapEntry(t, results?[t] == null ? c : c.withResult(results![t]!))),
        );
    await refresh();
    return results != null && !work.isStopped && !work.isEnded && ref.mounted;
  }

  /// Takes what has arrived in its new cloud off the former one. "Arrived":
  /// the last run found nothing left to send or to fetch on either side, and
  /// a second, separate look at the new copy opens every item of this phone
  /// there. Until then both have it. Gives whether any was finished.
  Future<bool> _finishMoves(_Work work) async {
    final moves = await work.moves.all();
    if (moves.isEmpty) return false;
    final over = moves.where((m) => !_isStillMeant(m)).toSet();
    final arrived = <OwnSyncMove>[];
    await Future.forEach(moves.where((m) => !over.contains(m)), (move) async {
      if (await _hasArrived(work, move)) arrived.add(move);
    });
    if (work.isEnded || !ref.mounted) return false;
    // The patient may have chosen again meanwhile.
    return _inTurn(() async {
      await refresh();
      if (work.isEnded || !ref.mounted) return false;
      final now = await work.moves.all();
      over.addAll(now.where((m) => !_isStillMeant(m)));
      final done = now.where((m) => arrived.contains(m) && !over.contains(m)).toList();
      // First the choice, then the note of it: cut short in between, the
      // choice is made again, which changes nothing.
      await Future.forEach(done, (move) => _choosing(move.from.keys, move.kinds, move.profiles, isOn: false));
      await work.moves.keep(now.where((m) => !done.contains(m) && !over.contains(m)));
      await refresh();
      return done.isNotEmpty;
    });
  }

  /// Not when the new cloud was turned off for them, or either copy changed.
  bool _isStillMeant(OwnSyncMove move) {
    bool isInUse(MapEntry<StorageTarget, String> copy) => state.clouds[copy.key]?.setId == copy.value;
    final choices = OwnSyncChoices(state.copyWith(moves: const []), profiles: move.profiles);
    return move.to.isNotEmpty &&
        move.from.entries.every(isInUse) &&
        move.to.entries.every(isInUse) &&
        move.to.keys.every((cloud) => move.kinds.every((kind) => choices.inCloud(cloud, kind) == SyncSelection.on));
  }

  Future<bool> _hasArrived(_Work work, OwnSyncMove move) async {
    OwnSyncState now(StorageTarget cloud) => state.clouds[cloud]!.stateOf(
          (kind, profile) =>
              move.kinds.any((k) => k.name == kind) && (move.profiles.isEmpty || move.profiles.contains(profile)),
          isRunning: false,
          hasChanges: state.hasChanges,
        );
    // A full cloud takes nothing more, but what it has may well have been read.
    final isRead = move.from.keys.every(
      (c) => switch (now(c)) {
        OwnSyncState.synced => true,
        OwnSyncState.cloudFull => state.clouds[c]!.result?.hasRead ?? false,
        _ => false,
      },
    );
    if (!isRead || move.to.keys.any((c) => now(c) != OwnSyncState.synced)) return false;
    final looks = await Future.wait(
      move.to.entries.map((to) => _isAllThere(work, cloud: to.key, setId: to.value, kinds: move.kinds)),
    );
    return looks.every((isThere) => isThere);
  }

  Future<bool> _isAllThere(
    _Work work, {
    required StorageTarget cloud,
    required String setId,
    required Set<SyncKind> kinds,
  }) async {
    final keys = await work.runner.keysIn(cloud, setId);
    if (keys == null) return false;
    try {
      final look = await work.runner.withStore(
        cloud,
        (store) => work.engine.preview(store: store, setId: setId, keys: keys),
      );
      return look != null && kinds.every((kind) => (look.leaving[kind] ?? 0) == 0);
    } on SyncStoreException {
      return false;
    }
  }

  /// Stops the work under way. What was done stays; "Sync now" carries on.
  void stop() {
    _work?.isStopped = true;
    state = state.copyWith(isStopped: true);
  }

  /// Whether something waits to be sent.
  Future<bool> hasChanges() async {
    final work = _work;
    if (work == null) return false;
    final changed = await work.engine.hasChanges();
    if (ref.mounted && !work.isEnded && state.hasChanges != changed) state = state.copyWith(hasChanges: changed);
    return changed;
  }

  // Choices.

  /// Turns [kinds] on or off in each of [clouds], for [profiles] (ids in the
  /// cloud; empty means "All profiles"), and syncs. On in one and off in
  /// another is a move: off waits until the new one has everything.
  Future<void> choose(
    Map<StorageTarget, bool> clouds,
    Iterable<SyncKind> kinds, {
    Set<String> profiles = const {},
  }) async {
    // What is in one cloud at a time goes its own way, for the whole account.
    final jobs = [
      (clouds: clouds, kinds: kinds.where((k) => !k.isInOneCloud).toSet(), profiles: profiles),
      ...kinds.where((k) => k.isInOneCloud).map(
            (k) => (
              clouds: OwnSyncChoices(state).inOneCloud(clouds, k, isAlone: kinds.length == 1),
              kinds: {k},
              profiles: const <String>{},
            ),
          ),
    ].where((job) => job.kinds.isNotEmpty && job.clouds.isNotEmpty).toList();
    _mustHaveRead(jobs.expand((job) => job.clouds.keys));
    _choices++;
    await _inTurn(() async {
      await Future.forEach(jobs, (job) => _chooseIn(job.clouds, job.kinds, job.profiles));
      final forAll = kinds.where((k) => k.isInOneCloud);
      if (forAll.isEmpty) return;
      await _editChoices(
        state.clouds.keys,
        (_, policy, edits) => forAll.fold(policy, (all, kind) => all.withoutOwnChoices(edits, kind)),
      );
    });
    await syncOnWifi();
  }

  Future<void> _chooseIn(Map<StorageTarget, bool> clouds, Set<SyncKind> kinds, Set<String> profiles) async {
    final work = _mustWork;
    final on = clouds.keys.where((cloud) => clouds[cloud]!).toSet();
    final off = clouds.keys.toSet().difference(on);
    Map<StorageTarget, String> copies(Set<StorageTarget> of) => {
          for (final cloud in of)
            if (state.clouds[cloud]?.setId case final setId?) cloud: setId,
        };
    final isMove = on.isNotEmpty && off.isNotEmpty;
    // Noted first: cut short before anything is on in the new cloud, there
    // is nothing to move, and the note goes.
    await work.moves.keep([
      ...await _movesWithout(kinds, profiles, clouds.keys),
      if (isMove) OwnSyncMove(kinds: kinds, profiles: profiles, from: copies(off), to: copies(on)),
    ]);
    await _choosing(on, kinds, profiles, isOn: true);
    if (!isMove) await _choosing(off, kinds, profiles, isOn: false);
  }

  /// Two devices may each have chosen another cloud, or a cloud came with its
  /// own choices: what is in one cloud at a time then moves to the one chosen
  /// last. Every device finds the same one.
  Future<void> _keepInOneCloud(_Work work) => _inTurn(() async {
        final policies = state.clouds.map((cloud, c) => MapEntry(cloud, c.policy));
        final found = SyncKind.choices.where((k) => k.isInOneCloud).expand((k) => movesToOneCloud(policies, k));
        if (found.isEmpty) return;
        final moves = await work.moves.all();
        String setOf(StorageTarget cloud) => state.clouds[cloud]!.setId;
        final added = found
            .map(
              (m) => OwnSyncMove(
                kinds: {m.kind},
                profiles: m.profiles,
                from: {for (final cloud in m.from) cloud: setOf(cloud)},
                to: {m.to: setOf(m.to)},
              ),
            )
            // On its way already, by the patient's own choice.
            .where((m) => !moves.any((old) => old.kinds.containsAll(m.kinds) && setEquals(old.profiles, m.profiles)));
        if (added.isEmpty) return;
        await work.moves.keep([...moves, ...added]);
        await refresh();
      });

  /// Until a copy that was joined is read, what is chosen in it is not known,
  /// and a choice would be lost without a word.
  void _mustHaveRead(Iterable<StorageTarget> clouds) {
    if (clouds.map((c) => state.clouds[c]).nonNulls.any((c) => c.policy == null)) {
      throw StateError('the choices were not read yet');
    }
  }

  /// The moves under way, without what is chosen again.
  Future<Iterable<OwnSyncMove>> _movesWithout(
    Iterable<SyncKind> kinds,
    Set<String> profiles,
    Iterable<StorageTarget> clouds,
  ) async =>
      (await _mustWork.moves.all()).expand((m) => m.except(kinds.toSet(), profiles, clouds.toSet()));

  Future<void> _choosing(
    Iterable<StorageTarget> clouds,
    Iterable<SyncKind> kinds,
    Set<String> profiles, {
    required bool isOn,
  }) async {
    final mayTakePart = await _mayTakePart(_mustWork);
    await _editChoices(
      clouds,
      (_, policy, edits) =>
          policy.choosing(edits, kinds: kinds, profiles: profiles, mayTakePart: mayTakePart, isOn: isOn),
    );
  }

  /// "Use the same as all profiles", in every cloud.
  Future<void> followAll(Iterable<SyncKind> kinds, Set<String> profiles) async {
    final work = _mustWork;
    // One that cannot be read now does not hold up the others: there the own
    // choice still shows once it is read.
    _mustHaveRead(state.clouds.values.any((c) => c.policy != null) ? const [] : state.clouds.keys);
    _choices++;
    final mayTakePart = await _mayTakePart(work);
    final isChanged = await _inTurn(() async {
      await work.moves.keep(await _movesWithout(kinds, profiles, state.clouds.keys));
      return _editChoices(
        state.clouds.keys,
        (_, policy, edits) => policy.followingAll(edits, kinds: kinds, profiles: profiles, mayTakePart: mayTakePart),
      );
    });
    if (isChanged) await syncOnWifi();
  }

  /// "Add new profiles automatically". Kept for clouds set up later, too.
  Future<void> addNewProfiles({required bool isOn}) async {
    await _mustWork.ports.prefs.setAddsNewProfiles(isOn);
    await _changeChoices(state.clouds.keys, (_, policy, edits) => edits.newProfiles(policy, isOn: isOn));
  }

  /// The patient says that [profile], an adult they look after, agrees.
  /// Recorded once, with the date; with [follows] they follow "All profiles"
  /// from then on, and without it a choice for them has to be made next.
  Future<void> agreeFor(String profile, {bool follows = true}) async {
    await _mustWork.engine.agree(profile);
    if (!follows) return refresh();
    final inCloud = state.profileIds[profile] ?? profile;
    await _changeChoices(state.clouds.keys, (_, policy, edits) => edits.member(policy, inCloud, isOn: true));
  }

  Future<void> _changeChoices(
    Iterable<StorageTarget> clouds,
    SyncPolicy Function(StorageTarget cloud, SyncPolicy policy, PolicyEdits edits) change,
  ) async {
    if (await _editChoices(clouds, change)) await syncOnWifi();
  }

  /// Without syncing yet. False when there was nothing to change.
  Future<bool> _editChoices(
    Iterable<StorageTarget> clouds,
    SyncPolicy Function(StorageTarget cloud, SyncPolicy policy, PolicyEdits edits) change,
  ) async {
    final work = _mustWork;
    final readable = clouds.where((c) => state.clouds[c]?.policy != null).toList();
    await Future.forEach(readable, (cloud) async {
      await work.engine.updatePolicy(cloud.id, (policy, edits) => change(cloud, policy, edits));
      await work.ports.prefs.setDue(state.clouds[cloud]!.setId);
    });
    await refresh();
    return readable.isNotEmpty;
  }

  // "Same person?", "Were these deleted on purpose?", "Changed on two phones"

  /// [cloudProfile] is [localProfile] here, or nobody yet (null). Throws
  /// [OwnSyncProfileInUseException].
  Future<void> samePerson(String cloudProfile, String? localProfile) => _answering(
        (engine) =>
            localProfile == null ? engine.addProfile(cloudProfile) : engine.linkProfile(cloudProfile, localProfile),
      );

  Future<void> answerPaused(({String kind, String profile, int missing}) paused, {required bool onPurpose}) =>
      _answering((engine) => engine.answerPaused(kind: paused.kind, profile: paused.profile, onPurpose: onPurpose));

  /// Throws [OwnSyncChangedMeanwhileException].
  Future<void> answerReview(SyncReview review, Map<String, ReviewVersion> use) =>
      _deciding((engine) => engine.answerReview(review, use: use));

  /// Throws [OwnSyncChangedMeanwhileException].
  Future<void> answerDeletion(SyncReview review, {required bool keep}) =>
      _deciding((engine) => engine.answerDeletion(review, keep: keep));

  /// The question as it is now is shown before the patient is told that the
  /// answer did not count.
  Future<void> _deciding(Future<bool> Function(OwnSyncEngine engine) decide) async {
    var isDecided = false;
    await _answering((engine) async => isDecided = await decide(engine));
    if (!isDecided) throw const OwnSyncChangedMeanwhileException();
  }

  Future<void> _answering(Future<void> Function(OwnSyncEngine engine) body) async {
    await body(_mustWork.engine);
    if (!ref.mounted) return;
    ref.read(dataRevisionProvider.notifier).dataChanged();
    await refresh();
    unawaited(syncQuietly());
  }

  /// Two accounts became one, and the patient has seen the choices again.
  Future<void> carryOn() async {
    await _mustWork.engine.resume();
    await syncOnWifi();
  }

  /// Whether a copy noted for deletion by an earlier installation may go.
  Future<void> answerLeftBehind(OwnSyncCopy copy, {required bool deletes}) async {
    final work = _mustWork;
    await _alone(() async {
      if (!deletes) return work.owed.leave(copy.setId);
      await work.owed.owe([copy]);
      await work.runner.alone(work.owed.retry);
    });
    await refresh();
  }

  // Ending. Works with the flag off.

  /// Syncs, and throws when something is still only in the copy in [cloud].
  /// Why the cloud cannot be used is thrown as itself. A copy that is gone, or
  /// that is not deleted because nobody knows where it is, has nothing to lose.
  Future<void> _bringHere(StorageTarget cloud) async {
    await syncOnWifi();
    final result = state.isAllowed && !state.isStopped ? state.clouds[cloud]?.result : null;
    switch (result?.state) {
      case OwnSyncState.copyGone || OwnSyncState.notFoundHere:
        return;
      case OwnSyncState.offline:
        throw const SyncOfflineException();
      case OwnSyncState.signedOut:
        throw const SyncSignedOutException();
      case OwnSyncState.notAnswering:
        throw const SyncNotAnsweringException();
      case _:
        await _checkFiles(cloud, isAllRead: result?.hasRead ?? false);
    }
  }

  Future<void> _checkFiles(StorageTarget cloud, {bool isAllRead = true}) async {
    final work = _mustWork;
    final copies = (await work.runner.copies()).values;
    final keys = await Future.wait(copies.map((c) async => (c.cloud.id, await work.runner.keysIn(c.cloud, c.setId))));
    final files = await work.engine.filesOnlyIn(
      cloud.id,
      keys: {
        for (final (id, key) in keys)
          if (key != null) id: key,
      },
    );
    if (files.isNotEmpty || !isAllRead) throw OwnSyncOnlyThereException(files: files.length, isAllRead: isAllRead);
  }

  /// "Stop on this phone": the copy stays for the other phones. This one can
  /// get no more files from it, so those that are only there are said first
  /// ([OwnSyncOnlyThereException]).
  Future<void> stopHere(StorageTarget cloud, {bool losesFiles = false}) async {
    if (!losesFiles && state.clouds[cloud]?.result?.state != OwnSyncState.copyGone) await _checkFiles(cloud);
    final work = _mustWork..isStopped = true;
    final setId = state.clouds[cloud]?.setId;
    await _dropMovesTo(cloud);
    await _alone(() => work.engine.stopHere(cloud.id));
    if (setId != null) await work.owed.leave(setId, owner: await backupOwnerTag(work.runner.userId));
    await _ended(work);
  }

  /// "Delete the copy for all my phones". What only it has is brought here
  /// before, as for [startAgain].
  Future<void> deleteCopy(StorageTarget cloud, {bool losesFiles = false}) async {
    final work = _mustWork;
    final setId = state.clouds[cloud]?.setId;
    if (setId == null) return;
    // Before anything is waited for: a sync under way would end the move.
    final choices = _choices;
    final dropped = await _dropMovesTo(cloud);
    try {
      if (!losesFiles) await _bringHere(cloud);
      await _working(cloud, (work, _) async {
        await work.runner.withStore(cloud, (store) => work.engine.deleteCopy(cloud: cloud.id, store: store));
        await work.owed.forget(setId, everywhere: true);
      });
    } on Object {
      await _takeUp(dropped, choices: choices);
      rethrow;
    }
    await _ended(work);
  }

  /// What was on its way to [cloud] stays where it was, too: that cloud is
  /// about to go.
  Future<Iterable<OwnSyncMove>> _dropMovesTo(StorageTarget cloud) => _inTurn(() async {
        final moves = _mustWork.moves;
        final all = await moves.all();
        await moves.keep(all.where((m) => !m.to.containsKey(cloud)));
        return all.where((m) => m.to.containsKey(cloud)).toList();
      });

  /// The cloud did not go after all: the moves to it go on, unless the
  /// patient chose something since ([choices] were made before).
  Future<void> _takeUp(Iterable<OwnSyncMove> dropped, {required int choices}) => _inTurn(() async {
        final work = _work;
        if (work == null || work.isEnded || choices != _choices) return;
        await work.moves.keep([...await work.moves.all(), ...dropped]);
        await refresh();
      });

  Future<void> _ended(_Work work) async {
    work.isStopped = false;
    await _keepSwitch(work);
    await refresh();
  }

  Future<void> _keepSwitch(_Work work) async {
    final isOn = (await work.runner.copies()).isNotEmpty;
    if (await work.ports.prefs.isOn() == isOn) return;
    await work.ports.prefs.setOn(isOn);
    await work.ports.onSwitched();
  }

  /// The backup's password was set or changed: it opens the synced copies too
  /// from the next run on.
  Future<void> passwordChanged(String password) => _quietly(() async {
        final work = _work;
        if (work == null) return;
        await Future.forEach(
          (await work.runner.copies()).values,
          (copy) async {
            final keys = await work.runner.keysIn(copy.cloud, copy.setId);
            if (keys != null) await work.owed.changePassword(copy.setId, keys, password);
          },
        );
        unawaited(syncQuietly());
      });
}

/// [endOwnSyncOf] for the app's own database. Does nothing where sync cannot
/// run.
final endOwnSyncProvider = Provider<Future<void> Function(String userId, {required bool deletesCopies})>(
  (ref) => (userId, {required deletesCopies}) async {
    final ports = ref.read(ownSyncPortsProvider);
    if (ports == null) return;
    // The run under way would write again what is deleted here.
    ref.read(ownSyncProvider.notifier).stop();
    await endOwnSyncOf(userId, db: ref.read(appDatabaseProvider), ports: ports, deletesCopies: deletesCopies);
    if (ref.mounted) await ref.read(ownSyncProvider.notifier).refresh();
  },
);

/// Ends sync for an account that leaves this phone or is deleted, whoever is
/// signed in. The rows of the account may be gone right after.
///
/// [deletesCopies]: the synced copies go as well. That is noted before sync
/// ends, and a cloud that cannot be reached now is tried again later
/// ([OwnSyncOwed.retry]).
Future<void> endOwnSyncOf(
  String userId, {
  required GeneratedDatabase db,
  required OwnSyncPorts ports,
  required bool deletesCopies,
}) async {
  final engine = ownSyncEngineFor(
    db,
    userId: userId,
    allowed: () => false,
    files: ports.filePlace,
    now: ports.now,
    storage: ports.tokens,
  );
  final runner = OwnSyncRunner(db: db, engine: engine, ports: ports, userId: userId);
  final copies = await runner.copies();
  if (copies.isEmpty) return;
  final owed = runner.owed;
  Future<void> note() async => deletesCopies ? owed.owe(copies.values) : null;
  Future<void> stop() async {
    await note();
    await Future.forEach(copies.keys, (cloud) => engine.stopHere(cloud.id));
    // A run elsewhere may have dropped it while the copy was in use.
    await note();
  }

  try {
    await runner.alone(() async {
      await stop();
      if (deletesCopies) await owed.retry();
    });
  } on OwnSyncBusyException {
    // The account goes whatever else is running. What that still writes is
    // deleted with the rest later.
    await stop();
  }
  await OwnSyncMoves(ports.tokens, userId).keep(const []);
  await ports.prefs.setOn(false);
  await ports.onSwitched();
  final owner = await backupOwnerTag(userId);
  await Future.forEach(
    copies.values,
    (copy) =>
        deletesCopies ? owed.forget(copy.setId, owner: owner, everywhere: true) : owed.leave(copy.setId, owner: owner),
  );
}
