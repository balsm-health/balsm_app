import 'package:collection/collection.dart';
import 'package:drift/drift.dart';

import '../../data_source/phone_full.dart';
import '../clock/sync_stamp.dart';
import '../crypto/sync_envelope.dart';
import '../crypto/sync_exceptions.dart';
import '../crypto/sync_keys.dart';
import '../crypto/sync_set_header.dart';
import '../merge/item_merge.dart';
import '../merge/item_state.dart';
import '../model/sync_entity.dart';
import '../model/sync_kind.dart';
import '../model/sync_table_map.dart';
import '../policy/sync_policy.dart';
import '../status/record_clouds.dart';
import '../status/scope_status.dart';
import '../store/sync_store.dart';
import '../track/change_capture.dart';
import '../track/cloud_ids.dart';
import '../track/file_refs.dart';
import '../track/item_rows.dart';
import '../track/item_states.dart';
import 'cloud_objects.dart';
import 'copy_header.dart';
import 'in_turn.dart';
import 'removed_rows.dart';
import 'sync_accounts.dart';
import 'sync_apply.dart';
import 'sync_body.dart';
import 'sync_files.dart';
import 'sync_run_result.dart';
import 'sync_watch.dart';

/// One run against one cloud: read the choices, read what changed, merge,
/// write back, tidy up. It may stop anywhere; the next run carries on.
///
/// Reading comes first and can fail without a trace: nothing is written to
/// the phone or the cloud until everything to be merged has been opened.
class SyncRun {
  SyncRun({
    required GeneratedDatabase db,
    required String userId,
    required this.cloud,
    required SyncStore store,
    required this.keys,
    required this.now,
    required this.kinds,
    required this.mayAddProfile,
    required this.mustAgree,
    required this.hasLooked,
    this.place,
    this.mayTransfer = _always,
    this.watch = const SyncWatch(),
  })  : _db = db,
        _userId = userId,
        _store = store,
        _accounts = SyncAccounts(db, userId),
        _states = ItemStates(db, userId),
        _rows = ItemRows(db, userId),
        _capture = ChangeCapture(db, userId);

  final GeneratedDatabase _db;
  final String _userId;
  final String cloud;
  final SyncStore _store;
  final SyncKeys keys;
  final DateTime Function() now;

  /// The kinds that sync in this version of the app.
  final Set<SyncKind> kinds;
  final Future<bool> Function(String localProfile) mayAddProfile;
  final Future<bool> Function(String localProfile) mustAgree;

  /// Every item was compared a moment ago.
  final bool hasLooked;
  final SyncWatch watch;

  /// Null where files cannot be read: then only the items sync, and nothing
  /// is said of their files.
  final SyncFilePlace? place;

  /// Whether a file may be sent or fetched now.
  final Future<bool> Function() mayTransfer;
  static Future<bool> _always() async => true;
  final SyncAccounts _accounts;
  final ItemStates _states;
  late final SentChanges _sent = SentChanges(_db, _userId, cloud);
  final ItemRows _rows;
  final ChangeCapture _capture;

  late final SyncEnvelope _envelope = SyncEnvelope(keys);
  late CloudObjects _objects;
  late final SyncFiles? _files = place == null
      ? null
      : SyncFiles(
          _db,
          _userId,
          place!,
          cloud: cloud,
          store: _store,
          keys: keys,
          objects: _objects,
          now: now,
          watch: watch,
          mayTransfer: mayTransfer,
        );

  /// Contents of files that are not in the cloud yet: no item may name one.
  Set<String> _unsent = const {};
  late ClockCorrection _correction;
  late String _phone;

  /// What this run read of the items that are part of a row.
  Map<ItemKey, List<StoredItem>> _halves = const {};

  /// Set when something changed under the run: there is more to do.
  bool _isBehind = false;

  /// Set when the cloud had no room for something. What is in it can still be
  /// read and removed, so the run goes on.
  bool _isFull = false;

  Future<SyncRunResult> call() async {
    final copy = await _accounts.copyIn(cloud);
    if (copy == null) return const SyncRunResult(state: OwnSyncState.off);
    if (await _accounts.isPaused()) return _all(OwnSyncState.pausedAccount, copy.policy);
    try {
      return await _run(copy);
    } on SyncStoppedException {
      return _all(OwnSyncState.notSyncedYet, (await _accounts.copyIn(cloud))?.policy);
    } on SyncTooNewException {
      return _all(OwnSyncState.appTooOld, copy.policy);
    } on SyncWrongKeyException {
      return _all(OwnSyncState.needsPassword, copy.policy);
    } on SyncStoreException catch (e) {
      return _all(
        switch (e) {
          SyncOfflineException() => OwnSyncState.offline,
          SyncSignedOutException() => OwnSyncState.signedOut,
          SyncOtherAccountException() => OwnSyncState.otherAccount,
          SyncNotAnsweringException() => OwnSyncState.notAnswering,
          SyncStoreFullException() => OwnSyncState.cloudFull,
          SyncStoreFailedException() => OwnSyncState.failed,
        },
        (await _accounts.copyIn(cloud))?.policy,
      );
    } on Object catch (e) {
      final left = await _accounts.copyIn(cloud);
      // Signed out, or sync was ended, while the run was under way.
      if (left == null) return const SyncRunResult(state: OwnSyncState.off);
      return _all(
        isPhoneFull(e) ? OwnSyncState.phoneFull : OwnSyncState.failed,
        left.policy,
        error: e.runtimeType,
      );
    }
  }

