import 'dart:math';

import 'package:core/src/own_sync/engine/in_turn.dart';
import 'package:flutter_test/flutter_test.dart';

import 'sim/sim_phones.dart';

/// Three phones do what a patient does, in an order the seed picks, and have
/// to end with the same data and the same open questions.
void main() {
  const seeds = 12;
  final endings = List.generate(seeds, _onceFor);

  for (final (seed, ending) in endings.indexed) {
    test('seed $seed: the second phone ends as the first', () async {
      final (:first, :second, third: _, fresh: _) = await ending();
      expect(second, first);
    });
    test('seed $seed: the third phone ends as the first', () async {
      final (:first, second: _, :third, fresh: _) = await ending();
      expect(third, first);
    });
    test('seed $seed: a new phone gets what the first has', () async {
      final (:first, second: _, third: _, :fresh) = await ending();
      expect(_items(fresh), _items(first));
    });
    test('seed $seed: what only one phone knew is kept', () async {
      expect((await ending()).first[_measures], [
        {'is_self': 0, 'weight_kg': 10, 'height_cm': 80},
        {'is_self': 1, 'weight_kg': 60, 'height_cm': 170},
      ]);
    });
  }

  // Equal is not enough: three empty phones are equal too.
  for (final MapEntry(key: name, value: sql) in _reached.entries) {
    test(
      'the endings hold $name',
      () async => expect((await inTurn(endings, (e) => e())).expand((e) => e.first[sql]!), isNotEmpty),
      timeout: const Timeout(Duration(minutes: 3)),
    );
  }
}

/// The ending of [seed], worked out when a test first asks for it.
Future<_Ending> Function() _onceFor(int seed) {
  late final ending = _run(Random(seed));
  return () => ending;
}

typedef _Data = Map<String, List<Object?>>;
typedef _Ending = ({_Data first, _Data second, _Data third, _Data fresh});

/// All but the open questions: a phone that joins later may know the answer
/// from the order things were written in.
_Data _items(_Data all) => {...all}..remove('reviews');

/// What is compared. A family member has another id on each phone.
const _looks = {
  'health_profile': 'SELECT is_self, blood_type FROM health_profile t ORDER BY is_self',
  'care_provider': 'SELECT t.id, p.is_self, name, phone, notes FROM care_provider t $_whose',
  'allergy': 'SELECT t.id, p.is_self, severity FROM allergy t $_whose',
  'check_in': 'SELECT t.id, p.is_self, recorded_at, mood, heart_rate FROM check_in t $_whose',
  'medications': 'SELECT t.id, p.is_self, dose_amount, end_date, notes FROM medications t $_whose',
  'dose_events': 'SELECT id, medication_id, outcome FROM dose_events t ORDER BY id',
  'health_record': 'SELECT t.id, p.is_self, type, title FROM health_record t $_whose',
};
const _whose = 'JOIN health_profile p ON p.id = t.health_profile_id ORDER BY t.id';

/// Filled in on one phone each before any syncs, and never touched again.
const _measures = 'SELECT is_self, weight_kg, height_cm FROM health_profile ORDER BY is_self';

/// What has to have come through in at least one ending.
const _reached = {
  'an own provider': "SELECT 1 FROM care_provider WHERE id LIKE 'self%'",
  "a provider of the first phone's child": "SELECT 1 FROM care_provider WHERE id LIKE 'child-p0%'",
  "a provider of the second phone's child": "SELECT 1 FROM care_provider WHERE id LIKE 'child-p1%'",
  "a provider of the third phone's child": "SELECT 1 FROM care_provider WHERE id LIKE 'child-p2%'",
  'an allergy': 'SELECT 1 FROM allergy',
  'a check-in': 'SELECT 1 FROM check_in WHERE mood > 0',
  'a reading': 'SELECT 1 FROM check_in WHERE heart_rate > 0',
  'a medicine that was edited': 'SELECT 1 FROM medications WHERE notes IS NOT NULL',
  'a medicine that was ended': 'SELECT 1 FROM medications WHERE end_date IS NOT NULL',
  'a dose': 'SELECT 1 FROM dose_events',
  'a record that moved to another kind': "SELECT 1 FROM health_record WHERE type = 'scan'",
  'a question for the patient': 'reviews',
};

T _oneOf<T>(List<T> list, Random random) => list[random.nextInt(list.length)];

typedef _Action = Future<void> Function(SimPhone phone, Random random);

/// Every row is the account holder's or the child's, where there is one.
/// Different phones add the same id only for the account holder.
Future<void> _add(SimPhone p, Random random, String table, Map<String, Object?> row) {
  final (isSelf, id) =
      [(1, 'self-${random.nextInt(4)}'), (0, 'child-${p.name}-${random.nextInt(2)}')][random.nextInt(2)];
  return p.write(
    'INSERT OR IGNORE INTO $table (id, health_profile_id, ${row.keys.join(', ')}) '
    'SELECT ?, id${', ?' * row.length} FROM health_profile WHERE is_self = $isSelf',
    [id, ...row.values],
  );
}

String _anyId(Random random) => [
      for (final n in Iterable<int>.generate(4)) 'self-$n',
      for (final p in Iterable<int>.generate(3)) 'child-p$p-${random.nextInt(2)}',
    ][random.nextInt(7)];

_Action _set(String table, String column, Object? Function(Random random) value) =>
    (p, r) => p.write('UPDATE $table SET $column = ? WHERE id = ?', [value(r), _anyId(r)]);

_Action _delete(String table) => (p, r) => p.write('DELETE FROM $table WHERE id = ?', [_anyId(r)]);

final _Action _refile = _set('health_record', 'type', (r) => ['lab', 'scan', 'report'][r.nextInt(3)]);

