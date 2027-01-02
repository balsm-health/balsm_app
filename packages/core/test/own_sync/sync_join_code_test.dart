import 'dart:convert';

import 'package:core/own_sync.dart';
import 'package:flutter_test/flutter_test.dart';

import 'sim/sim_phones.dart';

/// Opening a copy with the code another phone shows: once, for minutes, and
/// only with the patient's cloud at hand.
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

  Set<String> objects() => world.drive.objectsOf(setId()).keys.toSet();

  Future<void> changePassword(String password) async {
    world.pass(const Duration(seconds: 1));
    final wrapped = (await SyncSetHeader.create(keys(), ownerTag: '', password: password)).password;
    await a.engine.updateHeader(cloud: 'drive', store: world.drive, change: (h) => h.copyWith(password: wrapped));
  }

  Future<SyncKeys> openWith(String password) async =>
      (await findSyncedCopies(world.drive)).single.header!.openWithPassword(password);

  Future<String> newest() async => utf8.decode(
        (await world.drive.headers()).reduce((x, y) => x.object.createdAt.isAfter(y.object.createdAt) ? x : y).bytes,
      );

  group('a code', () {
    test('opens the copy', () async {
      expect((await take(await offer())).master, keys().master);
    });

    test('opens it as it was scanned', () async {
      expect((await take(JoinCode.tryParse((await offer()).qrText)!)).master, keys().master);
    });

    test('opens it as it was typed', () async {
      final typed = (await offer()).groups.join(' ').toLowerCase();
      expect((await take(JoinCode.tryParse(typed)!)).master, keys().master);
    });

    test('works once', () async {
      final code = await offer();
      await take(code);
      await expectLater(take(code), refused);
    });

    test('is refused when it is used twice at the same moment', () async {
      final code = await offer();
      world.drive.onCall = onceBefore('put', () => take(code));
      await expectLater(take(code), refused);
    });

    test('is good for five minutes', () async {
      expect((await take(await offer(), after: kJoinCodeLasts)).master, keys().master);
    });

    test('is refused after them', () async {
      final code = await offer();
      await expectLater(take(code, after: kJoinCodeLasts + const Duration(seconds: 1)), refused);
    });

    test('is refused once it was withdrawn', () async {
      final code = await offer();
      world.pass(const Duration(seconds: 1));
      await a.engine.withdrawJoin(cloud: 'drive', store: world.drive);
      await expectLater(take(code), refused);
    });

    test('is refused once a newer one was made', () async {
      final code = await offer();
      await offer();
      await expectLater(take(code), refused);
    });

    test('that is another one is refused', () async {
      await offer();
      await expectLater(take(JoinCode.generate()), refused);
    });

    test('that was mistyped does not use up the right one', () async {
      final code = await offer();
      await take(JoinCode.generate()).then<void>((_) {}, onError: (_) {});
      expect((await take(code)).master, keys().master);
    });

    test('is not in the cloud', () async {
      final code = await offer();
      final stored = world.drive.objectsOf(setId()).values.map((b) => utf8.decode(b, allowMalformed: true));
      expect(stored.join(), isNot(contains(code.value)));
    });

    test('leaves nothing of it in the cloud', () async {
      final before = objects();
      await take(await offer());
      expect(objects(), before);
    });

    test('that was withdrawn leaves nothing in the cloud', () async {
      final before = objects();
      await offer();
      await a.engine.withdrawJoin(cloud: 'drive', store: world.drive);
      expect(objects(), before);
    });

    test('that is refused as too old leaves nothing in the cloud', () async {
      final before = objects();
      await take(await offer(), after: const Duration(minutes: 6)).then<void>((_) {}, onError: (_) {});
      expect(objects(), before);
    });

    test('that nobody used and could not be withdrawn is gone at the next sync', () async {
      final before = objects();
      await offer();
      world.pass(kJoinCodeLasts + const Duration(seconds: 1));
      await a.sync(world.drive);
      expect(objects(), before);
    });

    test('still opens the copy after a sync in between', () async {
      final code = await offer();
      await a.sync(world.drive);
      expect((await take(code)).master, keys().master);
    });

    test('gives no key while the cloud still has it', () async {
      final code = await offer();
      world.drive.onCall = (call, {required done}) => call == 'delete' ? throw const SyncOfflineException() : null;
      await expectLater(take(code), throwsA(isA<SyncOfflineException>()));
    });

    test('can be used again after the connection broke before it was', () async {
      final code = await offer();
      world.drive.onCall = onceBefore('put', () async => throw const SyncOfflineException());
      await take(code).then<void>((_) {}, onError: (_) {});
      expect((await take(code)).master, keys().master);
    });

    test('is refused when another phone took it and broke off', () async {
      final code = await offer();
      world.drive.onCall = (call, {required done}) => call == 'delete' ? throw const SyncOfflineException() : null;
      await take(code).then<void>((_) {}, onError: (_) {});
      world.drive.onCall = null;
      await expectLater(take(code), refused);
    });

    test('leaves the password as it was', () async {
      final protected = await SyncSetHeader.create(keys(), ownerTag: 'owner', password: 'invented password');
      world.pass(const Duration(seconds: 1));
      await a.engine.updateHeader(cloud: 'drive', store: world.drive, change: (_) => protected);
      await take(await offer());
      final header = (await findSyncedCopies(world.drive)).single.header!;
      expect((await header.openWithPassword('invented password')).master, keys().master);
    });

    test('does not disturb the phone that showed it', () async {
      await take(await offer());
      expect((await a.sync(world.drive)).state, OwnSyncState.synced);
    });

    test('says nothing in a log', () => expect('${JoinCode.generate()}', 'JoinCode(hidden)'));
  });

  test('a code that is taken back while it is used asks for a new one', () async {
    final code = await offer();
    world.drive.onCall = onceBefore('has', () => a.engine.withdrawJoin(cloud: 'drive', store: world.drive));
    await expectLater(take(code), makeNew);
  });

  test('a code that opens nothing is not said to be gone', () async {
    await expectLater(take(JoinCode.generate()), throwsA(isNot(isA<SyncJoinOfferGoneException>())));
  });

  test('what a phone remembers of a code does not say it', () async {
    final code = await offer();
    expect('${JoinClaims()..begin(code, offer: 'offer')}', isNot(contains(code.value)));
  });

  for (final call in ['changes', 'get', 'put', 'has', 'delete']) {
    group('the password is changed while a code is used, before "$call"', () {
      setUp(() async {
        await changePassword('invented old');
        final code = await offer();
        world.drive.onCall = onceBefore(call, () async {
          await changePassword('invented new');
          world.pass(const Duration(seconds: 1));
        });
        await take(code).then<void>((_) {}, onError: (_) {});
        world.drive.onCall = null;
      });

      test('the new one opens the copy', () async {
        expect((await openWith('invented new')).master, keys().master);
      });

      test('the old one does not', () async {
        await expectLater(openWith('invented old'), throwsA(isA<SyncWrongKeyException>()));
      });
    });
  }

  test('withdrawing nothing writes nothing', () async {
    final before = await newest();
    await a.engine.withdrawJoin(cloud: 'drive', store: world.drive);
    expect(await newest(), before);
  });

  for (final (what, text) in [
    ('a link', 'https://example.org/t/abc#k=def'),
    ('too short', 'ABCD EFGH JKMN'),
    ('a recovery key', '0000 0000 0000 0000 0000 0000'),
    ('nothing', ''),
  ]) {
    test('$what is no code', () => expect(JoinCode.tryParse(text), isNull));
  }
}