  Future<SyncRunResult> _run(SyncedCopy copy) async {
    _phone = await _accounts.phoneId();
    final (:time, :isKnown) = await _cloudTime();
    final cloudTime = time;
    if (!await _isItsAccount(copy)) {
      // Before the account was kept: the copy is in another one, or deleted.
      return _all(copy.account == null ? OwnSyncState.notFoundHere : OwnSyncState.otherAccount, copy.policy);
    }
    _correction = ClockCorrection.between(phone: now(), cloud: cloudTime);
    if (isKnown) await _accounts.keepClock(_correction);
    _objects = CloudObjects(_db, _store, userId: _userId, cloud: cloud, setId: copy.setId);
    // Read again: taking a new phone id forgets where the last look ended.
    final current = (await _accounts.copyIn(cloud))!;
    final listed = await _objects.refresh(current.cursor, cloudTime: cloudTime, relist: current.mustRelist(cloudTime));
    switch (await _findHeader((await _accounts.copyIn(cloud))!, listed, cloudTime: isKnown ? cloudTime : null)) {
      case _Header.opened:
        if (isKnown) {
          await _fits(CopyHeader(_db, _store, userId: _userId, cloud: cloud, setId: copy.setId).dropFormerOffer);
          await _objects.removeFormerHeaders(cloudTime: cloudTime);
          await _objects.removeOffers(cloudTime: cloudTime);
        }
      case _Header.notYet:
        return _all(OwnSyncState.notSyncedYet, copy.policy);
      case _Header.gone:
        await _removeLeftovers();
        return _all(OwnSyncState.copyGone, copy.policy);
    }

    final before = copy.policy;
    final policy = await _readPolicy();
    if (policy == null) return _all(OwnSyncState.notSyncedYet, before);
    final supported = policy.scopes.where((s) => _supports(s.kind)).toSet();
    final waiting = await _waitingToAgree(policy);
    final scopes = supported.where((s) => !waiting.contains(s.profile)).toSet();
    final tags = await _tagsOf(scopes);
    final paused = await _capture.paused();
    bool isPaused(SyncScope s) => paused.contains((kind: s.kind, profile: s.profile));
    // What was turned off is read once more before it goes: another phone may
    // have sent something there that no other place has.
    final leaving = await _tagsOf(
      policy.formerScopes.where((s) => _supports(s.kind) && !waiting.contains(s.profile)).toSet(),
    );
    final toRead = Map.fromEntries([...tags.entries, ...leaving.entries].where((t) => !isPaused(t.value.scope)));
    final (:opened, :damaged, :unread) = await _open(
      toRead,
      on: scopes.where((s) => !isPaused(s)).map((s) => (kind: s.kind, profile: s.profile)).toSet(),
    );

    var isPolicySent = await _fits(() => _writePolicy(policy));
    await _files?.learn(scopes.map((s) => s.kind).toSet());
    final Set<String> unknown;
    try {
      unknown = await _merge(opened);
    } finally {
      // Stopped half-way, some of it is there too.
      if (opened.isNotEmpty) watch.onNews?.call();
    }
    KindOfProfile kindOf(SyncScope s) => (kind: s.kind, profile: s.profile);
    final notRead = unread.map((o) => o.name).toSet();
    // Whatever may name a file was read and understood.
    Future<bool> isAllRead() async =>
        supported.length == policy.scopes.length &&
        waiting.isEmpty &&
        (await _capture.paused()).isEmpty &&
        damaged.isEmpty &&
        unread.isEmpty &&
        unknown.isEmpty &&
        !_isBehind;
    Future<void> removeUnwanted() async {
      if (await isAllRead()) await _files?.removeUnwanted(await _files.wanted(policy.scopes.map(kindOf).toSet()));
    }

    if (_isFull) {
      // Room first: what was turned off, then the choice that says so.
      await _removeFormer(policy, except: notRead);
      await removeUnwanted();
      _isFull = false;
      isPolicySent = isPolicySent || await _fits(() => _writePolicy(policy));
    }
    final nowPaused = await _capture.paused();
    final mine = tags.entries
        .where((t) => !nowPaused.contains((kind: t.value.scope.kind, profile: t.value.scope.profile)))
        .toList();
    // Without the choices nothing may be sent.
    Future<void> write() => inTurn(mine.indexed, (t) async {
          final (index, MapEntry(key: tag, value: bucket)) = t;
          await watch.report(SyncStep.sending, index, mine.length);
          if (isPolicySent && !_isFull) await _fits(() => _writeBucket(bucket.scope, bucket.index, tag));
        });
    final files = _files;
    final active = mine.map((t) => kindOf(t.value.scope)).toSet();
    final wanted = await files?.wanted(active) ?? const [];
    final toSend = await files?.toSend(wanted) ?? const [];
    _unsent = toSend.map((f) => f.hash).toSet();
    await _sent.keepOnly(policy.scopes);
    // What can be read at once goes first, then the files, then what names them.
    await write();
    if (files != null && toSend.isNotEmpty && isPolicySent && !_isFull) {
      await _fits(() => files.send(toSend));
      _unsent = (await files.toSend(wanted)).map((f) => f.hash).toSet();
      await write();
    }
    await _removeFormer(policy, except: notRead);
    // Fetched first: what is here then may go.
    await files?.fetch(wanted);
    await files?.noteNowhere();
    await removeUnwanted();

    final stale = await _staleScopes(tags);
    if (isKnown && await isAllRead()) await _removeOrphans(policy, cloudTime: cloudTime);
    final left = await files?.left(await files.wanted(active));
    bool isChoice(SyncScope s) => SyncKind.tryParse(s.kind)?.isChoice ?? true;
    bool isSending(SyncScope s) => left?.toSend.contains(kindOf(s)) ?? false;
    final refused = await _states.refused();
    final asking = supported
        .where((s) => waiting.contains(s.profile) && isChoice(s))
        .map((s) => _status(s, OwnSyncState.needsAgreement));
    final states = scopes.where(isChoice).map(
          (s) => _status(
            s,
            nowPaused.contains((kind: s.kind, profile: s.profile))
                ? OwnSyncState.pausedDeletions
                : damaged.any((o) => tags[o.tag]?.scope == s)
                    ? OwnSyncState.failed
                    : _isBehind || unread.isNotEmpty || unknown.contains(s.profile)
                        ? OwnSyncState.notSyncedYet
                        // What names a file waits for it: that is said as such.
                        : stale.contains(s) && (_isFull || !isSending(s))
                            ? (_isFull ? OwnSyncState.cloudFull : OwnSyncState.notSyncedYet)
                            : refused.contains((kind: s.kind, profile: s.profile))
                                ? OwnSyncState.someNotStored
                                : isSending(s)
                                    ? OwnSyncState.filesUploading
                                    : left?.notHere.contains(kindOf(s)) ?? false
                                        ? OwnSyncState.filesNotHere
                                        : OwnSyncState.synced,
          ),
        );
    final turnedOff = _turnedOffElsewhere(before, policy);
    final kept = await _keptFor(policy);
    final all = [
      ...states,
      ...asking,
      ...kept.map((s) => _status(s, OwnSyncState.waitingToRemove)),
      ...turnedOff.whereNot(kept.contains).map((s) => _status(s, OwnSyncState.turnedOffElsewhere)),
    ];
    final isDamaged = damaged.isNotEmpty;
    final worst = isDamaged && !states.any((s) => s.state.index <= OwnSyncState.failed.index)
        ? OwnSyncState.failed
        : ScopeStatus.mostUrgent([...states, ...asking])?.state ?? OwnSyncState.off;
    final isSynced = !isDamaged && states.isNotEmpty && states.every((s) => _isDone(s.state));
    return SyncRunResult(
      state: worst,
      scopes: all,
      unknownProfiles: unknown.toList(),
      hasNews: opened.isNotEmpty,
      hasRead: !isDamaged && unread.isEmpty && unknown.isEmpty,
      syncedAt: isSynced ? _correction.apply(now()) : null,
    );
  }

