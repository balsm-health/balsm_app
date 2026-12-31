import 'package:core/src/own_sync/engine/sync_review.dart';
import 'package:flutter_test/flutter_test.dart';

import 'sim/sim_phones.dart';

/// "Changed on two devices": something new arrives, or is changed here, while
/// the question is open. An answer counts only for what the patient was shown.
/// Invented data only.
void main() {
  late SimPair pair;
  late SimPhone a;
  late SimPhone b;

  /// The question as it was shown on the first device.
  late SyncReview shown;

  setUp(() async {
    pair = await SimPair.create();
    (a, b) = (pair.a, pair.b);
  });
  tearDown(() => pair.world.close());

  Future<SyncReview> ask() async => (await a.engine.reviews()).single;
  ReviewVersion saying(SyncReview review, String group, String column, String value) =>
      review.versions[group]!.singleWhere((v) => v.value[column] == value);
  Future<Set<Object?>> choices(String group, String column) async =>
      (await ask()).versions[group]!.map((v) => v.value[column]).toSet();

  group('one field', () {
    Future<void> say(SimPhone phone, String blood) =>
        phone.write("UPDATE health_profile SET blood_type = ? WHERE id = 'self-${phone.name}'", [blood]);
    Future<List<Object?>> bloodOfBoth() async => [
          ...await a.values('SELECT blood_type FROM health_profile'),
          ...await b.values('SELECT blood_type FROM health_profile'),
        ];
    Future<bool> answer(SyncReview review, String blood) =>
        a.engine.answerReview(review, use: {'blood_type': saying(review, 'blood_type', 'blood_type', blood)});

    setUp(() async {
      await say(a, 'A+');
      await say(b, 'O-');
      await pair.settle();
      shown = await ask();
    });

    test('nothing new: the answer counts', () async => expect(await answer(shown, 'O-'), isTrue));

    test('nothing new: both have the answer', () async {
      await answer(shown, 'O-');
      await pair.settle();
      expect(await bloodOfBoth(), ['O-', 'O-']);
    });

    group('another value arrived', () {
      setUp(() async {
        await say(b, 'B+');
        await b.sync(pair.drive);
        await a.sync(pair.drive);
      });

      test('the answer does not count', () async => expect(await answer(shown, 'O-'), isFalse));

      test('each keeps its own', () async {
        await answer(shown, 'O-');
        await pair.settle();
        expect(await bloodOfBoth(), ['A+', 'B+']);
      });

      test('the question shows the new value', () async {
        await answer(shown, 'O-');
        expect(await choices('blood_type', 'blood_type'), {'A+', 'B+'});
      });

      test('the answer to that one counts on both', () async {
        await answer(shown, 'O-');
        await answer(await ask(), 'B+');
        await pair.settle();
        expect(await bloodOfBoth(), ['B+', 'B+']);
      });
    });

    group('changed on this device', () {
      setUp(() => say(a, 'AB+'));

      test('the answer does not count', () async => expect(await answer(shown, 'O-'), isFalse));

      test('the change stays', () async {
        await answer(shown, 'O-');
        expect((await bloodOfBoth()).first, 'AB+');
      });

      test('the question shows it', () async {
        await answer(shown, 'O-');
        expect(await choices('blood_type', 'blood_type'), {'AB+', 'O-'});
      });
    });

    test('answered on the other device meanwhile, that answer stays', () async {
      final there = (await b.engine.reviews()).single;
      await b.engine.answerReview(there, use: {'blood_type': saying(there, 'blood_type', 'blood_type', 'A+')});
      await b.sync(pair.drive);
      await a.sync(pair.drive);
      await answer(shown, 'O-');
      await pair.settle();
      expect(await bloodOfBoth(), ['A+', 'A+']);
    });
  });

  group("a medicine's plan", () {
    Future<void> dose(SimPhone phone, String amount) => phone.write('UPDATE medications SET dose_amount = ?', [amount]);
    Future<List<Object?>> dosesOfBoth() async => [
          ...await a.values('SELECT dose_amount FROM medications'),
          ...await b.values('SELECT dose_amount FROM medications'),
        ];
    Future<bool> answer(SyncReview review, String amount) =>
        a.engine.answerReview(review, use: {'plan': saying(review, 'plan', 'dose_amount', amount)});

    setUp(() async {
      await a.addMedicine('m');
      await pair.settle();
      await dose(a, '2');
      await dose(b, '3');
      await a.sync(pair.drive);
      await b.sync(pair.drive);
      await a.sync(pair.drive);
      shown = await ask();
    });

    test('nothing new: both have the answer', () async {
      await answer(shown, '2');
      await pair.settle();
      expect(await dosesOfBoth(), ['2', '2']);
    });

    group('another plan arrived', () {
      setUp(() async {
        await dose(b, '4');
        await b.sync(pair.drive);
        await a.sync(pair.drive);
      });

      test('the answer does not count', () async => expect(await answer(shown, '2'), isFalse));

      test('the new plan is not lost', () async {
        await answer(shown, '2');
        await pair.settle();
        expect(await dosesOfBoth(), ['4', '4']);
      });
    });
  });

  group('deleted on one and changed on the other', () {
    Future<void> severity(SimPhone phone, String value) => phone.write('UPDATE allergy SET severity = ?', [value]);
    Future<List<Object?>> severityOnBoth() async => [
          ...await a.values('SELECT severity FROM allergy'),
          ...await b.values('SELECT severity FROM allergy'),
        ];

    setUp(() async {
      await a.addAllergy('x');
      await pair.settle();
      await severity(b, 'severe');
      await a.write('DELETE FROM allergy');
      await pair.settle();
      shown = await ask();
    });

    test('nothing new: "delete" deletes it on both', () async {
      await a.engine.answerDeletion(shown, keep: false);
      await pair.settle();
      expect(await severityOnBoth(), isEmpty);
    });

    group('and changed there once more', () {
      setUp(() async {
        await severity(b, 'moderate');
        await b.sync(pair.drive);
        await a.sync(pair.drive);
      });

      test('"delete" does not count', () async {
        expect(await a.engine.answerDeletion(shown, keep: false), isFalse);
      });

      test('it stays on both, as it was changed', () async {
        await a.engine.answerDeletion(shown, keep: false);
        await pair.settle();
        expect(await severityOnBoth(), ['moderate', 'moderate']);
      });
    });

    test('changed on this device meanwhile, "delete" does not delete the change', () async {
      await severity(a, 'moderate');
      await a.engine.answerDeletion(shown, keep: false);
      await pair.settle();
      expect(await severityOnBoth(), ['moderate', 'moderate']);
    });
  });

  test('the other half of a deleted check-in changed meanwhile: "delete" does not count', () async {
    await a.addCheckIn('c', mood: 2, heartRate: 60);
    await pair.settle();
    await a.write('DELETE FROM check_in');
    await b.write("UPDATE check_in SET note = 'invented'");
    await pair.settle();
    final before = await ask();
    await b.write('UPDATE check_in SET heart_rate = 70');
    await b.sync(pair.drive);
    await a.sync(pair.drive);
    expect(await a.engine.answerDeletion(before, keep: false), isFalse);
  });
}
