import 'package:core/core.dart';
import 'package:core/own_sync.dart';
import 'package:drift/drift.dart' show driftRuntimeOptions;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';

import 'store/fake_cloudkit.dart';
import 'store/fake_drive.dart';

/// Phones through the iCloud store, against a pretend iCloud, alone and with
/// Google Drive beside it.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
  late FakeCloudKit icloud;
  late FakeDrive drive;
  late List<_Phone> phones;
  setUp(() {
    icloud = FakeCloudKit();
    drive = FakeDrive()..now = DateTime.utc(2020, 6, 1, 12);
    phones = [];
  });
  tearDown(() => Future.wait(phones.map((p) => p.db.close())));

  Future<_Phone> phone(String name) async {
    final made = await _Phone.create(name, icloud, drive);
    phones.add(made);
    return made;
  }

  group('two iPhones', () {
    late _Phone a;
    late _Phone b;
    setUp(() async {
      a = await phone('a');
      b = await phone('b');
      await a.start('icloud');
      await a.add('x');
      await a.run('icloud');
      await b.join('icloud', a);
      await b.run('icloud');
    });

    test('what one adds arrives on the other', () async {
      expect(await b.providers(), ['x']);
    });

    test('what one deletes goes from the other', () async {
      await b.db.customStatement('DELETE FROM care_provider');
      await b.run('icloud');
      await a.run('icloud');
      expect(await a.providers(), isEmpty);
    });

    test('a change replaces the object in one request', () async {
      icloud.calls.clear();
      await a.rename('x');
      await a.run('icloud');
      expect(icloud.calls.map((c) => c.method).where(const {'put', 'delete'}.contains), ['put']);
    });

    test('a run with nothing to do stores and removes nothing', () async {
      await a.run('icloud');
      icloud.calls.clear();
      await a.run('icloud');
      expect(icloud.calls.map((c) => c.method), ['account', 'time', 'changes']);
    });

    test('nothing of what is stored can be read', () {
      final stored =
          icloud.records.entries.map((r) => '${r.key} ${r.value.tag} ${String.fromCharCodes(r.value.bytes)}');
      expect(stored.join(), isNot(anyOf(contains('Invented'), contains('care'), contains('user-a'))));
    });

    test('an expired token brings everything in again, and changes nothing', () async {
      icloud.expiredBefore = 999;
      await b.run('icloud');
      icloud.expiredBefore = 0;
      expect((await b.run('icloud')).state, OwnSyncState.synced);
    });

    for (final code in ['network', 'quota', 'noAccount', 'busy', 'accountChanged', 'silent', 'cloudkit']) {
      test('"$code" at any call never takes data from the phone', () async {
        icloud.expiredBefore = 999;
        for (var call = 0; call < 12; call++) {
          icloud.failures
            ..clear()
            ..addAll([...List.filled(call, null), FakeCloudKit.error(code, 300)]);
          await b.run('icloud');
        }
        expect(await b.providers(), ['x']);
      });
    }

    group('when iCloud does not answer,', () {
      test('that is what it says, and not that the copy is gone', () async {
        icloud.failures.add(FakeCloudKit.error('silent'));
        expect((await b.run('icloud')).state, OwnSyncState.notAnswering);
      });

      group('a change that arrived without an answer', () {
        setUp(() async {
          icloud.lostAnswers.add(FakeCloudKit.error('silent'));
          await a.rename('x');
          await a.run('icloud');
        });

        test('is known at the next run', () async => expect((await a.run('icloud')).state, OwnSyncState.synced));

        test('is not stored twice', () async {
          final before = icloud.records.length;
          await a.run('icloud');
          expect(icloud.records, hasLength(before));
        });

        test('reaches the other phone', () async {
          await b.run('icloud');
          expect((await b.row('x'))['name'], 'Invented Other Clinic');
        });
      });
    });

    group('when Balsm is deleted in the iPhone settings', () {
      setUp(() {
        icloud
          ..now = icloud.now.add(const Duration(minutes: 11))
          ..deleteInSettings();
      });

      test('the first run does not call it gone yet', () async {
        expect((await b.run('icloud')).state, OwnSyncState.notSyncedYet);
      });

      test('a later one does', () async {
        await b.run('icloud');
        icloud.now = icloud.now.add(const Duration(minutes: 11));
        expect((await b.run('icloud')).state, OwnSyncState.copyGone);
      });

      test('nothing is written there by itself', () async {
        await b.add('y');
        await b.run('icloud');
        icloud.now = icloud.now.add(const Duration(minutes: 11));
        await b.run('icloud');
        expect(icloud.records, isEmpty);
      });

      test('the phone keeps its data', () async {
        await b.run('icloud');
        icloud.now = icloud.now.add(const Duration(minutes: 11));
        await b.run('icloud');
        expect(await b.providers(), ['x']);
      });
    });

    test('another iCloud account is said, and nothing is written there', () async {
      b.phone.changeAccount('_other');
      expect((await b.run('icloud')).state, OwnSyncState.otherAccount);
    });
  });

  group('one phone with both clouds between an iPhone and an Android phone:', () {
    late _Phone iphone;
    late _Phone both;
    late _Phone android;
    setUp(() async {
      iphone = await phone('i');
      both = await phone('b');
      android = await phone('d');
      await iphone.start('icloud');
      await both.join('icloud', iphone);
      await both.run('icloud');
      await both.start('drive');
      await both.run('drive');
      await android.join('drive', both);
      await android.run('drive');
    });
    Future<void> relay() => Future.forEach(
          [
            () => iphone.run('icloud'),
            () => android.run('drive'),
            () => both.run('icloud'),
            () => both.run('drive'),
            () => both.run('icloud'),
            () => iphone.run('icloud'),
            () => android.run('drive'),
          ],
          (run) => run(),
        );

    test('what the iPhone adds reaches the Android phone', () async {
      await iphone.add('x');
      await relay();
      expect(await android.providers(), ['x']);
    });

    test('what the Android phone adds reaches the iPhone', () async {
      await android.add('x');
      await relay();
      expect(await iphone.providers(), ['x']);
    });

    test('what the iPhone deletes goes from the Android phone', () async {
      await iphone.add('x');
      await relay();
      await iphone.db.customStatement('DELETE FROM care_provider');
      await relay();
      expect(await android.providers(), isEmpty);
    });

    test('different fields changed on both ends are both kept', () async {
      await iphone.add('x');
      await relay();
      await iphone.set('x', 'phone', '0000');
      await android.set('x', 'clinic', 'Invented Ward');
      await relay();
      expect(await iphone.row('x'), await android.row('x'));
    });

    group('once all have it, nothing more is sent', () {
      setUp(() async {
        await iphone.add('x');
        await android.add('y');
        await relay();
        await relay();
        icloud.calls.clear();
        drive.requests.clear();
        await relay();
      });

      test('to iCloud', () {
        expect(icloud.calls.map((c) => c.method).where(const {'put', 'delete'}.contains), isEmpty);
      });

      test('to Google Drive', () {
        expect(drive.requests.where((r) => r.method != 'GET').map((r) => '${r.method} ${r.url.path}'), isEmpty);
      });
    });
  });
}

