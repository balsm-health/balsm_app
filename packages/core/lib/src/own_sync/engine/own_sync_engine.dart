import 'dart:async';
import 'dart:convert';

import 'package:collection/collection.dart';
import 'package:drift/drift.dart';

import '../../backup/keys/recovery_key.dart';
import '../clock/sync_stamp.dart';
import '../crypto/join_code.dart';
import '../crypto/sync_join_offer.dart';
import '../crypto/sync_keys.dart';
import '../crypto/sync_set_header.dart';
import '../merge/item_merge.dart';
import '../merge/item_state.dart';
import '../model/sync_entity.dart';
import '../model/sync_kind.dart';
import '../model/sync_table_map.dart';
import '../policy/sync_policy.dart';
import '../status/scope_status.dart';
import '../store/sync_store.dart';
import '../track/change_capture.dart';
import '../track/cloud_ids.dart';
import '../track/file_refs.dart';
import '../track/item_rows.dart';
import '../track/item_states.dart';
import 'cloud_objects.dart';
import 'copy_header.dart';
import 'delete_synced_copy.dart';
import 'file_presence.dart';
import 'found_copy.dart';
import 'in_turn.dart';
import 'join_offer.dart';
import 'join_preview.dart';
import 'profile_link.dart';
import 'sync_accounts.dart';
import 'sync_apply.dart';
import 'sync_files.dart';
import 'sync_review.dart';
import 'sync_run.dart';
import 'sync_run_result.dart';
import 'sync_watch.dart';

/// This phone already syncs with that cloud.
class OwnSyncAlreadyOnException implements Exception {
  const OwnSyncAlreadyOnException();
}

/// The family profile already syncs in another cloud under its own id, so it
/// cannot also be taken for a different one.
class OwnSyncProfileInUseException implements Exception {
  const OwnSyncProfileInUseException();
}

/// Keeps the kinds of data one account chose the same on the patient's own
/// phones, through their own iCloud or Google Drive.
///
/// Talks only to the [SyncStore] it is given. Nothing runs unless [allowed]
/// says so (the `own_cloud_sync` flag, and cloud backup being possible here).
class OwnSyncEngine {
  OwnSyncEngine({
    required GeneratedDatabase db,
    required String userId,
    required this.allowed,
    DateTime Function()? now,
    Future<bool> Function(String localProfile)? mayAddProfile,
    Future<bool> Function(String localProfile)? mustAgree,
    Future<bool> Function()? isDeviceOnly,
    Iterable<SyncKind>? kinds,
    this.place,
  })  : _db = db,
        _userId = userId,
        _now = now ?? DateTime.now,
        _mayAddProfile = mayAddProfile ?? _never,
        _mustAgree = mustAgree ?? _never,
        _isDeviceOnly = isDeviceOnly ?? _notDeviceOnly,
        _kinds = (kinds ?? SyncKind.choices).toSet(),
        _accounts = SyncAccounts(db, userId),
        _states = ItemStates(db, userId);

  final GeneratedDatabase _db;
  final String _userId;
  final bool Function() allowed;

  /// Where the files of the records are; null: files are left alone.
  final SyncFilePlace? place;
  final DateTime Function() _now;

  /// Whether "Add new profiles automatically" may include a profile: not an
  /// adult whose agreement has not been confirmed.
  final Future<bool> Function(String localProfile) _mayAddProfile;

  /// Whether a profile that takes part has to agree first, as a child who has
  /// become an adult: until then nothing of theirs is sent, taken in or
  /// deleted.
  final Future<bool> Function(String localProfile) _mustAgree;

  /// Whether the account has no login on Balsm's server: only then its details
  /// sync here.
  final Future<bool> Function() _isDeviceOnly;
  static Future<bool> _notDeviceOnly() async => false;
  final Set<SyncKind> _kinds;
  final SyncAccounts _accounts;
  final ItemStates _states;
  Future<void> _last = Future.value();

  static Future<bool> _never(String _) async => false;
  static Future<bool> _always() async => true;

  /// One thing at a time.
  Future<T> _alone<T>(Future<T> Function() body) {
    final result = _last.then((_) => body());
    _last = result.then((_) {}, onError: (_) {});
    return result;
  }

