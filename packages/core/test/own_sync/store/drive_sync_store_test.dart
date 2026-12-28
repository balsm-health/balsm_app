import 'dart:io';
import 'dart:typed_data';

import 'package:core/src/own_sync/store/drive_sync_store.dart';
import 'package:core/src/own_sync/store/sync_store.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;

import 'fake_drive.dart';
import 'sync_store_contract.dart';

void main() {
  syncStoreContract('Google Drive', _DriveHarness.new);

  group('Google Drive', () {
    late FakeDrive drive;
    late DriveSyncStore store;
    late List<Duration> waits;
    setUp(() {
      drive = FakeDrive();
      waits = [];
      store = DriveSyncStore(clientFactory: () async => drive.client(), delay: (d) async => waits.add(d));
    });

    final bytes = Uint8List.fromList([1, 2, 3]);
    Future<SyncObjectInfo> put({String set = 's'}) async =>
        store.putNew(set, name: await store.newName(), tag: 'tag', bytes: bytes);
    void answerWith(int status, String reason, {int times = 1}) =>
        drive.failures.addAll(List.generate(times, (_) => driveError(status, reason)));

    test('files go to the private app folder', () async {
      await put();
      expect(drive.files.values.single.meta['parents'], ['appDataFolder']);
    });

    test('only the private app folder is listed', () async {
      await store.changes('s', null);
      expect(drive.requests.last.url.queryParameters['spaces'], 'appDataFolder');
    });

    test('only changes in the private app folder are asked for', () async {
      final cursor = (await store.changes('s', null)).cursor;
      await store.changes('s', cursor);
      expect(drive.requests.last.url.queryParameters['spaces'], 'appDataFolder');
    });

    test('a file name holds only random ids', () async {
      final x = await put();
      expect(drive.files.values.single.meta['name'], 'sync/s/${x.name}');
    });

    test("the backup's files are not in a full listing", () async {
      drive.addOther('b');
      expect((await store.changes('s', null)).present, isEmpty);
    });

    test("the backup's files are not in a list of changes", () async {
      final cursor = (await store.changes('s', null)).cursor;
      drive.addOther('b');
      expect((await store.changes('s', cursor)).present, isEmpty);
    });

    test('a full listing reads every page', () async {
      drive.pageSize = 2;
      await Future.wait(List.generate(5, (_) => put()));
      expect((await store.changes('s', null)).present, hasLength(5));
    });

    test('a list of changes reads every page', () async {
      drive.pageSize = 2;
      final cursor = (await store.changes('s', null)).cursor;
      await Future.wait(List.generate(5, (_) => put()));
      expect((await store.changes('s', cursor)).present, hasLength(5));
    });

    test('a file in the trash counts as removed', () async {
      final x = await put();
      final cursor = (await store.changes('s', null)).cursor;
      drive.trash(x.name);
      expect((await store.changes('s', cursor)).removed, [x.name]);
    });

    test('a place in the feed that Drive refuses has expired', () async {
      await expectLater(store.changes('s', 'nonsense'), throwsA(isA<SyncCursorExpiredException>()));
    });

    test('the names for many objects are asked for once', () async {
      await store.newName();
      await store.newName();
      expect(drive.requests, hasLength(1));
    });

    test('an upload whose answer was lost says the phone is offline', () async {
      drive.losesUploadAnswer = true;
      await expectLater(put(), throwsA(isA<SyncOfflineException>()));
    });

    test('an upload repeated under the same name is not an error', () async {
      final name = await store.newName();
      final first = await store.putNew('s', name: name, tag: 'tag', bytes: bytes);
      final again = await store.putNew('s', name: name, tag: 'tag', bytes: bytes);
      expect(again.createdAt, first.createdAt);
    });

    test('its clock is the one in its answers', () async {
      drive.now = DateTime.utc(2020, 6, 1, 7, 8, 9);
      expect(await store.serverTime(), DateTime.utc(2020, 6, 1, 7, 8, 9));
    });

    test('asking for the time asks for nothing about the person but an id', () async {
      await store.serverTime();
      expect(drive.requests.single.url.queryParameters['fields'], 'user/permissionId');
    });

    test('an answer that does not say whose Drive it is stops the run', () async {
      drive.failures.add(http.Response('{}', 200, headers: {'content-type': 'application/json'}));
      await expectLater(store.accountId(), throwsA(isA<SyncStoreFailedException>()));
    });

    test('no Google session reads as signed out', () async {
      final signedOut = DriveSyncStore(clientFactory: () async => null);
      await expectLater(signedOut.serverTime(), throwsA(isA<SyncSignedOutException>()));
    });

    test('it works again after signing in', () async {
      final clients = [null, drive.client()];
      final late = DriveSyncStore(clientFactory: () async => clients.removeAt(0));
      await late.serverTime().catchError((Object _) => drive.now);
      expect(await late.serverTime(), drive.now);
    });

    test('a refused session reads as signed out', () async {
      answerWith(401, 'authError');
      await expectLater(store.serverTime(), throwsA(isA<SyncSignedOutException>()));
    });

    test('a full Drive is said to be full', () async {
      final name = await store.newName();
      answerWith(403, 'storageQuotaExceeded');
      await expectLater(
        store.putNew('s', name: name, tag: 'tag', bytes: bytes),
        throwsA(isA<SyncStoreFullException>()),
      );
    });

    test('no network reads as offline', () async {
      final offline = DriveSyncStore(clientFactory: () async => _NoNetwork());
      await expectLater(offline.serverTime(), throwsA(isA<SyncOfflineException>()));
    });

    test('any other refusal reads as failed', () async {
      answerWith(403, 'appNotAuthorizedToFile');
      await expectLater(store.serverTime(), throwsA(isA<SyncStoreFailedException>()));
    });

    test('a refusal that will not pass is not tried again', () async {
      answerWith(403, 'appNotAuthorizedToFile');
      await store.serverTime().catchError((Object _) => drive.now);
      expect(waits, isEmpty);
    });

    test('"too many requests" is tried again', () async {
      answerWith(403, 'userRateLimitExceeded');
      expect(await store.serverTime(), drive.now);
    });

    test("Drive's own fault is tried again", () async {
      answerWith(503, 'backendError');
      expect(await store.serverTime(), drive.now);
    });

    test('each wait is longer than the one before', () async {
      answerWith(429, 'rateLimitExceeded', times: 3);
      await store.serverTime();
      expect(
        waits.map((w) => w.inSeconds ~/ 1).toList(),
        [inInclusiveRange(1, 2), inInclusiveRange(2, 3), inInclusiveRange(4, 5)],
      );
    });

    test('it gives up after a few tries', () async {
      answerWith(429, 'rateLimitExceeded', times: 9);
      await expectLater(store.serverTime(), throwsA(isA<SyncStoreFailedException>()));
    });

    group('a file over 5 MB', () {
      const size = 6 * 1024 * 1024;
      late File file;
      late String name;
      String? session;
      setUp(() async {
        final folder = await Directory.systemTemp.createTemp('drive_files');
        addTearDown(() => folder.delete(recursive: true));
        file = File('${folder.path}/f')..writeAsBytesSync(Uint8List.fromList(List.generate(size, (i) => i % 251)));
        name = await store.newName();
        session = null;
      });

      Future<SyncObjectInfo> send() => store.putFile(
            's',
            name: name,
            tag: 'tag',
            file: file,
            session: session,
            onSession: (s) async => session = s,
          );

      Future<Object?> tried() => send().then<Object?>((_) => null, onError: (Object e) => e);

      test('arrives whole', () async {
        await send();
        expect(drive.files[name]!.content, file.readAsBytesSync());
      });

      test('goes in parts of 2 MB', () async {
        await send();
        expect(
          drive.requests.where((r) => r.method == 'PUT').map((r) => r.bodyBytes.length),
          List.filled(3, 2 * 1024 * 1024),
        );
      });

      test('is described like every object', () async {
        await send();
        expect(drive.files[name]!.meta['name'], 'sync/s/$name');
      });

      test('lies in the private app folder', () async {
        await send();
        expect(drive.files[name]!.meta['parents'], ['appDataFolder']);
      });

      test('under 5 MB goes in one request', () async {
        file.writeAsBytesSync(Uint8List(1000));
        await send();
        expect(drive.sessions, isEmpty);
      });

      test('that broke off says the phone is offline', () async {
        drive.breaksAfter = 1000;
        expect(await tried(), isA<SyncOfflineException>());
      });

      test('that broke off goes on where Drive has it', () async {
        drive.breaksAfter = 1000;
        await tried();
        drive.breaksAfter = null;
        await send();
        expect(drive.partBytes, size);
      });

      test('that broke off is whole in the end', () async {
        drive.breaksAfter = 1000;
        await tried();
        drive.breaksAfter = null;
        await send();
        expect(drive.files[name]!.content, file.readAsBytesSync());
      });

      test('starts over when Drive has forgotten what it had', () async {
        drive.breaksAfter = 1000;
        await tried();
        drive.breaksAfter = null;
        drive.sessions.clear();
        await send();
        expect(drive.files[name]!.content, file.readAsBytesSync());
      });

      test('whose last answer was lost is not sent again', () async {
        drive.losesUploadAnswer = true;
        await tried();
        await send();
        expect(drive.partBytes, size);
      });

      test('that is there already, its address lost, is not sent again', () async {
        await send();
        session = null;
        await send();
        expect(drive.partBytes, size);
      });

      test('is refused when Drive is full', () async {
        answerWith(403, 'storageQuotaExceeded');
        expect(await tried(), isA<SyncStoreFullException>());
      });

      test('waits when Drive is busy', () async {
        answerWith(503, 'backendError');
        expect(await tried(), isNull);
      });

      test('is fetched from where it broke off', () async {
        await send();
        final into = File('${file.path}-back')..writeAsBytesSync(file.readAsBytesSync().sublist(0, 1000));
        await store.getFile('s', name, into: into);
        expect(drive.requests.last.headers['Range'], 'bytes=1000-');
      });
    });

    test('closing it releases the connection', () async {
      await store.serverTime();
      await store.close();
      expect(drive.closed, 1);
    });

    test('one connection serves every call', () async {
      await put();
      await store.changes('s', null);
      expect(drive.clients, 1);
    });
  });
}

class _NoNetwork extends http.BaseClient {
  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) => throw http.ClientException('no network');
}

class _DriveHarness implements SyncStoreHarness {
  final FakeDrive _drive = FakeDrive();

  @override
  late final DriveSyncStore store = DriveSyncStore(clientFactory: () async => _drive.client(), delay: (_) async {});

  @override
  void makeUnreadable(String name) => _drive.unreadable.add(name);

  @override
  void makeReadable(String name) => _drive.unreadable.remove(name);
}
