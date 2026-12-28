import 'package:collection/collection.dart';
import 'package:core/src/own_sync/model/sync_kind.dart';
import 'package:core/src/own_sync/store/memory_sync_store.dart';
import 'package:flutter_test/flutter_test.dart';

import 'sim/sim_phones.dart';

/// One check-in is two items: its readings and its report. Whatever the order
/// they travel in, the patient sees one entry with one time.
const _entry = 'SELECT id, recorded_at, mood, note, heart_rate FROM check_in ORDER BY id';
const _time = 'SELECT DISTINCT recorded_at FROM check_in';
const _first = '2020-06-01T08:00:00.000Z';
const _later = '2020-06-01T09:30:00.000Z';

void main() {
  late SimWorld world;
  tearDown(() => world.close());

  Future<SimPair> pairWith(Iterable<SyncKind> kinds) async {
    final pair = await SimPair.create(kinds: kinds);
    world = pair.world;
    return pair;
  }

  Future<void> turn(SimPair pair, SyncKind kind, {required bool isOn}) async {
    await pair.a.choose(pair.drive, (p, e) => e.all(p, kind, isOn: isOn));
    await pair.settle();
  }

  const both = [SyncKind.vitals, SyncKind.checkins];
  const orders = {
    'readings first': (SyncKind.vitals, SyncKind.checkins),
    'report first': (SyncKind.checkins, SyncKind.vitals),
  };

  group('arriving one after the other,', () {
    for (final MapEntry(key: name, value: (first, second)) in orders.entries) {
      test('$name: ends as one whole entry', () async {
        final pair = await pairWith([first]);
        await pair.a.addCheckIn('c', mood: 4, heartRate: 60, note: 'Findable');
        await pair.settle();
        await turn(pair, second, isOn: true);
        expect(await pair.b.rows(_entry), await pair.a.rows(_entry));
      });
    }
  });

  group('only one kind syncs:', () {
    final cases = <String, (SyncKind, Map<String, Object?>)>{
      'the readings arrive with no mood': (SyncKind.vitals, {'mood': 0, 'note': null, 'heart_rate': 60}),
      'the report arrives with no reading': (SyncKind.checkins, {'mood': 4, 'note': 'Findable', 'heart_rate': null}),
    };
    for (final MapEntry(key: name, value: (kind, shown)) in cases.entries) {
      test(name, () async {
        final pair = await pairWith([kind]);
        await pair.a.addCheckIn('c', mood: 4, heartRate: 60, note: 'Findable');
        await pair.settle();
        expect(await pair.b.rows('SELECT mood, note, heart_rate FROM check_in'), [shown]);
      });
    }

    test('the report is not in the cloud when only readings sync', () async {
      final pair = await pairWith([SyncKind.vitals]);
      await pair.a.addCheckIn('c', mood: 4, heartRate: 60, note: 'Findable');
      await pair.settle();
      expect(await world.readable(pair.drive), isNot(anyOf(contains('Findable'), contains('mood'))));
    });

    test('the readings are not in the cloud when only reports sync', () async {
      final pair = await pairWith([SyncKind.checkins]);
      await pair.a.addCheckIn('c', mood: 4, heartRate: 60);
      await pair.settle();
      expect(await world.readable(pair.drive), isNot(contains('heart_rate')));
    });

    test('an entry without a reading makes no empty one on the other phone', () async {
      final pair = await pairWith([SyncKind.vitals]);
      await pair.a.addCheckIn('c', mood: 4);
      await pair.settle();
      expect(await pair.b.rows(_entry), isEmpty);
    });

    test('an entry without a report makes no empty one on the other phone', () async {
      final pair = await pairWith([SyncKind.checkins]);
      await pair.a.addCheckIn('c', heartRate: 60);
      await pair.settle();
      expect(await pair.b.rows(_entry), isEmpty);
    });
  });

  group('one half goes,', () {
    final cases = <String, (Iterable<SyncKind>, String, Map<String, Object?>)>{
      'the reading, both sync: the report stays': (
        both,
        'UPDATE check_in SET heart_rate = NULL',
        {'mood': 4, 'heart_rate': null},
      ),
      'the mood, both sync: the reading stays': (
        both,
        'UPDATE check_in SET mood = 0',
        {'mood': 0, 'heart_rate': 60},
      ),
      'the reading, only reports sync: the other phone keeps both': (
        [SyncKind.checkins],
        'UPDATE check_in SET heart_rate = NULL',
        {'mood': 4, 'heart_rate': 60},
      ),
      'the mood, only readings sync: the other phone keeps both': (
        [SyncKind.vitals],
        'UPDATE check_in SET mood = 0',
        {'mood': 4, 'heart_rate': 60},
      ),
      'the whole entry, only readings sync: the other phone keeps the report': (
        [SyncKind.vitals],
        'DELETE FROM check_in',
        {'mood': 4, 'heart_rate': null},
      ),
      'the whole entry, only reports sync: the other phone keeps the reading': (
        [SyncKind.checkins],
        'DELETE FROM check_in',
        {'mood': 0, 'heart_rate': 60},
      ),
    };
    for (final MapEntry(key: name, value: (kinds, change, left)) in cases.entries) {
      test(name, () async {
        final pair = await pairWith(both);
        await pair.a.addCheckIn('c', mood: 4, heartRate: 60);
        await pair.settle();
        await pair.a.choose(
          pair.drive,
          (p, e) => both.fold(p, (p, k) => e.all(p, k, isOn: kinds.contains(k))),
        );
        await pair.settle();
        await pair.a.write(change);
        await pair.settle();
        expect(await pair.b.rows('SELECT mood, heart_rate FROM check_in'), [left]);
      });
    }

    test('the reading of an entry that had only that: the entry goes on both phones', () async {
      final pair = await pairWith([SyncKind.vitals]);
      await pair.a.addCheckIn('c', mood: 4, heartRate: 60);
      await pair.settle();
      await pair.a.write('UPDATE check_in SET heart_rate = NULL');
      await pair.settle();
      expect(await pair.b.rows(_entry), isEmpty);
    });

    test('the symptoms and the marked places: the other phone loses them too', () async {
      final pair = await pairWith(both);
      await pair.a.addCheckIn('c', mood: 4, heartRate: 60);
      await pair.a.write("INSERT INTO check_in_symptom (check_in_id, symptom_id) VALUES ('c', 'cough')");
      await pair.a.write("INSERT INTO check_in_pain_region (check_in_id, region_id) VALUES ('c', 'knee')");
      await pair.settle();
      await pair.a.write('DELETE FROM check_in_symptom');
      await pair.a.write('DELETE FROM check_in_pain_region');
      await pair.settle();
      expect(
        await pair.b.values(
          'SELECT symptom_id FROM check_in_symptom UNION SELECT region_id FROM check_in_pain_region',
        ),
        isEmpty,
      );
    });
  });

  group('a kind turned off later', () {
    late SimPair pair;
    setUp(() async {
      pair = await pairWith(both);
      await pair.a.addCheckIn('c', mood: 4, heartRate: 60);
      await pair.settle();
      await turn(pair, SyncKind.vitals, isOn: false);
    });

    test('leaves the cloud', () async => expect(await world.readable(pair.drive), isNot(contains('heart_rate'))));

    test('stays on the other phone', () async {
      expect(await pair.b.rows(_entry), await pair.a.rows(_entry));
    });

    test('and on again brings what changed meanwhile', () async {
      await pair.a.write('UPDATE check_in SET heart_rate = 77');
      await pair.settle();
      await turn(pair, SyncKind.vitals, isOn: true);
      expect(await pair.b.values('SELECT heart_rate FROM check_in'), [77]);
    });
  });

  test('a mood added on the phone that had only the reading is kept when reports sync too', () async {
    final pair = await pairWith([SyncKind.vitals]);
    await pair.a.addCheckIn('c', heartRate: 60);
    await pair.settle();
    await pair.b.write('UPDATE check_in SET mood = 2');
    await turn(pair, SyncKind.checkins, isOn: true);
    expect(await pair.a.rows('SELECT mood, heart_rate FROM check_in'), [
      {'mood': 2, 'heart_rate': 60},
    ]);
  });

  group('the time of an entry', () {
    test('changes on the other phone', () async {
      final pair = await pairWith(both);
      await pair.a.addCheckIn('c', mood: 4, heartRate: 60);
      await pair.settle();
      await pair.a.write("UPDATE check_in SET recorded_at = '$_later'");
      await pair.settle();
      expect(await pair.b.values(_time), [_later]);
    });

    test('changes there when only readings sync', () async {
      final pair = await pairWith([SyncKind.vitals]);
      await pair.a.addCheckIn('c', mood: 4, heartRate: 60);
      await pair.settle();
      await pair.a.write("UPDATE check_in SET recorded_at = '$_later'");
      await pair.settle();
      expect(await pair.b.values(_time), [_later]);
    });

    // The two halves carry it separately; an edit of one half on another phone
    // must not leave them with two times.
    const changeTime = "UPDATE check_in SET recorded_at = '$_later'";
    const edits = {
      'the mood': 'UPDATE check_in SET mood = 2',
      'the reading': 'UPDATE check_in SET heart_rate = 88',
    };
    for (final MapEntry(key: what, value: edit) in edits.entries) {
      final whens = <String, (String, String, String)>{
        'after': (changeTime, edit, _first),
        'before': (edit, changeTime, _later),
      };
      for (final MapEntry(key: order, value: (onA, onB, time)) in whens.entries) {
        Future<SimPair> edited() async {
          final pair = await pairWith(both);
          await pair.a.addCheckIn('c', mood: 4, heartRate: 60);
          await pair.settle();
          await pair.a.write(onA);
          await pair.b.write(onB);
          await pair.settle();
          await pair.settle();
          return pair;
        }

        test('$what changed elsewhere $order it: the newer edit has the time', () async {
          expect(await (await edited()).a.values(_time), [time]);
        });

        test('$what changed elsewhere $order it: the same on both phones', () async {
          final pair = await edited();
          expect(await pair.b.rows(_entry), await pair.a.rows(_entry));
        });

        test('$what changed elsewhere $order it: it stays so when everything is compared again', () async {
          final pair = await edited();
          final before = await pair.a.rows(_entry);
          await pair.a.db.customStatement('UPDATE own_sync_account SET full_scan = 1');
          await pair.settle();
          expect(await pair.b.rows(_entry), before);
        });

        test('$what changed elsewhere $order it: nothing is sent for ever', () async {
          final pair = await edited();
          final before = pair.drive.infosOf(world.copies[pair.drive]!.setId).map((i) => i.name).toSet();
          await pair.settle();
          expect(pair.drive.infosOf(world.copies[pair.drive]!.setId).map((i) => i.name).toSet(), before);
        });
      }
    }

    test('answering which report is right gives the readings its time', () async {
      final pair = await pairWith(both);
      await pair.a.addCheckIn('c', mood: 4, heartRate: 60);
      await pair.settle();
      await pair.a.write(changeTime);
      await pair.b.write('UPDATE check_in SET mood = 2');
      await pair.settle();
      final review = (await pair.a.engine.reviews()).singleWhere((r) => r.key.entity == 'check_in');
      await pair.a.engine.answerReview(
        review,
        use: {'report': review.versions['report']!.firstWhere((v) => v.value['recorded_at'] == _later)},
      );
      await pair.settle();
      await pair.settle();
      expect(await pair.b.rows(_entry), [
        {'id': 'c', 'recorded_at': _later, 'mood': 4, 'note': null, 'heart_rate': 60},
      ]);
    });
  });

  group('deleted on one phone, later edited on the other:', () {
    const edits = {
      'the mood': ('UPDATE check_in SET mood = 2', {'mood': 2, 'heart_rate': 60}),
      'the reading': ('UPDATE check_in SET heart_rate = 88', {'mood': 4, 'heart_rate': 88}),
      'both': ('UPDATE check_in SET mood = 2, heart_rate = 88', {'mood': 2, 'heart_rate': 88}),
    };
    const shown = 'SELECT mood, heart_rate FROM check_in';
    for (final MapEntry(key: what, value: (edit, left)) in edits.entries) {
      Future<SimPair> edited({bool isEditedFirst = false}) async {
        final pair = await pairWith(both);
        await pair.a.addCheckIn('c', mood: 4, heartRate: 60);
        await pair.settle();
        final changes = [(pair.a, 'DELETE FROM check_in'), (pair.b, edit)];
        await Future.forEach(isEditedFirst ? changes.reversed : changes, (c) => c.$1.write(c.$2));
        await pair.settle();
        await pair.settle();
        return pair;
      }

      test('$what: the whole entry comes back where it was deleted', () async {
        expect(await (await edited()).a.rows(shown), [left]);
      });

      test('$what: the whole entry stays where it was edited', () async {
        expect(await (await edited()).b.rows(shown), [left]);
      });

      test('$what: the patient is asked once, on either phone', () async {
        final pair = await edited();
        final asked = [...await pair.a.engine.reviews(), ...await pair.b.engine.reviews()];
        expect(asked.map((r) => r.deletedAt != null), [true, true]);
      });

      test('$what: "Delete it" takes the whole entry off both', () async {
        final pair = await edited();
        await pair.a.engine.answerDeletion((await pair.a.engine.reviews()).single, keep: false);
        await pair.settle();
        expect([...await pair.a.rows(shown), ...await pair.b.rows(shown)], isEmpty);
      });

      test('$what: "Keep it" is the end of it', () async {
        final pair = await edited();
        await pair.a.engine.answerDeletion((await pair.a.engine.reviews()).single, keep: true);
        await pair.settle();
        expect([...await pair.b.engine.reviews(), ...await pair.b.rows(shown)], [left]);
      });

      test('$what: nothing is sent for ever', () async {
        final pair = await edited();
        List<String> names() =>
            pair.drive.infosOf(world.copies[pair.drive]!.setId).map((i) => i.name).sorted((a, b) => a.compareTo(b));
        final before = names();
        await pair.settle();
        expect(names(), before);
      });

      test('$what, edited before it was deleted: it is gone', () async {
        final pair = await edited(isEditedFirst: true);
        expect([...await pair.a.rows(shown), ...await pair.b.rows(shown)], isEmpty);
      });
    }

    test('a reading taken off earlier does not come back with the mood', () async {
      final pair = await pairWith(both);
      await pair.a.addCheckIn('c', mood: 4, heartRate: 60);
      await pair.settle();
      await pair.a.write('UPDATE check_in SET heart_rate = NULL');
      await pair.a.sync(pair.drive);
      await pair.a.write('DELETE FROM check_in');
      await pair.b.write('UPDATE check_in SET mood = 2');
      await pair.settle();
      await pair.settle();
      expect(await pair.b.rows(shown), [
        {'mood': 2, 'heart_rate': null},
      ]);
    });
  });

  group('two clouds, readings in one and reports in the other:', () {
    late SimPhone a;
    late SimPhone b;
    Future<void> settle() => Future.forEach(
          [a, b, a, b],
          (p) => Future.forEach([world.drive, world.icloud], p.sync),
        );
    setUp(() async {
      world = SimWorld();
      a = await world.phone('a');
      b = await world.phone('b');
      await a.start(world.drive, kinds: [SyncKind.vitals]);
      await a.start(world.icloud, kinds: [SyncKind.checkins]);
      await a.addCheckIn('c', mood: 4, heartRate: 60, note: 'Findable');
      await a.sync(world.drive);
      await a.sync(world.icloud);
      await b.join(world.drive);
      await b.join(world.icloud);
      await settle();
    });

    test('a phone with both has the whole entry', () async {
      expect(await b.rows(_entry), await a.rows(_entry));
    });

    test('the one with readings has no report', () async {
      expect(await world.readable(world.drive), isNot(contains('Findable')));
    });

    test('the one with reports has no reading', () async {
      expect(await world.readable(world.icloud), isNot(contains('heart_rate')));
    });

    test('a phone with one of them has that half', () async {
      final android = await world.phone('android');
      await android.join(world.drive);
      await android.sync(world.drive);
      expect(await android.rows('SELECT mood, note, heart_rate FROM check_in'), [
        {'mood': 0, 'note': null, 'heart_rate': 60},
      ]);
    });

    test('a deletion reaches the other phone through both', () async {
      await a.write('DELETE FROM check_in');
      await settle();
      expect(await b.rows(_entry), isEmpty);
    });

    final clouds = <String, MemorySyncStore Function()>{'Drive': () => world.drive, 'iCloud': () => world.icloud};
    for (final MapEntry(key: name, value: cloud) in clouds.entries) {
      test('a deletion leaves nothing of it in $name', () async {
        await a.write('DELETE FROM check_in');
        await settle();
        expect(await world.readable(cloud()), isNot(contains('recorded_at')));
      });
    }

    test('a changed time is one time on the other phone', () async {
      await a.write("UPDATE check_in SET recorded_at = '$_later'");
      await settle();
      expect(await b.values(_time), [_later]);
    });
  });

  group('the same time', () {
    test('two readings of one moment, one from each phone, both show', () async {
      final pair = await pairWith(both);
      await pair.a.addCheckIn('x', heartRate: 60);
      await pair.b.addCheckIn('y', heartRate: 90);
      await pair.settle();
      expect(await pair.a.values('SELECT heart_rate FROM check_in ORDER BY heart_rate'), [60, 90]);
    });

    test('two readings with the very same values stay two', () async {
      final pair = await pairWith(both);
      await pair.a.addCheckIn('x', heartRate: 60);
      await pair.a.addCheckIn('y', heartRate: 60);
      await pair.settle();
      expect(await pair.b.values('SELECT id FROM check_in ORDER BY id'), ['x', 'y']);
    });

    test('one reading that both phones have from a backup shows once', () async {
      world = SimWorld();
      final a = await world.phone('a');
      final b = await world.phone('b');
      await a.addCheckIn('x', mood: 3, heartRate: 60);
      await b.addCheckIn('x', mood: 3, heartRate: 60);
      await a.start(world.drive);
      await a.sync(world.drive);
      await b.join(world.drive);
      await b.sync(world.drive);
      await a.sync(world.drive);
      expect([...await a.values('SELECT id FROM check_in'), ...await b.values('SELECT id FROM check_in')], ['x', 'x']);
    });
  });
}