  void _mustBeAllowed() => allowed() ? null : throw StateError('own-cloud sync is off');

  // Setting up.

  /// Makes a new, empty synced copy in [store]. Nothing syncs until the
  /// patient chooses ([updatePolicy]).
  ///
  /// [keep] puts the keys in the phone's secure storage before anything is in
  /// the cloud; when it, or anything after it, fails, nothing was turned on.
  /// The caller may have to delete the new copy then: here that is only tried.
  /// Ended through [watch], sync stays on, and the next [run] carries on.
  ///
  /// [choices]: what syncs from the start. With [replaces] the new copy takes
  /// the place of the one in use, in one step; until then nothing changes.
  /// The former one is left in the cloud for the caller to delete.
  /// [keepsKeyHere]: see [SyncSetHeader.keepsKeyHere].
  Future<({String setId, SyncKeys keys})> startNew({
    required String cloud,
    required SyncStore store,
    required String ownerTag,
    String? password,
    RecoveryKey? recovery,
    Future<void> Function(String setId, SyncKeys keys, String account)? keep,
    SyncPolicy Function(SyncPolicy policy, PolicyEdits edits)? choices,
    bool replaces = false,
    bool keepsKeyHere = false,
    SyncWatch watch = const SyncWatch(),
  }) =>
      _alone(() async {
        _mustBeAllowed();
        if (!replaces && await _accounts.copyIn(cloud) != null) throw const OwnSyncAlreadyOnException();
        final keys = SyncKeys.generate();
        final setId = _newId();
        final account = await store.accountId();
        final header = await SyncSetHeader.create(
          keys,
          ownerTag: ownerTag,
          password: password,
          recovery: recovery,
          keepsKeyHere: keepsKeyHere,
        );
        final name = await store.newName();
        await keep?.call(setId, keys, account);
        try {
          final made = await store.putNew(setId, name: name, tag: SyncSetHeader.tag, bytes: header.encode());
          await _use(
            store,
            cloud: cloud,
            setId: setId,
            account: account,
            header: made,
            choices: choices,
            replaces: replaces,
          );
        } on Object catch (e) {
          // One that does not answer would only be waited for again.
          if (e is! SyncNotAnsweringException) await _abandon(store, setId, name);
          rethrow;
        }
        await _firstLook(watch);
        return (setId: setId, keys: keys);
      });

  /// Whether or not the first object of a copy nobody uses arrived.
  Future<void> _abandon(SyncStore store, String setId, String name) async {
    try {
      await store.delete(setId, name);
    } on SyncStoreException {
      // The caller tries again.
    }
  }

  /// The new copy with [header] takes its place, all in one step. The time in
  /// the cloud is that of the object just stored: nothing more can go wrong
  /// there.
  Future<void> _use(
    SyncStore store, {
    required String cloud,
    required String setId,
    required String account,
    required SyncObjectInfo header,
    required SyncPolicy Function(SyncPolicy policy, PolicyEdits edits)? choices,
    required bool replaces,
  }) async {
    final cloudTime = header.createdAt;
    final edits = PolicyEdits._(cloudTime, await _accounts.phoneId());
    final empty = edits.member(SyncPolicy.empty(baseScope: _newId()), SyncPolicy.selfProfile, isOn: true);
    final policy = choices?.call(empty, edits) ?? empty;
    final clock = ClockCorrection.between(phone: _now(), cloud: cloudTime);
    await _db.transaction(() async {
      if (replaces) await _accounts.stopUsing(cloud);
      await _accounts.use(cloud, setId: setId, account: account, policy: policy, isJoined: true);
      await CloudObjects(_db, store, userId: _userId, cloud: cloud, setId: setId).rememberHeader(header);
      await _accounts.setSeen(cloud, header: header.name);
      await _accounts.keepClock(clock);
    });
  }

  /// Uses a copy another phone made, after the patient said it is theirs.
  /// [account] is the one it was found in ([FoundCopy.account]).
  Future<void> join({
    required String cloud,
    required String setId,
    required String account,
    SyncWatch watch = const SyncWatch(),
  }) =>
      _alone(() async {
        _mustBeAllowed();
        if (await _accounts.copyIn(cloud) != null) throw const OwnSyncAlreadyOnException();
        await _accounts.use(cloud, setId: setId, account: account, policy: null, isJoined: false);
        await _firstLook(watch);
      });

