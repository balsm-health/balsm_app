import 'dart:typed_data';

import 'package:core/own_sync.dart';
import 'package:flutter_test/flutter_test.dart';

import 'sim/sim_phones.dart';

/// What the screens say of one file, on the phone it was added on and on the
/// other one.
void main() {
  late SimPair pair;
  setUp(() async {
    pair = await SimPair.create(hasFiles: true);
    await pair.a.addFiled('r');
  });
  tearDown(() => pair.world.close());

  Future<FileStanding?> standing(SimPhone phone) async => fileStandingOf(
        phone.db,
        userId: phone.user,
        vault: phone.vault,
        path: (await phone.values('SELECT file_path FROM health_record')).single! as String,
      );
  Future<void> syncWithout(String call) async {
    pair.drive.onCall = failing(call);
    await pair.a.sync(pair.drive);
    pair.drive.onCall = null;
  }

  test('nothing is said of a file that never met sync', () async {
    expect(await standing(pair.a), isNull);
  });

  test('a file that did not reach the cloud is still uploading', () async {
    await syncWithout('putFile');
    expect(await standing(pair.a), FileStanding.uploading);
  });

  test('nothing is said of a file that arrived', () async {
    await pair.a.sync(pair.drive);
    expect(await standing(pair.a), isNull);
  });

  test('nothing is said of a file that was fetched', () async {
    await pair.settle();
    expect(await standing(pair.b), isNull);
  });

  test('a file that waits in the cloud is not here yet', () async {
    await pair.a.sync(pair.drive);
    pair.drive.unreadable.addAll(pair.drive.files);
    await pair.b.sync(pair.drive);
    expect(await standing(pair.b), FileStanding.notHereYet);
  });

  test('a file that came damaged is said to be', () async {
    await pair.a.sync(pair.drive);
    pair.drive.overwrite(pair.world.copies[pair.drive]!.setId, pair.drive.files.single, Uint8List(2000));
    await pair.b.sync(pair.drive);
    expect(await standing(pair.b), FileStanding.damaged);
  });

  group('one that is too large', () {
    setUp(() async {
      await pair.a.write('DELETE FROM health_record');
      await pair.a.addLarge('large', size: kSyncFileLimit + 1);
      await pair.settle();
    });

    test('says so where it is', () async {
      expect(await standing(pair.a), FileStanding.tooLarge);
    });

    test('says so where it is not', () async {
      expect(await standing(pair.b), FileStanding.tooLargeElsewhere);
    });

    test('is on its way where the cloud has it from an earlier Balsm', () async {
      await pair.b.write('UPDATE own_sync_file SET problem = 0');
      expect(await standing(pair.b), FileStanding.notHereYet);
    });
  });

  test('nothing waits for a cloud that is not used any more', () async {
    await syncWithout('putFile');
    await pair.a.engine.stopHere('drive');
    expect(await standing(pair.a), isNull);
  });
}
