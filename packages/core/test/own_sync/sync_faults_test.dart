import 'dart:typed_data';

import 'package:core/core.dart' show discardOwner;
import 'package:core/src/own_sync/crypto/sync_envelope.dart';
import 'package:core/src/own_sync/crypto/sync_keys.dart';
import 'package:core/src/own_sync/crypto/sync_set_header.dart';
import 'package:core/src/own_sync/engine/sync_run_result.dart';
import 'package:core/src/own_sync/model/sync_kind.dart';
import 'package:core/src/own_sync/policy/sync_policy.dart';
import 'package:core/src/own_sync/status/scope_status.dart';
import 'package:core/src/own_sync/store/sync_store.dart';
import 'package:core/src/own_sync/track/item_states.dart';
import 'package:flutter_test/flutter_test.dart';

import 'sim/sim_phones.dart';

void main() {
  late SimPair pair;
  late SimPhone a;
  late SimPhone b;
  setUp(() async {
    pair = await SimPair.create();
    (a, b) = (pair.a, pair.b);
  });
  tearDown(() => pair.world.close());

  String setId() => pair.world.copies[pair.drive]!.setId;
  Map<String, Uint8List> objects() => pair.drive.objectsOf(setId());

  /// The object that holds care provider x, sealed again after [change].
  Future<void> rewrite(Map<String, Object?> Function(Map<String, Object?> body) change, {String? item}) async {
    final keys = pair.world.copies[pair.drive]!.keys;
    final envelope = SyncEnvelope(keys);
    final (info, body) = await pair.world.objectWith(pair.drive, item ?? 'care_provider/x');
    final bytes = await envelope.seal(change(body), setId: setId(), name: 'rewritten', tag: info.tag);
    pair.world.pass(const Duration(seconds: 1));
    await pair.drive.putNew(setId(), name: 'rewritten', tag: info.tag, bytes: bytes);
    await pair.drive.delete(setId(), info.name);
  }

  Future<void> bothChange() async {
    await a.addProvider('x', phone: '1');
    await a.addMedicine('m');
    await a.addAllergy('gone', name: 'Findable Allergy');
    await pair.settle();
    await a.write("UPDATE care_provider SET phone = '2'");
    await a.addDose('d1');
    await a.write('DELETE FROM allergy');
    await b.write("UPDATE care_provider SET notes = 'n'");
    await b.addDose('d2');
  }

  Future<List<Object?>> all(SimPhone p) async => [
        ...await p.values("SELECT phone || '-' || notes FROM care_provider"),
        ...await p.values('SELECT id FROM dose_events ORDER BY id'),
        ...await p.values('SELECT id FROM allergy'),
      ];

  group('a stop at any cloud call loses nothing', () {
    // More than a run makes, so the last ones are runs without a stop.
    Iterable<int>.generate(24).expand((n) => [(n, true), (n, false)]).forEach((stop) {
      final (n, done) = stop;
      test('call $n, ${const {true: 'after', false: 'before'}[done]} it took effect', () async {
        await bothChange();
        pair.drive.onCall = failingAt(n, done: done);
        await a.sync(pair.drive);
        pair.drive.onCall = null;
        await pair.settle();
        const everything = ['2-n', 'd1', 'd2'];
        expect([await all(a), await all(b)], [everything, everything]);
      });
    });

    test('and what was deleted is gone from the cloud after it', () async {
      await bothChange();
      pair.drive.onCall = failingAt(4, done: true);
      await a.sync(pair.drive);
      pair.drive.onCall = null;
      await pair.settle();
      expect(await pair.world.readable(pair.drive), isNot(contains('Findable')));
    });
  });

  group('two phones write one bucket at once', () {
    // Three items of one bucket.
    final [shared, byA, byB] = Iterable<int>.generate(99)
        .map((n) => 'c$n')
        .where((id) => ItemStates.spread(id) % SyncKind.care.buckets == 0)
        .take(3)
        .toList();

    setUp(() async {
      await a.addProvider(shared, phone: '1');
      await pair.settle();
      await a.addProvider(byA);
      await a.write("UPDATE care_provider SET phone = 'a' WHERE id = '$shared'");
      await b.addProvider(byB);
      await b.write("UPDATE care_provider SET notes = 'b' WHERE id = '$shared'");
      // B's whole run falls between A's reading and A's writing.
      pair.drive.onCall = onceBefore('put', () => b.sync(pair.drive));
      await a.sync(pair.drive);
      pair.drive.onCall = null;
      await pair.settle();
    });

    for (final (name, phone) in [('one', () => a), ('other', () => b)]) {
      test('the $name phone has what both added', () async {
        expect((await phone().values('SELECT id FROM care_provider')).toSet(), {shared, byA, byB});
      });
      test('the $name phone has what both changed', () async {
        expect(await phone().rows("SELECT phone, notes FROM care_provider WHERE id = '$shared'"), [
          {'phone': 'a', 'notes': 'b'},
        ]);
      });
    }

    test('one object is left for each bucket', () async {
      final tags = pair.drive.infosOf(setId()).map((i) => i.tag).toList();
      expect(tags.toSet().length, tags.length);
    });
  });

  group('an object replaced while this phone was about to read it', () {
    setUp(() async {
      await a.addProvider('x', phone: '1');
      await a.sync(pair.drive);
      pair.drive.onCall = onceBefore('get', () async {
        await a.write("UPDATE care_provider SET phone = '2'");
        await a.sync(pair.drive);
      });
    });

    test('is not called synced', () async {
      expect((await b.sync(pair.drive)).state, OwnSyncState.notSyncedYet);
    });

    test('arrives with the next run', () async {
      await b.sync(pair.drive);
      await b.sync(pair.drive);
      expect(await b.values('SELECT phone FROM care_provider'), ['2']);
    });
  });

  test('an object the cloud lists late arrives when it is listed', () async {
    await a.addProvider('x');
    final before = objects().keys.toSet();
    await a.sync(pair.drive);
    final late = objects().keys.toSet().difference(before);
    pair.drive.unlisted.addAll(late);
    await b.sync(pair.drive);
    pair.drive.unlisted.clear();
    await b.sync(pair.drive);
    expect(await b.values('SELECT id FROM care_provider'), ['x']);
  });

  test('a change that claims to be from the future counts as made when it was sent', () async {
    await a.addProvider('x', phone: '1');
    await a.sync(pair.drive);
    await rewrite((body) {
      final items = body['i']! as Map<String, Object?>;
      final item = items['care_provider/x']! as Map<String, Object?>;
      return {
        ...body,
        'i': {
          ...items,
          'care_provider/x': {
            ...item,
            'g': {
              ...item['g']! as Map<String, Object?>,
              'phone': [
                {
                  's': '${DateTime.utc(2100).millisecondsSinceEpoch}.0.ahead',
                  'v': {'phone': 'future'},
                },
              ],
            },
          },
        },
      };
    });
    await pair.settle();
    await b.write("UPDATE care_provider SET phone = 'b1'");
    await b.sync(pair.drive);
    await b.write("UPDATE care_provider SET phone = 'b2'");
    await b.sync(pair.drive);
    await a.write("UPDATE care_provider SET phone = 'last'");
    await pair.settle();
    expect(await b.values('SELECT phone FROM care_provider'), ['last']);
  });

  test('an expired cursor means reading all again, with the same result', () async {
    await a.addProvider('x');
    await a.sync(pair.drive);
    pair.drive.expiredBefore = 1 << 30;
    await b.sync(pair.drive);
    expect(await b.values('SELECT id FROM care_provider'), ['x']);
  });

  group('a damaged object', () {
    setUp(() async {
      await a.addProvider('x');
      await a.addAllergy('y');
      await a.sync(pair.drive);
      final (info, _) = await pair.world.objectWith(pair.drive, 'care_provider/x');
      pair.drive.overwrite(setId(), info.name, Uint8List.fromList([1, ...List.filled(100, 7)]));
    });

    test('is said, not hidden', () async => expect((await b.sync(pair.drive)).state, OwnSyncState.failed));

    test('does not stop the others', () async {
      await b.sync(pair.drive);
      expect(await b.values('SELECT id FROM allergy'), ['y']);
    });

    test('is not removed by the phone that cannot read it', () async {
      final before = objects().keys.toSet();
      await b.sync(pair.drive);
      expect(before.difference(objects().keys.toSet()), isEmpty);
    });

    test('is not removed when its bucket is written', () async {
      final before = objects().keys.toSet();
      // Enough to reach every bucket of the kind.
      await Future.forEach(Iterable<int>.generate(12), (n) => b.addProvider('c$n'));
      await b.sync(pair.drive);
      expect(before.difference(objects().keys.toSet()), isEmpty);
    });

    test('does not make each run write again', () async {
      await b.sync(pair.drive);
      final before = objects().keys.toSet();
      await b.sync(pair.drive);
      expect(objects().keys.toSet(), before);
    });
  });

  test('a damaged choice list stops everything', () async {
    final tag = await pair.world.copies[pair.drive]!.keys.tagOf('policy');
    await a.addProvider('x');
    await a.choose(pair.drive, (p, e) => e.newProfiles(p, isOn: true));
    await a.sync(pair.drive);
    final list = pair.drive.infosOf(setId()).firstWhere((i) => i.tag == tag);
    pair.drive.overwrite(setId(), list.name, Uint8List.fromList([1, ...List.filled(100, 7)]));
    expect((await b.sync(pair.drive)).state, OwnSyncState.failed);
  });

  test('a copy deleted in the cloud is gone, not made again', () async {
    await a.addProvider('x');
    pair.drive.vanish(setId());
    expect([(await a.sync(pair.drive)).state, objects().length], [OwnSyncState.copyGone, 0]);
  });

  test('a copy that never listed all it wrote is not taken for gone at once', () async {
    pair.drive
      ..unlisted.addAll(objects().keys)
      ..expiredBefore = 1 << 30;
    expect((await a.sync(pair.drive)).state, OwnSyncState.synced);
  });

  group('a copy just made that is not listed yet', () {
    late SimWorld world;
    late SimPhone first;
    late SimPhone second;
    setUp(() async {
      world = SimWorld();
      first = await world.phone('first');
      second = await world.phone('second');
      await first.addProvider('x');
      await first.start(world.drive);
      world.drive.unlisted.addAll(world.drive.objectsOf(world.copies[world.drive]!.setId).keys);
    });
    tearDown(() => world.close());

    test('is not taken for gone by the phone that made it', () async {
      expect((await first.sync(world.drive)).state, OwnSyncState.synced);
    });

    test('is not taken for gone by a phone that joins', () async {
      await first.sync(world.drive);
      await second.join(world.drive);
      expect((await second.sync(world.drive)).state, OwnSyncState.notSyncedYet);
    });

    test('arrives on a phone that joined once it is listed', () async {
      await first.sync(world.drive);
      await second.join(world.drive);
      await second.sync(world.drive);
      world.drive.unlisted.clear();
      await second.sync(world.drive);
      expect(await second.values('SELECT id FROM care_provider'), ['x']);
    });
  });

  test('a copy whose first object cannot be read just now is not taken for gone', () async {
    final c = await pair.world.phone('c');
    await c.join(pair.drive);
    pair.drive.unreadable.addAll(objects().keys);
    expect((await c.sync(pair.drive)).state, OwnSyncState.notSyncedYet);
  });

  group('an object that is listed but cannot be read for a while', () {
    late Set<String> written;
    setUp(() async {
      final before = objects().keys.toSet();
      await a.addProvider('x');
      await a.sync(pair.drive);
      written = objects().keys.toSet().difference(before);
      pair.drive.unreadable.addAll(written);
      await b.sync(pair.drive);
    });

    test('is not called synced', () async {
      expect((await b.sync(pair.drive)).state, OwnSyncState.notSyncedYet);
    });

    test('arrives once it can be read', () async {
      pair.drive.unreadable.clear();
      await b.sync(pair.drive);
      expect(await b.values('SELECT id FROM care_provider'), ['x']);
    });

    test('is not removed by the phone that cannot read it', () async {
      for (final n in Iterable<int>.generate(12)) {
        await b.addProvider('c$n');
      }
      await b.sync(pair.drive);
      expect(written.difference(objects().keys.toSet()), isEmpty);
    });

    test('is not waited for once it was removed', () async {
      for (final name in written) {
        await pair.drive.delete(setId(), name);
      }
      expect((await b.sync(pair.drive)).state, OwnSyncState.synced);
    });
  });

  test('nothing is sent while the choices cannot be read', () async {
    await b.addProvider('x', name: 'Findable Clinic');
    final before = objects().keys.toSet();
    await a.choose(pair.drive, (p, e) => e.all(p, SyncKind.care, isOn: false));
    await a.sync(pair.drive);
    pair.drive.unreadable.addAll(objects().keys.toSet().difference(before));
    await b.sync(pair.drive);
    expect(await pair.world.readable(pair.drive), isNot(contains('Findable')));
  });

  group('the cloud refuses', () {
    final refusals = <OwnSyncState, SyncStoreException>{
      OwnSyncState.offline: const SyncOfflineException(),
      OwnSyncState.signedOut: const SyncSignedOutException(),
      OwnSyncState.notAnswering: const SyncNotAnsweringException(),
      OwnSyncState.cloudFull: const SyncStoreFullException(),
      OwnSyncState.failed: const SyncStoreFailedException(),
    };
    refusals.entries.map((e) => (e.key, e.value)).forEach((refusal) {
      final (state, error) = refusal;
      test('${state.name} is said', () async {
        await a.addProvider('x');
        pair.drive.onCall = failing('put', error);
        expect((await a.sync(pair.drive)).state, state);
      });

      test('${state.name}: sent once it is over', () async {
        await a.addProvider('x');
        pair.drive.onCall = failing('put', error);
        await a.sync(pair.drive);
        pair.drive.onCall = null;
        await pair.settle();
        expect(await b.values('SELECT id FROM care_provider'), ['x']);
      });
    });
  });

  group('signing out while a run is under way', () {
    late SyncRunResult result;
    late Set<String> before;
    setUp(() async {
      await a.addAllergy('before');
      await pair.settle();
      await a.addProvider('x', name: 'Findable Clinic');
      before = objects().keys.toSet();
      pair.drive.onCall = onceBefore('put', () => discardOwner(a.db, owner: a.user));
      result = await a.sync(pair.drive);
      pair.drive.onCall = null;
    });

    test('ends it', () => expect(result.state, OwnSyncState.off));

    test('deletes nothing in the cloud', () => expect(before.difference(objects().keys.toSet()), isEmpty));

    test('deletes nothing on the other phone', () async {
      await b.sync(pair.drive);
      expect(await b.values('SELECT id FROM allergy'), ['before']);
    });

    test('leaves the other phone syncing', () async {
      await b.addAllergy('y');
      expect((await b.sync(pair.drive)).state, OwnSyncState.synced);
    });
  });

  group('an error nobody expected', () {
    Future<SyncRunResult> run() {
      pair.drive.onCall = (_, {required done}) => throw StateError('Findable Detail');
      return a.sync(pair.drive);
    }

    test('is a failed run', () async => expect((await run()).state, OwnSyncState.failed));
    test('says what kind it was', () async => expect((await run()).error, StateError));
    test('never repeats its message', () async => expect('${await run()}', isNot(contains('Findable'))));
  });

  test('a key that does not open the copy asks for the password', () async {
    final c = await pair.world.phone('c');
    await c.join(pair.drive);
    final result = await c.engine.run(cloud: 'drive', store: pair.drive, keys: SyncKeys.generate());
    expect(result.state, OwnSyncState.needsPassword);
  });

  test('no key asks for the password', () async {
    expect((await a.engine.run(cloud: 'drive', store: pair.drive, keys: null)).state, OwnSyncState.needsPassword);
  });

  group('a newer app version', () {
    setUp(() async {
      await a.addProvider('x', phone: '1');
      await a.sync(pair.drive);
    });

    Map<String, Object?> withItem(Map<String, Object?> body, String id, Object? Function(Map<String, Object?>?) item) {
      final items = body['i']! as Map<String, Object?>;
      return {
        ...body,
        'i': {...items, id: item(items[id] as Map<String, Object?>?)},
      };
    }

    test('wrote a format this one must not touch: update asked for', () async {
      await rewrite((body) => {...body, 'r': 99});
      expect((await b.sync(pair.drive)).state, OwnSyncState.appTooOld);
    });

    test('wrote a format this one must not touch: nothing written', () async {
      await rewrite((body) => {...body, 'r': 99});
      await b.addAllergy('y');
      final before = objects().keys.toSet();
      await b.sync(pair.drive);
      expect(objects().keys.toSet(), before);
    });

    test('added a field: it survives an edit of this one', () async {
      await rewrite(
        (body) => withItem(body, 'care_provider/x', (item) {
          final groups = item!['g']! as Map<String, Object?>;
          final version = (groups['phone']! as List<Object?>).single! as Map<String, Object?>;
          return {
            ...item,
            'g': {
              ...groups,
              'phone': [
                {
                  ...version,
                  'v': {'phone': '1', 'extension': 'Findable Extension'},
                },
              ],
            },
          };
        }),
      );
      await b.sync(pair.drive);
      await b.write("UPDATE care_provider SET phone = '2'");
      await b.sync(pair.drive);
      expect(await pair.world.readable(pair.drive), contains('Findable Extension'));
    });

    test('added a group of fields: it is passed on', () async {
      await rewrite(
        (body) => withItem(
          body,
          'care_provider/x',
          (item) => {
            ...item!,
            'g': {
              ...item['g']! as Map<String, Object?>,
              'newer': [
                {
                  's': '5.0.newer',
                  'v': {'newer': 'Findable Group'},
                },
              ],
            },
          },
        ),
      );
      await b.sync(pair.drive);
      await b.write("UPDATE care_provider SET phone = '2'");
      await b.sync(pair.drive);
      expect(await pair.world.readable(pair.drive), contains('Findable Group'));
    });

    test('added a type of item: it is passed on', () async {
      await rewrite(
        (body) => withItem(
          body,
          'newer_item/n',
          (_) => {
            'g': {
              'text': [
                {
                  's': '5.0.newer',
                  'v': {'text': 'Findable Item'},
                },
              ],
            },
          },
        ),
      );
      await b.sync(pair.drive);
      await b.write("UPDATE care_provider SET phone = '2'");
      await b.sync(pair.drive);
      expect(await pair.world.readable(pair.drive), contains('Findable Item'));
    });

    test('added a type of item: this one is still synced', () async {
      await rewrite(
        (body) => withItem(
          body,
          'newer_item/n',
          (_) => {
            'g': {
              'text': [
                {'s': '5.0.newer', 'v': <String, Object?>{}},
              ],
            },
          },
        ),
      );
      expect((await b.sync(pair.drive)).state, OwnSyncState.synced);
    });
  });

  group('what the provider can see', () {
    setUp(() async {
      await a.addMember('findable-kid', name: 'Findable Child');
      await a.addProvider('findable-id', name: 'Findable Clinic');
      await a.choose(pair.drive, (p, e) => e.member(p, 'findable-kid', isOn: true));
      await a.sync(pair.drive);
    });

    test('names and tags are random or keyed', () {
      final seen = pair.drive.infosOf(setId()).where((i) => i.tag != SyncSetHeader.tag);
      expect(seen.expand((i) => [i.name, i.tag]), everyElement(matches(RegExp(r'^[0-9a-f]{32}$'))));
    });

    test('no object contains anything readable', () {
      final text = objects().values.map(String.fromCharCodes).join();
      expect(RegExp('findable|care|${SyncPolicy.selfProfile}|clinic', caseSensitive: false).hasMatch(text), isFalse);
    });
  });
}