  /// What joining [setId] would bring and send. Changes nothing.
  Future<JoinPreview?> preview({required SyncStore store, required String setId, required SyncKeys keys}) =>
      previewJoin(db: _db, userId: _userId, store: store, setId: setId, keys: keys, supported: _kinds);

  /// Replaces the copy's first object: another password or recovery key, or
  /// another owner's tag. The key itself stays, so the other phones go on
  /// without noticing. The former one is removed by a later [run]. Null from
  /// [change] leaves it as it is.
  ///
  /// Another phone may do the same at that moment, from the same former one:
  /// then what both changed is stored once more.
  Future<void> updateHeader({
    required String cloud,
    required SyncStore store,
    required FutureOr<SyncSetHeader?> Function(SyncSetHeader current) change,
  }) =>
      _alone(() async {
        final copy = await _accounts.copyIn(cloud);
        // Sync ended here meanwhile.
        if (copy == null) return;
        await _headerOf(copy.setId, cloud: cloud, store: store).update(change);
      });

  CopyHeader _headerOf(String setId, {required String cloud, required SyncStore store}) =>
      CopyHeader(_db, store, userId: _userId, cloud: cloud, setId: setId);

  /// Lets one more phone open the copy with the code this gives, for
  /// [kJoinCodeLasts]. An offer made before is replaced.
  Future<JoinCode> offerJoin({required String cloud, required SyncStore store, required SyncKeys keys}) =>
      _alone(() async {
        final copy = await _accounts.copyIn(cloud);
        // Without it the code would open nothing.
        final isThere = copy != null && (await _headerOf(copy.setId, cloud: cloud, store: store).all()).isNotEmpty;
        if (!isThere) throw const SyncStoreFailedException();
        final objects = CloudObjects(_db, store, userId: _userId, cloud: cloud, setId: copy.setId);
        await objects.removeOffers();
        final code = JoinCode.generate();
        await objects.remember(
          await store.putNew(
            copy.setId,
            name: await store.newName(),
            tag: SyncJoinOffer.tag,
            bytes: (await SyncJoinOffer.create(keys, code)).encode(),
          ),
          content: '',
        );
        return code;
      });

  /// The code that was shown opens nothing any more. Throws when that cannot
  /// be done now; the next [run] after [kJoinCodeLasts] does it then.
  Future<void> withdrawJoin({required String cloud, required SyncStore store}) => _alone(() async {
        final copy = await _accounts.copyIn(cloud);
        if (copy == null) return;
        await CloudObjects(_db, store, userId: _userId, cloud: cloud, setId: copy.setId).removeOffers();
      });

  /// Records what is here as it is now, when sync has just been turned on:
  /// what the patient changes from here on can then be told from the rest.
  /// Cut short, the next [run] does what is left before anything else.
  Future<void> _firstLook(SyncWatch watch) async {
    try {
      if (await _lookAtEverything(watch)) await _accounts.comparedEverything();
    } on SyncStoppedException {
      // `full_scan` stays set.
    }
  }

  /// Compares every item, when that is asked for. Local, so it works offline
  /// and "Stop" does not hold it up: until it is done, what the patient
  /// changes cannot be told from what was here before. `full_scan` stays set.
  /// Gives whether it looked.
  Future<bool> _lookAtEverything(SyncWatch watch) async {
    // Taking a new phone id asks for a full look.
    final phone = await _accounts.phoneId();
    if (!await _accounts.isFullScan() || await _accounts.isPaused()) return false;
    final at = await _toCloudTime(_now());
    final capture = ChangeCapture(_db, _userId);
    final local = watch.untilEnded;
    await capture.prepare(now: _now, at: at, phone: phone, watch: local);
    await _db.transaction(() => capture.run(now: _now(), at: at, phone: phone, watch: local));
    return true;
  }

  /// The part of a [run] that needs no cloud, for when there can be none now.
  Future<void> finishLook({SyncWatch watch = const SyncWatch()}) => _alone(() async {
        if (!allowed() || (await _accounts.copies()).isEmpty) return;
        try {
          await _lookAtEverything(watch);
        } on SyncStoppedException {
          // The next run does what is left.
        }
      });

