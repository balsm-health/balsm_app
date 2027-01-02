import 'package:core/own_sync.dart';
import 'package:flutter_test/flutter_test.dart';

import 'sim/sim_phones.dart';

/// The copy's first object is replaced by two phones at the same moment: what
/// each of them changed is in it afterwards.
void main() {
  late SimPair pair;
  setUp(() async {
    pair = await SimPair.create();
    await pair.settle();
    // In a real cloud no two objects are stored at the same instant.
    pair.drive.now = () => pair.world.now = pair.world.now.add(const Duration(milliseconds: 1));
  });
  tearDown(() => pair.world.close());

  SyncKeys keys() => pair.world.copies[pair.drive]!.keys;

  Future<void> change(SimPhone phone, SyncSetHeader Function(SyncSetHeader header) change) {
    pair.world.pass(const Duration(seconds: 1));
    return phone.engine.updateHeader(cloud: 'drive', store: pair.drive, change: change);
  }

  Future<SyncSetHeader> withPassword(String password) => SyncSetHeader.create(keys(), ownerTag: '', password: password);

  Future<SyncSetHeader> header() async => (await findSyncedCopies(pair.drive)).single.header!;

  // Each time another phone can come in between.
  for (final (moment, once) in [
    ('before the first stores it', (Future<void> Function() other) => onceBefore('put', other)),
    ('just after the first read it', (Future<void> Function() other) => onceAfter('headers', other)),
    ('just after the first stored it', (Future<void> Function() other) => onceAfter('put', other)),
  ]) {
    group('one changes the password, the other the owner $moment', () {
      setUp(() async {
        final wrapped = (await withPassword('invented new')).password;
        pair.drive.onCall = once(() async {
          await change(pair.b, (h) => h.copyWith(ownerTag: 'new owner'));
          pair.world.pass(const Duration(seconds: 1));
        });
        await change(pair.a, (h) => h.copyWith(password: wrapped));
      });

      test('the new password opens the copy', () async {
        expect((await (await header()).openWithPassword('invented new')).master, keys().master);
      });

      test('the new owner is there', () async => expect((await header()).ownerTag, 'new owner'));
    });
  }

  group('both change the password', () {
    setUp(() async {
      final first = (await withPassword('invented first')).password;
      final later = (await withPassword('invented later')).password;
      pair.drive.onCall = onceBefore('put', () async {
        await change(pair.b, (h) => h.copyWith(password: first));
        pair.world.pass(const Duration(seconds: 1));
      });
      await change(pair.a, (h) => h.copyWith(password: later));
    });

    test('the one stored last opens the copy', () async {
      expect((await (await header()).openWithPassword('invented later')).master, keys().master);
    });
  });
}
