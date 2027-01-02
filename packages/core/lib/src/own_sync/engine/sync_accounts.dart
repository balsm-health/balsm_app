import 'dart:convert';

import 'package:drift/drift.dart';
import 'package:meta/meta.dart';

import '../clock/sync_stamp.dart';
import '../policy/sync_policy.dart';

/// A synced copy this phone uses.
@immutable
class SyncedCopy {
  const SyncedCopy({
    required this.cloud,
    required this.setId,
    required this.policy,
    required this.cursor,
    required this.wasSeen,
    this.account,
    this.listedAt,
    this.header,
    this.missingSince,
    this.isGone = false,
  });

  final String cloud;
  final String setId;

  /// The provider's account it is in (`SyncStore.accountId`); null for one
  /// made before that was kept.
  final String? account;

  /// The choice list as last known; null until it has been read.
  final SyncPolicy? policy;
  final String? cursor;

  /// When everything in it was last listed, by the cloud's clock.
  final DateTime? listedAt;

  /// How long to rely on lists of changes. A full listing can miss what was
  /// written just before it, and a list of changes never names that again.
  static const _relistAfter = Duration(hours: 1);

  bool mustRelist(DateTime cloudTime) => listedAt == null || cloudTime.difference(listedAt!) >= _relistAfter;

  /// Whether this phone made it or has read it: one that is not there then
  /// is gone, and not merely not listed yet.
  final bool wasSeen;

  /// The name of its first object, once known.
  final String? header;

  /// Since when the cloud was asked for [header] in vain, by its own clock.
  final DateTime? missingSince;

  /// Whether it is proven to have been deleted.
  final bool isGone;
}

/// The set ids of the copies any account on this phone uses: those are never
/// to be deleted as left over.
Future<Set<String>> syncedCopiesInUse(GeneratedDatabase db) async =>
    (await db.customSelect('SELECT set_id FROM own_sync_cloud').get()).map((r) => r.read<String>('set_id')).toSet();

/// The random id of this installation's database: another one after Balsm was
/// installed again, or a backup was restored.
Future<String> ownSyncInstallation(GeneratedDatabase db) => SyncAccounts(db, '').phoneId();

/// What one account's sync is set to on this phone.
class SyncAccounts {
  const SyncAccounts(this._db, this._userId);

  final GeneratedDatabase _db;
  final String _userId;

  Variable<String> get _user => Variable.withString(_userId);

  Future<List<SyncedCopy>> copies() async => (await _db.customSelect(
        'SELECT cloud, set_id, account, policy, cursor, listed_at, seen_copy, header, missing_since, gone '
        'FROM own_sync_cloud WHERE user_id = ? ORDER BY cloud',
        variables: [_user],
      ).get())
          .map(
            (r) => SyncedCopy(
              cloud: r.read<String>('cloud'),
              setId: r.read<String>('set_id'),
              account: r.readNullable<String>('account'),
              policy: switch (r.read<String>('policy')) {
                '' => null,
                final text => SyncPolicy.fromJson(jsonDecode(text) as Map<String, Object?>),
              },
              cursor: r.readNullable<String>('cursor'),
              wasSeen: r.read<bool>('seen_copy'),
              header: r.readNullable<String>('header'),
              listedAt: _time(r.readNullable<int>('listed_at')),
              missingSince: _time(r.readNullable<int>('missing_since')),
              isGone: r.read<bool>('gone'),
            ),
          )
          .toList();

  static DateTime? _time(int? ms) => ms == null ? null : DateTime.fromMillisecondsSinceEpoch(ms, isUtc: true);

  Future<SyncedCopy?> copyIn(String cloud) async => (await copies()).where((c) => c.cloud == cloud).firstOrNull;

  /// Starts using a copy. From here on, changes are recorded. [isJoined] when
  /// it was made here: there is nobody in it to ask about, and it was seen.
  Future<void> use(
    String cloud, {
    required String setId,
    required String account,
    required SyncPolicy? policy,
    required bool isJoined,
  }) =>
      _db.transaction(() async {
        await _db.customStatement('INSERT OR IGNORE INTO own_sync_account (user_id) VALUES (?)', [_userId]);
        // Starting again after a stop: the choices are being shown now.
        if ((await copies()).isEmpty) await resume();
        // Left by a run that a sign-out cut short.
        await _db.customStatement(
          'DELETE FROM own_sync_object WHERE user_id = ? AND cloud = ?',
          [_userId, cloud],
        );
        await _db.customStatement('DELETE FROM own_sync_sent WHERE user_id = ? AND cloud = ?', [_userId, cloud]);
        await _db.customStatement(
          'INSERT INTO own_sync_cloud (user_id, cloud, set_id, account, policy, joined, seen_copy) '
          'VALUES (?, ?, ?, ?, ?, ?, ?)',
          [_userId, cloud, setId, account, _text(policy), if (isJoined) 1 else 0, if (isJoined) 1 else 0],
        );
      });