  /// Family members in the cloud that may be ones this phone has, with what
  /// their card says.
  Future<List<UnknownProfile>> unknownProfiles() async {
    final ids = await CloudIds.load(_db, _userId);
    return (await _states.ofEntity('profile_card'))
        .where((s) => s.isHeld && ids.profileIn(s.itemId) == null)
        .map((s) => UnknownProfile(id: s.itemId, card: _valuesOf(s)))
        .toList();
  }

  static Values _valuesOf(StoredItem item) =>
      ItemMerge(syncEntityNamed(item.entity)).resolve({item.kind: item.state}).values.values.fold(
            const {},
            (all, group) => {...all, ...group},
          );

  /// The profile ids of this phone as the cloud knows them.
  Future<Map<String, String>> profileIds() async {
    final ids = await CloudIds.load(_db, _userId);
    return Map.fromEntries(ids.profiles.map((p) => MapEntry(p, ids.profileOut(p)!)));
  }

  /// The synced copies this phone uses, by cloud, with the provider's account
  /// each is in.
  Future<Map<String, ({String setId, String? account})>> copies() async => Map.fromEntries(
        (await _accounts.copies()).map((c) => MapEntry(c.cloud, (setId: c.setId, account: c.account))),
      );

  /// "Same person?": [cloudProfile] is [localProfile] here.
  Future<void> linkProfile(String cloudProfile, String localProfile) => _alone(
        () => _db.transaction(() async {
          final inCloud = (await CloudIds.load(_db, _userId)).profileOut(localProfile) ?? localProfile;
          final copies = await _accounts.copies();
          if (inCloud != cloudProfile && copies.any((c) => c.policy?.takesPart(inCloud) ?? false)) {
            throw const OwnSyncProfileInUseException();
          }
          await _link(cloudProfile, localProfile);
        }),
      );

  /// "Same person?": none of those here; add [cloudProfile] to this phone.
  Future<void> addProfile(String cloudProfile) => _alone(
        () => _db.transaction(() => _link(cloudProfile, cloudProfile)),
      );

  Future<void> _link(String cloudProfile, String localProfile) async {
    // What the patient changed since goes first, with its own time.
    await _look();
    await ProfileLink(_db, _userId)(cloudProfile: cloudProfile, localProfile: localProfile);
    await _accounts.compareEverything();
  }

  // Choices.

  /// The choices in [cloud] as last known; null when they were never read.
  Future<SyncPolicy?> policyOf(String cloud) async => (await _accounts.copyIn(cloud))?.policy;

  /// Changes the choices in [cloud]. They reach the cloud, and what was turned
  /// off leaves it, at the next [run].
  Future<void> updatePolicy(String cloud, SyncPolicy Function(SyncPolicy policy, PolicyEdits edits) change) async {
    final edits = PolicyEdits._(await _accounts.cloudTime(_now()), await _accounts.phoneId());
    await _db.transaction(() async {
      final policy = await policyOf(cloud);
      if (policy == null) throw StateError('the choices were not read yet');
      await _accounts.keepPolicy(cloud, change(policy, edits));
    });
  }

  // Running.

  /// Brings this phone and [store] up to date with each other. Every failure
  /// of the cloud comes back as a state, never as an error.
  ///
  /// [keys] null: this phone has none yet and must ask for the password.
  /// [mayTransfer] is asked before each file.
  Future<SyncRunResult> run({
    required String cloud,
    required SyncStore store,
    required SyncKeys? keys,
    SyncWatch watch = const SyncWatch(),
    Future<bool> Function() mayTransfer = _always,
  }) =>
      _alone(() async {
        if (!allowed() || await _accounts.copyIn(cloud) == null) return const SyncRunResult(state: OwnSyncState.off);
        final bool hasLooked;
        try {
          await _accounts.keepDeviceOnly(isDeviceOnly: await _isDeviceOnly());
          hasLooked = await _lookAtEverything(watch);
        } on SyncStoppedException {
          return const SyncRunResult(state: OwnSyncState.notSyncedYet);
        } on Object catch (e) {
          return SyncRunResult(state: OwnSyncState.failed, error: e.runtimeType);
        }
        if (keys == null) return const SyncRunResult(state: OwnSyncState.needsPassword);
        return SyncRun(
          db: _db,
          userId: _userId,
          cloud: cloud,
          store: store,
          keys: keys,
          now: _now,
          kinds: _kinds,
          mayAddProfile: _mayAddProfile,
          mustAgree: _mustAgree,
          hasLooked: hasLooked,
          place: place,
          mayTransfer: mayTransfer,
          watch: watch.stoppedToo(() => !allowed()),
        )();
      });

