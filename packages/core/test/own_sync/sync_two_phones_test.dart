import 'package:core/src/own_sync/engine/own_sync_engine.dart';
import 'package:core/src/own_sync/model/sync_kind.dart';
import 'package:core/src/own_sync/status/scope_status.dart';
import 'package:flutter_test/flutter_test.dart';

import 'sim/sim_phones.dart';

void main() {
  late SimPair pair;
  late SimPhone a;
  late SimPhone b;
  setUp(() async {
    pair = await SimPair.create();
    (a, b) = (pair.a, pair.b);
  });
  tearDown(() => pair.world.close());

  group('what one phone adds, the other shows', () {
    final kinds = <String, (Future<void> Function(SimPhone), String)>{
      'care team': ((p) => p.addProvider('x', phone: '1'), 'SELECT name, phone, type FROM care_provider'),
      'allergy': ((p) => p.addAllergy('x'), 'SELECT name, severity FROM allergy'),
      'medicine': ((p) => p.addMedicine('x'), 'SELECT name, dose_amount, start_date FROM medications'),
      'reading': ((p) => p.addCheckIn('x', heartRate: 61), 'SELECT heart_rate, mood, recorded_at FROM check_in'),
      'check-in': ((p) => p.addCheckIn('x', mood: 3, note: 'n'), 'SELECT mood, note FROM check_in'),
      'lab test': ((p) => p.addRecord('x'), 'SELECT title, type, source FROM health_record'),
    };
    kinds.entries.map((e) => (e.key, e.value.$1, e.value.$2)).forEach((kind) {
      final (name, add, query) = kind;
      test(name, () async {
        await add(a);
        await pair.settle();
        expect(await b.rows(query), await a.rows(query));
      });
    });

    test('a dose of a medicine', () async {
      await a.addMedicine('m');
      await a.addDose('d');
      await pair.settle();
      expect(await b.values('SELECT outcome FROM dose_events'), ['taken']);
    });

    test('symptoms and pain sites of a check-in', () async {
      await a.addCheckIn('c', mood: 2);
      await a.write("INSERT INTO check_in_symptom (check_in_id, symptom_id, blood) VALUES ('c', 'cough', 1)");
      await a.write("INSERT INTO check_in_pain_region (check_in_id, region_id) VALUES ('c', 'knee')");
      await pair.settle();
      expect(
        await b.rows('SELECT symptom_id, blood, region_id FROM check_in_symptom JOIN check_in_pain_region'),
        [
          {'symptom_id': 'cough', 'blood': 1, 'region_id': 'knee'},
        ],
      );
    });

    test('who added it', () async {
      await a.addRecord('r');
      await a.write(
        'INSERT INTO entry_provenance (id, health_profile_id, entry_kind, entry_id, actor_kind, action, occurred_at) '
        "VALUES ('e', 'self-a', 'health_record', 'r', 'family', 'added', '2020-01-01')",
      );
      await pair.settle();
      expect(await b.rows('SELECT id, health_profile_id, entry_id FROM entry_provenance'), [
        {'id': 'e', 'health_profile_id': 'self-b', 'entry_id': 'r'},
      ]);
    });

    test("under the other phone's own account and profile", () async {
      await a.addRecord('r');
      await pair.settle();
      expect(await b.rows('SELECT user_id, health_profile_id FROM health_record'), [
        {'user_id': 'user-b', 'health_profile_id': 'self-b'},
      ]);
    });

    test('a file path stays behind', () async {
      await a.addRecord('r');
      await pair.settle();
      expect(await b.values('SELECT file_path FROM health_record'), [null]);
    });

    test('an edit of a record keeps the path the phone has', () async {
      await a.addRecord('r');
      await pair.settle();
      await b.write("UPDATE health_record SET title = 'Renamed'");
      await pair.settle();
      expect(await a.rows('SELECT title, file_path FROM health_record'), [
        {'title': 'Renamed', 'file_path': 'private/r.enc'},
      ]);
    });

    test('blood type of the same person', () async {
      await a.write("UPDATE health_profile SET blood_type = 'O+' WHERE is_self = 1");
      await pair.settle();
      expect(await b.values('SELECT blood_type FROM health_profile'), ['O+']);
    });
  });

  test('an empty new phone never clears what the first one has', () async {
    final world = SimWorld();
    addTearDown(world.close);
    final first = await world.phone('a');
    await first.write("UPDATE health_profile SET blood_type = 'O+', updated_at = '1'");
    await first.start(world.drive);
    await first.sync(world.drive);
    final second = await world.phone('b');
    await second.join(world.drive);
    await second.sync(world.drive);
    await first.sync(world.drive);
    expect(await first.values('SELECT blood_type FROM health_profile'), ['O+']);
  });

  group('both offline', () {
    test('both add: both kept', () async {
      await a.addProvider('x');
      await b.addProvider('y');
      await pair.settle();
      expect(await a.values('SELECT id FROM care_provider ORDER BY id'), ['x', 'y']);
    });

    test('both add a dose of one medicine: both kept', () async {
      await a.addMedicine('m');
      await pair.settle();
      await a.addDose('d1');
      await b.addDose('d2', outcome: 'skipped');
      await pair.settle();
      expect(await a.values('SELECT id FROM dose_events ORDER BY id'), ['d1', 'd2']);
    });

    test('different fields of one item: both edits kept', () async {
      await a.addProvider('x', phone: '1');
      await pair.settle();
      await a.write("UPDATE care_provider SET phone = '2'");
      await b.write("UPDATE care_provider SET notes = 'n'");
      await pair.settle();
      expect(await a.rows('SELECT phone, notes FROM care_provider'), [
        {'phone': '2', 'notes': 'n'},
      ]);
    });

    test('the same field: the newer edit wins, though it was sent first', () async {
      await a.addProvider('x', phone: '1');
      await pair.settle();
      await a.write("UPDATE care_provider SET phone = 'older'");
      await b.write("UPDATE care_provider SET phone = 'newer'");
      await b.sync(pair.drive);
      await pair.settle();
      expect(await a.values('SELECT phone FROM care_provider'), ['newer']);
    });

    test('allergy deleted on one, edited on the other: kept', () async {
      await a.addAllergy('x');
      await pair.settle();
      await b.write("UPDATE allergy SET severity = 'severe'");
      await a.write('DELETE FROM allergy');
      await pair.settle();
      expect(await a.values('SELECT severity FROM allergy'), ['severe']);
    });

    test('two primary emergency contacts: the newer stays primary', () async {
      Future<void> contact(SimPhone p, String id) => p.write(
            'INSERT INTO emergency_contact (id, health_profile_id, name, phone, is_primary, created_at) '
            "VALUES ('$id', 'self-${p.name}', 'Invented', '1', 1, '2020-01-01')",
          );
      await contact(a, 'older');
      await contact(b, 'newer');
      await pair.settle();
      expect(await a.values('SELECT id FROM emergency_contact WHERE is_primary = 1'), ['newer']);
    });
  });

  group('a medicine whose dose changed on both phones', () {
    setUp(() async {
      await a.addMedicine('m');
      await pair.settle();
      await a.write("UPDATE medications SET dose_amount = '2'");
      await b.write("UPDATE medications SET dose_amount = '3'");
      await pair.settle();
    });

    test('uses the newer', () async => expect(await a.values('SELECT dose_amount FROM medications'), ['3']));
    test('asks on the first phone', () async => expect(await a.engine.reviews(), hasLength(1)));
    test('asks on the second phone', () async => expect(await b.engine.reviews(), hasLength(1)));
    test('shows both versions', () async {
      final review = (await a.engine.reviews()).single;
      expect(review.versions['plan']!.map((v) => v.value['dose_amount']), ['2', '3']);
    });

    Future<void> answer() async {
      final review = (await b.engine.reviews()).single;
      pair.world.pass(const Duration(seconds: 1));
      await b.engine.answerReview(review, use: {'plan': review.versions['plan']!.first});
      await pair.settle();
    }

    test('an answer is used on both phones', () async {
      await answer();
      expect([
        ...await a.values('SELECT dose_amount FROM medications'),
        ...await b.values('SELECT dose_amount FROM medications'),
      ], [
        '2',
        '2',
      ]);
    });
    test('an answer on one phone ends the question on both', () async {
      await answer();
      expect([...await a.engine.reviews(), ...await b.engine.reviews()], isEmpty);
    });
  });

  test('answering "delete" to an item kept after a deletion removes it everywhere', () async {
    await a.addAllergy('x');
    await pair.settle();
    await b.write("UPDATE allergy SET severity = 'severe'");
    await a.write('DELETE FROM allergy');
    await pair.settle();
    await a.engine.answerDeletion((await a.engine.reviews()).single, keep: false);
    await pair.settle();
    expect(await b.values('SELECT id FROM allergy'), isEmpty);
  });

  test('answering "keep" to an item kept after a deletion ends the question', () async {
    await a.addAllergy('x');
    await pair.settle();
    await b.write("UPDATE allergy SET severity = 'severe'");
    await a.write('DELETE FROM allergy');
    await pair.settle();
    await a.engine.answerDeletion((await a.engine.reviews()).single, keep: true);
    await pair.settle();
    expect([...await a.engine.reviews(), ...await b.engine.reviews()], isEmpty);
  });

  group('a check-in is two halves', () {
    test('only vitals sync: the reading arrives with no mood', () async {
      final only = await SimPair.create(kinds: [SyncKind.vitals]);
      addTearDown(only.world.close);
      await only.a.addCheckIn('c', mood: 4, heartRate: 60, note: 'private');
      await only.settle();
      expect(await only.b.rows('SELECT mood, heart_rate, note FROM check_in'), [
        {'mood': 0, 'heart_rate': 60, 'note': null},
      ]);
    });

    test('deleting it where only vitals sync leaves the rest on the other phone', () async {
      await a.addCheckIn('c', mood: 4, heartRate: 60);
      await pair.settle();
      await a.choose(pair.drive, (p, e) => e.all(p, SyncKind.checkins, isOn: false));
      await pair.settle();
      await a.write('DELETE FROM check_in');
      await pair.settle();
      expect(await b.rows('SELECT mood, heart_rate FROM check_in'), [
        {'mood': 4, 'heart_rate': null},
      ]);
    });

    test('deleting it where both sync removes it', () async {
      await a.addCheckIn('c', mood: 4, heartRate: 60);
      await pair.settle();
      await a.write('DELETE FROM check_in');
      await pair.settle();
      expect(await b.values('SELECT id FROM check_in'), isEmpty);
    });
  });

  group('a lab test refiled as a scan', () {
    test('changes on the other phone when both kinds sync', () async {
      await a.addRecord('r');
      await pair.settle();
      await a.write("UPDATE health_record SET type = 'scan'");
      await pair.settle();
      expect(await b.values('SELECT type FROM health_record'), ['scan']);
    });

    test('stays as it was on the other phone when scans do not sync', () async {
      final labs = await SimPair.create(kinds: [SyncKind.labs]);
      addTearDown(labs.world.close);
      await labs.a.addRecord('r');
      await labs.settle();
      await labs.a.write("UPDATE health_record SET type = 'scan'");
      await labs.settle();
      expect(await labs.b.values('SELECT type FROM health_record'), ['lab']);
    });

    test('is no longer in the cloud when scans do not sync', () async {
      final labs = await SimPair.create(kinds: [SyncKind.labs]);
      addTearDown(labs.world.close);
      await labs.a.addRecord('r', title: 'Findable Title');
      await labs.settle();
      await labs.a.write("UPDATE health_record SET type = 'scan'");
      await labs.settle();
      expect(await labs.world.readable(labs.drive), isNot(contains('Findable Title')));
    });
  });

  test('a scan of a pregnancy brings the least of the pregnancy along', () async {
    final scans = await SimPair.create(kinds: [SyncKind.scans]);
    addTearDown(scans.world.close);
    await scans.a.write(
      'INSERT INTO pregnancy (id, health_profile_id, due_date, ob_name, created_at) '
      "VALUES ('g', 'self-a', '2020-12-01', 'Dr Invented', 1)",
    );
    await scans.a.write(
      'INSERT INTO pregnancy_item (id, pregnancy_id, about, kind, recorded_on, created_at) '
      "VALUES ('i', 'g', 'me', 'scan', '2020-05-01', 1)",
    );
    await scans.settle();
    expect(await scans.b.rows('SELECT i.kind, g.due_date, g.ob_name FROM pregnancy_item i JOIN pregnancy g'), [
      {'kind': 'scan', 'due_date': '2020-12-01', 'ob_name': null},
    ]);
  });

  test('a link of a care provider goes with it when it is deleted', () async {
    await a.addProvider('x');
    await a.write(
      'INSERT INTO care_provider_file (id, care_provider_id, path, kind, created_at) '
      "VALUES ('l', 'x', 'https://invented.example', 'link', 1)",
    );
    await pair.settle();
    await b.write('DELETE FROM care_provider');
    await pair.settle();
    expect(await pair.world.readable(pair.drive), isNot(contains('invented.example')));
  });

  group('a link added while the other phone deletes the care provider', () {
    late OwnSyncState last;
    setUp(() async {
      await a.addProvider('x');
      await pair.settle();
      await b.write('DELETE FROM care_provider');
      await a.write(
        'INSERT INTO care_provider_file (id, care_provider_id, path, kind, created_at) '
        "VALUES ('l', 'x', 'https://invented.example', 'link', 1)",
      );
      await b.sync(pair.drive);
      last = (await a.sync(pair.drive)).state;
    });

    test('goes from the cloud with it', () async {
      expect(await pair.world.readable(pair.drive), isNot(contains('invented.example')));
    });

    test('leaves nothing waiting', () => expect(last, OwnSyncState.synced));
  });

  test("a care provider's attached file is not sent, nor removed where it is", () async {
    await a.addProvider('x');
    await a.write(
      "INSERT INTO care_provider_file (id, care_provider_id, path, kind, created_at) VALUES ('f', 'x', 'p', 'file', 1)",
    );
    await pair.settle();
    await b.write("UPDATE care_provider SET phone = '9'");
    await pair.settle();
    expect([
      await a.values('SELECT id FROM care_provider_file'),
      await b.values('SELECT id FROM care_provider_file'),
    ], [
      ['f'],
      <Object?>[],
    ]);
  });

  group('nothing changed', () {
    test('a run writes nothing to the cloud', () async {
      await a.addProvider('x');
      await pair.settle();
      final before = pair.drive.objectsOf(pair.world.copies[pair.drive]!.setId).keys.toSet();
      await pair.settle();
      expect(pair.drive.objectsOf(pair.world.copies[pair.drive]!.setId).keys.toSet(), before);
    });

    test('a run writes nothing to the phone', () async {
      await a.addProvider('x');
      await pair.settle();
      final before = await a.values('SELECT total_changes()');
      await a.sync(pair.drive);
      expect(await a.values('SELECT total_changes()'), before);
    });
  });

  group('what a run says', () {
    test('synced, when all is done', () async => expect((await a.sync(pair.drive)).state, OwnSyncState.synced));

    test('off with the flag off', () async {
      a.flag = false;
      expect((await a.sync(pair.drive)).state, OwnSyncState.off);
    });

    test('with the flag off the cloud is not even asked', () async {
      a.flag = false;
      final before = pair.drive.calls;
      await a.sync(pair.drive);
      expect(pair.drive.calls, before);
    });

    test('a copy cannot be started with the flag off', () async {
      a.flag = false;
      await expectLater(
        a.engine.startNew(cloud: 'icloud', store: pair.world.icloud, ownerTag: 'owner'),
        throwsStateError,
      );
    });

    test('nothing in it names what a kind holds', () async {
      await a.addProvider('x', name: 'Findable Name');
      final result = await a.sync(pair.drive);
      expect('$result', isNot(contains('Findable')));
    });
  });

  test('an edit made while a run is under way is not lost', () async {
    await a.addProvider('x', phone: '1');
    var edits = 0;
    pair.drive.onCall = (call, {required done}) => edits++;
    final running = a.sync(pair.drive);
    await a.write("UPDATE care_provider SET phone = 'during'");
    await running;
    pair.drive.onCall = null;
    await pair.settle();
    expect([
      edits > 0,
      await b.values('SELECT phone FROM care_provider'),
    ], [
      true,
      ['during'],
    ]);
  });

  test('the engine is one per account: another account here is never read', () async {
    await a.write("INSERT INTO health_profile (id, user_id, is_self, updated_at) VALUES ('other', 'someone', 1, '1')");
    await a.addProvider('x', name: 'Someone Else', profile: 'other');
    await pair.settle();
    expect(await pair.world.readable(pair.drive), isNot(contains('Someone Else')));
  });

  test('turning sync on is only possible once per cloud', () async {
    await expectLater(
      a.engine.startNew(cloud: 'drive', store: pair.drive, ownerTag: 'owner'),
      throwsA(isA<OwnSyncAlreadyOnException>()),
    );
  });
}