  /// Forgets a copy on this phone; the last one ends sync here.
  ///
  /// What is known of the items stays, and changes go on being recorded, on
  /// this phone only: joining again can then tell what the patient changed in
  /// between, and when, from what the other phones changed.
  Future<void> stopUsing(String cloud) => _db.transaction(() async {
        await Future.forEach(
          const ['own_sync_cloud', 'own_sync_object', 'own_sync_upload', 'own_sync_waiting', 'own_sync_sent'],
          (t) => _db.customStatement('DELETE FROM $t WHERE user_id = ? AND cloud = ?', [_userId, cloud]),
        );
        if ((await copies()).isNotEmpty) return;
        await _db.customStatement('DELETE FROM own_sync_paused WHERE user_id = ?', [_userId]);
      });

  /// Whether sync was stopped here and what was known then is still kept.
  Future<bool> hasStopped() async => await _flag('1') && (await copies()).isEmpty;

  Future<void> keepPolicy(String cloud, SyncPolicy policy) => _db.customStatement(
        'UPDATE own_sync_cloud SET policy = ? WHERE user_id = ? AND cloud = ? AND policy <> ?',
        [_text(policy), _userId, cloud, _text(policy)],
      );

  static String _text(SyncPolicy? policy) => policy == null ? '' : jsonEncode(policy.toJson());

  /// The random id this installation signs its changes with. A new one after
  /// a restore: then the cloud is read again from the start, and everything
  /// here is compared.
  Future<String> phoneId() => _db.transaction(() async {
        final known = (await _db.customSelect('SELECT phone_id FROM own_sync_installation').get()).firstOrNull;
        if (known != null) return known.read<String>('phone_id');
        final id = SyncStamp.newPhoneId();
        await _db.customStatement('INSERT INTO own_sync_installation (phone_id) VALUES (?)', [id]);
        await _db.customStatement('UPDATE own_sync_cloud SET cursor = NULL, missing_since = NULL, gone = 0');
        await _db.customStatement('UPDATE own_sync_account SET full_scan = 1');
        return id;
      });

  /// Remembers how far this phone's clock is off, for what is decided between
  /// runs. The cloud's answer takes a varying moment to arrive, which is not
  /// worth a write; but a clock that turns out to be faster always is, so that
  /// [cloudTime] is never ahead of the cloud's.
  Future<void> keepClock(ClockCorrection correction) => _db.customStatement(
        'UPDATE own_sync_account SET clock_offset = ? WHERE user_id = ? AND (clock_offset > ? OR ? - clock_offset > ?)',
        [
          correction.offset.inMilliseconds,
          _userId,
          correction.offset.inMilliseconds,
          correction.offset.inMilliseconds,
          _clockJitter.inMilliseconds,
        ],
      );

  static const _clockJitter = Duration(seconds: 30);

  /// [phoneTime] by the cloud's clock, as far as it is known. A little early
  /// rather than late: a time later than the cloud's own reads differently on
  /// the other phones.
  Future<DateTime> cloudTime(DateTime phoneTime) async {
    final offset = (await _db.customSelect(
      'SELECT clock_offset FROM own_sync_account WHERE user_id = ?',
      variables: [_user],
    ).get())
        .firstOrNull
        ?.read<int>('clock_offset');
    return phoneTime.add(Duration(milliseconds: offset ?? 0));
  }

  /// Whether the account has no login on Balsm's server, as last said.
  Future<bool> isDeviceOnly() => _flag('device_only = 1');

  /// Everything is compared again when that changed.
  Future<void> keepDeviceOnly({required bool isDeviceOnly}) => _db.customStatement(
        'UPDATE own_sync_account SET device_only = ?, full_scan = 1 WHERE user_id = ? AND device_only <> ?',
        [if (isDeviceOnly) 1 else 0, _userId, if (isDeviceOnly) 1 else 0],
      );

  Future<bool> isPaused() => _flag('paused IS NOT NULL');