  /// Carries on after two accounts became one, once the patient has seen the
  /// choices again.
  Future<void> resume() => _alone(_accounts.resume);

  /// Whether something that may sync was changed here since the last run.
  Future<bool> hasChanges() async {
    if ((await _accounts.copies()).isEmpty) return false;
    final synced = {..._kinds, SyncKind.card, SyncKind.groups};
    final tables = kSyncEntities.where((e) => synced.contains(e.kindOf(const {}))).map((e) => e.table).toSet();
    final found = await _db.customSelect(
      'SELECT 1 FROM own_sync_dirty WHERE tbl IN (SELECT value FROM json_each(?)) LIMIT 1',
      variables: [Variable.withString(jsonEncode(tables.toList()))],
    ).get();
    return found.isNotEmpty;
  }

  // Agreeing. Kept with the date, and goes with the account.

  /// Who agreed to syncing, by the profile's id on this phone:
  /// [SyncPolicy.selfProfile] for the patient, the others for adults the
  /// patient looks after.
  Future<Map<String, DateTime>> agreements() => _accounts.agreements();

  Future<void> agree(String profile) => _accounts.agree(profile, at: _now());

  /// The files that records here name, that are not on this phone, and that
  /// only the copy in [cloud] can still give once [staying] are the choices
  /// there; none, when the whole copy goes. The other clouds in use may have
  /// them too, as far as [keys] opens those.
  ///
  /// As of the last [run]: what another phone sent since is not counted.
  Future<List<FileRef>> filesOnlyIn(
    String cloud, {
    required Map<String, SyncKeys> keys,
    SyncPolicy? Function(SyncPolicy policy, PolicyEdits edits)? staying,
  }) async {
    final place = this.place;
    final key = keys[cloud];
    if (place == null || key == null) return const [];
    final presence = FilePresence(_db, _userId, place.vault);
    final only = (await presence.onlyIn(await _accounts.tagsIn(cloud), key)).values;
    if (only.isEmpty) return const [];
    final policy = await policyOf(cloud);
    final edits = PolicyEdits._(await _accounts.cloudTime(_now()), await _accounts.phoneId());
    final stays = policy == null ? null : staying?.call(policy, edits);
    final named = await _states.filesNamedIn(
      (stays?.scopes ?? const {}).map((s) => (kind: s.kind, profile: s.profile)).toSet(),
    );
    final elsewhere = await inTurn(keys.entries.where((k) => k.key != cloud), (k) async {
      final there = await _accounts.tagsIn(k.key);
      return inTurn(only, (r) async => there.contains(await fileTagOf(k.value, r.hash)) ? r.hash : null);
    });
    final safe = {...named.map((f) => f.hash), ...elsewhere.expand((e) => e).nonNulls};
    return only.where((r) => !safe.contains(r.hash)).toList();
  }

  // Ending. Allowed with the flag off: what is in a cloud can always be
  // removed.

  /// Whether sync was stopped on this phone after it had been on: what was
  /// changed or deleted here since then is sent when it joins again.
  Future<bool> hasStopped() => _accounts.hasStopped();

  /// "Stop on this phone". The copy stays for the other phones.
  Future<void> stopHere(String cloud) => _alone(() => _accounts.stopUsing(cloud));

  /// "Delete the copy for all my phones". Another phone finds it gone and
  /// never makes it again. Can be repeated when it was cut short.
  Future<void> deleteCopy({required String cloud, required SyncStore store}) => _alone(() async {
        final copy = await _accounts.copyIn(cloud);
        if (copy == null) return;
        await deleteSyncedCopy(
          store,
          copy.setId,
          account: copy.account,
          alsoNamed: await _accounts.namesIn(cloud),
        );
        await _accounts.stopUsing(cloud);
      });

