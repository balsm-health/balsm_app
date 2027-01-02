import 'package:core/src/own_sync/engine/sync_watch.dart';
import 'package:core/src/own_sync/status/scope_status.dart';
import 'package:flutter_test/flutter_test.dart';

import 'sim/sim_phones.dart';

/// The first look at what a phone holds is local and sends nothing. Until it
/// is over, nobody can tell what the patient changes from what was here
/// before; whatever cuts it short, no change made meanwhile is lost silently.
void main() {
  late SimWorld world;
  late SimPhone a;
  late SimPhone b;

  /// Both phones hold x and y; A changed x's number while B did not sync yet.
  setUp(() async {
    world = SimWorld();
    a = await world.phone('a');
    b = await world.phone('b');
    for (final phone in [a, b]) {
      await phone.addProvider('x', phone: 'before');
      await phone.addProvider('y');
    }
    await a.start(world.drive);
    await a.sync(world.drive);
    await a.write("UPDATE care_provider SET phone = 'older', notes = 'from A' WHERE id = 'x'");
    await a.sync(world.drive);
  });
  tearDown(() => world.close());

  Future<void> join(SyncWatch watch) =>
      b.engine.join(cloud: 'drive', setId: world.copies[world.drive]!.setId, account: 'account', watch: watch);
  Future<void> edit(String phone) => b.write("UPDATE care_provider SET phone = ? WHERE id = 'x'", [phone]);
  Future<void> settle() => Future.forEach([b, a, b, a], (p) => p.sync(world.drive));
  Future<List<Object?>> onBoth(String sql) async => [...await a.values(sql), ...await b.values(sql)];
  Future<List<Object?>> phones() => onBoth("SELECT phone FROM care_provider WHERE id = 'x'");

  group('after "Stop"', () {
    setUp(() => join(SyncWatch(isStopped: () => true)));

    test('an edit made here beats an older one made there', () async {
      await edit('newer');
      await settle();
      expect(await phones(), ['newer', 'newer']);
    });

    test('what was not touched here does not undo an edit made there', () async {
      await edit('newer');
      await settle();
      expect(await onBoth("SELECT notes FROM care_provider WHERE id = 'x'"), ['from A', 'from A']);
    });

    test('an item deleted here does not come back', () async {
      await b.write("DELETE FROM care_provider WHERE id = 'y'");
      await settle();
      expect(await onBoth('SELECT id FROM care_provider'), ['x', 'x']);
    });

    test('nothing is asked', () async {
      await edit('newer');
      await settle();
      expect(await b.engine.reviews(), isEmpty);
    });
  });

  group('ended half-way, as when the app is closed,', () {
    setUp(() => join(SyncWatch(isEnded: () => true)));

    /// The edit or deletion is made after a run in [cloud] that ended with
    /// [run].
    Future<OwnSyncState> run({bool hasKeys = true}) async => (await b.engine.run(
          cloud: 'drive',
          store: world.drive,
          keys: hasKeys ? world.copies[world.drive]!.keys : null,
        ))
            .state;

    test('it is finished by a run without internet', () async {
      world.drive.onCall = failing('time');
      await run();
      world.drive.onCall = null;
      await edit('newer');
      await settle();
      expect(await phones(), ['newer', 'newer']);
    });

    test('it is finished by a run that waits for the password', () async {
      await run(hasKeys: false);
      await edit('newer');
      await settle();
      expect(await phones(), ['newer', 'newer']);
    });

    test('it is finished without a run', () async {
      await b.engine.finishLook();
      await edit('newer');
      await settle();
      expect(await phones(), ['newer', 'newer']);
    });

    group('an item edited before it was looked at', () {
      setUp(() async {
        await edit('newer');
        await settle();
      });

      for (final (name, phone) in [('here', () => b), ('there', () => a)]) {
        test('is asked about $name, with both versions', () async {
          final versions = (await phone().engine.reviews()).single.versions['phone']!;
          expect(versions.map((v) => v.value['phone']), unorderedEquals(['older', 'newer']));
        });
      }

      test('is the same on both until the answer', () async {
        expect((await phones()).toSet(), hasLength(1));
      });

      test('does not undo what the other phone changed and this one did not', () async {
        expect(await onBoth("SELECT notes FROM care_provider WHERE id = 'x'"), ['from A', 'from A']);
      });

      test('has the answer on both', () async {
        final review = (await b.engine.reviews()).single;
        await b.engine.answerReview(
          review,
          use: review.versions.map((g, v) => MapEntry(g, v.firstWhere((v) => v.value['phone'] != 'older'))),
        );
        await settle();
        expect(await phones(), ['newer', 'newer']);
      });
    });

    test('an item deleted before it was looked at does not come back', () async {
      await b.write("DELETE FROM care_provider WHERE id = 'y'");
      await settle();
      expect(await onBoth('SELECT id FROM care_provider'), ['x', 'x']);
    });

    test('one the other phone changed later does', () async {
      await b.write("DELETE FROM care_provider WHERE id = 'y'");
      await a.write("UPDATE care_provider SET phone = 'later' WHERE id = 'y'");
      await settle();
      expect(await onBoth('SELECT id FROM care_provider ORDER BY id'), ['x', 'y', 'x', 'y']);
    });

    test('one the other phone deleted, edited here before it was looked at, is kept', () async {
      await a.write("DELETE FROM care_provider WHERE id = 'x'");
      await a.sync(world.drive);
      await edit('newer');
      await settle();
      expect(await phones(), ['newer', 'newer']);
    });

    test('and asked about', () async {
      await a.write("DELETE FROM care_provider WHERE id = 'x'");
      await a.sync(world.drive);
      await edit('newer');
      await settle();
      expect((await b.engine.reviews()).single.deletedAt, isNotNull);
    });

    test('a family member removed before the look takes nothing from the other phone', () async {
      await a.addMember('kid');
      await b.addMember('kid');
      await a.addProvider('of-kid', profile: 'kid');
      await b.addProvider('of-kid', profile: 'kid');
      await a.choose(world.drive, (p, e) => e.member(p, 'kid', isOn: true));
      await a.sync(world.drive);
      await b.write("DELETE FROM care_provider WHERE id = 'of-kid'");
      await b.write("DELETE FROM health_profile WHERE id = 'kid'");
      await settle();
      expect(await a.values("SELECT id FROM care_provider WHERE id = 'of-kid'"), ['of-kid']);
    });
  });

  test('an edit made while the look is under way is not lost silently', () async {
    var isMade = false;
    await join(
      SyncWatch(
        onProgress: (_) => isMade
            ? null
            : [
                isMade = true,
                b.db.customStatement("UPDATE care_provider SET phone = 'newer' WHERE id = 'x'"),
              ],
      ),
    );
    await settle();
    final asked = (await b.engine.reviews()).expand((r) => r.versions.values).expand((v) => v);
    expect({...await phones(), ...asked.map((v) => v.value['phone'])}, contains('newer'));
  });

  test('switched off, a run stops before it sends more', () async {
    await join(const SyncWatch());
    await b.sync(world.drive);
    await b.addProvider('z');
    world.drive.onCall = (call, {required done}) => b.flag = !(done && call == 'changes');
    final before = world.drive.objectsOf(world.copies[world.drive]!.setId).keys.toSet();
    await b.sync(world.drive);
    expect(world.drive.objectsOf(world.copies[world.drive]!.setId).keys.toSet(), before);
  });
}