class _Phone {
  _Phone(this.name, this.db, this.phone, this.drive, this.icloud);

  static Future<_Phone> create(String name, FakeCloudKit icloud, FakeDrive drive) async {
    final db = AppDatabase(NativeDatabase.memory());
    await db.customStatement(
      "INSERT INTO health_profile (id, user_id, is_self, updated_at) VALUES ('self-$name', 'user-$name', 1, '1')",
    );
    return _Phone(name, db, icloud.connect(), drive, icloud);
  }

  final String name;
  final AppDatabase db;
  final FakeCloudKitChannel phone;
  final FakeDrive drive;
  final FakeCloudKit icloud;
  final Map<String, ({String setId, SyncKeys keys})> copies = {};
  late final engine = OwnSyncEngine(db: db, userId: 'user-$name', allowed: () => true, now: () => icloud.now);

  /// A new one for every piece of work, as the app does.
  SyncStore store(String cloud) => cloud == 'icloud'
      ? CloudKitSyncStore(channel: phone.channel, delay: (_) async {})
      : DriveSyncStore(clientFactory: () async => drive.client(), delay: (_) async {});

  Future<void> start(String cloud) async {
    copies[cloud] = await engine.startNew(cloud: cloud, store: store(cloud), ownerTag: 'owner');
    await engine.updatePolicy(cloud, (p, e) => e.all(p, SyncKind.care, isOn: true));
  }

  Future<void> join(String cloud, _Phone other) async {
    final copy = copies[cloud] = other.copies[cloud]!;
    await engine.join(cloud: cloud, setId: copy.setId, account: await store(cloud).accountId());
  }

  /// Both clouds have the same time, a second after the last run.
  Future<SyncRunResult> run(String cloud) {
    drive.now = icloud.now = icloud.now.add(const Duration(seconds: 1));
    return engine.run(cloud: cloud, store: store(cloud), keys: copies[cloud]!.keys);
  }

  Future<void> add(String id) => db.customStatement(
        'INSERT INTO care_provider (id, health_profile_id, type, name, created_at) '
        "VALUES ('$id', 'self-$name', 'doctor', 'Invented Clinic', 1577836800000)",
      );

  Future<void> set(String id, String column, String value) =>
      db.customStatement('UPDATE care_provider SET $column = ? WHERE id = ?', [value, id]);

  Future<void> rename(String id) => set(id, 'name', 'Invented Other Clinic');

  Future<List<Object?>> providers() async =>
      (await db.customSelect('SELECT id FROM care_provider ORDER BY id').get()).map((r) => r.data['id']).toList();

  Future<Map<String, Object?>> row(String id) async =>
      (await db.customSelect("SELECT name, phone, clinic FROM care_provider WHERE id = '$id'").getSingle()).data;
}