  // "Were these deleted on purpose?"

  /// Kinds that wait for an answer, with how many items are gone.
  Future<List<({String kind, String profile, int missing})>> pausedDeletions() => _accounts.pausedKinds();

  /// On purpose: the deletions are sent. Not: the items come back from the
  /// cloud. Both happen at the next [run].
  Future<void> answerPaused({required String kind, required String profile, required bool onPurpose}) => _alone(
        () => _db.transaction(() async {
          final scope = (kind: kind, profile: profile);
          await (onPurpose ? _look(confirmed: {scope}) : _bringBack(scope));
          await _accounts.unpause(kind: kind, profile: profile);
        }),
      );

  Future<void> _look({Set<KindOfProfile> confirmed = const {}}) async {
    final now = _now();
    await ChangeCapture(_db, _userId).run(
      now: now,
      at: await _toCloudTime(now),
      phone: await _accounts.phoneId(),
      confirmed: confirmed,
    );
  }

  Future<DateTime Function(DateTime phoneTime)> _toCloudTime(DateTime now) async {
    final offset = (await _accounts.cloudTime(now)).difference(now);
    DateTime toCloud(DateTime t) => t.add(offset);
    return toCloud;
  }

  /// Forgets the missing items, so what the cloud has of them is new here.
  Future<void> _bringBack(KindOfProfile scope) async {
    final ids = await CloudIds.load(_db, _userId);
    final known = (await _states.inBucket(kind: scope.kind, profile: scope.profile, buckets: 1, index: 0))
        .where((s) => s.state.hasContent && !s.isHeld);
    await Future.forEach(kSyncEntities, (entity) async {
      final mine = known.where((s) => s.entity == entity.name).toList();
      final here = (await ItemRows(_db, _userId)
              .read(entity, ids, localIds: mine.map((s) => ids.itemIn(entity, s.itemId)).nonNulls))
          .map((r) => r.itemId)
          .toSet();
      final missing = mine.where((s) => !here.contains(s.itemId));
      await Future.forEach(missing, (s) async {
        await _states.forget(s.key);
        await _db.customStatement(
          // The other half of a check-in may still wait for its own answer.
          'DELETE FROM own_sync_dirty WHERE tbl = ? AND item_id = ? AND NOT EXISTS (SELECT 1 FROM own_sync_version '
          'WHERE user_id = ? AND item_id = ? AND content = 1 AND entity IN (SELECT value FROM json_each(?)))',
          [
            entity.table,
            ids.itemIn(entity, s.itemId) ?? s.itemId,
            _userId,
            s.itemId,
            jsonEncode(kSyncEntities.where((e) => e.table == entity.table).map((e) => e.name).toList()),
          ],
        );
      });
    });
    await ChangeCapture(_db, _userId).readAgain();
  }

  /// What arrived and could not be put in its place, in no order.
  Future<List<SetAsideItem>> setAside() async => (await _states.held())
      .map((item) => (item: item, entity: syncEntityNamed(item.entity)))
      .where((i) => i.entity == null || i.item.hold == ItemHold.refused)
      .where((i) => !i.item.state.isWithdrawn)
      .map(
        (i) => SetAsideItem(
          key: i.item.key,
          kind: i.item.kind,
          profile: i.item.profile,
          values: switch (i.entity) {
            null => const {},
            final entity => i.item.state.groups.entries.fold(
                {},
                (all, g) => {...all, ...?ItemMerge(entity).inUse(g.key, g.value).value},
              ),
          },
          needsNewerApp: i.entity == null,
        ),
      )
      .toList();

  // "Changed on two phones"

  Future<List<SyncReview>> reviews() async {
    final phone = await _accounts.phoneId();
    final all = (await inTurn(await _states.toReview(), (item) => _reviewOf(item, phone))).nonNulls.toList();
    // A row deleted whole is asked about once, whichever halves were edited.
    final asked = all.where((r) => r.deletedAt != null).groupListsBy(
          (r) => (table: syncEntityNamed(r.key.entity)!.table, id: r.key.itemId),
        );
    return all.whereNot((r) => asked.values.any((same) => same.skip(1).contains(r))).toList();
  }

