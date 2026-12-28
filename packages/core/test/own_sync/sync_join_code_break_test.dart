import 'package:core/own_sync.dart';
import 'package:flutter_test/flutter_test.dart';

import 'sim/sim_phones.dart';

/// The connection breaks while a phone uses a code: the same phone goes on
/// with it, and never do two phones get in.
void main() {
  late SimWorld world;
  late SimPhone a;
  setUp(() async {
    world = SimWorld();
    a = await world.phone('a');
    await a.start(world.drive, kinds: [SyncKind.care]);
    await a.sync(world.drive);
  });
  tearDown(() => world.close());

  String setId() => world.copies[world.drive]!.setId;
  SyncKeys keys() => world.copies[world.drive]!.keys;
  Future<JoinCode> offer() {
    world.pass(const Duration(seconds: 1));
    return a.engine.offerJoin(cloud: 'drive', store: world.drive, keys: keys());
  }

  /// Another phone each time, unless [phone] remembers what one did before.
  Future<SyncKeys> take(JoinCode code, {Duration after = const Duration(seconds: 30), JoinClaims? phone}) {
    world.pass(after);
    return takeJoinOffer(world.drive, setId: setId(), code: code, claims: phone ?? JoinClaims());
  }

  final refused = throwsA(isA<SyncJoinCodeException>());
  final makeNew = throwsA(isA<SyncJoinOfferGoneException>());

  // Every step of using a code, and whether what it did had arrived when the
  // connection broke.
  for (final (step, breaks) in [
    ('before its claim was stored', () => onceBefore('put', _breaks)),
    ('after its claim was stored', () => onceAfter('put', _breaks)),
    ('while it looked for other phones', () => _secondTime('changes')),
    ('before it looked for the offer', () => onceBefore('has', _breaks)),
    ('after it looked for the offer', () => onceAfter('has', _breaks)),
    ('before the offer was deleted', () => onceBefore('delete', _breaks)),
  ]) {
    group('the connection breaks $step:', () {
      late JoinCode code;
      late JoinClaims phone;
      setUp(() async {
        code = await offer();
        phone = JoinClaims();
        world.drive.onCall = breaks();
        await take(code, phone: phone).then<void>((_) {}, onError: (_) {});
        world.drive.onCall = null;
      });

      test('the same phone goes on with the code', () async {
        expect((await take(code, phone: phone)).master, keys().master);
      });

      test('and leaves nothing of it in the cloud', () async {
        await take(code, phone: phone);
        expect(world.drive.infosOf(setId()).where((o) => o.tag == SyncJoinOffer.tag), isEmpty);
      });

      test('but not when its time is over', () async {
        await expectLater(take(code, phone: phone, after: kJoinCodeLasts), refused);
      });

      test('of it and another phone, at most one gets in', () async {
        final results = [
          await _isIn(() => take(code)),
          await _isIn(() => take(code, phone: phone)),
        ];
        expect(results.where((isIn) => isIn).length, lessThanOrEqualTo(1));
      });
    });
  }

  group('the connection breaks after the offer was deleted', () {
    late JoinCode code;
    late JoinClaims phone;
    setUp(() async {
      code = await offer();
      phone = JoinClaims();
      world.drive.onCall = onceAfter('delete', _breaks);
      await take(code, phone: phone).then<void>((_) {}, onError: (_) {});
      world.drive.onCall = null;
    });

    test('a new code is asked for', () => expectLater(take(code, phone: phone), makeNew));

    test('however often it is tried', () async {
      await take(code, phone: phone).then<void>((_) {}, onError: (_) {});
      await expectLater(take(code, phone: phone), makeNew);
    });

    test('that new code works', () async {
      expect((await take(await offer(), phone: phone)).master, keys().master);
    });
  });

  for (final call in ['put', 'changes', 'has', 'delete']) {
    test('another phone comes in before the "$call" of one that goes on: at most one gets in', () async {
      final code = await offer();
      final phone = JoinClaims();
      world.drive.onCall = onceAfter('put', _breaks);
      await take(code, phone: phone).then<void>((_) {}, onError: (_) {});
      final others = <bool>[];
      world.drive.onCall = onceBefore(call, () async => others.add(await _isIn(() => take(code))));
      final isIn = await _isIn(() => take(code, phone: phone));
      expect([...others, isIn].where((isIn) => isIn).length, lessThanOrEqualTo(1));
    });
  }
}

Future<void> _breaks() async => throw const SyncOfflineException();

Future<bool> _isIn(Future<SyncKeys> Function() take) => take().then((_) => true, onError: (_) => false);

/// Breaks the second call called [name] off.
OnCall _secondTime(String name) {
  final left = [_breaks, () async {}];
  return (call, {required done}) =>
      call == name && !done && left.isNotEmpty ? left.removeLast()() : Future<void>.value();
}