  /// No item is left to send or to fetch. A file may be: the state says so.
  static bool _isDone(OwnSyncState state) => const {
        OwnSyncState.synced,
        OwnSyncState.someNotStored,
        OwnSyncState.filesUploading,
        OwnSyncState.filesNotHere,
      }.contains(state);

  /// The time in the cloud. iCloud tells it only by what it stores; when it
  /// is full, the time is this phone's, as far as that was off when it was
  /// last known. That is enough to read and to remove by.
  Future<({DateTime time, bool isKnown})> _cloudTime() async {
    try {
      return (time: await _store.serverTime(), isKnown: true);
    } on SyncStoreFullException {
      _isFull = true;
      return (time: await _accounts.cloudTime(now()), isKnown: false);
    }
  }

  /// Whether there was room for what [write] stores.
  Future<bool> _fits(Future<void> Function() write) async {
    try {
      await write();
      return true;
    } on SyncStoreFullException {
      _isFull = true;
      return false;
    }
  }

  /// Those who take part and have to agree first, by their id in the cloud.
  Future<Set<String>> _waitingToAgree(SyncPolicy policy) async {
    final ids = await CloudIds.load(_db, _userId);
    final unasked = ids.profiles.where((p) {
      final id = ids.profileOut(p)!;
      return id != SyncPolicy.selfProfile && policy.takesPart(id) && !policy.members[id]!.hasAgreed;
    });
    final waiting = await inTurn(unasked, (p) async => await mustAgree(p) ? ids.profileOut(p) : null);
    return waiting.nonNulls.toSet();
  }