  Future<SyncReview?> _reviewOf(StoredItem item, String phone) async {
    final entity = syncEntityNamed(item.entity);
    if (entity == null) return null;
    final state = ItemStates.withRowValues(item.state, await _rowOf(item));
    final merge = ItemMerge(entity);
    final several = state.groups.entries.where((g) => merge.isAsked(g.key, g.value));
    // Marked by a version of Balsm that still asked about it.
    if (several.isEmpty && state.deleted == null) return null;
    return SyncReview(
      key: item.key,
      kind: item.kind,
      profile: item.profile,
      versions: Map.fromEntries(
        several.map((g) {
          final used = merge.inUse(g.key, g.value);
          // What is shown here now: until the answer it is this phone's own.
          bool isInUse(GroupVersion v) => merge.isUndecided(g.key, g.value)
              ? used.hash != null && fingerprint(v.value) == used.hash
              : v.stamp == used.stamp;
          return MapEntry(
            g.key,
            g.value
                .map(
                  (v) => ReviewVersion(
                    stamp: v.stamp,
                    value: v.value ?? const {},
                    isInUse: isInUse(v),
                    isFromHere: v.stamp.isStarting ? null : v.stamp.phone == phone,
                  ),
                )
                .toList(),
          );
        }),
      ),
      deletedAt: state.deleted?.stamp.time,
      content: state.deleted == null ? null : await _contentOf(entity, item.itemId),
    );
  }

  /// A fingerprint of all that the row of an item holds, in every version of
  /// it: what a deletion would take away.
  Future<String> _contentOf(SyncEntity entity, String itemId) async => fingerprint(
        Map.fromEntries(
          await inTurn([entity, ...entity.others], (e) async {
            final item = await _itemOf(e, itemId);
            final groups = item == null
                ? const <String, List<GroupVersion>>{}
                : ItemStates.withRowValues(item.state, await _rowOf(item)).groups;
            return MapEntry(
              e.name,
              groups.map((name, versions) => MapEntry(name, distinctValues(versions.map((v) => v.value)))),
            );
          }),
        ),
      );

  /// The item with what is known of it, in the kind it belongs to.
  Future<StoredItem?> _itemOf(SyncEntity entity, String itemId) async =>
      (await _states.ofEntity(entity.name, itemIds: [itemId])).where((s) => s.state.hasContent).firstOrNull;

  /// Whether the patient would be asked just what [review] asked.
  Future<bool> _isStillAsked(SyncReview review) async {
    final item = await _itemOf(syncEntityNamed(review.key.entity)!, review.key.itemId);
    final now = item == null ? null : await _reviewOf(item, await _accounts.phoneId());
    return now != null && now.asksTheSame(review);
  }

  Future<ItemRow?> _rowOf(StoredItem item) async {
    final entity = syncEntityNamed(item.entity)!;
    final ids = await CloudIds.load(_db, _userId);
    final localId = ids.itemIn(entity, item.itemId);
    return localId == null ? null : (await ItemRows(_db, _userId).read(entity, ids, localIds: [localId])).firstOrNull;
  }

  /// Uses the chosen version of each group in [use] on all phones. Groups
  /// left out keep waiting.
  ///
  /// False when the item is not any more as [review] showed it: then nothing
  /// was decided, and [reviews] has the question as it is now, if any.
  Future<bool> answerReview(SyncReview review, {required Map<String, ReviewVersion> use}) => _decide(
        review,
        (state, stamp) => state.copyWith(
          groups: state.groups.map(
            (name, versions) => MapEntry(
              name,
              use[name] == null ? versions : [_answer(state, name, stamp, use[name]!.value)],
            ),
          ),
        ),
      );

  /// For an item deleted on one phone and edited on the other. False as for
  /// [answerReview].
  Future<bool> answerDeletion(SyncReview review, {required bool keep}) => _decide(
        review,
        isWholeRow: true,
        (state, stamp) => keep
            ? state.copyWith(
                // Its values were not changed by the answer: they have now seen
                // the deletion, and keep their own time.
                groups: state.groups.map(
                  (name, versions) =>
                      MapEntry(name, versions.length > 1 ? versions : [_knowing(versions.single, state)]),
                ),
              )
            : ItemState(groups: state.groups, deleted: RemovalMark(stamp: stamp, seen: state.allSeen)),
      );

