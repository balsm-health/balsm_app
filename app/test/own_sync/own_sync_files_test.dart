import 'package:app/balsm_app/own_sync/own_sync_files.dart';
import 'package:core/own_sync.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support/sync_phone.dart';

/// Records whose files sync, between two pretend phones. Invented data only.
void main() {
  late MemorySyncStore cloud;
  late MemorySyncStore apple;
  late SyncPhone a;
  final page = List.generate(5000, (i) => i % 251);

  setUp(() async {
    debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
    addTearDown(() => debugDefaultTargetPlatformOverride = null);
    var time = DateTime.utc(2026, 5);
    DateTime now() => time = time.add(const Duration(milliseconds: 10));
    cloud = MemorySyncStore(now: now);
    apple = MemorySyncStore(now: now, account: 'apple');
    a = await SyncPhone.create(cloud, icloud: apple);
    await a.controller.turnOn(drive, password: 'invented-password');
    await a.controller.choose({drive: true}, [SyncKind.labs]);
    await a.addLab('x', page);
  });

  /// The files that are in [store] now.
  Set<String> filesIn(MemorySyncStore store) {
    final setId = a.sync.clouds[{cloud: drive, apple: icloud}[store]]!.setId;
    return store.files.intersection(store.objectsOf(setId).keys.toSet());
  }

  OwnSyncState labsOf(SyncPhone phone) => phone.sync.stateOf(SyncKind.labs).state;
  Future<FileStanding?> standingOn(SyncPhone phone) async {
    final row = await phone.db.customSelect('SELECT file_path FROM health_record').getSingle();
    final provider = fileStandingProvider(row.read<String>('file_path'));
    phone.container.listen(provider, (_, __) {});
    return phone.container.read(provider.future);
  }

  Future<SyncPhone> another() async {
    final b = await SyncPhone.create(cloud, icloud: apple, name: 'b');
    await b.joinWith();
    return b;
  }

  /// The phone leaves Wi-Fi once the data is in the cloud, before the files.
  void leaveWifi() => cloud.onCall = (call, {required done}) {
        a.isOnWifi = a.isOnWifi && call != 'put';
      };

  test('a lab test arrives with its file', () async {
    await a.controller.syncNow();
    final b = await another();
    expect(await b.fileOf('x'), page);
  });

  group('Wi-Fi lost before the files', () {
    test('leaves them to be uploaded', () async {
      leaveWifi();
      await a.controller.syncQuietly();
      expect(labsOf(a), OwnSyncState.filesUploading);
    });

    test('sends none on mobile data', () async {
      leaveWifi();
      await a.controller.syncQuietly();
      expect(filesIn(cloud), isEmpty);
    });

    test('is said of the file itself', () async {
      leaveWifi();
      await a.controller.syncQuietly();
      expect(await standingOn(a), FileStanding.uploading);
    });

    test('does not hold up "Sync now", which may use mobile data', () async {
      leaveWifi();
      await a.controller.syncNow();
      expect(filesIn(cloud), hasLength(1));
    });
  });

  group('a file that the cloud does not give yet', () {
    late SyncPhone b;
    setUp(() async {
      await a.controller.syncNow();
      cloud.unreadable.addAll(cloud.files);
      b = await another();
    });

    test('is said of the kind', () {
      expect(labsOf(b), OwnSyncState.filesNotHere);
    });

    test('is said of the file', () async {
      expect(await standingOn(b), FileStanding.notHereYet);
    });

    test('is asked for again', () async {
      cloud.unreadable.clear();
      await b.controller.syncNow();
      expect(await b.fileOf('x'), page);
    });

    test('has nothing more said once it is here', () async {
      await standingOn(b);
      cloud.unreadable.clear();
      await b.controller.syncNow();
      expect(await standingOn(b), isNull);
    });
  });

  group('moving to another cloud', () {
    setUp(() async {
      await a.controller.syncNow();
      await a.controller.turnOn(icloud, password: 'invented-password');
    });
    Future<void> move() => a.controller.choose({icloud: true, drive: false}, [SyncKind.labs]);
    void refuseFiles() =>
        apple.onCall = (call, {required done}) => call == 'putFile' ? throw const SyncOfflineException() : null;

    test('takes the files along', () async {
      await move();
      expect(filesIn(apple), hasLength(1));
    });

    test('takes them out of the former one', () async {
      await move();
      expect(filesIn(cloud), isEmpty);
    });

    test('leaves them in the former one until they arrived', () async {
      refuseFiles();
      await move();
      expect(filesIn(cloud), hasLength(1));
    });

    test('is not done until they arrived', () async {
      refuseFiles();
      await move();
      expect(a.sync.moves, hasLength(1));
    });
  });

  test('turning the kind off takes its files out of the cloud', () async {
    await a.controller.syncNow();
    await a.controller.choose({drive: false}, [SyncKind.labs]);
    expect(filesIn(cloud), isEmpty);
  });

  test('turning the kind off keeps them on this phone', () async {
    await a.controller.syncNow();
    await a.controller.choose({drive: false}, [SyncKind.labs]);
    expect(await a.fileOf('x'), page);
  });
}
