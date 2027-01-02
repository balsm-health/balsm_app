import 'package:core/src/own_sync/model/sync_kind.dart';
import 'package:core/src/own_sync/status/scope_status.dart';
import 'package:flutter_test/flutter_test.dart';

import 'sim/sim_phones.dart';

/// A family member with more waiting check-ins than are placed in one part:
/// the two halves of one can be placed at different moments.
void main() {
  const many = 130;
  const entries = 'SELECT id, recorded_at, mood, heart_rate FROM check_in ORDER BY id';

  late SimWorld world;
  tearDown(() => world.close());

  Future<void> logMany(SimPhone phone) => Future.forEach(
        Iterable<int>.generate(many),
        (n) => phone.write(
          'INSERT INTO check_in (id, health_profile_id, recorded_at, mood, heart_rate) VALUES (?, ?, ?, ?, ?)',
          ['c$n', 'kid', '2020-05-01T08:00:00.000Z', 4, 60 + n],
        ),
      );

  /// The first phone's child is somebody the second has to be asked about.
  Future<({SimPhone a, SimPhone b})> phones({required bool isLoggedFirst}) async {
    world = SimWorld();
    final a = await world.phone('a');
    final b = await world.phone('b');
    await a.addMember('kid');
    await b.addMember('other-kid');
    final log = [() => logMany(a)];
    await Future.forEach(log.where((_) => isLoggedFirst), (l) => l());
    await a.start(world.drive, kinds: [SyncKind.vitals, SyncKind.checkins]);
    await a.choose(world.drive, (p, e) => e.member(p, 'kid', isOn: true));
    await a.sync(world.drive);
    await Future.forEach(log.where((_) => !isLoggedFirst), (l) => l());
    await a.sync(world.drive);
    await b.join(world.drive);
    await b.sync(world.drive);
    return (a: a, b: b);
  }

  final answers = <String, Future<void> Function(SimPhone b)>{
    'added': (b) => b.engine.addProfile('kid'),
    'linked': (b) => b.engine.linkProfile('kid', 'other-kid'),
  };
  for (final MapEntry(key: how, value: answer) in answers.entries) {
    for (final (moment, isLoggedFirst) in [('before', true), ('after', false)]) {
      group('the child is $how, check-ins logged $moment sync began:', () {
        late SimPhone a;
        late SimPhone b;
        setUp(() async {
          (:a, :b) = await phones(isLoggedFirst: isLoggedFirst);
          await answer(b);
        });

        test('the run ends as synced', () async {
          await b.sync(world.drive);
          expect((await b.sync(world.drive)).state, OwnSyncState.synced);
        });

        test('every one arrives whole', () async {
          await b.sync(world.drive);
          await b.sync(world.drive);
          expect(await b.rows(entries), await a.rows(entries));
        });

        test("this phone's own new reading is still sent", () async {
          await b.sync(world.drive);
          await b.addCheckIn('new', heartRate: 77);
          await b.sync(world.drive);
          await a.sync(world.drive);
          expect(await a.values("SELECT heart_rate FROM check_in WHERE id = 'new'"), [77]);
        });
      });
    }
  }
}
