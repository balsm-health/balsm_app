import 'package:core/src/own_sync/model/sync_kind.dart';
import 'package:core/src/own_sync/status/scope_status.dart';
import 'package:flutter_test/flutter_test.dart';

import 'sim/sim_phones.dart';

/// Something arrives that this phone cannot store. It is set aside and said;
/// everything else goes on.
void main() {
  late SimPair pair;
  setUp(() async => pair = await SimPair.create(kinds: [SyncKind.medical, SyncKind.care]));
  tearDown(() => pair.world.close());

  Future<void> refuse(String event, String where) => pair.b.db.customStatement(
        "CREATE TRIGGER refuse BEFORE $event WHEN $where BEGIN SELECT RAISE(ABORT, 'refused'); END",
      );
  Future<void> accept() => pair.b.db.customStatement('DROP TRIGGER refuse');
  Future<List<Object?>> allergiesOf(SimPhone phone) => phone.values('SELECT id FROM allergy ORDER BY id');

  Future<OwnSyncState> stateOf(SyncKind kind) async =>
      (await pair.b.sync(pair.drive)).scopes.firstWhere((s) => s.kind == kind.name).state;

  group('a row the database refuses:', () {
    setUp(() async {
      await refuse('INSERT ON allergy', "NEW.id = 'bad'");
      await pair.a.addAllergy('bad');
      await pair.a.addAllergy('good');
      await pair.a.sync(pair.drive);
    });

    test('the others arrive', () async {
      await pair.b.sync(pair.drive);
      expect(await allergiesOf(pair.b), ['good']);
    });

    test('its kind is not called synced', () async {
      expect(await stateOf(SyncKind.medical), OwnSyncState.someNotStored);
    });

    test('it is still said at the next run', () async {
      await pair.b.sync(pair.drive);
      expect(await stateOf(SyncKind.medical), OwnSyncState.someNotStored);
    });

    test('it can be named', () async {
      await pair.b.sync(pair.drive);
      expect((await pair.b.engine.setAside()).map((i) => i.values['name']), ['Invented Pollen']);
    });

    test('nothing is named any more once it went in', () async {
      await pair.b.sync(pair.drive);
      await accept();
      await pair.b.sync(pair.drive);
      expect(await pair.b.engine.setAside(), isEmpty);
    });

    test('another kind is synced', () async {
      expect(await stateOf(SyncKind.care), OwnSyncState.synced);
    });

    test("this phone's own changes are sent", () async {
      await pair.b.sync(pair.drive);
      await pair.b.addAllergy('mine');
      await pair.settle();
      expect(await allergiesOf(pair.a), ['bad', 'good', 'mine']);
    });

    test('it goes in as soon as it can, with nothing new from the cloud', () async {
      await pair.b.sync(pair.drive);
      await accept();
      await pair.b.sync(pair.drive);
      expect(await allergiesOf(pair.b), ['bad', 'good']);
    });

    test('then all is synced', () async {
      await pair.b.sync(pair.drive);
      await accept();
      expect(await stateOf(SyncKind.medical), OwnSyncState.synced);
    });
  });

  group('a phone without room for it:', () {
    setUp(() async {
      await pair.a.addAllergy('r');
      await pair.a.sync(pair.drive);
      final pages = (await pair.b.values('PRAGMA page_count')).single! as int;
      await pair.b.db.customStatement('PRAGMA max_page_count = $pages');
      await pair.a.addAllergy('long', name: 'Invented ' * 2000);
      await pair.a.sync(pair.drive);
    });

    test('says that the phone is full', () async {
      expect((await pair.b.sync(pair.drive)).state, OwnSyncState.phoneFull);
    });

    test('has it as soon as there is room', () async {
      await pair.b.sync(pair.drive);
      await pair.b.db.customStatement('PRAGMA max_page_count = 100000');
      await pair.b.sync(pair.drive);
      expect(await allergiesOf(pair.b), ['long', 'r']);
    });
  });

  test('a deletion that is refused is said', () async {
    await pair.a.addAllergy('bad');
    await pair.settle();
    await refuse('DELETE ON allergy', "OLD.id = 'bad'");
    await pair.a.write("DELETE FROM allergy WHERE id = 'bad'");
    await pair.a.sync(pair.drive);
    expect(await stateOf(SyncKind.medical), OwnSyncState.someNotStored);
  });

  group('one that fails after it was put in its place:', () {
    Future<void> addPrimary(SimPhone phone, String id, {bool isPrimary = true}) => phone.write(
          'INSERT INTO emergency_contact (id, health_profile_id, name, phone, is_primary, created_at) '
          'VALUES (?, ?, ?, ?, ?, ?)',
          [id, 'self-${phone.name}', 'Invented Contact', '000', isPrimary, '2020-01-01T00:00:00.000Z'],
        );

    setUp(() async {
      await refuse('UPDATE ON emergency_contact', "NEW.id = 'older' AND NEW.is_primary = 0");
      await addPrimary(pair.a, 'older');
      await addPrimary(pair.a, 'other', isPrimary: false);
      await addPrimary(pair.b, 'newer');
      await pair.a.sync(pair.drive);
    });

    test('the others arrive', () async {
      await pair.b.sync(pair.drive);
      expect(await pair.b.values('SELECT id FROM emergency_contact ORDER BY id'), ['newer', 'other']);
    });

    test('its kind is not called synced', () async {
      expect(await stateOf(SyncKind.medical), OwnSyncState.someNotStored);
    });
  });
}