  /// Whether the phone is signed in to the account that has [copy]. Before
  /// that was kept, only finding the copy tells, and it is kept then.
  Future<bool> _isItsAccount(SyncedCopy copy) async {
    final account = await _store.accountId();
    if (copy.account != null) return copy.account == account;
    final isHere = (await _store.headers()).any((h) => h.setId == copy.setId);
    if (isHere) await _accounts.keepAccount(cloud, account);
    return isHere;
  }

  bool _supports(String kind) => switch (SyncKind.tryParse(kind)) {
        final known? => !known.isChoice || kinds.contains(known),
        null => false,
      };

  /// Whether the copy is still there. Throws when [keys] do not open it.
  /// Without the cloud's own time nothing is concluded from how long it was
  /// missing.
  Future<_Header> _findHeader(SyncedCopy copy, ListedHeader listed, {required DateTime? cloudTime}) async {
    final headers = await _objects.tagged(SyncSetHeader.tag);
    // One that was replaced is named as removed while the new one is there.
    final isSure = listed != ListedHeader.leftOut && copy.missingSince == null;
    if (isSure && headers.any((h) => h.isMerged)) return _Header.opened;
    if (headers.every((h) => h.isMerged)) return _missingHeader(copy, listed, cloudTime: cloudTime);
    final read = (await inTurn(headers, (h) async {
      final bytes = await _objects.bytesOf(h);
      return bytes == null ? null : (object: h, isOpened: await SyncSetHeader.decode(bytes).isOpenedBy(keys));
    }))
        .nonNulls
        .toList();
    final mine = read.where((h) => h.isOpened).firstOrNull;
    if (read.isNotEmpty && mine == null) throw const SyncWrongKeyException();
    // Listed, but it cannot be read just now.
    if (mine == null) return _Header.notYet;
    await _objects.markMerged(mine.object, content: '');
    await _accounts.setSeen(cloud, header: mine.object.name);
    return _Header.opened;
  }

  /// No listing shows the header. It is gone only when a listing named it as
  /// removed, or when the cloud has none twice, in runs far enough apart for
  /// one that lags to have caught up. Until then nothing is deleted.
  Future<_Header> _missingHeader(SyncedCopy copy, ListedHeader listed, {required DateTime? cloudTime}) async {
    if (!copy.wasSeen) return _Header.notYet;
    if (listed == ListedHeader.removed || copy.isGone) {
      await _accounts.setGone(cloud);
      return _Header.gone;
    }
    final name = copy.header;
    if (name == null) return _Header.notYet;
    final bytes = await _store.get(copy.setId, name);
    if (bytes != null) {
      if (!await SyncSetHeader.decode(bytes).isOpenedBy(keys)) throw const SyncWrongKeyException();
      await _accounts.setSeen(cloud, header: name);
      return _Header.opened;
    }
    if (cloudTime == null) return _Header.notYet;
    final since = copy.missingSince;
    if (since == null) await _accounts.setMissing(cloud, since: cloudTime);
    if (since == null || cloudTime.difference(since) < listingDelay) return _Header.notYet;
    await _accounts.setGone(cloud);
    return _Header.gone;
  }

  /// The copy was deleted for all phones, maybe while this one was writing to
  /// it: what is still there of what this phone wrote or has read goes too.
  /// Anything it never read is left alone.
  Future<void> _removeLeftovers() async {
    await inTurn((await _objects.all()).where((o) => o.isMerged), _objects.remove);
  }

  // The choice list.

  /// The cloud's choices and this phone's as one. Null when neither has any,
  /// or part of the cloud's cannot be read just now: without them nothing may
  /// be sent.
  Future<SyncPolicy?> _readPolicy() async {
    final tag = await keys.tagOf(SyncBody.policyBucket);
    final (:opened, :damaged, :unread) = await _open({tag: null});
    if (damaged.isNotEmpty) throw const SyncStoreFailedException();
    if (unread.isNotEmpty) return null;
    final read = opened
        .map(
          (o) => (object: o.object, body: o.body, policy: SyncBody.policyFrom(o.body, writtenAt: o.object.createdAt)),
        )
        .toList();
    final ids = await CloudIds.load(_db, _userId);
    final asked = await inTurn(
      ids.profiles,
      (p) async => (profile: ids.profileOut(p)!, isAllowed: await mayAddProfile(p)),
    );
    return _db.transaction(() async {
      final mine = (await _accounts.copyIn(cloud))!.policy;
      final joined = read.map((r) => r.policy).fold(mine, (a, b) => a?.merge(b) ?? b);
      if (joined == null) return null;
      final merged = await _withAgreements(joined, ids);
      final policy = merged.addsNewProfiles
          ? asked.where((p) => p.isAllowed && !merged.members.containsKey(p.profile)).fold(
                merged,
                // The app's doing: it never undoes a choice made elsewhere.
                (all, p) => all.withMember(p.profile, isOn: true, at: SyncStamp.longAgo, phone: _phone),
              )
          : merged;
      await _accounts.keepPolicy(cloud, policy);
      await Future.forEach(
        read,
        (r) => _objects.markMerged(r.object, content: SyncBody.fingerprintOf(r.body)),
      );
      return policy;
    });
  }

