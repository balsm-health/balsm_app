import 'package:core/src/own_sync/engine/sync_watch.dart';
import 'package:flutter_test/flutter_test.dart';

import 'sim/sim_phones.dart';

/// A phone that lost a whole list asks first, and until then nothing of it is
/// taken in. Invented data only.
void main() {
  late SimPair pair;
  setUp(() async {
    pair = await SimPair.create();
    await Future.forEach(List.generate(30, (i) => 'x$i'), (id) => pair.a.addProvider(id));
    await pair.settle();
    // The same objects bring a change as this phone notices the deletions.
    await pair.b.write("UPDATE care_provider SET phone = '1' WHERE id IN ('x1', 'x2')");
    await pair.b.sync(pair.drive);
    await pair.a.write('DELETE FROM care_provider');
    await pair.a.sync(pair.drive);
  });
  tearDown(() => pair.world.close());

  Future<void> answer({required bool onPurpose}) async {
    final paused = (await pair.a.engine.pausedDeletions()).single;
    await pair.a.engine.answerPaused(kind: paused.kind, profile: paused.profile, onPurpose: onPurpose);
    await pair.settle();
  }

  Future<int> left(SimPhone phone) async => (await phone.values('SELECT id FROM care_provider')).length;

  test('none comes back while the question waits', () async => expect(await left(pair.a), 0));

  test('none comes back once it was on purpose', () async {
    await answer(onPurpose: true);
    expect(await left(pair.a), 0);
  });

  test('all go from the other phone then', () async {
    await answer(onPurpose: true);
    expect(await left(pair.b), 0);
  });

  test('all come back when it was not', () async {
    await answer(onPurpose: false);
    expect(await left(pair.a), 30);
  });

  test('with what the other phone changed', () async {
    await answer(onPurpose: false);
    expect(await pair.a.values("SELECT id FROM care_provider WHERE phone = '1' ORDER BY id"), ['x1', 'x2']);
  });

  group('screens hear of what was taken in', () {
    late int told;
    Future<void> run() => pair.b.engine.run(
          cloud: 'drive',
          store: pair.drive,
          keys: pair.world.copies[pair.drive]!.keys,
          watch: SyncWatch(onNews: () => told++),
        );
    setUp(() async {
      told = 0;
      await pair.a.addProvider('new');
      await pair.a.write('INSERT INTO allergy (id, health_profile_id, name, severity, created_at) '
          "VALUES ('y', 'self-a', 'Invented Pollen', 'mild', '2020-01-01T00:00:00.000Z')");
      await pair.settle();
      await pair.a.write("UPDATE allergy SET name = 'Invented Dust'");
      await pair.a.sync(pair.drive);
    });

    test('before anything is sent', () async {
      await pair.b.addAllergy('mine');
      pair.drive.onCall = failing('putNew');
      await run();
      expect(told, 1);
    });

    test('and not when nothing came', () async {
      await run();
      told = 0;
      await run();
      expect(told, 0);
    });
  });
}
