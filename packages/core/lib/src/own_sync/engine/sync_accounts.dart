import 'dart:convert';

import 'package:drift/drift.dart';
import 'package:meta/meta.dart';

import '../clock/sync_stamp.dart';
import '../policy/sync_policy.dart';

/// A synced copy this phone uses.
@immutable
class SyncedCopy {
  const SyncedCopy({required this.cloud, required this.setId, required this.policy, required this.cursor});

  final String cloud;
  final String setId;

  /// The choice list as last known; null until it has been read.
  final SyncPolicy? policy;
  final String? cursor;
}

/// What one account's sync is set to on this phone.
class SyncAccounts {
  const SyncAccounts(this._db, this._userId);

  final GeneratedDatabase _db;
  final String _userId;

  Variable<String> get _user => Variable.withString(_userId);

  Future<List<SyncedCopy>> copies() async => (await _db.customSelect(
        'SELECT cloud, set_id, policy, cursor FROM own_sync_cloud WHERE user_id = ? ORDER BY cloud',
        variables: [_user],
      ).get())
          .map(
            (r) => SyncedCopy(
              cloud: r.read<String>('cloud'),
              setId: r.read<String>('set_id'),
              policy: switch (r.read<String>('policy')) {
                '' => null,
                final text => SyncPolicy.fromJson(jsonDecode(text) as Map<String, Object?>),
              },
              cursor: r.readNullable<String>('cursor'),
            ),
          )
          .toList();

  Future<SyncedCopy?> copyIn(String cloud) async => (await copies()).where((c) => c.cloud == cloud).firstOrNull;

  /// Starts using a copy. From here on, changes are recorded.
  Future<void> use(String cloud, {required String setId, required SyncPolicy? policy, required bool isJoined}) =>
      _db.transaction(() async {
        await _db.customStatement('INSERT OR IGNORE INTO own_sync_account (user_id) VALUES (?)', [_userId]);
        // Left by a run that a sign-out cut short.
        await _db.customStatement(
          'DELETE FROM own_sync_object WHERE user_id = ? AND cloud = ?',
          [_userId, cloud],
        );
        await _db.customStatement(
          'INSERT INTO own_sync_cloud (user_id, cloud, set_id, policy, joined) VALUES (?, ?, ?, ?, ?)',
          [_userId, cloud, setId, _text(policy), if (isJoined) 1 else 0],
        );
      });

  /// Forgets a copy on this phone; the last one ends sync here.
  Future<void> stopUsing(String cloud) => _db.transaction(() async {
        await Future.forEach(
          const ['own_sync_cloud', 'own_sync_object'],
          (t) => _db.customStatement('DELETE FROM $t WHERE user_id = ? AND cloud = ?', [_userId, cloud]),
        );
        if ((await copies()).isNotEmpty) return;
        await Future.forEach(
          const ['own_sync_account', 'own_sync_profile', 'own_sync_version', 'own_sync_paused'],
          (t) => _db.customStatement('DELETE FROM $t WHERE user_id = ?', [_userId]),
        );
        await _db.customStatement('DELETE FROM own_sync_dirty WHERE NOT EXISTS (SELECT 1 FROM own_sync_account)');
      });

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
        await _db.customStatement('UPDATE own_sync_cloud SET cursor = NULL');
        await _db.customStatement('UPDATE own_sync_account SET full_scan = 1');
        return id;
      });

  /// Remembers how far this phone's clock is off, for what is decided between
  /// runs. The cloud's answer takes a varying moment to arrive, which is not
  /// worth a write.
  Future<void> keepClock(ClockCorrection correction) => _db.customStatement(
        'UPDATE own_sync_account SET clock_offset = ? WHERE user_id = ? AND ABS(clock_offset - ?) > ?',
        [
          correction.offset.inMilliseconds,
          _userId,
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
    return phoneTime
        .add(Duration(milliseconds: offset ?? 0))
        .subtract((offset ?? 0) < 0 ? _clockJitter : Duration.zero);
  }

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

  /// Says which profile here is [cloudProfile].
  Future<void> link(String cloudProfile, String localProfile) => _db.transaction(() async {
        await _db.customStatement(
          'INSERT OR REPLACE INTO own_sync_profile (user_id, cloud_profile, local_profile) VALUES (?, ?, ?)',
          [_userId, cloudProfile, localProfile],
        );
        if (cloudProfile == localProfile) return compareEverything();
        // Known until now under this phone's own id; it is compared again
        // under the shared one.
        await _db.customStatement(
          'DELETE FROM own_sync_version WHERE user_id = ? AND profile = ?',
          [_userId, localProfile],
        );
        await compareEverything();
      });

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