  /// Who agreed, as said here or on another phone, known in both places.
  Future<SyncPolicy> _withAgreements(SyncPolicy policy, CloudIds ids) async {
    final here = (await _accounts.agreements()).keys.toSet();
    final others = ids.profiles.where((p) => ids.profileOut(p) != SyncPolicy.selfProfile);
    await Future.forEach(
      others.where((p) => !here.contains(p) && (policy.members[ids.profileOut(p)]?.hasAgreed ?? false)),
      (p) => _accounts.agree(p, at: _correction.apply(now())),
    );
    return policy.withAgreed(others.where(here.contains).map((p) => ids.profileOut(p)!).toSet());
  }

  Future<void> _writePolicy(SyncPolicy policy) async {
    final tag = await keys.tagOf(SyncBody.policyBucket);
    final body = SyncBody.ofPolicy(policy);
    await _objects.keepOnly(tag, content: SyncBody.fingerprintOf(body), revision: 0, seal: (n) => _seal(body, n, tag));
  }

  // Reading.

  /// Opens every object under [tags] that is not merged yet. One that cannot
  /// be read is replaced by another phone, or not ready: it stays known and
  /// unmerged, and is tried again, until a listing says it was removed. A
  /// damaged one, or one that does not belong under its tag, is reported and
  /// never removed. A tag without a bucket is the choice list's.
  /// [on]: what syncs.
  Future<({List<_Opened> opened, List<KnownObject> damaged, List<KnownObject> unread})> _open(
    Map<String, _Bucket?> tags, {
    Set<KindOfProfile> on = const {},
  }) async {
    final waiting = (await _objects.all()).where((o) => !o.isMerged && tags.containsKey(o.tag)).toList();
    final damaged = <KnownObject>[];
    final unread = <KnownObject>[];
    final opened = await inTurn(waiting.indexed, (o) async {
      final (index, object) = o;
      await watch.report(SyncStep.reading, index, waiting.length);
      final bytes = await _objects.bytesOf(object);
      if (bytes == null) {
        unread.add(object);
        return null;
      }
      try {
        final body = await _envelope.open(bytes, setId: _objects.setId, name: object.name, tag: object.tag);
        final items = switch (tags[object.tag]) {
          null => const <StoredItem>[],
          _Bucket(:final scope, :final index) => SyncBody.itemsFrom(
              body,
              scope: scope,
              index: index,
              isOn: (kind) => on.contains((kind: kind, profile: scope.profile)),
              writtenAt: object.createdAt,
            ),
        };
        return _Opened(object, body, items);
      } on SyncObjectException {
        damaged.add(object);
        return null;
      }
    });
    return (opened: opened.nonNulls.toList(), damaged: damaged, unread: unread);
  }

  // Merging.

  /// Takes in this phone's own changes, then the cloud's, a few objects at a
  /// time, each part in one transaction. Gives the cloud's profiles that are
  /// not known here.
  Future<Set<String>> _merge(List<_Opened> opened) async {
    _halves = opened
        .expand((o) => o.items)
        .where((i) => syncEntityNamed(i.entity)?.sharesRow ?? false)
        .groupListsBy((i) => i.key);
    final ids = await CloudIds.load(_db, _userId);
    final addsProfiles = await _accounts.isJoined(cloud) || ids.profiles.length <= 1;
    final parts = _partsOf(opened);
    final total = opened.map((o) => o.items.length).sum;
    await inTurn(parts.indexed, (p) async {
      final (index, part) = p;
      if (total > 0) {
        await watch.report(
          SyncStep.adding,
          parts.take(index).expand((p) => p).map((o) => o.items.length).sum,
          total,
        );
      }
      return _db.transaction(() => _mergePart(part, addsProfiles: addsProfiles, isFirst: index == 0));
    });
    final mustRetry = await _accounts.isFullScan();
    if (mustRetry || opened.isNotEmpty || (await _states.refused()).isNotEmpty) {
      await _retryHeld(addsProfiles: addsProfiles);
    }
    return _db.transaction(() async {
      await RemovedRows(_db, _userId).followCheckIns();
      final after = await CloudIds.load(_db, _userId);
      final unknown =
          (await _states.held()).map((s) => s.profile).where((p) => p.isNotEmpty && after.profileIn(p) == null).toSet();
      if (!await _accounts.isJoined(cloud) && unknown.isEmpty) await _accounts.setJoined(cloud);
      if (mustRetry) await _accounts.comparedEverything();
      return unknown;
    });
  }

