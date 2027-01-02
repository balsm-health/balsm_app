import 'package:core/own_sync.dart';
import 'package:flutter_test/flutter_test.dart';

import 'sim/sim_phones.dart';

/// Which clouds a record has really reached.
void main() {
  late SimPair pair;
  setUp(() async {
    pair = await SimPair.create(hasFiles: true);
    await pair.a.addFiled('r');
  });
  tearDown(() => pair.world.close());

  Future<Set<String>> clouds(SimPhone phone, [String id = 'r']) async =>
      (await recordClouds(phone.db, userId: phone.user))[id] ?? const {};

  test('a record that was just added is in none', () async {
    expect(await clouds(pair.a), isEmpty);
  });

  test('once synced it is in the cloud', () async {
    await pair.a.sync(pair.drive);
    expect(await clouds(pair.a), {'drive'});
  });

  test('on the phone it came to as well', () async {
    await pair.settle();
    expect(await clouds(pair.b), {'drive'});
  });

  test('without its file it is not there yet', () async {
    pair.drive.onCall = failing('putFile');
    await pair.a.sync(pair.drive);
    expect(await clouds(pair.a), isEmpty);
  });

  test('a run that could send nothing says nothing of it', () async {
    pair.drive.onCall = failing('put');
    await pair.a.sync(pair.drive);
    expect(await clouds(pair.a), isEmpty);
  });

  test('a change waits for the next run', () async {
    await pair.a.sync(pair.drive);
    await pair.a.write("UPDATE health_record SET title = 'Invented other' WHERE id = 'r'");
    expect(await clouds(pair.a), isEmpty);
  });

  group('with another record added after a run', () {
    setUp(() async {
      await pair.a.sync(pair.drive);
      await pair.a.addFiled('late', content: 'invented other scan');
    });

    test('the first one is still in the cloud', () async {
      expect(await clouds(pair.a), {'drive'});
    });

    test('the new one is not', () async {
      expect(await clouds(pair.a, 'late'), isEmpty);
    });

    test('the first one stays while the file of the new one waits', () async {
      pair.drive.onCall = failing('putFile');
      await pair.a.sync(pair.drive);
      expect(await clouds(pair.a), {'drive'});
    });
  });

  test('a file too large to sync stays on the phone', () async {
    await pair.a.addLarge('large', size: kSyncFileLimit + 1);
    await pair.a.sync(pair.drive);
    expect(await clouds(pair.a, 'large'), isEmpty);
  });

  test('a kind that stops syncing is in no cloud', () async {
    await pair.a.sync(pair.drive);
    await pair.a.choose(pair.drive, (p, e) => e.all(p, SyncKind.labs, isOn: false));
    await pair.a.sync(pair.drive);
    expect(await clouds(pair.a), isEmpty);
  });
}
