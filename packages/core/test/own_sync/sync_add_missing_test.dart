import 'package:core/core.dart';
import 'package:core/src/own_sync/model/sync_kind.dart';
import 'package:core/src/own_sync/status/scope_status.dart';
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';

import 'sim/sim_phones.dart';

/// "Add what's missing" from a backup made before something was deleted.
void main() {
  late SimPair pair;
  late SimPhone a;
  late SimPhone b;
  late AppDatabase backup;
  setUp(() async {
    pair = await SimPair.create();
    (a, b) = (pair.a, pair.b);
    await a.addProvider('kept');
    await a.addProvider('deleted', name: 'Findable Clinic');
    await a.write(
      "INSERT INTO care_provider_file (id, care_provider_id, path, kind, created_at) VALUES ('l', 'deleted', "
      "'https://x.invalid', 'link', 1)",
    );
    await a.addCheckIn('c', mood: 3, heartRate: 70);
    await pair.settle();
    backup = AppDatabase(NativeDatabase(await a.backup()));
  });
  tearDown(() async {
    await backup.close();
    await pair.world.close();
  });

  Future<({int added, int leftOut})> addMissing() => mergeDatabase(into: a.db, from: backup);
  Future<List<Object?>> providers(SimPhone p) => p.values('SELECT id FROM care_provider ORDER BY id');

  for (final (name, on) in [('this phone', () => a), ('the other phone', () => b)]) {
    group('an item deleted while it syncs', () {
      setUp(() async {
        await on().write("DELETE FROM care_provider WHERE id = 'deleted'");
        await pair.settle();
        await addMissing();
      });

      test('on $name is not brought back', () async => expect(await providers(a), ['kept']));

      test('on $name: its link is not brought back', () async {
        expect(await a.values('SELECT id FROM care_provider_file'), isEmpty);
      });

      test('on $name: both phones agree', () async {
        await pair.settle();
        expect(await providers(b), await providers(a));
      });

      test('on $name: it stays out of the cloud', () async {
        await pair.settle();
        expect(await pair.world.readable(pair.drive), isNot(contains('Findable')));
      });

      test('on $name: ends synced', () async {
        await pair.settle();
        expect((await a.sync(pair.drive)).state, OwnSyncState.synced);
      });
    });
  }

  test('what was left out is counted', () async {
    await a.write("DELETE FROM care_provider WHERE id = 'deleted'");
    await a.sync(pair.drive);
    expect((await addMissing()).leftOut, 1);
  });

  test('a deletion not sent yet counts as well', () async {
    await a.write("DELETE FROM care_provider WHERE id = 'deleted'");
    await addMissing();
    expect(await providers(a), ['kept']);
  });

  test('nothing deleted: nothing is left out', () async => expect((await addMissing()).leftOut, 0));

  group('a kind that no longer syncs', () {
    setUp(() async {
      await a.write("DELETE FROM care_provider WHERE id = 'deleted'");
      await pair.settle();
      await a.choose(pair.drive, (p, e) => e.all(p, SyncKind.care, isOn: false));
      await pair.settle();
      await addMissing();
    });

    test('comes back as it does without sync', () async => expect(await providers(a), ['deleted', 'kept']));

    test('and is on both phones once it syncs again', () async {
      await a.choose(pair.drive, (p, e) => e.all(p, SyncKind.care, isOn: true));
      await pair.settle();
      expect(await providers(b), ['deleted', 'kept']);
    });
  });

  test('sync stopped on this phone: comes back, and is on both phones after joining again', () async {
    await a.write("DELETE FROM care_provider WHERE id = 'deleted'");
    await pair.settle();
    await a.engine.stopHere('drive');
    await addMissing();
    await a.join(pair.drive);
    await pair.settle();
    expect(await providers(b), ['deleted', 'kept']);
  });

  test('a check-in deleted where only its readings sync comes back without them', () async {
    await a.choose(pair.drive, (p, e) => e.all(p, SyncKind.checkins, isOn: false));
    await a.write("DELETE FROM check_in WHERE id = 'c'");
    await pair.settle();
    await addMissing();
    expect(await a.rows('SELECT mood, heart_rate FROM check_in'), [
      {'mood': 3, 'heart_rate': null},
    ]);
  });
}
