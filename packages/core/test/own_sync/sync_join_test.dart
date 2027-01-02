import 'dart:convert';
import 'dart:typed_data';

import 'package:core/own_sync.dart';
import 'package:core/src/backup/keys/recovery_key.dart';
import 'package:flutter_test/flutter_test.dart';

import 'sim/sim_phones.dart';

/// What a phone can say before it joins, and what stands in the copy's first
/// object.
void main() {
  late SimWorld world;
  late SimPhone a;
  late SimPhone b;
  setUp(() async {
    world = SimWorld();
    a = await world.phone('a');
    b = await world.phone('b');
    await a.start(world.drive, kinds: [SyncKind.care, SyncKind.medical]);
  });
  tearDown(() => world.close());

  String setId() => world.copies[world.drive]!.setId;
  SyncKeys keys() => world.copies[world.drive]!.keys;
  Future<List<FoundCopy>> found() => findSyncedCopies(world.drive);

  group('finding a copy', () {
    test('gives its id', () async {
      expect((await found()).single.setId, setId());
    });

    test('tells the owner it belongs to', () async {
      expect((await found()).single.isOf('owner'), isTrue);
    });

    test("tells it is not another account's", () async {
      expect((await found()).single.isOf('someone'), isFalse);
    });

    test('one a newer app wrote is found, and cannot be opened', () async {
      final name = await world.drive.newName();
      await world.drive.putNew(
        'newer',
        name: name,
        tag: SyncSetHeader.tag,
        bytes: const SyncSetHeader(keyCheck: 'c', ownerTag: 'o').encode(),
      );
      world.drive.overwrite('newer', name, _newer);
      expect((await found()).firstWhere((c) => c.setId == 'newer').header, isNull);
    });

    test('a damaged one is left out', () async {
      final header = world.drive.infosOf(setId()).single;
      world.drive.overwrite(setId(), header.name, _damaged);
      expect(await found(), isEmpty);
    });
  });

  group('the preview', () {
    setUp(() async {
      await a.addProvider('both');
      await a.addProvider('arrives');
      await a.addAllergy('arrives too');
      await a.sync(world.drive);
      await b.addProvider('both');
      await b.addProvider('leaves');
      await b.addMedicine('does not sync');
    });

    Future<JoinPreview> preview() async => (await b.engine.preview(store: world.drive, setId: setId(), keys: keys()))!;

    test('counts what arrives, by kind', () async {
      expect((await preview()).arriving, {SyncKind.care: 1, SyncKind.medical: 1});
    });

    test('counts what this phone adds, of the kinds that sync', () async {
      expect((await preview()).leaving, {SyncKind.care: 1});
    });

    test('names the kinds that sync there', () async {
      expect((await preview()).kinds, {SyncKind.care, SyncKind.medical});
    });

    test('leaves this phone as it was', () async {
      await preview();
      expect(await b.values('SELECT COUNT(*) FROM own_sync_version'), [0]);
    });

    test('leaves the cloud as it was', () async {
      final before = world.drive.objectsOf(setId()).keys.toList();
      await preview();
      expect(world.drive.objectsOf(setId()).keys, before);
    });

    test('is not given when the choice list cannot be read', () async {
      world.drive.unreadable.addAll(world.drive.objectsOf(setId()).keys);
      expect(await b.engine.preview(store: world.drive, setId: setId(), keys: keys()), isNull);
    });
  });

  test('a family member the phone does not know is given with the name on its card', () async {
    await a.addMember('child');
    await b.addMember('other', name: 'Another Child');
    await a.choose(world.drive, (p, e) => e.member(p, 'child', isOn: true));
    await a.sync(world.drive);
    await b.join(world.drive);
    await b.sync(world.drive);
    expect((await b.engine.unknownProfiles()).map((p) => (p.id, p.name)), [('child', 'Invented Child')]);
  });

  test('the profiles of a phone are given by the ids the cloud uses', () async {
    await a.addMember('child');
    expect(await a.engine.profileIds(), {'self-a': SyncPolicy.selfProfile, 'child': 'child'});
  });

  group('after the password is changed', () {
    final recovery = RecoveryKey.generate();
    Future<void> change(String password) => a.engine.updateHeader(
          cloud: 'drive',
          store: world.drive,
          change: (h) async => h.copyWith(
            password: (await SyncSetHeader.create(keys(), ownerTag: '', password: password)).password,
          ),
        );
    int headers() => world.drive.infosOf(setId()).where((i) => i.tag == SyncSetHeader.tag).length;

    test('the new one opens the copy', () async {
      await change('invented new');
      final opened = await (await found()).single.header!.openWithPassword('invented new');
      expect(opened.master, keys().master);
    });

    test('the recovery key still does', () async {
      await a.engine.updateHeader(
        cloud: 'drive',
        store: world.drive,
        change: (h) async => h.copyWith(
          recovery: (await SyncSetHeader.create(keys(), ownerTag: '', recovery: recovery)).recovery,
        ),
      );
      world.pass(const Duration(seconds: 1));
      await change('invented new');
      final opened = await (await found()).single.header!.openWithRecoveryKey(recovery);
      expect(opened.master, keys().master);
    });

    test('the former first object stays until a listing can have caught up', () async {
      await change('invented new');
      await a.sync(world.drive);
      expect(headers(), 2);
    });

    test('and is removed after that', () async {
      await change('invented new');
      world.pass(const Duration(minutes: 11));
      await a.sync(world.drive);
      expect(headers(), 1);
    });

    test('the other phone goes on as before', () async {
      await b.join(world.drive);
      await b.sync(world.drive);
      await change('invented new');
      world.pass(const Duration(minutes: 11));
      await a.sync(world.drive);
      expect((await b.sync(world.drive)).state, OwnSyncState.synced);
    });
  });

  test('what a full listing missed is found by the next one, an hour later', () async {
    await a.sync(world.drive);
    await b.join(world.drive);
    await a.addProvider('x');
    await a.sync(world.drive);
    final late = world.drive.infosOf(setId()).map((i) => i.name).toSet();
    // Never named by a list of changes either.
    world.drive.onCall =
        (call, {required done}) => call == 'changes' && !done ? world.drive.unlisted.addAll(late) : null;
    await b.sync(world.drive);
    world.drive.onCall = null;
    world.drive.unlisted.clear();
    world.pass(const Duration(minutes: 61));
    await b.sync(world.drive);
    expect(await b.values('SELECT id FROM care_provider'), ['x']);
  });
}

final Uint8List _newer = utf8.encode(jsonEncode({'f': 99, 'r': 99}));
final Uint8List _damaged = Uint8List.fromList([1, 2, 3]);
