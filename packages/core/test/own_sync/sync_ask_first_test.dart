import 'package:flutter_test/flutter_test.dart';

import 'sim/sim_phones.dart';

/// Two phones that say different things of the patient's blood type when they
/// first meet: the patient decides, and until then neither takes the other's.
/// Invented data only.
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

  Future<void> say(SimPhone phone, String? blood, {String at = '1577836800000'}) => phone.write(
        "UPDATE health_profile SET blood_type = ?, updated_at = ? WHERE id = 'self-${phone.name}'",
        [blood, at],
      );
  Future<Object?> bloodOf(SimPhone phone) async =>
      (await phone.values("SELECT blood_type FROM health_profile WHERE id = 'self-${phone.name}'")).single;
  Future<void> meet() async {
    await a.start(world.drive);
    await a.sync(world.drive);
    await b.join(world.drive);
    await Future.forEach([b, a, b], (p) => p.sync(world.drive));
  }

  group('two that differ', () {
    setUp(() async {
      await say(a, 'A+');
      await say(b, 'O-', at: '1580000000000');
      await meet();
    });

    test('are asked about on the first phone', () async {
      expect((await a.engine.reviews()).single.versions.keys, ['blood_type']);
    });
    test('are asked about on the second phone', () async {
      expect((await b.engine.reviews()).single.versions.keys, ['blood_type']);
    });
    test('leave the first phone its own', () async => expect(await bloodOf(a), 'A+'));
    test('leave the second phone its own', () async => expect(await bloodOf(b), 'O-'));

    test("the question marks the phone's own as in use", () async {
      final versions = (await a.engine.reviews()).single.versions['blood_type']!;
      expect(versions.singleWhere((v) => v.isInUse).value['blood_type'], 'A+');
    });

    test('a third phone shows neither', () async {
      final c = await world.phone('c');
      await c.join(world.drive);
      await c.sync(world.drive);
      expect(await bloodOf(c), isNull);
    });

    group('once the patient chose on the first phone', () {
      setUp(() async {
        final review = (await a.engine.reviews()).single;
        final chosen = review.versions['blood_type']!.singleWhere((v) => v.value['blood_type'] == 'O-');
        await a.engine.answerReview(review, use: {'blood_type': chosen});
        await Future.forEach([a, b, a], (p) => p.sync(world.drive));
      });

      test('it has that one', () async => expect(await bloodOf(a), 'O-'));
      test('the second has it too', () async => expect(await bloodOf(b), 'O-'));
      test('the second asks no more', () async => expect(await b.engine.reviews(), isEmpty));
    });

    test('one typed into the profile meanwhile waits for the answer as well', () async {
      await say(b, 'B+');
      await Future.forEach([b, a], (p) => p.sync(world.drive));
      expect(
        (await a.engine.reviews()).single.versions['blood_type']!.map((v) => v.value['blood_type']).toSet(),
        {'A+', 'B+'},
      );
    });
  });

  test('one edited just before the other phone joined is asked about too', () async {
    await say(a, 'A+');
    await say(b, 'O-');
    await a.start(world.drive);
    await a.sync(world.drive);
    await say(a, 'B+');
    await a.sync(world.drive);
    await b.join(world.drive);
    await b.sync(world.drive);
    expect(await b.engine.reviews(), hasLength(1));
  });

  group('filled in on one phone only', () {
    setUp(() async {
      await say(a, 'A+');
      await say(b, null, at: '1590000000000');
      await meet();
    });

    test('goes to the other', () async => expect(await bloodOf(b), 'A+'));
    test('stays where it was', () async => expect(await bloodOf(a), 'A+'));
    test('is not asked about', () async => expect(await b.engine.reviews(), isEmpty));

    test('and cleared on purpose later, it is cleared on both', () async {
      await say(b, null);
      await Future.forEach([b, a], (p) => p.sync(world.drive));
      expect(await bloodOf(a), isNull);
    });
  });

  test('two that agree are not asked about', () async {
    await say(a, 'A+');
    await say(b, 'A+', at: '1590000000000');
    await meet();
    expect(await b.engine.reviews(), isEmpty);
  });
}
