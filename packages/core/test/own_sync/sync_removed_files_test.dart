import 'dart:convert';
import 'dart:io';

import 'package:core/core.dart';
import 'package:core/src/own_sync/model/sync_kind.dart';
import 'package:flutter_test/flutter_test.dart';

import 'sim/sim_phones.dart';

/// What becomes of a record's file on this phone when another phone deletes
/// the record, and when the record comes back.
void main() {
  late SimPair pair;
  late SimPhone a;
  late SimPhone b;

  Future<void> begin(Iterable<SyncKind> kinds) async {
    pair = await SimPair.create(kinds: kinds);
    a = pair.a;
    b = pair.b;
  }

  tearDown(() => pair.world.close());

  Future<List<Object?>> paths(SimPhone p) => p.values('SELECT file_path FROM health_record ORDER BY id');

  group('a record deleted here and edited later on the other phone', () {
    // The third phone has the file; the first deletes, the second edits.
    late SimPhone c;
    setUp(() async {
      await begin([SyncKind.labs]);
      await a.addRecord('r');
      await pair.settle();
      c = await pair.world.phone('c');
      await c.join(pair.drive);
      await c.sync(pair.drive);
      // As when its own copy of the file was stored there.
      await b.write("UPDATE health_record SET file_path = 'user-b/r.pdf.enc' WHERE id = 'r'");
      await c.write("DELETE FROM health_record WHERE id = 'r'");
      await a.write("UPDATE health_record SET title = 'Another Title' WHERE id = 'r'");
      await c.sync(pair.drive);
      await b.sync(pair.drive);
    });

    test('is gone at first', () async => expect(await paths(b), isEmpty));

    test('comes back with its file', () async {
      await a.sync(pair.drive);
      await b.sync(pair.drive);
      expect(await paths(b), ['user-b/r.pdf.enc']);
    });

    test('comes back without the file once the waiting time is over', () async {
      final folder = Directory.systemTemp.createTempSync('removed_files');
      addTearDown(() => folder.deleteSync(recursive: true));
      final vault = EncryptedFileStore(root: folder, activeUser: () => null, keyFor: (_) async => List.filled(32, 1));
      await LeftFiles(b.db, vault).tidy(b.now.add(LeftFiles.wait));
      await a.sync(pair.drive);
      await b.sync(pair.drive);
      expect(await paths(b), [null]);
    });
  });

  group('a check-in with a photo, deleted here', () {
    setUp(() async {
      await begin([SyncKind.checkins, SyncKind.vitals]);
      await b.addRecord('photo', type: 'scan', title: 'Invented Photo');
      await b.write("UPDATE health_record SET source = 'check-in'");
      await b.addCheckIn('c', mood: 3);
      await b.write("UPDATE check_in SET photo_record_id = 'photo'");
      await pair.settle();
      await a.write("DELETE FROM health_record WHERE id = 'photo'");
      await a.write("DELETE FROM check_in WHERE id = 'c'");
    });

    test('loses its photo on the other phone too', () async {
      await pair.settle();
      expect(await b.values('SELECT id FROM health_record'), isEmpty);
    });

    test('and edited later on the other phone, keeps the photo there', () async {
      await b.write('UPDATE check_in SET mood = 5');
      await pair.settle();
      expect(await paths(b), ['private/photo.enc']);
    });

    test('and edited later on the other phone, has the record of the photo here again', () async {
      await b.write('UPDATE check_in SET mood = 5');
      await pair.settle();
      expect(
        await a.values('SELECT title FROM health_record WHERE id = (SELECT photo_record_id FROM check_in)'),
        ['Invented Photo'],
      );
    });

    test('and edited later to have no photo, does not bring it back', () async {
      await b.write('UPDATE check_in SET photo_record_id = NULL, mood = 5');
      await pair.settle();
      expect(await b.values('SELECT id FROM health_record'), isEmpty);
    });

    group('while the other phone read only the photo’s deletion so far', () {
      setUp(() async {
        // The phone goes away between the two things it sends.
        await a.db.customStatement("DELETE FROM own_sync_dirty WHERE tbl = 'check_in'");
        await a.sync(pair.drive);
        await b.sync(pair.drive);
      });

      test('the photo is kept', () async => expect(await b.values('SELECT id FROM health_record'), ['photo']));

      test('and goes once the check-in does', () async {
        await b.write('DELETE FROM check_in');
        await b.db.customStatement("DELETE FROM own_sync_dirty WHERE tbl = 'health_record'");
        await b.sync(pair.drive);
        expect(await b.values('SELECT id FROM health_record'), isEmpty);
      });

      test('and is then gone from the cloud', () async {
        await b.write('DELETE FROM check_in');
        await pair.settle();
        expect(await pair.world.readable(pair.drive), isNot(contains('Invented Photo')));
      });
    });

    test('of an account that went online since, comes back under the new account', () async {
      await a.sync(pair.drive);
      await b.db.customStatement(
        'INSERT INTO own_sync_removed_row (user_id, entity, item_id, content, at) '
        "SELECT user_id, 'health_record', id, json_object('id', id, 'user_id', 'before', 'type', type, 'title', title, "
        "'tags', tags, 'source', source, 'file_path', file_path, 'taken_at', taken_at, 'created_at', created_at), 1 "
        'FROM health_record',
      );
      await b.write('UPDATE check_in SET mood = 5');
      await b.sync(pair.drive);
      expect(await b.values('SELECT user_id FROM health_record'), ['user-b']);
    });
  });

  test('what is kept of a removed row leaves with the account', () async {
    await begin([SyncKind.labs]);
    await a.addRecord('r');
    await pair.settle();
    await b.write("UPDATE health_record SET file_path = 'user-b/r.pdf.enc'");
    await a.write('DELETE FROM health_record');
    await pair.settle();
    await discardOwner(b.db, owner: 'user-b');
    expect(await b.values('SELECT content FROM own_sync_removed_row'), isEmpty);
  });

  test('a removed row is never sent', () async {
    await begin([SyncKind.labs]);
    await a.addRecord('r');
    await pair.settle();
    await b.write("UPDATE health_record SET file_path = 'user-b/r.pdf.enc'");
    await a.write('DELETE FROM health_record');
    await pair.settle();
    final sent = await pair.world.opened(pair.drive);
    expect(jsonEncode(sent.map((e) => e.$2).toList()), isNot(contains('r.pdf')));
  });
}
