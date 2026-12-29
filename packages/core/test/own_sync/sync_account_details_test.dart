import 'package:core/own_sync.dart';
import 'package:flutter_test/flutter_test.dart';

import 'sim/sim_phones.dart';

/// The details of an account that is only on the patient's phones. Invented
/// data only.
void main() {
  late SimWorld world;
  late SimPhone a;
  late SimPhone b;

  setUp(() async {
    world = SimWorld();
    a = await world.phone('a')
      ..isDeviceOnly = true;
    b = await world.phone('b')
      ..isDeviceOnly = true;
  });
  tearDown(() => world.close());

  Future<void> say(SimPhone phone, String column, String? value) => phone.write(
        'INSERT INTO account_details (user_id, $column, updated_at) VALUES (?, ?, ?) '
        'ON CONFLICT (user_id) DO UPDATE SET $column = excluded.$column, updated_at = excluded.updated_at',
        [phone.user, value, phone.now.millisecondsSinceEpoch],
      );
  Future<List<Object?>> of(SimPhone phone, String column) =>
      phone.values("SELECT $column FROM account_details WHERE user_id = '${phone.user}'");
  Future<void> syncAll(List<SimPhone> phones) => Future.forEach(phones, (p) => p.sync(world.drive));
  Future<void> meet() async {
    await a.start(world.drive);
    await a.sync(world.drive);
    await b.join(world.drive);
    await syncAll([b, a, b]);
  }

  test('nothing is recorded while sync is off', () async {
    await say(a, 'bio', 'Invented');
    expect(await a.values('SELECT item_id FROM own_sync_dirty'), isEmpty);
  });

  test('a change is recorded once it is on', () async {
    await a.start(world.drive);
    await say(a, 'bio', 'Invented');
    expect(await a.values("SELECT item_id FROM own_sync_dirty WHERE tbl = 'account_details'"), ['user-a']);
  });

  group('two device-only phones', () {
    setUp(() async {
      await say(a, 'first_name', 'Test');
      await say(b, 'nationality', 'EG');
      await meet();
    });

    test('the second gets what only the first had', () async => expect(await of(b, 'first_name'), ['Test']));
    test('the first gets what only the second had', () async => expect(await of(a, 'nationality'), ['EG']));
    test('neither is asked anything', () async => expect(await b.engine.reviews(), isEmpty));

    test('an edit arrives', () async {
      await say(b, 'first_name', 'Another');
      await syncAll([b, a]);
      expect(await of(a, 'first_name'), ['Another']);
    });

    test('edits of two fields on two phones both stay', () async {
      await say(a, 'last_name', 'Person');
      await say(b, 'handle', 'invented');
      await syncAll([a, b, a]);
      expect([...await of(a, 'last_name'), ...await of(a, 'handle')], ['Person', 'invented']);
    });

    test('clearing one on purpose arrives', () async {
      await say(b, 'first_name', null);
      await syncAll([b, a]);
      expect(await of(a, 'first_name'), [null]);
    });

    test("no phone's account id goes to the cloud with them", () async {
      expect(await world.readable(world.drive), isNot(contains('user-')));
    });

    test('a row removed on one phone stays on the other', () async {
      await a.write('DELETE FROM account_details');
      await syncAll([a, b, a, b]);
      expect(await of(b, 'first_name'), ['Test']);
    });

    group('of which one goes online', () {
      setUp(() async {
        a.isDeviceOnly = false;
        await a.write('DELETE FROM account_details');
        await syncAll([a, b, a, b]);
      });

      test('the other keeps its details', () async => expect(await of(b, 'first_name'), ['Test']));
      test('the online one is given none', () async => expect(await of(a, 'first_name'), isEmpty));

      test('an edit of the other does not reach it', () async {
        await say(b, 'first_name', 'Another');
        await syncAll([b, a]);
        expect(await of(a, 'first_name'), isEmpty);
      });

      test('a new device-only phone still gets them', () async {
        final c = await world.phone('c')
          ..isDeviceOnly = true;
        await c.join(world.drive);
        await c.sync(world.drive);
        expect(await of(c, 'first_name'), ['Test']);
      });

      test('both come to rest', () async {
        await syncAll([a, b]);
        final before = (await world.opened(world.drive)).map((o) => o.$1.name).toSet();
        await syncAll([a, b, a, b]);
        expect((await world.opened(world.drive)).map((o) => o.$1.name).toSet(), before);
      });

      test('it says that it is synced', () async {
        expect((await a.sync(world.drive)).state, OwnSyncState.synced);
      });
    });
  });

  test('an online account sends none of its own', () async {
    a.isDeviceOnly = false;
    await say(a, 'first_name', 'Test');
    await meet();
    expect(await world.readable(world.drive), isNot(contains('account_details')));
  });

  for (final (column, one, other) in [
    ('date_of_birth', '1990-02-03', '1990-03-02'),
    ('gender', 'male', 'female'),
    ('national_id', '000-1', '000-2'),
  ]) {
    group('two phones that differ in $column', () {
      setUp(() async {
        await say(a, column, one);
        await say(b, column, other);
        await meet();
      });

      test('ask', () async => expect((await a.engine.reviews()).single.versions.keys, [column]));
      test('keep the own one on the first', () async => expect(await of(a, column), [one]));
      test('keep the own one on the second', () async => expect(await of(b, column), [other]));
    });
  }
}
