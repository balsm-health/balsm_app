import 'package:core/core.dart';
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';

/// "Add what's missing" on the real app schema (foreign keys on, the
/// append-only dose-history guards in place). Placeholder values only.
void main() {
  late AppDatabase phone;
  late AppDatabase backup;

  setUp(() {
    phone = AppDatabase(NativeDatabase.memory());
    backup = AppDatabase(NativeDatabase.memory());
  });

  tearDown(() async {
    await phone.close();
    await backup.close();
  });

  Future<void> profile(AppDatabase db, String id, String user, {bool self = true, String? group}) => db.customStatement(
        'INSERT INTO health_profile (id, user_id, is_self, kind, group_id, updated_at) VALUES (?, ?, ?, ?, ?, ?)',
        [id, user, if (self) 1 else 0, if (self) 'self' else 'dependent', group, 't'],
      );
  Future<void> medicine(AppDatabase db, String id, String user, String profileId) => db.customStatement(
        'INSERT INTO medications (id, user_id, health_profile_id, name, schedule_type, schedule_config, start_date) '
        "VALUES (?, ?, ?, 'n', 'daily', '{}', 't')",
        [id, user, profileId],
      );
  Future<void> dose(AppDatabase db, String id, String med) => db.customStatement(
        "INSERT INTO dose_events (id, medication_id, scheduled_at, recorded_at, outcome) VALUES (?, ?, 't', 't', ?)",
        [id, med, 'taken'],
      );
  Future<void> allergy(AppDatabase db, String id, String profileId, {String name = 'n'}) => db.customStatement(
        "INSERT INTO allergy (id, health_profile_id, name, severity, created_at) VALUES (?, ?, ?, 'mild', 't')",
        [id, profileId, name],
      );
  Future<void> contact(AppDatabase db, String id, String profileId, {required bool primary}) => db.customStatement(
        "INSERT INTO emergency_contact (id, health_profile_id, name, phone, is_primary, created_at) VALUES (?, ?, 'n', '0', ?, 't')",
        [id, profileId, if (primary) 1 else 0],
      );
  Future<void> addGroup(AppDatabase db, String id, String user, String key) => db.customStatement(
        "INSERT INTO member_group (id, user_id, system_key, name, created_at) VALUES (?, ?, ?, '', 0)",
        [id, user, key],
      );
  Future<List<String>> rows(AppDatabase db, String sql) async =>
      (await db.customSelect(sql).get()).map((r) => r.data.values.join('|')).toList();

  Future<int> mergeOwn(String user) async {
    await prepareForMerge(backup, live: phone, into: MergeOwnAccount(user));
    return (await mergeDatabase(into: phone, from: backup)).added;
  }

  group('what describes a person', () {
    setUp(() async {
      await profile(phone, 'p1', 'u1');
      await profile(phone, 'd1', 'u1', self: false);
      await profile(backup, 'other-self', 'u1');
      await profile(backup, 'd1', 'u1', self: false);
      await phone.customStatement("UPDATE health_profile SET height_cm = 1.5 WHERE id = 'p1'");
      await backup.customStatement("UPDATE health_profile SET blood_type = 'x', height_cm = 2.5, sex = 'y'");
      await phone.customStatement("INSERT INTO account_details (user_id, bio, updated_at) VALUES ('u1', 'phone', 1)");
      await backup.customStatement(
        "INSERT INTO account_details (user_id, bio, handle, updated_at) VALUES ('u1', 'backup', 'h', 1)",
      );
    });

    test('is filled in where the self profile here has nothing, and never overwritten', () async {
      await mergeOwn('u1');
      expect(
        await rows(phone, "SELECT blood_type, height_cm, sex FROM health_profile WHERE id = 'p1'"),
        ['x|1.5|y'],
      );
    });

    test('is filled in for a dependent with the same id', () async {
      await mergeOwn('u1');
      expect(await rows(phone, "SELECT blood_type, height_cm FROM health_profile WHERE id = 'd1'"), ['x|2.5']);
    });

    test('is filled in in the account details', () async {
      await mergeOwn('u1');
      expect(await rows(phone, 'SELECT bio, handle FROM account_details'), ['phone|h']);
    });
  });

  group('own account', () {
    test('adds what only the backup has, keeps the phone version of the rest, children after parents', () async {
      await profile(phone, 'p1', 'u1');
      await medicine(phone, 'm1', 'u1', 'p1');
      await dose(phone, 'd1', 'm1');
      await allergy(phone, 'a1', 'p1', name: 'phone');

      await profile(backup, 'p1', 'u1');
      await medicine(backup, 'm1', 'u1', 'p1');
      await medicine(backup, 'm2', 'u1', 'p1');
      await dose(backup, 'd1', 'm1');
      await dose(backup, 'd2', 'm1');
      await dose(backup, 'd3', 'm2');
      await allergy(backup, 'a1', 'p1', name: 'backup');
      await allergy(backup, 'a2', 'p1');

      final added = await mergeOwn('u1');

      expect(added, 4);
      expect(await rows(phone, 'SELECT id FROM medications ORDER BY id'), ['m1', 'm2']);
      expect(await rows(phone, 'SELECT id, medication_id FROM dose_events ORDER BY id'), ['d1|m1', 'd2|m1', 'd3|m2']);
      expect(await rows(phone, 'SELECT id, name FROM allergy ORDER BY id'), ['a1|phone', 'a2|n']);
      // Nothing was updated or deleted: the append-only guards never fired
      // and are still in place.
      await expectLater(phone.customStatement("UPDATE dose_events SET outcome = 'x'"), throwsA(anything));
    });

    test("the backup's self profile folds into the phone's: no second self", () async {
      await profile(phone, 'p-new', 'u1');
      await profile(backup, 'p-old', 'u1');
      await profile(backup, 'p-kid', 'u1', self: false);
      await allergy(backup, 'a1', 'p-old');
      await allergy(backup, 'a2', 'p-kid');
      await medicine(backup, 'm1', 'u1', 'p-old');
      await dose(backup, 'd1', 'm1');

      await mergeOwn('u1');

      expect(await rows(phone, 'SELECT id, is_self FROM health_profile ORDER BY id'), ['p-kid|0', 'p-new|1']);
      expect(await rows(phone, 'SELECT id, health_profile_id FROM allergy ORDER BY id'), ['a1|p-new', 'a2|p-kid']);
      expect(await rows(phone, 'SELECT health_profile_id FROM medications'), ['p-new']);
      expect(await rows(phone, 'SELECT id FROM dose_events'), ['d1']);
    });

    test("another account's rows in the backup are left out", () async {
      await profile(phone, 'p1', 'u1');
      await profile(backup, 'p1', 'u1');
      await profile(backup, 'p2', 'u2');
      await medicine(backup, 'm2', 'u2', 'p2');
      await dose(backup, 'd2', 'm2');
      await allergy(backup, 'a2', 'p2');

      await mergeOwn('u1');

      expect(await rows(phone, 'SELECT id FROM health_profile'), ['p1']);
      expect(await rows(phone, 'SELECT id FROM medications'), isEmpty);
      expect(await rows(phone, 'SELECT id FROM dose_events'), isEmpty);
      expect(await rows(phone, 'SELECT id FROM allergy'), isEmpty);
    });

    test('a default group the phone has is not added twice', () async {
      await addGroup(phone, 'g-phone', 'u1', 'family');
      await profile(phone, 'p1', 'u1');
      await addGroup(backup, 'g-backup', 'u1', 'family');
      await addGroup(backup, 'g-other', 'u1', 'neighbours');
      await profile(backup, 'p1', 'u1');
      await profile(backup, 'p-kid', 'u1', self: false, group: 'g-backup');

      await mergeOwn('u1');

      expect(await rows(phone, 'SELECT id FROM member_group ORDER BY id'), ['g-other', 'g-phone']);
      expect(await rows(phone, "SELECT group_id FROM health_profile WHERE id = 'p-kid'"), ['g-phone']);
    });

    test('a profile with a primary contact on the phone gets the backup ones as non-primary', () async {
      await profile(phone, 'p1', 'u1');
      await contact(phone, 'c1', 'p1', primary: true);
      await profile(backup, 'p1', 'u1');
      await contact(backup, 'c2', 'p1', primary: true);

      await mergeOwn('u1');

      expect(await rows(phone, 'SELECT id, is_primary FROM emergency_contact ORDER BY id'), ['c1|1', 'c2|0']);
    });

    test('merging the same backup twice adds nothing the second time', () async {
      await profile(phone, 'p1', 'u1');
      await profile(backup, 'p1', 'u1');
      await medicine(backup, 'm1', 'u1', 'p1');
      await dose(backup, 'd1', 'm1');
      expect(await mergeOwn('u1'), 2);
      expect((await mergeDatabase(into: phone, from: backup)).added, 0);
    });

    test('sync state, caches and the profile selection are never merged', () async {
      await profile(phone, 'p1', 'u1');
      await profile(backup, 'p1', 'u1');
      await backup.customStatement(
        "INSERT INTO sync_outbox (user_id, entity, entity_id, op, payload, created_at) VALUES ('u1','e','x','o','{}',0)",
      );
      await backup
          .customStatement("INSERT INTO active_profile (user_id, health_profile_id, selected_at) VALUES ('u1','p1',0)");
      await mergeOwn('u1');
      expect(await rows(phone, 'SELECT COUNT(*) FROM sync_outbox'), ['0']);
      expect(await rows(phone, 'SELECT COUNT(*) FROM active_profile'), ['0']);
    });

    test('a row whose parent is nowhere fails the whole merge and changes nothing', () async {
      await profile(phone, 'p1', 'u1');
      await profile(backup, 'p1', 'u1');
      await medicine(backup, 'm1', 'u1', 'p1');
      await backup.customStatement('PRAGMA foreign_keys = OFF');
      await dose(backup, 'd-orphan', 'm-gone');
      await expectLater(mergeOwn('u1'), throwsA(anything));
      expect(await rows(phone, 'SELECT id FROM medications'), isEmpty);
      expect(await rows(phone, 'SELECT id FROM dose_events'), isEmpty);
    });
  });

  group("someone else's backup", () {
    test('becomes a separate family profile of the phone account, never merged into its own', () async {
      await profile(phone, 'p-me', 'me');
      await allergy(phone, 'a-me', 'p-me');
      await profile(backup, 'p-them', 'them');
      await medicine(backup, 'm1', 'them', 'p-them');
      await dose(backup, 'd1', 'm1');
      await allergy(backup, 'a1', 'p-them');

      await prepareForMerge(
        backup,
        live: phone,
        into: const MergeAsSeparateProfile(from: 'them', to: 'me', displayName: 'Name'),
      );
      await mergeDatabase(into: phone, from: backup);

      expect(
        await rows(phone, 'SELECT id, user_id, is_self, kind, display_name FROM health_profile ORDER BY id'),
        ['p-me|me|1|self|null', 'p-them|me|0|dependent|Name'],
      );
      expect(await rows(phone, 'SELECT id, health_profile_id FROM allergy ORDER BY id'), ['a-me|p-me', 'a1|p-them']);
      expect(await rows(phone, 'SELECT user_id, health_profile_id FROM medications'), ['me|p-them']);
      expect(await rows(phone, 'SELECT id FROM dose_events'), ['d1']);
      expect(await rows(phone, "SELECT COUNT(*) FROM health_profile WHERE user_id = 'them'"), ['0']);
    });
  });
}
