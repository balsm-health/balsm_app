import 'package:app/balsm_app/own_sync/own_sync_controller.dart';
import 'package:core/own_sync.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support/sync_phone.dart';

/// "Changed on two devices" is answered as it was shown a while ago. Invented
/// data only.
void main() {
  late SyncPhone a;
  late SyncPhone b;
  late SyncReview shown;

  Future<void> syncAll(List<SyncPhone> phones) => Future.forEach(phones, (p) => p.controller.syncNow());
  Future<void> say(SyncPhone phone, String blood) => phone.sql("UPDATE health_profile SET blood_type = '$blood'");
  Future<Object?> bloodOf(SyncPhone phone) async =>
      (await phone.db.customSelect('SELECT blood_type AS b FROM health_profile').getSingle()).data['b'];
  Set<Object?> choices() => a.sync.reviews.single.versions['blood_type']!.map((v) => v.value['blood_type']).toSet();
  Future<void> answer(SyncReview review, String blood) => a.controller.answerReview(review, {
        'blood_type': review.versions['blood_type']!.singleWhere((v) => v.value['blood_type'] == blood),
      });

  setUp(() async {
    var now = DateTime.utc(2026, 5, 3, 9);
    final cloud = MemorySyncStore(now: () => now = now.add(const Duration(seconds: 1)));
    a = await SyncPhone.create(cloud);
    b = await SyncPhone.create(cloud, name: 'b');
    await say(a, 'A+');
    await say(b, 'O-');
    await a.controller.turnOn(drive, password: 'invented-password');
    await a.controller.choose({drive: true}, [SyncKind.medical]);
    await b.joinWith();
    await syncAll([a, b, a]);
    shown = a.sync.reviews.single;
  });

  test('an answer to what is still asked is used', () async {
    await answer(shown, 'O-');
    await a.controller.syncNow();
    expect(await bloodOf(a), 'O-');
  });

  group('another value came', () {
    setUp(() async {
      await say(b, 'B+');
      await b.controller.syncNow();
      await a.controller.syncNow();
    });

    test('the answer is refused', () async {
      await expectLater(answer(shown, 'O-'), throwsA(isA<OwnSyncChangedMeanwhileException>()));
      await a.controller.syncNow();
    });

    test('the question is there with the new value', () async {
      await answer(shown, 'O-').catchError((Object _) {});
      await a.controller.syncNow();
      expect(choices(), {'A+', 'B+'});
    });

    test('and its answer reaches both', () async {
      await answer(shown, 'O-').catchError((Object _) {});
      await answer(a.sync.reviews.single, 'B+');
      await syncAll([a, b]);
      expect([await bloodOf(a), await bloodOf(b)], ['B+', 'B+']);
    });
  });
}
