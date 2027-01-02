import 'dart:convert';
import 'dart:typed_data';

import 'package:core/own_sync.dart';
import 'package:flutter_test/flutter_test.dart';

import 'sim/sim_phones.dart';

/// Earlier versions of Balsm kept the key, wrapped with a code, in the copy's
/// first object. Whoever syncs next takes it out.
void main() {
  late SimPair pair;
  setUp(() async {
    pair = await SimPair.create(kinds: [SyncKind.care]);
    await pair.settle();
    // In a real cloud no two objects are stored at the same instant.
    pair.drive.now = () => pair.world.now = pair.world.now.add(const Duration(milliseconds: 1));
  });
  tearDown(() => pair.world.close());

  String setId() => pair.world.copies[pair.drive]!.setId;
  SyncKeys keys() => pair.world.copies[pair.drive]!.keys;
  Future<SyncSetHeader> withPassword(String password) =>
      SyncSetHeader.create(keys(), ownerTag: 'owner', password: password);

  /// A header of an earlier version, which another phone stored.
  Future<void> storeFormer({String? password}) async {
    pair.world.pass(const Duration(seconds: 1));
    final header =
        password == null ? await SyncSetHeader.create(keys(), ownerTag: 'owner') : await withPassword(password);
    final offer = (await SyncJoinOffer.create(keys(), JoinCode.generate())).wrapped.toJson();
    final json = (jsonDecode(utf8.decode(header.encode())) as Map<String, Object?>)..['jo'] = offer;
    await pair.drive.putNew(
      setId(),
      name: await pair.drive.newName(),
      tag: SyncSetHeader.tag,
      bytes: Uint8List.fromList(utf8.encode(jsonEncode(json))),
    );
  }

  List<Map<String, Object?>> stored() => pair.drive
      .infosOf(setId())
      .where((o) => o.tag == SyncSetHeader.tag)
      .map((o) => jsonDecode(utf8.decode(pair.drive.objectsOf(setId())[o.name]!)) as Map<String, Object?>)
      .toList();
  Future<SyncSetHeader> newest() async => (await findSyncedCopies(pair.drive)).single.header!;

  group('an offer of an earlier version in the header', () {
    setUp(() async {
      await storeFormer(password: 'invented password');
      await pair.a.sync(pair.drive);
    });

    test('is not in the newest header after a sync', () async => expect((await newest()).hasFormerOffer, isFalse));

    test('nor in any, once no phone can miss the new one', () async {
      pair.world.pass(const Duration(minutes: 11));
      await pair.a.sync(pair.drive);
      expect(stored().where((h) => h.containsKey('jo')), isEmpty);
    });

    test('leaves the password as it was', () async {
      expect((await (await newest()).openWithPassword('invented password')).master, keys().master);
    });

    test('is taken out once', () async {
      final before = stored().length;
      await pair.settle();
      expect(stored(), hasLength(before));
    });

    test('does not disturb the other phone', () async {
      expect((await pair.b.sync(pair.drive)).state, OwnSyncState.synced);
    });
  });

  test('a phone that syncs next to nothing new does not read the header again', () async {
    await pair.a.sync(pair.drive);
    final calls = <String>[];
    pair.drive.onCall = (call, {required done}) => calls.add(call);
    await pair.a.sync(pair.drive);
    expect(calls, isNot(contains('headers')));
  });

  test('one in a former header goes too', () async {
    await storeFormer();
    await pair.b.engine.updateHeader(cloud: 'drive', store: pair.drive, change: (h) => h.copyWith(ownerTag: 'new'));
    await pair.a.sync(pair.drive);
    pair.world.pass(const Duration(minutes: 11));
    await pair.settle();
    expect(stored().where((h) => h.containsKey('jo')), isEmpty);
  });

  test('is taken out later when the cloud is full', () async {
    await storeFormer();
    pair.drive.onCall = failing('put', const SyncStoreFullException());
    await pair.a.sync(pair.drive);
    pair.drive.onCall = null;
    await pair.a.sync(pair.drive);
    expect((await newest()).hasFormerOffer, isFalse);
  });

  // Each time another phone can change the header in between.
  for (final (moment, once) in [
    ('before it is stored', (Future<void> Function() other) => onceBefore('put', other)),
    ('just after it was read', (Future<void> Function() other) => onceAfter('headers', other)),
    ('just after it was stored', (Future<void> Function() other) => onceAfter('put', other)),
  ]) {
    group('another phone changes the password $moment:', () {
      setUp(() async {
        await storeFormer(password: 'invented old');
        final wrapped = (await withPassword('invented new')).password;
        pair.drive.onCall = once(() async {
          pair.world.pass(const Duration(seconds: 1));
          await pair.b.engine
              .updateHeader(cloud: 'drive', store: pair.drive, change: (h) => h.copyWith(password: wrapped));
          pair.world.pass(const Duration(seconds: 1));
        });
        await pair.a.sync(pair.drive);
      });

      test('the new password opens the copy', () async {
        expect((await (await newest()).openWithPassword('invented new')).master, keys().master);
      });

      test('the offer is gone', () async => expect((await newest()).hasFormerOffer, isFalse));
    });
  }
}
