import 'dart:typed_data';

import 'package:core/own_sync.dart';
import 'package:flutter_test/flutter_test.dart';

import 'sim/sim_phones.dart';

/// The cloud may hold the only copy of a file: the phone that sent it is gone
/// and the other has not fetched it. Nothing a phone does by itself may then
/// remove it from there.
void main() {
  late SimPair pair;
  late SimPhone a;
  late SimPhone b;
  late MemorySyncStore drive;

  setUp(() async {
    pair = await SimPair.create(hasFiles: true);
    a = pair.a;
    b = pair.b;
    drive = pair.drive;
  });
  tearDown(() => pair.world.close());

  String copy() => pair.world.copies[drive]!.setId;
  int filesInCloud() => drive.objectsOf(copy()).keys.toSet().intersection(drive.files).length;

  void breakFetching() => drive.onCall = failing('getFile', const SyncStoreFailedException());

  Future<void> rounds(Iterable<SimPhone> phones, {int times = 2}) =>
      Future.forEach(List.filled(times, phones).expand((p) => p), (p) => p.sync(drive));

  Future<void> turnOff(SimPhone p, SyncKind kind) => p.choose(drive, (s, e) => e.all(s, kind, isOn: false));

  group('the kind is turned off on a phone that has not fetched the file:', () {
    setUp(() async {
      await a.addFiled('r');
      await a.sync(drive);
      breakFetching();
      await b.sync(drive);
      await turnOff(b, SyncKind.labs);
    });

    test('it stays in the cloud', () async {
      await rounds([b]);
      expect(filesInCloud(), 1);
    });

    test('and is said to be there still', () async {
      expect(
        (await b.sync(drive)).scopes.where((s) => s.state == OwnSyncState.waitingToRemove).map((s) => s.kind),
        ['labs'],
      );
    });

    test('and stays however long it takes', () async {
      await rounds([b]);
      pair.world.pass(const Duration(days: 30));
      await rounds([b]);
      expect(filesInCloud(), 1);
    });

    test('it is fetched all the same once that works', () async {
      await rounds([b]);
      drive.onCall = null;
      await rounds([b]);
      expect(await b.contentOf('r'), 'invented scan');
    });

    test('and leaves the cloud then', () async {
      drive.onCall = null;
      await rounds([b]);
      expect(filesInCloud(), 0);
    });

    test('and nothing is said to be left', () async {
      drive.onCall = null;
      await rounds([b]);
      expect((await b.sync(drive)).scopes.where((s) => s.state == OwnSyncState.waitingToRemove), isEmpty);
    });

    test('the record deleted here, it leaves at once', () async {
      await b.write('DELETE FROM health_record');
      await b.sync(drive);
      expect(filesInCloud(), 0);
    });

    test('damaged there, it goes after a week', () async {
      final name = drive.objectsOf(copy()).keys.toSet().intersection(drive.files).single;
      drive
        ..onCall = null
        ..overwrite(copy(), name, Uint8List(2000));
      await rounds([b]);
      pair.world.pass(const Duration(days: 8));
      await rounds([b]);
      expect(filesInCloud(), 0);
    });
  });

  test('what a phone never read of a kind arrives before that kind leaves the cloud', () async {
    await a.addProvider('x');
    await a.sync(drive);
    await turnOff(b, SyncKind.care);
    await b.sync(drive);
    expect(await b.values('SELECT id FROM care_provider'), ['x']);
  });

  group('refiled under a kind that is off, by a phone that has not fetched the file,', () {
    setUp(() async {
      await turnOff(a, SyncKind.scans);
      await a.addFiled('r');
      await rounds([a]);
      breakFetching();
      await b.sync(drive);
      await b.write("UPDATE health_record SET type = 'scan'");
      await rounds([b]);
    });

    test('it stays in the cloud', () => expect(filesInCloud(), 1));

    test('and arrives in the end', () async {
      drive.onCall = null;
      await rounds([b]);
      expect(await b.contentOf('r'), 'invented scan');
    });
  });

  group('two records with one file, one deleted', () {
    setUp(() async {
      await a.addFiled('r');
      await a.addFiled('s', type: 'scan');
      await rounds([a]);
      // The place of the second record cannot be read.
      final (hidden, _) = await pair.world.objectWith(drive, 'health_record/s');
      drive.unreadable.add(hidden.name);
      await b.sync(drive);
      await b.write("DELETE FROM health_record WHERE id = 'r'");
      await rounds([b]);
    });

    test('while the place of the other cannot be read: the file stays', () => expect(filesInCloud(), 1));

    test('and the other arrives with it', () async {
      drive.unreadable.clear();
      await rounds([b]);
      expect(await b.contentOf('s'), 'invented scan');
    });
  });

  test('a file nothing explains any more waits a week from when that was noticed, however old', () async {
    await a.addFiled('r');
    await rounds([a]);
    pair.world.pass(const Duration(days: 60));
    final c = await pair.world.phone('c');
    // The place of the record is empty for a while.
    await a.db.customStatement("DELETE FROM own_sync_version WHERE entity = 'health_record'");
    final (named, _) = await pair.world.objectWith(drive, 'health_record/r');
    await drive.delete(copy(), named.name);
    await c.join(drive);
    await rounds([c]);
    expect(filesInCloud(), 1);
  });

  group('how many files are only in the cloud', () {
    final keys = {'drive': () => pair.world.copies[pair.drive]!.keys};
    Future<int> only(SimPhone p, {Set<SyncKind> leaving = const {}}) async => (await p.engine.filesOnlyIn(
          'drive',
          keys: {'drive': keys['drive']!()},
          staying: (policy, edits) =>
              leaving.isEmpty ? null : leaving.fold(policy, (all, k) => edits.all(all!, k, isOn: false)),
        ))
            .length;

    setUp(() async {
      await a.addFiled('r');
      await a.addFiled('s', type: 'scan', content: 'another scan');
      await a.sync(drive);
      breakFetching();
      await b.sync(drive);
    });

    test('is known on the phone that lacks them', () async => expect(await only(b), 2));

    test('is none on the phone that has them', () async => expect(await only(a), 0));

    test('counts one kind alone', () async => expect(await only(b, leaving: {SyncKind.labs}), 1));

    test('is none once they are here', () async {
      drive.onCall = null;
      await rounds([b]);
      expect(await only(b), 0);
    });

    test('leaves out what a kind that stays has too', () async {
      await a.addFiled('t', type: 'scan');
      drive.onCall = null;
      await a.sync(drive);
      breakFetching();
      await b.sync(drive);
      expect(await only(b, leaving: {SyncKind.labs}), 0);
    });
  });
}