  /// What waited for something else: that may have come with any of the parts.
  /// In the order that puts what others hang on first.
  Future<void> _retryHeld({required bool addsProfiles}) async {
    final order = Map.fromEntries(kSyncEntities.indexed.map((e) => MapEntry(e.$2.name, e.$1)));
    final waiting = (await _states.held())
        .where((s) => order.containsKey(s.entity))
        .map((s) => s.key)
        .toSet()
        .sorted((a, b) => order[a.entity]!.compareTo(order[b.entity]!));
    await inTurn(waiting.slices(SyncWatch.itemsAtOnce), (keys) async {
      await watch.pause();
      await _db.transaction(() => _apply(const [], keys: keys, addsProfiles: addsProfiles));
    });
  }

  /// Whose data it is comes first and in one part: whether a family member is
  /// new is decided once. There is always one part, for this phone's changes.
  static List<List<_Opened>> _partsOf(List<_Opened> opened) {
    final people = opened.where((o) => o.isAboutPeople).toList();
    final parts = [people];
    var items = SyncWatch.itemsAtOnce;
    for (final object in opened.whereNot((o) => o.isAboutPeople)) {
      if (items >= SyncWatch.itemsAtOnce) {
        parts.add([]);
        items = 0;
      }
      parts.last.add(object);
      items += object.items.length;
    }
    return parts;
  }

  Future<void> _mergePart(List<_Opened> part, {required bool addsProfiles, required bool isFirst}) async {
    await _look(isRepeated: hasLooked || !isFirst);
    // That look may have found a list to ask about first: it is left as it is, in the cloud too, until then.
    final paused = await _capture.paused();
    final open = part.whereNot((o) => o.items.any((i) => paused.contains((kind: i.kind, profile: i.profile)))).toList();
    await _apply(open.expand((o) => o.items), addsProfiles: addsProfiles);
    await Future.forEach(
      open,
      (o) => _objects.markMerged(o.object, content: SyncBody.fingerprintOf(o.body)),
    );
  }

  /// Joins [items], and what is known of [keys], with this phone's data.
  Future<void> _apply(
    Iterable<StoredItem> items, {
    required bool addsProfiles,
    Iterable<ItemKey> keys = const [],
  }) async {
    final incoming = items.groupListsBy((i) => i.key);
    final all = {...incoming.keys, ...keys};
    final known = await _known(all);
    final arrivals =
        all.map((key) => _joined(key, incoming[key] ?? const [], known[key] ?? const {})).nonNulls.toList();
    await SyncApply(
      _db,
      _userId,
      now: now(),
      addsProfiles: addsProfiles,
      watch: watch,
      staying: await _staying(arrivals),
    ).run(arrivals);
  }

  /// The halves of rows that were deleted whole on one phone while the other
  /// half was edited here or elsewhere: that edit brings back both.
  Future<Set<ItemKey>> _staying(List<Arrival> arrivals) async {
    final gone = arrivals.where((a) => a.merged.isDeleted && (syncEntityNamed(a.key.entity)?.sharesRow ?? false));
    Iterable<ItemKey> othersOf(ItemKey key) =>
        syncEntityNamed(key.entity)!.others.map((e) => (entity: e.name, itemId: key.itemId));
    final known = await _known(gone.expand((a) => othersOf(a.key)).toSet());
    bool isEdited(Arrival half) => othersOf(half.key).any((key) {
          final ItemMerge(:join, :resolve) = ItemMerge(syncEntityNamed(key.entity));
          final states = known[key]?.map((kind, s) => MapEntry(kind, s.state)) ?? const <String, ItemState>{};
          final other = resolve(
            (_halves[key] ?? const <StoredItem>[]).fold(
              states,
              (all, i) => {...all, i.kind: all[i.kind] == null ? i.state : join(all[i.kind]!, i.state)},
            ),
          );
          final mark = other.states[other.kind]?.deleted?.stamp;
          return half.merged.states.values
              .map((s) => s.deleted?.stamp)
              .nonNulls
              .any((s) => s.ms == mark?.ms && s.phone == mark?.phone);
        });
    return gone.where(isEdited).map((a) => a.key).toSet();
  }

  /// The states of [keys] with their values, by item and kind.
  Future<Map<ItemKey, Map<String, StoredItem>>> _known(Set<ItemKey> keys) async {
    final byEntity = keys.groupListsBy((k) => k.entity);
    final families = await inTurn(byEntity.entries, (e) async {
      final stored = await _states.ofEntity(e.key, itemIds: e.value.map((k) => k.itemId));
      return _withValues(e.key, stored);
    });
    return familiesOf(families.expand((f) => f));
  }

  Future<List<StoredItem>> _withValues(String entityName, List<StoredItem> stored) async {
    final entity = syncEntityNamed(entityName);
    if (entity == null) return stored;
    final ids = await CloudIds.load(_db, _userId);
    final rows = Map.fromEntries(
      (await _rows.read(entity, ids, localIds: stored.map((s) => ids.itemIn(entity, s.itemId)).nonNulls))
          .map((r) => MapEntry(r.itemId, r)),
    );
    return stored
        .map(
          (s) => StoredItem(
            entity: s.entity,
            itemId: s.itemId,
            kind: s.kind,
            profile: s.profile,
            hold: s.hold,
            needsReview: s.needsReview,
            state: ItemStates.withRowValues(s.state, rows[s.itemId]).copyWith(
              carried: rows[s.itemId]?.carried.isNotEmpty ?? false ? rows[s.itemId]!.carried : null,
            ),
          ),
        )
        .toList();
  }

