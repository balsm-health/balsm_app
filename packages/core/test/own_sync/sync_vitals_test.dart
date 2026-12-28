import 'package:core/src/own_sync/model/sync_kind.dart';
import 'package:flutter_test/flutter_test.dart';

import 'sim/sim_phones.dart';

/// Growth and pregnancy measurements belong to Vitals. A value, a date or a
/// person never changes on the way.
void main() {
  late SimPair pair;
  late SimPhone a;
  late SimPhone b;
  setUp(() async {
    pair = await SimPair.create(kinds: [SyncKind.vitals]);
    (a, b) = (pair.a, pair.b);
  });
  tearDown(() => pair.world.close());

  group('each column of a reading arrives as it was:', () {
    const values = <String, Object>{
      'systolic': 121,
      'diastolic': 79,
      'heart_rate': 61,
      'temperature': 36.6,
      'weight_kg': 70.35,
      'spo2': 98,
      'glucose_fasting': 91,
      'glucose_post_meal': 141,
      'glucose_random': 111,
    };
    for (final MapEntry(key: column, :value) in values.entries) {
      test(column, () async {
        await a.write(
          'INSERT INTO check_in (id, health_profile_id, recorded_at, mood, $column) VALUES (?, ?, ?, 0, ?)',
          ['c', 'self-a', '2020-06-01T21:59:59.123Z', value],
        );
        await pair.settle();
        expect(await b.rows('SELECT ${values.keys.join(', ')}, recorded_at FROM check_in'), [
          {...values.map((c, _) => MapEntry(c, null)), column: value, 'recorded_at': '2020-06-01T21:59:59.123Z'},
        ]);
      });
    }
  });

  const growth = 'SELECT id, measured_on, weight_kg, height_cm, created_at FROM growth_entry WHERE deleted_at IS NULL';
  Future<void> addGrowth(SimPhone p, String id, {double? weight = 12.45, double? height = 88.5}) => p.write(
        'INSERT INTO growth_entry (id, health_profile_id, measured_on, weight_kg, height_cm, created_at) '
        "VALUES (?, ?, '2020-02-29', ?, ?, 1577836800000)",
        [id, 'self-${p.name}', weight, height],
      );

  group('a growth entry', () {
    setUp(() async {
      await addGrowth(a, 'g');
      await pair.settle();
    });

    test('arrives as it was', () async => expect(await b.rows(growth), await a.rows(growth)));

    test('changes with an edit', () async {
      await b.write('UPDATE growth_entry SET weight_kg = 13');
      await pair.settle();
      expect(await a.values('SELECT weight_kg FROM growth_entry'), [13]);
    });

    test('is deleted on the other phone too', () async {
      await b.write('UPDATE growth_entry SET deleted_at = 1590969600000');
      await pair.settle();
      expect(await a.rows(growth), isEmpty);
    });

    test('leaves nothing in the cloud once deleted', () async {
      await b.write('UPDATE growth_entry SET deleted_at = 1590969600000');
      await pair.settle();
      expect(await pair.world.readable(pair.drive), isNot(contains('measured_on')));
    });

    test('two of one day both show', () async {
      await addGrowth(b, 'h');
      await pair.settle();
      expect(await a.rows(growth), hasLength(2));
    });
  });

  test("a child's readings stay the child's", () async {
    await a.addMember('kid');
    await a.write(
      "INSERT INTO growth_entry (id, health_profile_id, measured_on, weight_kg, created_at) VALUES ('g', 'kid', "
      "'2020-02-29', 12, 1)",
    );
    await a.addCheckIn('own', heartRate: 60);
    await a.choose(pair.drive, (p, e) => e.member(p, 'kid', isOn: true));
    b.mayAddProfiles = true;
    await pair.settle();
    await b.engine.addProfile('kid');
    await pair.settle();
    expect(
      await b.rows(
        'SELECT is_self, g.id AS growth, c.id AS reading FROM health_profile p '
        'LEFT JOIN growth_entry g ON g.health_profile_id = p.id '
        'LEFT JOIN check_in c ON c.health_profile_id = p.id ORDER BY is_self',
      ),
      [
        {'is_self': 0, 'growth': 'g', 'reading': null},
        {'is_self': 1, 'growth': null, 'reading': 'own'},
      ],
    );
  });

  group('a pregnancy measurement', () {
    const items = 'SELECT kind, title, recorded_on, fetal_hr_bpm, efw_g, other_label, other_value FROM pregnancy_item '
        'WHERE deleted_at IS NULL';
    setUp(() async {
      await a.write(
        'INSERT INTO pregnancy (id, health_profile_id, due_date, status, ob_name, created_at) '
        "VALUES ('p', 'self-a', '2020-09-30', 'active', 'Findable Doctor', 1577836800000)",
      );
      await a.write(
        'INSERT INTO pregnancy_item (id, pregnancy_id, about, kind, title, recorded_on, fetal_hr_bpm, efw_g, '
        "other_label, other_value, created_at) VALUES ('m', 'p', 'mother', 'measure', 'Invented', '2020-05-31', 141, "
        "1250, 'Test length', '4.5 cm', 1577836800000)",
      );
      await a.write(
        'INSERT INTO pregnancy_item (id, pregnancy_id, about, kind, title, recorded_on, created_at) '
        "VALUES ('d', 'p', 'mother', 'doc', 'Findable paper', '2020-05-31', 1577836800000)",
      );
      await pair.settle();
    });

    test('arrives as it was, though the pregnancy itself does not sync', () async {
      expect(await b.rows(items), await a.rows("$items AND kind = 'measure'"));
    });

    test('brings the due date it is counted from', () async {
      expect(await b.values('SELECT due_date FROM pregnancy'), ['2020-09-30']);
    });

    test('takes nothing else of the pregnancy to the cloud', () async {
      expect(await pair.world.readable(pair.drive), isNot(contains('Findable')));
    });

    test('is deleted on the other phone too', () async {
      await a.write("UPDATE pregnancy_item SET deleted_at = 1590969600000 WHERE id = 'm'");
      await pair.settle();
      expect(await b.rows(items), isEmpty);
    });
  });
}
