import 'package:core/core.dart';
import 'package:core/own_sync.dart';
import 'package:drift/drift.dart' show driftRuntimeOptions;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';

import 'store/fake_drive.dart';

/// Two phones through the Google Drive store, against a pretend Drive.
void main() {
  driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
  late FakeDrive drive;
  late _Phone a;
  late _Phone b;
  late ({String setId, SyncKeys keys}) copy;
  setUp(() async {
    drive = FakeDrive()..now = DateTime.utc(2020, 6, 1, 12);
    a = await _Phone.create('a', drive);
    b = await _Phone.create('b', drive);
    copy = await a.engine.startNew(cloud: 'drive', store: a.store, ownerTag: 'owner');
    await a.engine.updatePolicy(
      'drive',
      (p, e) => [SyncKind.care, SyncKind.medical].fold(p, (p, k) => e.all(p, k, isOn: true)),
    );
    await a.add('x');
    await a.run(copy.keys);
    await b.engine.join(cloud: 'drive', setId: copy.setId, account: FakeDrive.account);
    await b.run(copy.keys);
  });
  tearDown(() => Future.wait([a.db.close(), b.db.close()]));

  test('what one adds arrives on the other', () async {
    expect(await b.providers(), ['x']);
  });

  test('what one deletes goes from the other', () async {
    await b.db.customStatement('DELETE FROM care_provider');
    await b.run(copy.keys);
    await a.run(copy.keys);
    expect(await a.providers(), isEmpty);
  });

  test('a run with nothing to do writes nothing', () async {
    await a.run(copy.keys);
    final before = drive.requests.length;
    await a.run(copy.keys);
    expect(drive.requests.skip(before).where((r) => r.method != 'GET'), isEmpty);
  });

  test('a run with nothing to do asks Drive twice: the time, and what changed', () async {
    await a.run(copy.keys);
    final before = drive.requests.length;
    await a.run(copy.keys);
    expect(drive.requests.length - before, 2);
  });

  test('nothing waits after a run', () async {
    await a.run(copy.keys);
    expect(await a.engine.hasChanges(), isFalse);
  });

  test('a change waits until the next run', () async {
    await a.run(copy.keys);
    await a.add('y');
    expect(await a.engine.hasChanges(), isTrue);
  });

  test('a change of a kind that does not sync yet does not wait', () async {
    final only = OwnSyncEngine(db: a.db, userId: 'user-a', allowed: () => true, kinds: {SyncKind.medical});
    await a.run(copy.keys);
    await a.add('y');
    expect(await only.hasChanges(), isFalse);
  });

  test('a run that brings nothing says so', () async {
    await b.run(copy.keys);
    expect((await b.run(copy.keys)).hasNews, isFalse);
  });

  test('a run that brings something says so', () async {
    await a.add('y');
    await a.run(copy.keys);
    expect((await b.run(copy.keys)).hasNews, isTrue);
  });

  test('nothing of what is stored can be read', () {
    final stored = drive.files.values.map((f) => '${f.meta}${String.fromCharCodes(f.content)}').join();
    expect(stored, isNot(anyOf(contains('Invented'), contains('care'), contains('user-a'))));
  });

  test('deleting the copy leaves the backup alone', () async {
    drive.addOther('backup');
    await a.engine.deleteCopy(cloud: 'drive', store: a.store);
    expect(drive.files.keys, ['backup']);
  });
}

class _Phone {
  _Phone(this.name, this.db, this.store, this.engine);

  static Future<_Phone> create(String name, FakeDrive drive) async {
    final db = AppDatabase(NativeDatabase.memory());
    await db.customStatement(
      "INSERT INTO health_profile (id, user_id, is_self, updated_at) VALUES ('self-$name', 'user-$name', 1, '1')",
    );
    final store = DriveSyncStore(clientFactory: () async => drive.client(), delay: (_) async {});
    final engine = OwnSyncEngine(db: db, userId: 'user-$name', allowed: () => true, now: () => drive.now);
    return _Phone(name, db, store, engine);
  }

  final String name;
  final AppDatabase db;
  final DriveSyncStore store;
  final OwnSyncEngine engine;

  Future<void> add(String id) => db.customStatement(
        'INSERT INTO care_provider (id, health_profile_id, type, name, created_at) '
        "VALUES ('$id', 'self-$name', 'doctor', 'Invented Clinic', 1577836800000)",
      );

  Future<SyncRunResult> run(SyncKeys keys) => engine.run(cloud: 'drive', store: store, keys: keys);

  Future<List<String>> providers() async =>
      (await db.customSelect('SELECT id FROM care_provider').get()).map((r) => r.read<String>('id')).toList();
}