  /// Null when the cloud says nothing new about an item that is in place.
  Arrival? _joined(ItemKey key, List<StoredItem> incoming, Map<String, StoredItem> stored) {
    final merge = ItemMerge(syncEntityNamed(key.entity));
    final known = stored.map((kind, s) => MapEntry(kind, s.state));
    final all = incoming.fold(
      known,
      (states, i) => {...states, i.kind: states[i.kind] == null ? i.state : merge.join(states[i.kind]!, i.state)},
    );
    final merged = merge.resolve(all);
    // A deletion noted before this phone knew the item does not say whose.
    final profile =
        [...stored.values, ...incoming].map((i) => i.profile).firstWhere((p) => p.isNotEmpty, orElse: () => '');
    final isInPlace = stored.values.every((s) => s.profile == profile);
    if (incoming.isNotEmpty && isInPlace && _text(merged.states) == _text(known)) return null;
    return Arrival(key: key, profile: profile, merged: merged);
  }

  static String _text(Map<String, ItemState> states) =>
      canonicalJson(states.map((k, s) => MapEntry(k, s.toJson(forCloud: true)..remove(ItemState.carriedKey))));

  Future<void> _look({bool isRepeated = false}) =>
      _capture.run(now: now(), at: _correction.apply, phone: _phone, watch: watch, isRepeated: isRepeated);

  // Writing.

  Future<Map<String, _Bucket>> _tagsOf(Set<SyncScope> scopes) async => Map.fromEntries(
        await inTurn(
          scopes.expand((s) => Iterable.generate(s.buckets, (i) => _Bucket(s, i))),
          (b) async => MapEntry(await keys.tagOf(b.scope.bucketName(b.index)), b),
        ),
      );

  Future<void> _writeBucket(SyncScope scope, int index, String tag) async {
    final tagged = await _objects.tagged(tag);
    final revision = (await _states.revisions(
      kind: scope.kind,
      profile: scope.profile,
      buckets: scope.buckets,
    ))[index];
    if (revision == null) return;
    if (CloudObjects.isUpToDate(tagged, revision)) return _sent.note(scope, index, revision);
    final (:items, revision: upTo) = await _db.transaction(() async {
      await _look();
      final stored = await _states.inBucket(
        kind: scope.kind,
        profile: scope.profile,
        buckets: scope.buckets,
        index: index,
      );
      final filled = await inTurn(
        stored.groupListsBy((s) => s.entity).entries,
        (e) => _withValues(e.key, e.value),
      );
      return (items: filled.expand((i) => i).toList(), revision: await _states.revision());
    });
    if (items.expand((i) => i.state.groups.values).expand((v) => v).any((v) => v.value == null)) {
      // Never send an item with a part missing.
      _isBehind = true;
      return;
    }
    final ready = items.map(_withoutUnsent).nonNulls.toList();
    if (ready.isEmpty && tagged.isEmpty) return;
    final body = SyncBody.ofBucket(scope, index, ready);
    final isWhole = ready.length == items.length && ready.indexed.every((i) => identical(i.$2, items[i.$1]));
    await _objects.keepOnly(
      tag,
      content: SyncBody.fingerprintOf(body),
      // Behind until the files are there: written again then.
      revision: isWhole ? upTo : 0,
      seal: (name) => _seal(body, name, tag),
    );
    await _sent.note(scope, index, upTo);
  }

  /// [item] as it may be sent now: it says nothing of a file that is not in
  /// the cloud. Null for one that is nothing without it.
  StoredItem? _withoutUnsent(StoredItem item) {
    final versions = item.state.groups[SyncGroup.attachment];
    bool isUnsent(GroupVersion v) => _unsent.contains(FileRefs.namedBy(v.value)?.hash);
    if (versions == null || !versions.any(isUnsent)) return item;
    if (syncEntityNamed(item.entity)?.isItsFile ?? false) return null;
    final sent = versions.whereNot(isUnsent).toList();
    return StoredItem(
      entity: item.entity,
      itemId: item.itemId,
      kind: item.kind,
      profile: item.profile,
      hold: item.hold,
      needsReview: item.needsReview,
      state: item.state.copyWith(
        groups: {
          ...{...item.state.groups}..remove(SyncGroup.attachment),
          if (sent.isNotEmpty) SyncGroup.attachment: sent,
        },
      ),
    );
  }

