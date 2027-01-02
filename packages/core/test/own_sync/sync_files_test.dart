import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:core/core.dart' hide FileRef;
import 'package:core/src/own_sync/crypto/sync_file_seal.dart';
import 'package:core/src/own_sync/engine/delete_synced_copy.dart';
import 'package:core/src/own_sync/engine/file_presence.dart';
import 'package:core/src/own_sync/engine/sync_run_result.dart';
import 'package:core/src/own_sync/model/sync_kind.dart';
import 'package:core/src/own_sync/status/file_standing.dart';
import 'package:core/src/own_sync/status/scope_status.dart';
import 'package:core/src/own_sync/store/memory_sync_store.dart';
import 'package:core/src/own_sync/store/sync_store.dart';
import 'package:core/src/own_sync/track/file_refs.dart';
import 'package:flutter_test/flutter_test.dart';

import 'sim/sim_phones.dart';

/// The files of records between two phones: they arrive whole, are sent once,
/// say honestly where they are, and leave the cloud with their record.
void main() {
  late SimPair pair;
  late SimPhone a;
  late SimPhone b;
  late MemorySyncStore drive;

  Future<void> begin({Iterable<SyncKind>? kinds}) async {
    pair = await SimPair.create(kinds: kinds, hasFiles: true);
    a = pair.a;
    b = pair.b;
    drive = pair.drive;
  }

  setUp(begin);
  tearDown(() => pair.world.close());

  Set<String> filesInCloud([MemorySyncStore? store]) {
    final cloud = store ?? drive;
    return cloud.objectsOf(pair.world.copies[cloud]!.setId).keys.toSet().intersection(cloud.files);
  }

  OwnSyncState stateOf(SyncRunResult result, SyncKind kind) =>
      result.scopes.firstWhere((s) => s.kind == kind.name && s.profile == self).state;

  group('a file arrives', () {
    setUp(() => a.addFiled('r'));

    test('with the content it had', () async {
      await pair.settle();
      expect(await b.contentOf('r'), 'invented scan');
    });

    test('in this phone’s own encrypted store', () async {
      await pair.settle();
      expect((await b.vault.listAll()).map((f) => f.owner), ['user-b']);
    });

    test('under a name the patient knows it by', () async {
      await pair.settle();
      final path = (await b.values('SELECT file_path FROM health_record')).single! as String;
      expect(vaultDisplayName(path), 'r-Invented name.pdf');
    });

    test('and is sent only once', () async {
      await pair.settle();
      final sent = drive.sentBytes;
      await pair.settle();
      expect(drive.sentBytes, sent);
    });

    test('and is not sent back', () async {
      await pair.settle();
      expect(filesInCloud(), hasLength(1));
    });

    test('and both say so', () async {
      await pair.settle();
      expect(
        [stateOf(await a.sync(drive), SyncKind.labs), stateOf(await b.sync(drive), SyncKind.labs)],
        [OwnSyncState.synced, OwnSyncState.synced],
      );
    });

    test('and nothing that syncs changes after that', () async {
      await pair.settle();
      final before = drive.objectsOf(pair.world.copies[drive]!.setId).keys.toSet();
      await pair.settle();
      expect(drive.objectsOf(pair.world.copies[drive]!.setId).keys.toSet(), before);
    });
  });

  test('the file is in the cloud before anything there names it', () async {
    await a.addFiled('r');
    final named = <bool>[];
    drive.onCall = (call, {required done}) async {
      if (call != 'putFile' || done) return;
      drive.onCall = null;
      named.add((await pair.world.readable(drive)).contains('"attachment"'));
    };
    await a.sync(drive);
    expect(named, [false]);
  });

  test('what the record says is there before its file is', () async {
    await a.addFiled('r');
    drive.onCall = failing('putFile');
    await a.sync(drive);
    drive.onCall = null;
    await b.sync(drive);
    expect(await b.values('SELECT title FROM health_record'), ['Invented Result']);
  });

  group('neither names, types nor sizes', () {
    test('are in the clear', () async {
      await a.addFiled('r');
      await a.sync(drive);
      final set = pair.world.copies[drive]!.setId;
      final stored = drive.objectsOf(set);
      final said = [
        ...drive.infosOf(set).expand((i) => [i.name, i.tag]),
        ...stored.values.map(latin1.decode),
      ].join('\n');
      // Three letters alone turn up in encrypted bytes by chance.
      expect(['Invented', '.pdf', '"lab"', 'invented scan'].where(said.contains), isEmpty);
    });

    test('two files of about the same size are the same size there', () async {
      await a.addFiled('r');
      await a.addFiled('s', content: 'a longer invented scan than the first');
      await a.sync(drive);
      final set = pair.world.copies[drive]!.setId;
      expect(filesInCloud().map((n) => drive.objectsOf(set)[n]!.length).toSet(), hasLength(1));
    });
  });

  group('cut short', () {
    final large = List.generate(3000, (i) => 'invented $i').join(' ');

    test('an upload goes on where it stopped', () async {
      await a.addFiled('r', content: large);
      drive.breaksAfter = 10000;
      await Future.forEach(Iterable<int>.generate(12), (_) => a.sync(drive));
      final set = pair.world.copies[drive]!.setId;
      expect(drive.sentBytes, drive.objectsOf(set)[filesInCloud().single]!.length);
    });

    test('and says what is left', () async {
      await a.addFiled('r', content: large);
      drive.onCall = failing('putFile', const SyncStoreFailedException());
      expect(stateOf(await a.sync(drive), SyncKind.labs), OwnSyncState.filesUploading);
    });

    test('a download goes on where it stopped', () async {
      await a.addFiled('r', content: large);
      await a.sync(drive);
      drive.breaksAfter = 10000;
      await Future.forEach(Iterable<int>.generate(12), (_) => b.sync(drive));
      final set = pair.world.copies[drive]!.setId;
      expect(drive.receivedBytes, drive.objectsOf(set)[filesInCloud().single]!.length);
    });

    test('a download that was cut short is whole in the end', () async {
      await a.addFiled('r', content: large);
      await a.sync(drive);
      drive.breaksAfter = 10000;
      await Future.forEach(Iterable<int>.generate(12), (_) => b.sync(drive));
      expect(await b.contentOf('r'), large);
    });

    test('leaves nothing behind on the phone', () async {
      await a.addFiled('r', content: large);
      drive.breaksAfter = 10000;
      await Future.forEach(Iterable<int>.generate(12), (_) => a.sync(drive));
      expect(a.temp.listSync(), isEmpty);
    });

    test('and its record deleted meanwhile, leaves nothing in the cloud', () async {
      await a.addFiled('r');
      // The file arrives; the phone is killed before it hears of it.
      drive.onCall = (call, {required done}) =>
          call == 'put' && done && drive.files.isNotEmpty ? throw const SyncOfflineException() : null;
      await a.sync(drive);
      drive.onCall = null;
      await a.write('DELETE FROM health_record');
      await a.sync(drive);
      expect(filesInCloud(), isEmpty);
    });

    for (final from in [0, 10, 20, 30]) {
      test('at any call from number $from on, the file is there in the end', () async {
        final arrived = <String?>[];
        final calls = Iterable<int>.generate(10, (i) => from + i);
        await Future.forEach(calls, (n) async {
          await a.addFiled('r$n', content: 'invented $n');
          drive.onCall = failingAt(n, done: n.isOdd);
          await a.sync(drive);
          await b.sync(drive);
          drive.onCall = null;
          await pair.settle();
          arrived.add(await b.contentOf('r$n'));
        });
        expect(arrived, calls.map((n) => 'invented $n'));
      });
    }
  });

  group('a file that did not arrive', () {
    late String object;
    setUp(() async {
      await a.addFiled('r');
      await a.sync(drive);
      object = filesInCloud().single;
    });

    void damage() => drive.overwrite(pair.world.copies[drive]!.setId, object, Uint8List(2000));

    test('is said to be missing', () async {
      drive.unreadable.add(object);
      expect(stateOf(await b.sync(drive), SyncKind.labs), OwnSyncState.filesNotHere);
    });

    test('is fetched once it can be', () async {
      drive.unreadable.add(object);
      await b.sync(drive);
      drive.unreadable.clear();
      await b.sync(drive);
      expect(await b.contentOf('r'), 'invented scan');
    });

    test('damaged, is never kept', () async {
      damage();
      await b.sync(drive);
      expect(await b.vault.listAll(), isEmpty);
    });

    test('damaged, is known to be', () async {
      damage();
      await b.sync(drive);
      expect(await b.values('SELECT problem FROM own_sync_file'), [2]);
    });

    test('damaged, is not fetched again at once', () async {
      damage();
      await b.sync(drive);
      final received = drive.receivedBytes;
      await b.sync(drive);
      expect(drive.receivedBytes, received);
    });

    test('damaged, is not removed from the cloud', () async {
      damage();
      await b.sync(drive);
      expect(filesInCloud(), [object]);
    });

    test('damaged, is tried again later', () async {
      final whole = drive.objectsOf(pair.world.copies[drive]!.setId)[object]!;
      damage();
      await b.sync(drive);
      drive.overwrite(pair.world.copies[drive]!.setId, object, whole);
      pair.world.pass(const Duration(hours: 2));
      await b.sync(drive);
      expect(await b.contentOf('r'), 'invented scan');
    });

    test('does not hold up an edit of its record', () async {
      drive.unreadable.add(object);
      await b.sync(drive);
      await b.write("UPDATE health_record SET title = 'Another Title'");
      await b.sync(drive);
      await a.sync(drive);
      expect(await a.values('SELECT title FROM health_record'), ['Another Title']);
    });

    test('is not taken from the record that waits for it', () async {
      drive.unreadable.add(object);
      await b.sync(drive);
      await b.write("UPDATE health_record SET title = 'Another Title'");
      await b.sync(drive);
      await a.sync(drive);
      expect(await a.contentOf('r'), 'invented scan');
    });
  });

  group('a file that cannot be read here', () {
    Future<void> damageHere(SimPhone p) async {
      final file = (await p.vault.listAll()).single;
      File('${p.vault.root.path}/${file.owner}/${file.path}').writeAsBytesSync([1, 2, 3]);
    }

    test('is never deleted elsewhere', () async {
      await a.addFiled('r');
      await pair.settle();
      await damageHere(b);
      await b.write("UPDATE health_record SET title = 'Another Title'");
      await pair.settle();
      expect(await a.contentOf('r'), 'invented scan');
    });

    test('stays in the cloud', () async {
      await a.addFiled('r');
      await pair.settle();
      await damageHere(b);
      await pair.settle();
      expect(filesInCloud(), hasLength(1));
    });

    test('and was never sent, does not hold up its record', () async {
      await a.addFiled('r');
      await damageHere(a);
      await pair.settle();
      expect(await b.values('SELECT title FROM health_record'), ['Invented Result']);
    });

    test('is sent once it can be read again', () async {
      await a.addFiled('r');
      final file = (await a.vault.listAll()).single;
      final stored = File('${a.vault.root.path}/${file.owner}/${file.path}');
      final whole = stored.readAsBytesSync();
      stored.writeAsBytesSync([1, 2, 3]);
      await pair.settle();
      stored.writeAsBytesSync(whole);
      await pair.settle();
      expect(await b.contentOf('r'), 'invented scan');
    });

    test('is fetched again when it is lost here', () async {
      await a.addFiled('r');
      await pair.settle();
      final file = (await b.vault.listAll()).single;
      await b.vault.delete(file.path);
      await b.sync(drive);
      expect(await b.contentOf('r'), 'invented scan');
    });
  });

  group('leaves the cloud', () {
    setUp(() async {
      await a.addFiled('r');
      await pair.settle();
    });

    test('with its record', () async {
      await a.write('DELETE FROM health_record');
      await a.sync(drive);
      expect(filesInCloud(), isEmpty);
    });

    test('when the phone that did not add it deletes the record', () async {
      await b.write('DELETE FROM health_record');
      await b.sync(drive);
      expect(filesInCloud(), isEmpty);
    });

    test('when its kind is turned off', () async {
      await a.choose(drive, (p, e) => e.all(p, SyncKind.labs, isOn: false));
      await a.sync(drive);
      expect(filesInCloud(), isEmpty);
    });

    test('and both phones keep it when its kind is turned off', () async {
      await a.choose(drive, (p, e) => e.all(p, SyncKind.labs, isOn: false));
      await pair.settle();
      expect([await a.contentOf('r'), await b.contentOf('r')], ['invented scan', 'invented scan']);
    });

    test('with the whole copy', () async {
      final set = pair.world.copies[drive]!.setId;
      await deleteSyncedCopy(drive, set, account: drive.account);
      expect(drive.objectsOf(set), isEmpty);
    });

    test('but not while another record has the same file', () async {
      await a.addFiled('s');
      await pair.settle();
      await a.write("DELETE FROM health_record WHERE id = 'r'");
      await pair.settle();
      expect(filesInCloud(), hasLength(1));
    });

    test('and the other record keeps it on both phones', () async {
      await a.addFiled('s');
      await pair.settle();
      await a.write("DELETE FROM health_record WHERE id = 'r'");
      await pair.settle();
      expect([await a.contentOf('s'), await b.contentOf('s')], ['invented scan', 'invented scan']);
    });

    test('and is sent again when the record comes back', () async {
      await a.write('DELETE FROM health_record');
      await b.write("UPDATE health_record SET title = 'Another Title'");
      await a.sync(drive);
      await b.sync(drive);
      expect(filesInCloud(), hasLength(1));
    });

    test('and the record that comes back has it on both phones', () async {
      await a.write('DELETE FROM health_record');
      await b.write("UPDATE health_record SET title = 'Another Title'");
      await pair.settle();
      expect([await a.contentOf('r'), await b.contentOf('r')], ['invented scan', 'invented scan']);
    });

    test('when another file takes its place', () async {
      final path = await a.vault.save('new.pdf', Uint8List.fromList('another scan'.codeUnits));
      await a.write('UPDATE health_record SET file_path = ?', [path]);
      await pair.settle();
      expect((filesInCloud().length, await b.contentOf('r')), (1, 'another scan'));
    });

    test('when it was taken off its record', () async {
      await a.write('UPDATE health_record SET file_path = NULL');
      await pair.settle();
      expect((filesInCloud().length, await b.contentOf('r')), (0, null));
    });
  });

  group('what nothing explains', () {
    setUp(() async {
      await pair.drive.putNew(
        pair.world.copies[drive]!.setId,
        name: 'left',
        tag: 'of-a-phone-that-never-came-back',
        bytes: Uint8List(1),
      );
    });

    bool isThere() => drive.objectsOf(pair.world.copies[drive]!.setId).containsKey('left');

    test('stays at first: it may belong to what another phone has not sent', () async {
      await pair.settle();
      expect(isThere(), isTrue);
    });

    test('is removed a week after that was noticed', () async {
      await pair.settle();
      pair.world.pass(const Duration(days: 8));
      await pair.settle();
      expect(isThere(), isFalse);
    });

    test('stays while anything could not be read', () async {
      await a.addFiled('r');
      await a.sync(drive);
      drive.unreadable.addAll(
        drive.infosOf(pair.world.copies[drive]!.setId).map((i) => i.name).where((n) => n != 'left'),
      );
      pair.world.pass(const Duration(days: 8));
      await b.sync(drive);
      expect(isThere(), isTrue);
    });
  });

  group('kinds', () {
    test('a file is not sent for a kind that does not sync', () async {
      await pair.world.close();
      await begin(kinds: [SyncKind.scans]);
      await a.addFiled('r');
      await pair.settle();
      expect(filesInCloud(), isEmpty);
    });

    test('a lab test filed as a scan keeps its file, without sending it again', () async {
      await a.addFiled('r');
      await pair.settle();
      final sent = drive.sentBytes;
      await a.write("UPDATE health_record SET type = 'scan'");
      await pair.settle();
      expect((drive.sentBytes, await b.contentOf('r')), (sent, 'invented scan'));
    });

    test('filed as a kind that does not sync, its file leaves the cloud', () async {
      await pair.world.close();
      await begin(kinds: [SyncKind.labs]);
      await a.addFiled('r');
      await pair.settle();
      await a.write("UPDATE health_record SET type = 'scan'");
      await pair.settle();
      expect(filesInCloud(), isEmpty);
    });

    test('and stays on the other phone', () async {
      await pair.world.close();
      await begin(kinds: [SyncKind.labs]);
      await a.addFiled('r');
      await pair.settle();
      await a.write("UPDATE health_record SET type = 'scan'");
      await pair.settle();
      expect(await b.contentOf('r'), 'invented scan');
    });

    test('the photo of a check-in goes with Check-ins', () async {
      await pair.world.close();
      await begin(kinds: [SyncKind.checkins]);
      await a.addFiled('photo', type: 'scan', source: 'check-in');
      await a.addCheckIn('c', mood: 3);
      await a.write("UPDATE check_in SET photo_record_id = 'photo'");
      await pair.settle();
      expect(await b.contentOf('photo'), 'invented scan');
    });

    test('a scan of a pregnancy goes with Scans', () async {
      await pair.world.close();
      await begin(kinds: [SyncKind.scans]);
      final path = await a.vault.save('scan.jpg', Uint8List.fromList('invented echo'.codeUnits));
      await a.write(
        'INSERT INTO pregnancy (id, health_profile_id, due_date, status, created_at) VALUES (?, ?, ?, ?, 1)',
        ['p', 'self-a', '2020-12-01', 'active'],
      );
      await a.write(
        'INSERT INTO pregnancy_item (id, pregnancy_id, about, kind, recorded_on, attachment_ref, created_at) '
        "VALUES ('i', 'p', 'mother', 'scan', '2020-06-01', ?, 1)",
        [path],
      );
      await pair.settle();
      expect(await b.contentAt('SELECT attachment_ref FROM pregnancy_item'), 'invented echo');
    });

    Future<void> addPrescription(String kind, String path) => a.write(
          'INSERT INTO prescription (id, user_id, health_profile_id, clinician, items, issued_at, created_at, '
          "attachment_kind, attachment_path) VALUES ('rx', ?, 'self-a', 'Invented', '[]', '2020-01-01', "
          "'2020-01-01', ?, ?)",
          [a.user, kind, path],
        );

    test('a prescription arrives with its file', () async {
      await addPrescription('image', await a.vault.save('rx.jpg', Uint8List.fromList('invented rx'.codeUnits)));
      await pair.settle();
      expect(await b.contentAt('SELECT attachment_path FROM prescription'), 'invented rx');
    });

    test('a prescription’s link arrives as it is', () async {
      await addPrescription('url', 'https://example.invalid/rx');
      await pair.settle();
      expect(await b.values('SELECT attachment_path FROM prescription'), ['https://example.invalid/rx']);
    });

    Future<void> attach(String kind, String path) => a.write(
          'INSERT INTO care_provider_file (id, care_provider_id, path, kind, created_at) '
          "VALUES ('f', 'c', ?, ?, 1)",
          [path, kind],
        );

    test('a file of a care team member arrives', () async {
      await a.addProvider('c');
      await attach('file', await a.vault.save('x.pdf', Uint8List.fromList('invented card'.codeUnits)));
      await pair.settle();
      expect(await b.contentAt('SELECT path FROM care_provider_file'), 'invented card');
    });

    test('a link of a care team member arrives as it is', () async {
      await a.addProvider('c');
      await attach('link', 'https://example.invalid/');
      await pair.settle();
      expect(await b.values('SELECT path FROM care_provider_file'), ['https://example.invalid/']);
    });

    test('a file of a care team member is not there before it can be opened', () async {
      await a.addProvider('c');
      await attach('file', await a.vault.save('x.pdf', Uint8List.fromList('invented card'.codeUnits)));
      drive.onCall = failing('putFile');
      await a.sync(drive);
      drive.onCall = null;
      await b.sync(drive);
      expect(await b.values('SELECT path FROM care_provider_file'), isEmpty);
    });
  });

  group('room and network', () {
    test('a cloud that is full in the middle of the files says so', () async {
      await a.addFiled('r');
      drive.onCall = failing('putFile', const SyncStoreFullException());
      expect(stateOf(await a.sync(drive), SyncKind.labs), OwnSyncState.cloudFull);
    });

    test('and goes on when there is room again', () async {
      await a.addFiled('r');
      drive.onCall = failing('putFile', const SyncStoreFullException());
      await a.sync(drive);
      drive.onCall = null;
      await pair.settle();
      expect(await b.contentOf('r'), 'invented scan');
    });

    test('files that lost Wi-Fi before they were sent are said to be uploading', () async {
      await a.addFiled('r');
      final result = await a.engine.run(
        cloud: 'drive',
        store: drive,
        keys: pair.world.copies[drive]!.keys,
        mayTransfer: () async => false,
      );
      expect(stateOf(result, SyncKind.labs), OwnSyncState.filesUploading);
    });

    test('files that lost Wi-Fi wait', () async {
      await a.addFiled('r');
      await a.sync(drive);
      final result = await b.engine.run(
        cloud: 'drive',
        store: drive,
        keys: pair.world.copies[drive]!.keys,
        mayTransfer: () async => false,
      );
      expect(stateOf(result, SyncKind.labs), OwnSyncState.filesNotHere);
    });

    test('a file goes on from one cloud to the other', () async {
      final icloud = pair.world.icloud;
      await b.start(icloud);
      await a.addFiled('r');
      await a.sync(drive);
      await b.sync(drive);
      await b.sync(icloud);
      expect(filesInCloud(icloud), hasLength(1));
    });

    test('a phone restored from a backup does not send its files again', () async {
      await a.addFiled('r');
      await pair.settle();
      final sent = drive.sentBytes;
      await a.restore(await a.backup());
      await pair.settle();
      expect(drive.sentBytes, sent);
    });
  });

  group('a file that is too large', () {
    setUp(() async {
      await a.addLarge('r', size: kSyncFileLimit + 1);
      await pair.settle();
    });

    test('is not sent', () => expect(filesInCloud(), isEmpty));

    test('is not even read', () => expect(a.vault.reads, isEmpty));

    test('does not hold up its record', () async {
      expect(await b.values('SELECT title FROM health_record'), ['Invented Result']);
    });

    test('is known to be too large on the other phone', () async {
      expect(await b.values('SELECT size FROM own_sync_file'), [kSyncFileLimit + 1]);
    });

    test('is not waited for', () async {
      expect(stateOf(await b.sync(drive), SyncKind.labs), OwnSyncState.synced);
    });
  });

  group('a file over the limit that an earlier Balsm sent', () {
    // As that one left it: known by its content, and in the cloud.
    setUp(() async {
      final bytes = Uint8List(kSyncFileLimit + 1);
      final hash = FileRefs.hashOf(bytes);
      await a.addFiled('large', content: String.fromCharCodes(bytes));
      final path = (await a.values('SELECT file_path FROM health_record')).single! as String;
      await FileRefs(a.db, a.user).keep(FileRef(path: path, hash: hash, size: bytes.length, name: 'large.pdf'));
      final (:setId, :keys) = pair.world.copies[drive]!;
      final name = await drive.newName();
      final tag = await fileTagOf(keys, hash);
      final sealed = File('${Directory.systemTemp.createTempSync('own_sync_large').path}/sealed');
      addTearDown(() => sealed.parent.deleteSync(recursive: true));
      await SyncFileSeal(keys).seal(bytes, setId: setId, name: name, tag: tag, into: sealed);
      await drive.putFile(setId, name: name, tag: tag, file: sealed);
      await pair.settle();
    });

    test('still arrives, whole', () async {
      final path = (await b.values('SELECT file_path FROM health_record')).single! as String;
      expect(await b.vault.sizeOf(path), kSyncFileLimit + 1);
    });
  });

  group('when the phone is full as a file arrives', () {
    setUp(() async {
      await a.addFiled('r');
      await a.sync(drive);
      b.vault.onFile = () => throw const StorageWriteException(
            'full',
            FileSystemException('full', '', OSError('No space left on device', 28)),
          );
    });

    test('that is said', () async {
      expect((await b.sync(drive)).state, OwnSyncState.phoneFull);
    });

    test('the file is there once there is room', () async {
      await b.sync(drive);
      b.vault.onFile = null;
      await b.sync(drive);
      expect(await b.contentOf('r'), 'invented scan');
    });
  });

  group('a file that no cloud has any more', () {
    setUp(() async {
      await a.addFiled('r');
      await a.sync(drive);
      await drive.delete(pair.world.copies[drive]!.setId, drive.files.single);
      await a.vault.clear();
    });

    test('is said to be nowhere', () async {
      await b.sync(drive);
      expect(await b.standing(), FileStanding.nowhere);
    });

    test('is not said to be when another cloud may have it', () async {
      await b.start(pair.world.icloud);
      await b.sync(drive);
      expect(await b.standing(), FileStanding.notHereYet);
    });
  });

  group('a file that Balsm was ended for', () {
    final large = 'x' * (1024 * 1024);

    group('while it was looked at', () {
      setUp(() async {
        await a.addFiled('r', content: large);
        await a.endedIn(() => a.sync(drive));
        a.vault.reads.clear();
      });

      test('is left alone at the next start', () async {
        await a.sync(drive);
        expect(a.vault.reads, isEmpty);
      });

      test('does not hold up other files', () async {
        await a.addFiled('s');
        await a.sync(drive);
        expect(filesInCloud(), hasLength(1));
      });

      test('is said to be set aside', () async {
        await a.sync(drive);
        expect(await a.standing(), FileStanding.setAside);
      });

      test('is tried again after a day', () async {
        await a.sync(drive);
        pair.world.pass(const Duration(days: 1, minutes: 1));
        await pair.settle();
        expect(await b.contentOf('r'), large);
      });

      test('has nothing more said then', () async {
        await a.sync(drive);
        pair.world.pass(const Duration(days: 1, minutes: 1));
        await pair.settle();
        expect(await a.standing(), isNull);
      });
    });

    group('while it was put away on the other phone', () {
      setUp(() async {
        await a.addFiled('r', content: large);
        await a.sync(drive);
        await b.endedIn(() => b.sync(drive));
        await b.sync(drive);
      });

      test('is said to be set aside', () async {
        expect(await b.standing(), FileStanding.setAsideThere);
      });

      test('is said to be missing of its kind', () async {
        expect(stateOf(await b.sync(drive), SyncKind.labs), OwnSyncState.filesNotHere);
      });

      test('stays in the cloud', () => expect(filesInCloud(), hasLength(1)));

      test('arrives after a day', () async {
        pair.world.pass(const Duration(days: 1, minutes: 1));
        await b.sync(drive);
        expect(await b.contentOf('r'), large);
      });
    });

    test('nor is a small one, which cannot be the reason', () async {
      await a.addFiled('r');
      await a.endedIn(() => a.sync(drive));
      await pair.settle();
      expect(await b.contentOf('r'), 'invented scan');
    });
  });
}
