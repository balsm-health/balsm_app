import 'dart:async';

import 'package:core/src/own_sync/engine/sync_watch.dart';
import 'package:core/src/own_sync/status/scope_status.dart';
import 'package:flutter_test/flutter_test.dart';

import 'sim/sim_phones.dart';

/// Turning on and joining with much data: in small steps that a screen can
/// follow, that leave the app its turn, and that may be stopped anywhere.
void main() {
  const doses = 450;
  late SimWorld world;
  setUp(() => world = SimWorld());
  tearDown(() => world.close());

  Future<SimPhone> phoneWithDoses(String name) async {
    final phone = await world.phone(name);
    await phone.addMedicine('m');
    await phone.db.customStatement(
      'WITH RECURSIVE n(i) AS (SELECT 0 UNION ALL SELECT i + 1 FROM n WHERE i < $doses - 1) '
      'INSERT INTO dose_events (id, medication_id, scheduled_at, recorded_at, outcome) '
      "SELECT 'd' || i, 'm', '2020-01-01T08:00:00.000Z', '2020-01-01T08:00:00.000Z', 'taken' FROM n",
    );
    return phone;
  }

  /// Follows the work, and stops it after [stopAfter] reports.
  ({SyncWatch watch, List<SyncProgress> seen}) watching({int? stopAfter}) {
    final seen = <SyncProgress>[];
    return (
      watch: SyncWatch(onProgress: seen.add, isStopped: () => stopAfter != null && seen.length >= stopAfter),
      seen: seen,
    );
  }

  Future<List<Object?>> dosesOf(SimPhone phone) => phone.values('SELECT COUNT(*) FROM dose_events');

  Future<int> known(SimPhone phone) async =>
      (await phone.values('SELECT COUNT(*) FROM own_sync_version')).single! as int;

  group('turning on', () {
    late SimPhone a;
    setUp(() async => a = await phoneWithDoses('a'));

    test('says how far the first look is', () async {
      final watched = watching();
      await a.engine.startNew(cloud: 'drive', store: world.drive, ownerTag: 'owner', watch: watched.watch);
      expect(
        watched.seen.where((p) => p.step == SyncStep.looking).map((p) => p.done),
        containsAllInOrder([0, 103, 203]),
      );
    });

    test('ends the first look with everything', () async {
      final watched = watching();
      await a.engine.startNew(cloud: 'drive', store: world.drive, ownerTag: 'owner', watch: watched.watch);
      expect(watched.seen.last.done, watched.seen.last.total);
    });

    test('lets the app use the database in between', () async {
      final whenWritten = Completer<int>();
      final started = a.engine.startNew(
        cloud: 'drive',
        store: world.drive,
        ownerTag: 'owner',
        watch: SyncWatch(
          onProgress: (p) => p.done == 103
              ? unawaited(a.addProvider('x').then((_) async => whenWritten.complete(await known(a))))
              : null,
        ),
      );
      await started;
      expect(await whenWritten.future, lessThan(doses));
    });

    test('stopped half-way leaves sync on', () async {
      await a.engine
          .startNew(cloud: 'drive', store: world.drive, ownerTag: 'owner', watch: watching(stopAfter: 2).watch);
      expect(await a.engine.policyOf('drive'), isNotNull);
    });

    test('stopped half-way keeps what was done', () async {
      await a.engine
          .startNew(cloud: 'drive', store: world.drive, ownerTag: 'owner', watch: watching(stopAfter: 6).watch);
      expect(await known(a), greaterThanOrEqualTo(100));
    });

    test('is turned on only once the keys are kept', () async {
      await a.engine
          .startNew(
            cloud: 'drive',
            store: world.drive,
            ownerTag: 'owner',
            keep: (_, __, ___) async => throw const FormatException('no key store'),
          )
          .then<void>((_) {}, onError: (_) {});
      expect(await a.engine.policyOf('drive'), isNull);
    });

    test('leaves nothing in the cloud when the keys cannot be kept', () async {
      await a.engine
          .startNew(
            cloud: 'drive',
            store: world.drive,
            ownerTag: 'owner',
            keep: (_, __, ___) async => throw const FormatException('no key store'),
          )
          .then<void>((_) {}, onError: (_) {});
      expect(await world.drive.headers(), isEmpty);
    });
  });

  group('joining', () {
    late SimPhone a;
    late SimPhone b;
    setUp(() async {
      a = await phoneWithDoses('a');
      b = await world.phone('b');
      await a.start(world.drive);
      await a.sync(world.drive);
      await b.join(world.drive);
    });

    Future<OwnSyncState> runB(SyncWatch watch) async => (await b.engine.run(
          cloud: 'drive',
          store: world.drive,
          keys: world.copies[world.drive]!.keys,
          watch: watch,
        ))
            .state;

    test('goes through reading, adding and sending', () async {
      final watched = watching();
      await runB(watched.watch);
      expect(watched.seen.map((p) => p.step).toSet().toList(), [SyncStep.reading, SyncStep.adding, SyncStep.sending]);
    });

    test('adds in more than one part', () async {
      final watched = watching();
      await runB(watched.watch);
      expect(watched.seen.where((p) => p.step == SyncStep.adding).length, greaterThan(3));
    });

    test('brings everything', () async {
      await runB(const SyncWatch());
      expect(await dosesOf(b), [doses]);
    });

    test('stopped half-way does not say synced', () async {
      expect(await runB(watching(stopAfter: 40).watch), OwnSyncState.notSyncedYet);
    });

    test('stopped again and again ends with everything', () async {
      await Future.forEach(List.generate(12, (i) => 5 + i * 8), (n) => runB(watching(stopAfter: n).watch));
      await runB(const SyncWatch());
      expect(await dosesOf(b), [doses]);
    });

    test('stopped again and again changes nothing on the other phone', () async {
      await Future.forEach(List.generate(12, (i) => 5 + i * 8), (n) => runB(watching(stopAfter: n).watch));
      await runB(const SyncWatch());
      await a.sync(world.drive);
      expect(await dosesOf(a), [doses]);
    });

    test('what the patient adds while it is stopped is kept', () async {
      await runB(watching(stopAfter: 40).watch);
      await b.addProvider('x');
      await runB(const SyncWatch());
      await a.sync(world.drive);
      expect(await a.values('SELECT id FROM care_provider'), ['x']);
    });
  });
}