  /// What every phone of this version could have written, on or off, is
  /// explained; the rest was left behind.
  Future<void> _removeOrphans(SyncPolicy policy, {required DateTime cloudTime}) async {
    final files = _files;
    if (files == null) return;
    final buckets = await _tagsOf({...policy.scopes, ...policy.formerScopes});
    final wanted = await files.wanted(policy.scopes.map((s) => (kind: s.kind, profile: s.profile)).toSet());
    await files.removeOrphans(
      {
        SyncSetHeader.tag,
        await keys.tagOf(SyncBody.policyBucket),
        ...buckets.keys,
        ...wanted.map((w) => w.tag),
      },
      cloudTime: cloudTime,
    );
  }

  Future<Uint8List> _seal(Map<String, Object?> body, String name, String tag) =>
      _envelope.seal(body, setId: _objects.setId, name: name, tag: tag);

  /// What was turned off is removed from the cloud, whoever wrote it. What
  /// could not be read just now ([except]) waits for the next run.
  Future<void> _removeFormer(SyncPolicy policy, {required Set<String> except}) async {
    final former = await _tagsOf(policy.formerScopes);
    await inTurn(
      (await _objects.all()).where((o) => former.containsKey(o.tag) && !except.contains(o.name)),
      _objects.remove,
    );
  }

  /// Kinds that were turned off and have files in the cloud all the same,
  /// because this phone has not got them yet.
  Future<Set<SyncScope>> _keptFor(SyncPolicy policy) async {
    final files = _files;
    if (files == null) return const {};
    final kept = (await files.onlyThere()).values.map((r) => r.hash).toSet();
    if (kept.isEmpty) return const {};
    final former = policy.formerScopes.where((s) => _supports(s.kind)).groupListsBy((s) => (s.kind, s.profile));
    final on = policy.scopes.map((s) => (s.kind, s.profile)).toSet();
    final off = former.keys.where((k) => !on.contains(k)).map((k) => (kind: k.$1, profile: k.$2)).toSet();
    return (await files.wanted(off))
        .where((w) => kept.contains(w.hash))
        .expand((w) => w.scopes)
        .map((s) => former[(s.kind, s.profile)]!.first)
        .toSet();
  }

  /// Those with a change that is not in the cloud yet, one made during this
  /// run included.
  Future<Set<SyncScope>> _staleScopes(Map<String, _Bucket> tags) async {
    await _db.transaction(_look);
    final byTag = (await _objects.all()).groupListsBy((o) => o.tag);
    final stale = await inTurn(tags.entries.groupListsBy((t) => t.value.scope).entries, (s) async {
      await watch.pause();
      final revisions = await _states.revisions(kind: s.key.kind, profile: s.key.profile, buckets: s.key.buckets);
      return s.value.any((t) {
        final revision = revisions[t.value.index];
        return revision != null && !CloudObjects.isUpToDate(byTag[t.key] ?? const [], revision);
      })
          ? s.key
          : null;
    });
    return stale.nonNulls.toSet();
  }

  // What to say.

  static Iterable<SyncScope> _turnedOffElsewhere(SyncPolicy? before, SyncPolicy after) {
    final on = after.scopes.map((s) => (s.kind, s.profile)).toSet();
    return (before?.scopes ?? const <SyncScope>{})
        .where((s) => !on.contains((s.kind, s.profile)) && (SyncKind.tryParse(s.kind)?.isChoice ?? false));
  }

  ScopeStatus _status(SyncScope s, OwnSyncState state) =>
      ScopeStatus(cloud: cloud, kind: s.kind, profile: s.profile, state: state);

  /// The run could not finish: everything that syncs here is in [state].
  Future<SyncRunResult> _all(OwnSyncState state, SyncPolicy? policy, {Type? error}) async => SyncRunResult(
        state: state,
        error: error,
        scopes: [
          ...?policy?.scopes
              .where((s) => _supports(s.kind) && (SyncKind.tryParse(s.kind)?.isChoice ?? false))
              .map((s) => _status(s, state)),
          ...await _waitingToBeRemoved(policy),
        ],
      );

  Future<List<ScopeStatus>> _waitingToBeRemoved(SyncPolicy? policy) async {
    if (policy == null) return const [];
    final on = policy.scopes.map((s) => (s.kind, s.profile)).toSet();
    final former = await _tagsOf(policy.formerScopes);
    final present = await _accounts.tagsIn(cloud);
    return former.entries
        .where((t) => present.contains(t.key))
        .map((t) => t.value.scope)
        .where((s) => !on.contains((s.kind, s.profile)))
        .toSet()
        .map((s) => _status(s, OwnSyncState.waitingToRemove))
        .toList();
  }
}

/// What was found of the copy's header.
enum _Header {
  opened,

  /// Not listed, or not readable, though it may well be there.
  notYet,

  /// Deleted: it was there before.
  gone,
}

class _Opened {
  const _Opened(this.object, this.body, this.items);

  final KnownObject object;
  final Map<String, Object?> body;
  final List<StoredItem> items;

  /// A profile's card or the family groups.
  bool get isAboutPeople => const ['card', 'groups'].contains(body['k']);
}

class _Bucket {
  const _Bucket(this.scope, this.index);

  final SyncScope scope;
  final int index;
}
