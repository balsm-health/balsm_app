import 'package:app/balsm_app/own_sync/own_sync_controller.dart';
import 'package:core/own_sync.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support/sync_phone.dart';

/// The old phone sent everything and is gone. The new one has the records, and
/// the cloud alone has the file. Invented data only.
void main() {
  late MemorySyncStore cloud;
  late SyncPhone phone;
  final page = List.generate(5000, (i) => i % 251);

  setUp(() async {
    debugDefaultTargetPlatformOverride = TargetPlatform.android;
    addTearDown(() => debugDefaultTargetPlatformOverride = null);
    var time = DateTime.utc(2026, 5);
    cloud = MemorySyncStore(now: () => time = time.add(const Duration(milliseconds: 10)));
    final old = await SyncPhone.create(cloud);
    await old.controller.turnOn(drive, password: 'invented-password');
    await old.controller.choose({drive: true}, [SyncKind.labs]);
    await old.addLab('x', page);
    await old.controller.syncNow();
    cloud.unreadable.addAll(cloud.files);
    phone = await SyncPhone.create(cloud, name: 'b');
    await phone.joinWith();
  });

  /// What a thing that would lose the file throws.
  Matcher saysThat({required int files}) =>
      throwsA(isA<OwnSyncOnlyThereException>().having((e) => e.files, 'files', files));

  for (final (name, act) in <(String, Future<void> Function({bool losesFiles}))>[
    ('starting again', ({losesFiles = false}) => phone.controller.startAgain(drive, losesFiles: losesFiles)),
    ('deleting the copy', ({losesFiles = false}) => phone.controller.deleteCopy(drive, losesFiles: losesFiles)),
  ]) {
    group(name, () {
      test('gets the file first', () async {
        cloud.unreadable.clear();
        await act();
        expect(await phone.fileOf('x'), page);
      });

      test('says how many files are only there', () async {
        await expectLater(act(), saysThat(files: 1));
      });

      test('leaves the copy in use then', () async {
        final before = phone.sync.clouds[drive]!.setId;
        await act().catchError((_) {});
        expect(phone.sync.clouds[drive]?.setId, before);
      });

      test('leaves the file in the cloud then', () async {
        final setId = phone.sync.clouds[drive]!.setId;
        await act().catchError((_) {});
        expect(cloud.files.intersection(cloud.objectsOf(setId).keys.toSet()), hasLength(1));
      });

      test('goes on when the patient accepts that', () async {
        final before = phone.sync.clouds[drive]!.setId;
        await act(losesFiles: true);
        expect(cloud.objectsOf(before), isEmpty);
      });

      test('without a connection says that, and nothing else', () async {
        cloud.onCall = (_, {required done}) => throw const SyncOfflineException();
        await expectLater(act(), throwsA(isA<SyncOfflineException>()));
      });

      test('on mobile data does not take the file for lost, and asks', () async {
        cloud.unreadable.clear();
        phone.isOnWifi = false;
        await expectLater(act(), saysThat(files: 1));
      });
    });
  }

  group('turning sync off on this phone', () {
    test('says how many files it can not get any more', () async {
      await expectLater(phone.controller.stopHere(drive), saysThat(files: 1));
    });

    test('goes on when the patient accepts that', () async {
      await phone.controller.stopHere(drive, losesFiles: true);
      expect(phone.sync.clouds, isEmpty);
    });

    test('asks nothing when every file is here', () async {
      cloud.unreadable.clear();
      await phone.controller.syncNow();
      await phone.controller.stopHere(drive);
      expect(phone.sync.clouds, isEmpty);
    });
  });

  group('a copy that is gone', () {
    setUp(() async {
      await deleteSyncedCopy(cloud, phone.sync.clouds[drive]!.setId, account: null);
      await phone.controller.syncNow();
    });

    test('has nothing more to lose: starting again asks nothing', () async {
      await phone.controller.startAgain(drive);
      expect(phone.sync.clouds, hasLength(1));
    });

    test('nor does turning sync off', () async {
      await phone.controller.stopHere(drive);
      expect(phone.sync.clouds, isEmpty);
    });
  });

  test('turning the kind off leaves the file in the cloud until it is here', () async {
    await phone.controller.choose({drive: false}, [SyncKind.labs]);
    expect(cloud.files, hasLength(1));
  });
}