  Future<bool> isFullScan() => _flag('full_scan = 1');

  Future<bool> _flag(String condition) async => (await _db.customSelect(
        'SELECT 1 FROM own_sync_account WHERE user_id = ? AND $condition',
        variables: [_user],
      ).get())
          .isNotEmpty;

  /// Carries on after an account change, comparing everything.
  Future<void> resume() =>
      _db.customStatement('UPDATE own_sync_account SET paused = NULL, full_scan = 1 WHERE user_id = ?', [_userId]);

  Future<void> compareEverything() =>
      _db.customStatement('UPDATE own_sync_account SET full_scan = 1 WHERE user_id = ?', [_userId]);

  Future<void> comparedEverything() =>
      _db.customStatement('UPDATE own_sync_account SET full_scan = 0 WHERE user_id = ?', [_userId]);

  /// The copy is there, and [header] is the name of its first object.
  Future<void> setSeen(String cloud, {required String header}) => _db.customStatement(
        'UPDATE own_sync_cloud SET seen_copy = 1, header = ?, missing_since = NULL, gone = 0 '
        'WHERE user_id = ? AND cloud = ? AND (seen_copy = 0 OR header IS NOT ? OR missing_since IS NOT NULL OR gone = 1)',
        [header, _userId, cloud, header],
      );

  Future<void> setMissing(String cloud, {required DateTime since}) => _db.customStatement(
        'UPDATE own_sync_cloud SET missing_since = ? WHERE user_id = ? AND cloud = ?',
        [since.millisecondsSinceEpoch, _userId, cloud],
      );

  Future<void> setGone(String cloud) => _db.customStatement(
        'UPDATE own_sync_cloud SET gone = 1 WHERE user_id = ? AND cloud = ? AND gone = 0',
        [_userId, cloud],
      );

  Future<void> keepAccount(String cloud, String account) => _db.customStatement(
        'UPDATE own_sync_cloud SET account = ? WHERE user_id = ? AND cloud = ?',
        [account, _userId, cloud],
      );

  /// Whether the patient has said which family profiles are the same.
  Future<bool> isJoined(String cloud) async => (await _db.customSelect(
        'SELECT 1 FROM own_sync_cloud WHERE user_id = ? AND cloud = ? AND joined = 1',
        variables: [_user, Variable.withString(cloud)],
      ).get())
          .isNotEmpty;

  Future<void> setJoined(String cloud) => _db.customStatement(
        'UPDATE own_sync_cloud SET joined = 1 WHERE user_id = ? AND cloud = ?',
        [_userId, cloud],
      );

  /// The tags of the objects known to be in [cloud].
  Future<Set<String>> tagsIn(String cloud) => _ofObjects('tag', cloud);

  /// The names of the objects known to be in [cloud].
  Future<Set<String>> namesIn(String cloud) => _ofObjects('name', cloud);

  Future<Set<String>> _ofObjects(String column, String cloud) async => (await _db.customSelect(
        'SELECT DISTINCT $column AS v FROM own_sync_object WHERE user_id = ? AND cloud = ?',
        variables: [_user, Variable.withString(cloud)],
      ).get())
          .map((r) => r.read<String>('v'))
          .toSet();

  Future<Map<String, DateTime>> agreements() async => Map.fromEntries(
        (await _db.customSelect('SELECT profile, at FROM own_sync_agreed WHERE user_id = ?', variables: [_user]).get())
            .map((r) => MapEntry(r.read<String>('profile'), _time(r.read<int>('at'))!)),
      );

  /// The first time counts.
  Future<void> agree(String profile, {required DateTime at}) => _db.customStatement(
        'INSERT OR IGNORE INTO own_sync_agreed (user_id, profile, at) VALUES (?, ?, ?)',
        [_userId, profile, at.millisecondsSinceEpoch],
      );

  Future<void> unpause({required String kind, required String profile}) => _db.customStatement(
        'DELETE FROM own_sync_paused WHERE user_id = ? AND kind = ? AND profile = ?',
        [_userId, kind, profile],
      );

  Future<List<({String kind, String profile, int missing})>> pausedKinds() async => (await _db.customSelect(
        'SELECT kind, profile, missing FROM own_sync_paused WHERE user_id = ? ORDER BY kind, profile',
        variables: [_user],
      ).get())
          .map(
            (r) => (kind: r.read<String>('kind'), profile: r.read<String>('profile'), missing: r.read<int>('missing')),
          )
          .toList();
}
