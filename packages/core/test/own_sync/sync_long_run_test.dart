import 'dart:math';

import 'package:core/src/own_sync/model/sync_kind.dart';
import 'package:core/src/own_sync/status/scope_status.dart';
import 'package:flutter_test/flutter_test.dart';

import 'sim/sim_phones.dart';

void main() {
  test('data relays from one cloud to another through a phone that uses both', () async {
    final world = SimWorld();
    addTearDown(world.close);
    final android = await world.phone('android');
    final both = await world.phone('both');
    final iphone = await world.phone('iphone');
    await android.start(world.drive);
    await both.start(world.icloud);
    await android.sync(world.drive);
    await both.sync(world.icloud);
    await both.join(world.drive);
    await iphone.join(world.icloud);
    await android.addProvider('x');
    await android.sync(world.drive);
    await both.sync(world.drive);
    await both.sync(world.icloud);
    await iphone.sync(world.icloud);
    expect(await iphone.values('SELECT id FROM care_provider'), ['x']);
  });

  test('and an answer or a deletion relays back', () async {
    final world = SimWorld();
    addTearDown(world.close);
    final android = await world.phone('android');
    final both = await world.phone('both');
    final iphone = await world.phone('iphone');
    await android.start(world.drive);
    await both.start(world.icloud);
    await android.addProvider('x');
    await android.sync(world.drive);
    await both.sync(world.icloud);
    await both.join(world.drive);
    await iphone.join(world.icloud);
    await both.sync(world.drive);
    await both.sync(world.icloud);
    await iphone.sync(world.icloud);
    await iphone.write('DELETE FROM care_provider');
    await iphone.sync(world.icloud);
    await both.sync(world.icloud);
    await both.sync(world.drive);
    await android.sync(world.drive);
    expect(await android.values('SELECT id FROM care_provider'), isEmpty);
  });

  test('moving a kind to another cloud leaves it in the new one only', () async {
    final world = SimWorld();
    addTearDown(world.close);
    final a = await world.phone('a');
    await a.start(world.drive);
    await a.start(world.icloud);
    await a.addProvider('x', name: 'Findable Clinic');
    await a.sync(world.drive);
    await a.sync(world.icloud);
    await a.choose(world.drive, (p, e) => e.all(p, SyncKind.care, isOn: false));
    await a.sync(world.drive);
    expect(
      [
        (await world.readable(world.drive)).contains('Findable'),
        (await world.readable(world.icloud)).contains('Findable'),
      ],
      [false, true],
    );
  });

  group('a wrong clock', () {
    final wrong = <String, Duration>{
      'two hours behind': const Duration(hours: -2),
      'four minutes behind': const Duration(minutes: -4),
      'two hours ahead': const Duration(hours: 2),
      'four minutes ahead': const Duration(minutes: 4),
      'ten years ahead': const Duration(days: 3650),
    };
    wrong.entries.map((e) => (e.key, e.value)).forEach((clock) {
      final (name, off) = clock;

      Future<(SimPair, List<Object?>)> edits(List<String> order) async {
        final pair = await SimPair.create(clockB: off);
        addTearDown(pair.world.close);
        final phones = {'a': pair.a, 'b': pair.b};
        await pair.a.addProvider('x', phone: '0');
        await pair.settle();
        await Future.forEach(order, (p) async {
          await phones[p]!.write("UPDATE care_provider SET phone = '$p'");
          pair.world.pass(const Duration(minutes: 1));
        });
        await pair.settle();
        return (
          pair,
          [
            ...await pair.a.values('SELECT phone FROM care_provider'),
            ...await pair.b.values('SELECT phone FROM care_provider'),
          ]
        );
      }

      test('$name: its later edit wins', () async => expect((await edits(['a', 'b'])).$2, ['b', 'b']));
      test('$name: its earlier edit loses', () async => expect((await edits(['b', 'a'])).$2, ['a', 'a']));
      test('$name: its edit after seeing the other wins at once', () async {
        final (pair, _) = await edits(['a']);
        await pair.b.write("UPDATE care_provider SET phone = 'seen'");
        await pair.settle();
        expect(await pair.a.values('SELECT phone FROM care_provider'), ['seen']);
      });
      test('$name: an edit after seeing its edit wins at once', () async {
        final (pair, _) = await edits(['b']);
        await pair.a.write("UPDATE care_provider SET phone = 'seen'");
        await pair.settle();
        expect(await pair.b.values('SELECT phone FROM care_provider'), ['seen']);
      });
    });
  });

  group('decisions made on a phone ten years ahead', () {
    late SimPair pair;
    setUp(() async => pair = await SimPair.create(clockB: const Duration(days: 3650)));
    tearDown(() => pair.world.close());

    test('an answered question does not beat a later edit', () async {
      await pair.a.addMedicine('m');
      await pair.settle();
      await pair.a.write("UPDATE medications SET dose_amount = '2'");
      await pair.b.write("UPDATE medications SET dose_amount = '3'");
      await pair.settle();
      final review = (await pair.b.engine.reviews()).single;
      await pair.b.engine.answerReview(review, use: {'plan': review.versions['plan']!.first});
      await pair.settle();
      await pair.a.write("UPDATE medications SET dose_amount = '4'");
      await pair.settle();
      expect(await pair.b.values('SELECT dose_amount FROM medications'), ['4']);
    });

    test('a choice made there does not beat a later one the other phone makes offline', () async {
      await pair.b.choose(pair.drive, (p, e) => e.all(p, SyncKind.care, isOn: false));
      pair.world.pass(const Duration(minutes: 5));
      await pair.a.choose(pair.drive, (p, e) => e.own(p, self, SyncKind.care, isOn: true));
      await pair.a.choose(pair.drive, (p, e) => e.all(p, SyncKind.care, isOn: false));
      await pair.a.choose(pair.drive, (p, e) => e.all(p, SyncKind.care, isOn: true));
      await pair.settle();
      expect((await pair.b.engine.policyOf('drive'))!.defaults['care']!.isOn, isTrue);
    });
  });

  group('a phone away for a year', () {
    late SimPair pair;
    setUp(() async {
      pair = await SimPair.create();
      await pair.a.addProvider('deleted');
      await pair.a.addProvider('edited', phone: '1');
      await pair.settle();
      await pair.a.write("DELETE FROM care_provider WHERE id = 'deleted'");
      await pair.a.write("UPDATE care_provider SET phone = '2'");
      await pair.a.sync(pair.drive);
      await pair.b.addProvider('new');
      pair.world.pass(const Duration(days: 365));
      pair.drive.expiredBefore = 1 << 30;
      await pair.settle();
    });
    tearDown(() => pair.world.close());

    test('brings nothing deleted back', () async {
      expect(await pair.a.values('SELECT id FROM care_provider ORDER BY id'), ['edited', 'new']);
    });

    test('has everything after one run', () async {
      expect(await pair.b.values('SELECT phone FROM care_provider ORDER BY id'), ['2', null]);
    });
  });

  group('restoring an old backup', () {
    late SimPair pair;
    setUp(() async {
      pair = await SimPair.create();
      await pair.a.addProvider('x', phone: 'old');
      await pair.a.addProvider('deleted');
      await pair.settle();
      final backup = await pair.a.backup();
      await pair.a.addProvider('newer');
      await pair.a.write("UPDATE care_provider SET phone = 'new' WHERE id = 'x'");
      await pair.a.write("DELETE FROM care_provider WHERE id = 'deleted'");
      await pair.settle();
      await pair.a.restore(backup);
      await pair.settle();
    });
    tearDown(() => pair.world.close());

    test("the cloud's newer state wins here", () async {
      expect(await pair.a.rows('SELECT id, phone FROM care_provider ORDER BY id'), [
        {'id': 'newer', 'phone': null},
        {'id': 'x', 'phone': 'new'},
      ]);
    });

    test('the other phone loses nothing', () async {
      expect(await pair.b.rows('SELECT id, phone FROM care_provider ORDER BY id'), [
        {'id': 'newer', 'phone': null},
        {'id': 'x', 'phone': 'new'},
      ]);
    });

    test('an edit after it still wins', () async {
      await pair.a.write("UPDATE care_provider SET phone = 'after' WHERE id = 'x'");
      await pair.settle();
      expect(await pair.b.values("SELECT phone FROM care_provider WHERE id = 'x'"), ['after']);
    });
  });

  test('two phones restored from one backup do not see everything as changed', () async {
    final world = SimWorld();
    addTearDown(world.close);
    final a = await world.phone('a');
    final b = await world.phone('b');
    await Future.forEach([a, b], (p) async {
      await p.addAllergy('x');
      await p.addMedicine('m');
    });
    await a.start(world.drive);
    await a.sync(world.drive);
    await b.join(world.drive);
    await b.sync(world.drive);
    await a.sync(world.drive);
    expect([...await a.engine.reviews(), ...await b.engine.reviews()], isEmpty);
  });

  test('a medicine that differs in two copies of one backup is asked about', () async {
    final world = SimWorld();
    addTearDown(world.close);
    final a = await world.phone('a');
    final b = await world.phone('b');
    await a.addMedicine('m');
    await b.addMedicine('m', dose: '2');
    await a.start(world.drive);
    await a.sync(world.drive);
    await b.join(world.drive);
    await b.sync(world.drive);
    expect(await b.engine.reviews(), hasLength(1));
  });

  group('the deletion guard', () {
    late SimPair pair;
    setUp(() async {
      pair = await SimPair.create();
      await Future.forEach(Iterable<int>.generate(30), (n) => pair.a.addProvider('c$n'));
      await pair.a.addAllergy('y');
      await pair.settle();
      await pair.a.write("DELETE FROM care_provider WHERE id <> 'c0'");
      await pair.a.write("UPDATE allergy SET severity = 'severe'");
    });
    tearDown(() => pair.world.close());

    Future<Object?> countOn(SimPhone p) async => (await p.values('SELECT COUNT(*) FROM care_provider')).single;
    Future<void> answer({required bool onPurpose}) async {
      await pair.a.sync(pair.drive);
      await pair.a.engine.answerPaused(kind: 'care', profile: self, onPurpose: onPurpose);
      await pair.settle();
    }

    test('sends no mass deletion', () async {
      await pair.settle();
      expect(await countOn(pair.b), 30);
    });

    test('says so', () async => expect((await pair.a.sync(pair.drive)).state, OwnSyncState.pausedDeletions));

    test('stays until answered', () async {
      await pair.settle();
      expect((await pair.a.sync(pair.drive)).state, OwnSyncState.pausedDeletions);
    });

    test('counts what is gone', () async {
      await pair.a.sync(pair.drive);
      expect((await pair.a.engine.pausedDeletions()).map((p) => (p.kind, p.missing)), [('care', 29)]);
    });

    test('the other kinds go on', () async {
      await pair.settle();
      expect(await pair.b.values('SELECT severity FROM allergy'), ['severe']);
    });

    test('on purpose: gone from the other phone', () async {
      await answer(onPurpose: true);
      expect(await countOn(pair.b), 1);
    });

    test('not on purpose: back on this phone', () async {
      await answer(onPurpose: false);
      expect(await countOn(pair.a), 30);
    });

    test('is done after the answer', () async {
      await answer(onPurpose: false);
      expect((await pair.a.sync(pair.drive)).state, OwnSyncState.synced);
    });

    for (final onPurpose in [true, false]) {
      test('an item added while it waits is synced after the answer (on purpose: $onPurpose)', () async {
        await pair.a.sync(pair.drive);
        await pair.a.addProvider('added');
        await pair.a.sync(pair.drive);
        await answer(onPurpose: onPurpose);
        expect(await pair.b.values("SELECT id FROM care_provider WHERE id = 'added'"), ['added']);
      });

      test('an item edited while it waits is synced after the answer (on purpose: $onPurpose)', () async {
        await pair.a.sync(pair.drive);
        await pair.a.write("UPDATE care_provider SET phone = '7' WHERE id = 'c0'");
        await pair.a.sync(pair.drive);
        await answer(onPurpose: onPurpose);
        expect(await pair.b.values("SELECT phone FROM care_provider WHERE id = 'c0'"), ['7']);
      });
    }

    test('a few deletions need no question', () async {
      final small = await SimPair.create();
      addTearDown(small.world.close);
      await Future.forEach(Iterable<int>.generate(20), (n) => small.a.addProvider('c$n'));
      await small.settle();
      await small.a.write('DELETE FROM care_provider');
      await small.settle();
      expect(await countOn(small.b), 0);
    });
  });

  group('the deletion guard asks about both halves of check-ins', () {
    late SimPair pair;
    setUp(() async {
      pair = await SimPair.create();
      for (final n in Iterable<int>.generate(25)) {
        await pair.a.addCheckIn('c$n', mood: 3, heartRate: 60);
      }
      await pair.settle();
      await pair.a.write('DELETE FROM check_in');
      await pair.a.sync(pair.drive);
    });
    tearDown(() => pair.world.close());

    Future<void> answer(List<(String, bool)> answers) async {
      for (final (kind, onPurpose) in answers) {
        await pair.a.engine.answerPaused(kind: kind, profile: self, onPurpose: onPurpose);
      }
      await pair.settle();
    }

    const both = 'SELECT DISTINCT mood, heart_rate FROM check_in';
    final answers = <String, (List<(String, bool)>, Map<String, Object?>)>{
      'readings back, then check-ins deleted': (
        [('vitals', false), ('checkins', true)],
        {'mood': 0, 'heart_rate': 60},
      ),
      'check-ins deleted, then readings back': (
        [('checkins', true), ('vitals', false)],
        {'mood': 0, 'heart_rate': 60},
      ),
      'check-ins back, then readings deleted': (
        [('checkins', false), ('vitals', true)],
        {'mood': 3, 'heart_rate': null},
      ),
      'readings deleted, then check-ins back': (
        [('vitals', true), ('checkins', false)],
        {'mood': 3, 'heart_rate': null},
      ),
    };
    for (final MapEntry(key: name, value: (given, left)) in answers.entries) {
      test('$name: here', () async {
        await answer(given);
        expect(await pair.a.rows(both), [left]);
      });
      test('$name: on the other phone', () async {
        await answer(given);
        expect(await pair.b.rows(both), [left]);
      });
      test('$name: nothing is left waiting', () async {
        await answer(given);
        expect((await pair.a.sync(pair.drive)).state, OwnSyncState.synced);
      });
    }
  });

  group('three phones editing at random end the same', () {
    void endsTheSame(int seed) {
      test('seed $seed', () async {
        final random = Random(seed);
        final world = SimWorld();
        addTearDown(world.close);
        final clocks = [Duration.zero, const Duration(minutes: 3), const Duration(hours: -5)];
        final phones = [
          await world.phone('p0', clock: clocks[0]),
          await world.phone('p1', clock: clocks[1]),
          await world.phone('p2', clock: clocks[2]),
        ];
        await phones[0].start(world.drive);
        await phones[0].sync(world.drive);
        await Future.forEach(phones.skip(1), (p) => p.join(world.drive));
        await Future.forEach(phones, (p) => p.sync(world.drive));
        String id() => 'i${random.nextInt(4)}';
        final actions = <Future<void> Function(SimPhone p)>[
          (p) => p.write(
                'INSERT OR REPLACE INTO care_provider (id, health_profile_id, type, name, phone, created_at) '
                "VALUES (?, ?, 'doctor', 'Invented', ?, 1)",
                [id(), 'self-${p.name}', '${random.nextInt(9)}'],
              ),
          (p) => p.write('UPDATE care_provider SET notes = ? WHERE id = ?', ['${random.nextInt(9)}', id()]),
          (p) => p.write('DELETE FROM care_provider WHERE id = ?', [id()]),
          (p) => p.write(
                'INSERT OR REPLACE INTO allergy (id, health_profile_id, name, severity, created_at) '
                "VALUES (?, ?, 'Invented', ?, '2020-01-01')",
                [id(), 'self-${p.name}', '${random.nextInt(9)}'],
              ),
          (p) => p.write('DELETE FROM allergy WHERE id = ?', [id()]),
          (p) => p.write(
                'INSERT OR REPLACE INTO check_in (id, health_profile_id, recorded_at, mood, heart_rate) '
                "VALUES (?, ?, '2020-06-01', ?, ?)",
                [id(), 'self-${p.name}', random.nextInt(3), 60 + random.nextInt(9)],
              ),
          (p) => p.write('UPDATE check_in SET heart_rate = NULL WHERE id = ?', [id()]),
          (p) => p.write('DELETE FROM check_in WHERE id = ?', [id()]),
          (p) => p.sync(world.drive),
          (p) => p.sync(world.drive),
        ];
        await Future.forEach(
          Iterable<int>.generate(70),
          (_) => actions[random.nextInt(actions.length)](phones[random.nextInt(3)]),
        );
        await Future.forEach([...phones, ...phones, ...phones], (p) => p.sync(world.drive));
        Future<List<Object?>> all(SimPhone p) async => [
              ...await p.rows('SELECT id, name, phone, notes FROM care_provider ORDER BY id'),
              ...await p.rows('SELECT id, severity FROM allergy ORDER BY id'),
              ...await p.rows('SELECT id, mood, heart_rate FROM check_in ORDER BY id'),
              (await p.engine.reviews()).map((r) => '${r.key} ${r.versions.keys}').toList()..sort(),
            ];
        final first = await all(phones[0]);
        expect([await all(phones[1]), await all(phones[2])], [first, first]);
      });
    }

    Iterable<int>.generate(6).forEach(endsTheSame);
  });
}