String _digit(Random random) => '${random.nextInt(9)}';

Future<void> _sync(SimPhone p, Random _) => p.sync(p.world.drive);

final _edits = <_Action>[
  (p, r) => _add(p, r, 'care_provider', {'type': 'doctor', 'name': 'Invented', 'phone': _digit(r), 'created_at': 1}),
  _set('care_provider', 'notes', _digit),
  _set('care_provider', 'phone', (_) => null),
  _delete('care_provider'),
  (p, r) => _add(p, r, 'allergy', {'name': 'Invented', 'severity': _digit(r), 'created_at': '2020-01-01'}),
  _delete('allergy'),
  (p, r) =>
      _add(p, r, 'check_in', {'recorded_at': '2020-06-01', 'mood': r.nextInt(3), 'heart_rate': 60 + r.nextInt(9)}),
  _set('check_in', 'mood', (r) => r.nextInt(3)),
  _set('check_in', 'heart_rate', (_) => null),
  _set('check_in', 'recorded_at', (r) => '2020-05-0${1 + r.nextInt(9)}'),
  _delete('check_in'),
  (p, r) => _add(p, r, 'medications', {
        'user_id': p.user,
        'name': 'Medicine A',
        'dose_amount': _digit(r),
        'schedule_type': 'daily',
        'schedule_config': '{}',
        'start_date': '2020-01-01',
      }),
  _set('medications', 'dose_amount', _digit),
  _set('medications', 'notes', _digit),
  _set('medications', 'end_date', (_) => '2020-05-31'),
  (p, r) => p.write(
        'INSERT INTO dose_events (id, medication_id, scheduled_at, recorded_at, outcome) '
        "SELECT ?, id, '2020-06-01', '2020-06-01', ? FROM medications WHERE id = ?",
        ['${p.name}-${r.nextInt(1 << 30)}', _digit(r), _anyId(r)],
      ),
  (p, r) => _add(p, r, 'health_record', {
        'user_id': p.user,
        'type': 'lab',
        'title': _digit(r),
        'tags': '[]',
        'source': 'self',
        'taken_at': '2020-01-01',
        'created_at': '2020-01-01',
      }),
  _refile,
  _set('health_record', 'title', _digit),
  _delete('health_record'),
  (p, r) => p.write('UPDATE health_profile SET blood_type = ? WHERE is_self = ?', [_digit(r), r.nextInt(2)]),
];

final List<_Action> _editsAndRuns = [
  ..._edits,
  _sync,
  _sync,
  _sync,
  _sync,
];

Future<_Data> _data(SimPhone p) async => {
      ...Map.fromEntries(
        await inTurn(
          {
            _measures,
            ..._looks.values,
            ..._reached.values.toSet().difference({'reviews'}),
          },
          (sql) async => MapEntry(sql, await p.rows(sql)),
        ),
      ),
      'reviews': (await p.engine.reviews()).map((r) => '${r.key} ${r.versions} ${r.deletedAt}').toList()..sort(),
    };

Future<_Ending> _run(Random random) async {
  final world = SimWorld();
  final [p0, p1, p2] = [
    await world.phone('p0'),
    await world.phone('p1', clock: const Duration(minutes: 3)),
    await world.phone('p2', clock: const Duration(hours: -5)),
  ];
  final phones = [p0, p1, p2];
  Future<void> syncAll() => Future.forEach(phones, (p) => p.sync(world.drive));
  Future<void> doAtRandom(int times, [List<_Action>? actions]) => Future.forEach(
        Iterable<int>.generate(times),
        (_) => _oneOf(actions ?? _editsAndRuns, random)(phones[random.nextInt(3)], random),
      );

  // Each has data of its own, and the first two the same child, before any syncs.
  await p0.addMember('kid');
  await p1.addMember('kid-of-p1');
  await p0.write("UPDATE health_profile SET weight_kg = 10 WHERE id = 'kid'");
  await p1.write("UPDATE health_profile SET height_cm = 80 WHERE id = 'kid-of-p1'");
  await p0.write('UPDATE health_profile SET weight_kg = 60 WHERE is_self = 1');
  await p2.write('UPDATE health_profile SET height_cm = 170 WHERE is_self = 1');
  await doAtRandom(15, _edits);
  await p0.start(world.drive);
  await p0.choose(world.drive, (p, e) => e.member(p, 'kid', isOn: true));
  await p0.sync(world.drive);
  await Future.forEach([p1, p2], (p) => p.join(world.drive));
  await doAtRandom(15);
  await syncAll();
  final restored = phones[random.nextInt(3)];
  final backup = await restored.backup();
  await doAtRandom(20);
  await restored.restore(backup);
  await doAtRandom(10);
  await p1.sync(world.drive);
  await p1.engine.linkProfile('kid', 'kid-of-p1');
  await doAtRandom(20);
  await p2.sync(world.drive);
  await p2.engine.addProfile('kid');
  await doAtRandom(20);
  final late = phones[random.nextInt(3)];
  final lateBackup = await late.backup();
  await doAtRandom(20);
  await late.restore(lateBackup);
  await doAtRandom(20);
  await syncAll();
  await syncAll();
  await syncAll();
  // Until then each phone keeps its own blood type.
  final blood = (await p0.engine.reviews()).where((r) => r.versions.containsKey('blood_type'));
  await Future.forEach(
    blood,
    (r) => p0.engine.answerReview(r, use: {'blood_type': r.versions['blood_type']!.first}),
  );
  await syncAll();
  await syncAll();
  final p3 = await world.phone('p3');
  await p3.join(world.drive);
  await p3.sync(world.drive);
  final [first, second, third, fresh] = await inTurn([...phones, p3], _data);
  await world.close();
  return (first: first, second: second, third: third, fresh: fresh);
}