  static GroupVersion _knowing(GroupVersion version, ItemState state) => GroupVersion(
        stamp: version.stamp,
        value: version.value,
        hash: version.hash,
        seen: version.seen.including([if (state.deleted case final deleted?) deleted.stamp]),
      );

  /// A version that has seen all the others, and a deletion if there was one.
  static GroupVersion _answer(ItemState state, String group, SyncStamp stamp, Values value) => GroupVersion(
        stamp: stamp,
        value: value,
        seen: state.groups[group]!.fold(
          SeenStamps.of([if (state.deleted != null) state.deleted!.stamp]),
          (seen, v) => seen.union(v.seen).including([v.stamp]),
        ),
      );

  /// [isWholeRow]: what the patient sees as one item is decided as one.
  Future<bool> _decide(
    SyncReview review,
    ItemState Function(ItemState state, SyncStamp stamp) decide, {
    bool isWholeRow = false,
  }) =>
      _alone(
        () => _db.transaction(() async {
          // What the patient changed since goes first.
          await _look();
          if (!await _isStillAsked(review)) return false;
          final entity = syncEntityNamed(review.key.entity)!;
          final decided = await inTurn(
            [entity, if (isWholeRow) ...entity.others],
            (e) => _decided(e, review.key.itemId, decide),
          );
          await SyncApply(_db, _userId, now: _now(), addsProfiles: false).run(decided.nonNulls.toList());
          return true;
        }),
      );

  Future<Arrival?> _decided(
    SyncEntity entity,
    String itemId,
    ItemState Function(ItemState state, SyncStamp stamp) decide,
  ) async {
    final family = await _states.ofEntity(entity.name, itemIds: [itemId]);
    final item = family.where((s) => s.state.hasContent).firstOrNull;
    if (item == null) return null;
    final state = ItemStates.withRowValues(item.state, await _rowOf(item));
    final stamp =
        SyncStamp.next(await _accounts.cloudTime(_now()), await _accounts.phoneId(), after: state.allSeen.stamps);
    final merged = ItemMerge(entity).resolve({
      ...Map.fromEntries(family.map((s) => MapEntry(s.kind, s.state))),
      item.kind: decide(state, stamp),
    });
    return Arrival(key: item.key, profile: item.profile, merged: merged);
  }

  static String _newId() => SyncStamp.newObjectName();
}

/// A family member in the cloud that this phone does not know.
class UnknownProfile {
  const UnknownProfile({required this.id, required Values card}) : _card = card;

  /// Its id in the cloud.
  final String id;
  final Values _card;

  String get name => _card['display_name'] as String? ?? '';
  String? get relationship => _card['relationship'] as String?;
  String? get dateOfBirth => _card['date_of_birth'] as String?;
}

/// The changes a patient can make to a choice list, all at one moment.
class PolicyEdits {
  const PolicyEdits._(this._at, this._phone);

  final DateTime _at;
  final String _phone;

  /// "All profiles": [kind] on or off.
  SyncPolicy all(SyncPolicy policy, SyncKind kind, {required bool isOn}) =>
      policy.withDefault(kind, isOn: isOn, at: _at, phone: _phone, newId: OwnSyncEngine._newId);

  /// A profile's own choice.
  SyncPolicy own(SyncPolicy policy, String profile, SyncKind kind, {required bool isOn}) =>
      policy.withOwn(profile, kind, isOn: isOn, at: _at, phone: _phone, newId: OwnSyncEngine._newId);

  /// "Use the same as all profiles".
  SyncPolicy same(SyncPolicy policy, String profile, SyncKind kind) =>
      policy.withoutOwn(profile, kind, at: _at, phone: _phone);

  SyncPolicy member(SyncPolicy policy, String profile, {required bool isOn}) =>
      policy.withMember(profile, isOn: isOn, at: _at, phone: _phone);

  SyncPolicy newProfiles(SyncPolicy policy, {required bool isOn}) =>
      policy.withNewProfiles(isOn: isOn, at: _at, phone: _phone);
}
