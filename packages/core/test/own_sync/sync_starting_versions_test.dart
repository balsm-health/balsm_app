import 'package:core/core.dart' show AppDatabase, mergeDatabase;
import 'package:core/src/own_sync/engine/own_sync_engine.dart';
import 'package:core/src/own_sync/engine/sync_review.dart';
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';

import 'sim/sim_phones.dart';

/// What was on a phone before it synced, and what was never filled in, is not
/// a change the patient makes now. What they clear on purpose is one.
void main() {
  late SimWorld world;
  late SimPhone a;
  late SimPhone b;
  setUp(() async {
    world = SimWorld();
    a = await world.phone('a');
    b = await world.phone('b');
  });
  tearDown(() => world.close());

  Future<void> settle() async {
    for (final phone in [a, b, a, b]) {
      await phone.sync(world.drive);
    }
  }

  Future<List<Object?>> onBoth(String sql) async => [...await a.values(sql), ...await b.values(sql)];

  group('"Same person?"', () {
    Future<List<Object?>> kid(String column) async => [
          ...await a.values("SELECT $column FROM health_profile WHERE id = 'kid-a'"),
          ...await b.values("SELECT $column FROM health_profile WHERE id = 'kid-b'"),
        ];

    setUp(() async {
      await a.addMember('kid-a', name: 'Name There');
      await a.write("UPDATE health_profile SET blood_type = 'O+' WHERE id = 'kid-a'");
      await b.addMember('kid-b', name: 'Name Here');
      await b.write("UPDATE health_profile SET weight_kg = 12 WHERE id = 'kid-b'");
      await a.start(world.drive);
      await a.choose(world.drive, (p, e) => e.member(p, 'kid-a', isOn: true));
      await a.sync(world.drive);
      await a.write("UPDATE health_profile SET display_name = 'Renamed There' WHERE id = 'kid-a'");
      await a.sync(world.drive);
      await b.join(world.drive);
      await b.sync(world.drive);
    });

    Future<void> answer() async {
      await b.engine.linkProfile('kid-a', 'kid-b');
      await settle();
    }

    test('what this phone never filled in is kept from the other', () async {
      await answer();
      expect(await kid('blood_type'), ['O+', 'O+']);
    });

    test('what only this phone had reaches the other', () async {
      await answer();
      expect(await kid('weight_kg'), [12.0, 12.0]);
    });

    test('a name changed while syncing is not undone', () async {
      await answer();
      expect(await kid('display_name'), ['Renamed There', 'Renamed There']);
    });

    test('a name changed here after joining, before the answer, is a change', () async {
      await b.write("UPDATE health_profile SET display_name = 'Renamed Here' WHERE id = 'kid-b'");
      await answer();
      expect(await kid('display_name'), ['Renamed Here', 'Renamed Here']);
    });

    test('a field cleared after the answer is cleared on both', () async {
      await answer();
      await b.write("UPDATE health_profile SET blood_type = NULL WHERE id = 'kid-b'");
      await settle();
      expect(await kid('blood_type'), [null, null]);
    });

    test('a field cleared after the answer, before the next run, is cleared on both', () async {
      await b.write("UPDATE health_profile SET weight_kg = NULL WHERE id = 'kid-b'");
      await answer();
      expect(await kid('weight_kg'), [null, null]);
    });

    test('a scan about them names them on both', () async {
      await b.write(
        'INSERT INTO pregnancy (id, health_profile_id, due_date, created_at) '
        "VALUES ('g', 'self-b', '2020-12-01', 1)",
      );
      await b.write(
        'INSERT INTO pregnancy_item (id, pregnancy_id, about, kind, recorded_on, created_at) '
        "VALUES ('i', 'g', 'baby', 'scan', '2020-05-01', 1)",
      );
      await b.write("INSERT INTO pregnancy_item_baby (item_id, health_profile_id) VALUES ('i', 'kid-b')");
      await b.sync(world.drive);
      await answer();
      expect(await onBoth('SELECT health_profile_id FROM pregnancy_item_baby'), ['kid-a', 'kid-b']);
    });

    test('nothing is waiting after the answer', () async {
      await b.engine.linkProfile('kid-a', 'kid-b');
      await b.sync(world.drive);
      expect(await b.values('SELECT item_id FROM own_sync_version WHERE held = 1'), isEmpty);
    });

    test('one that already stands for someone who syncs cannot stand for another', () async {
      await answer();
      await expectLater(b.engine.linkProfile('kid-c', 'kid-b'), throwsA(isA<OwnSyncProfileInUseException>()));
    });
  });

  group('an edit between joining and the first run', () {
    setUp(() async {
      await a.write("UPDATE health_profile SET blood_type = 'O+', height_cm = 170");
      await b.write('UPDATE health_profile SET height_cm = 171');
      await a.start(world.drive);
      await a.sync(world.drive);
      await b.join(world.drive);
      await b.write('UPDATE health_profile SET weight_kg = 70');
      await settle();
    });

    test('reaches the other phone', () async {
      expect(await onBoth('SELECT weight_kg FROM health_profile'), [70.0, 70.0]);
    });
    test('does not empty the fields next to it', () async {
      expect(await onBoth('SELECT blood_type FROM health_profile'), ['O+', 'O+']);
    });
  });

  test('an edit between turning sync on and the first run does not empty the fields next to it', () async {
    await a.addProvider('x', phone: '1');
    await b.addProvider('x', phone: '1');
    await b.write("UPDATE care_provider SET notes = 'n'");
    await a.start(world.drive);
    await a.write("UPDATE care_provider SET phone = '2'");
    await a.sync(world.drive);
    await b.join(world.drive);
    await settle();
    expect(await onBoth("SELECT phone || '-' || notes FROM care_provider"), ['2-n', '2-n']);
  });

  test('a field cleared between joining and the first run is cleared on both', () async {
    await a.addProvider('x', phone: '1');
    await b.addProvider('x', phone: '1');
    await a.start(world.drive);
    await a.sync(world.drive);
    await b.join(world.drive);
    await b.write('UPDATE care_provider SET phone = NULL');
    await settle();
    expect(await onBoth('SELECT phone FROM care_provider'), [null, null]);
  });

  group("the account holder's profile made here only after joining", () {
    setUp(() async {
      await a.write("UPDATE health_profile SET blood_type = 'O+'");
      await a.start(world.drive);
      await a.sync(world.drive);
      await b.db.customStatement('DELETE FROM health_profile');
      await b.join(world.drive);
      await b.sync(world.drive);
      await b.write(
        "INSERT INTO health_profile (id, user_id, is_self, weight_kg, updated_at) VALUES ('self-b', 'user-b', 1, 70, '9')",
      );
      await settle();
    });

    test('empties nothing', () async {
      expect(await onBoth('SELECT blood_type FROM health_profile'), ['O+', 'O+']);
    });
    test('is not taken for a family member', () async {
      expect(await b.values('SELECT id FROM health_profile'), ['self-b']);
    });
  });

  test('an item added again after it was deleted does not get its old values back', () async {
    await a.start(world.drive);
    await a.addProvider('x', phone: 'old');
    await a.sync(world.drive);
    await b.join(world.drive);
    await b.sync(world.drive);
    await a.write('DELETE FROM care_provider');
    await a.sync(world.drive);
    await a.addProvider('x');
    await settle();
    expect(await onBoth('SELECT phone FROM care_provider'), [null, null]);
  });

  group('differing copies of one backup', () {
    final kinds = <String, (Future<void> Function(SimPhone, int), String, String)>{
      'a medicine': ((p, n) => p.addMedicine('x', dose: '$n'), 'UPDATE medications SET dose_amount = ?', 'dose_amount'),
      'a reading': ((p, n) => p.addCheckIn('x', heartRate: n), 'UPDATE check_in SET heart_rate = ?', 'heart_rate'),
      'a check-in': ((p, n) => p.addCheckIn('x', mood: n), 'UPDATE check_in SET mood = ?', 'mood'),
    };

    for (final MapEntry(key: name, value: (add, change, column)) in kinds.entries) {
      /// A's was 1 and is changed to 3 while it syncs; B joins with [here].
      Future<void> joinWith(int here) async {
        await add(a, 1);
        await add(b, here);
        await a.start(world.drive);
        await a.sync(world.drive);
        await a.write(change, [3]);
        await a.sync(world.drive);
        await b.join(world.drive);
        await settle();
      }

      List<String> versionsIn(List<SyncReview> reviews) =>
          reviews.expand((r) => r.versions.values.expand((v) => v)).map((v) => '${v.value[column]}').toList();

      test('$name: another version than the one changed is asked about here', () async {
        await joinWith(2);
        expect(versionsIn(await b.engine.reviews()), ['2', '3']);
      });
      test('$name: another version than the one changed is asked about there', () async {
        await joinWith(2);
        expect(versionsIn(await a.engine.reviews()), ['2', '3']);
      });
      test('$name: the version that was changed is not asked about', () async {
        await joinWith(1);
        expect([...await a.engine.reviews(), ...await b.engine.reviews()], isEmpty);
      });
      test('$name: the version it was changed to is not asked about', () async {
        await joinWith(3);
        expect([...await a.engine.reviews(), ...await b.engine.reviews()], isEmpty);
      });
      test('$name: the version it was changed to is not asked about after the next edit', () async {
        await joinWith(3);
        await a.write(change, [4]);
        await settle();
        expect([...await a.engine.reviews(), ...await b.engine.reviews()], isEmpty);
      });
    }
  });

  group('what the app does by itself', () {
    test('a contact made primary elsewhere stays so, though this phone settles two later', () async {
      Future<void> contact(SimPhone p, String id) => p.write(
            'INSERT INTO emergency_contact (id, health_profile_id, name, phone, is_primary, created_at) '
            "VALUES ('$id', 'self-${p.name}', 'Invented', '1', 1, '2020-01-01')",
          );
      await a.start(world.drive);
      await contact(a, 'chosen');
      await a.sync(world.drive);
      await b.join(world.drive);
      await contact(b, 'other');
      // A changes it twice without reaching the cloud.
      world.drive.onCall = failing('put');
      await a.write('UPDATE emergency_contact SET is_primary = 0');
      await a.sync(world.drive);
      await a.write('UPDATE emergency_contact SET is_primary = 1');
      await a.sync(world.drive);
      world.drive.onCall = null;
      await b.sync(world.drive);
      await settle();
      expect(await onBoth('SELECT id FROM emergency_contact WHERE is_primary = 1'), ['chosen', 'chosen']);
    });

    test('a profile added automatically does not undo "do not sync them"', () async {
      await a.addMember('kid');
      await b.addMember('kid');
      await a.start(world.drive);
      await a.choose(world.drive, (p, e) => e.newProfiles(p, isOn: true));
      await a.sync(world.drive);
      await b.join(world.drive);
      await b.sync(world.drive);
      await a.choose(world.drive, (p, e) => e.member(p, 'kid', isOn: false));
      b.mayAddProfiles = true;
      await b.sync(world.drive);
      await settle();
      expect((await b.engine.policyOf('drive'))!.takesPart('kid'), isFalse);
    });

    test('"keep it" after a deletion does not undo an edit of another field', () async {
      await a.start(world.drive);
      await a.addAllergy('x');
      await a.sync(world.drive);
      await b.join(world.drive);
      await b.sync(world.drive);
      await b.write("UPDATE allergy SET severity = 'severe'");
      await a.write('DELETE FROM allergy');
      await settle();
      await b.write("UPDATE allergy SET name = 'Renamed'");
      world.pass(const Duration(minutes: 1));
      await a.engine.answerDeletion((await a.engine.reviews()).single, keep: true);
      await settle();
      expect(await onBoth('SELECT name FROM allergy'), ['Renamed', 'Renamed']);
    });
  });

  group('a difference with no record of when it was made', () {
    setUp(() async {
      await a.start(world.drive);
      await a.addProvider('x', phone: '1');
      await a.sync(world.drive);
      await b.join(world.drive);
      await b.sync(world.drive);
    });

    /// Puts [a] back to how it was after [change], with the record of it lost.
    Future<void> restoredAfter(String change, {required String then}) async {
      await a.write(change);
      final backup = await a.backup();
      await b.write(then);
      await settle();
      await a.restore(backup);
      await a.db.customStatement('DELETE FROM own_sync_dirty');
      await settle();
    }

    test('does not beat a newer edit', () async {
      await restoredAfter("UPDATE care_provider SET phone = '2'", then: "UPDATE care_provider SET phone = '3'");
      expect(await onBoth('SELECT phone FROM care_provider'), ['3', '3']);
    });

    test('does not delete what was edited since', () async {
      await restoredAfter('DELETE FROM care_provider', then: "UPDATE care_provider SET phone = '3'");
      expect(await onBoth('SELECT phone FROM care_provider'), ['3', '3']);
    });

    test('still reaches the other phone when nothing newer is there', () async {
      await a.write("UPDATE care_provider SET phone = '2'");
      await a.db.customStatement('DELETE FROM own_sync_dirty');
      await a.engine.resume();
      await settle();
      expect(await onBoth('SELECT phone FROM care_provider'), ['2', '2']);
    });

    test('"Add what is missing" does not beat what the other phone changed', () async {
      final backup = AppDatabase(NativeDatabase.memory());
      addTearDown(backup.close);
      await b.addProvider('y', phone: 'new');
      await backup.customStatement(
        "INSERT INTO health_profile (id, user_id, is_self, updated_at) VALUES ('self-a', 'user-a', 1, '1')",
      );
      await backup.customStatement(
        'INSERT INTO care_provider (id, health_profile_id, type, name, phone, created_at) '
        "VALUES ('y', 'self-a', 'doctor', 'Invented Clinic', 'old', 1)",
      );
      await mergeDatabase(into: a.db, from: backup);
      world.pass(const Duration(minutes: 1));
      await settle();
      expect(await onBoth("SELECT phone FROM care_provider WHERE id = 'y'"), ['new', 'new']);
    });
  });

  test('a field this phone learns of with an app update does not empty it elsewhere', () async {
    await a.start(world.drive);
    await a.addProvider('x', phone: '1');
    await a.write("UPDATE care_provider SET notes = 'n'");
    await a.sync(world.drive);
    await b.join(world.drive);
    await b.sync(world.drive);
    // As the older app left it: no notes in the row, nor known of.
    await b.db.customStatement('UPDATE care_provider SET notes = NULL');
    await b.db.customStatement(
      "UPDATE own_sync_version SET state = json_remove(state, ?) WHERE entity = 'care_provider'",
      [r'$.g.notes'],
    );
    await b.write("UPDATE care_provider SET phone = '2'");
    await b.sync(world.drive);
    await settle();
    expect(await onBoth("SELECT phone || '-' || notes FROM care_provider"), ['2-n', '2-n']);
  });
}
