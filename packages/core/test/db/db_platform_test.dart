import 'dart:io';

import 'package:core/core.dart';
import 'package:core/src/db/database_connection_io.dart';
import 'package:core/src/db/db_key.dart';
import 'package:core/src/db/db_key_check_web.dart' as web;
import 'package:drift/native.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqlite3/sqlite3.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late Directory docs;

  setUp(() async {
    docs = await Directory.systemTemp.createTemp('balsm_db');
    addTearDown(() => docs.delete(recursive: true));
    FlutterSecureStorage.setMockInitialValues({});
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(
      const MethodChannel('plugins.flutter.io/path_provider'),
      (_) async => docs.path,
    );
  });

  // Core's tests link plain SQLite, so opening must refuse rather than write an
  // unencrypted database. The app links SQLCipher (app/pubspec.yaml hooks).
  Future<void> expectRefusedWithoutCipher() async {
    final db = await AppDatabase.open();
    await expectLater(
      db.customSelect('SELECT 1').get(),
      throwsA(predicate((e) => '$e'.contains('SQLCipher not loaded'))),
    );
  }

  test('a first open makes a key, drops the legacy one and refuses without SQLCipher', () async {
    FlutterSecureStorage.setMockInitialValues({kLegacyDbKeyStorageKey: 'old'});
    await expectRefusedWithoutCipher();
    const storage = FlutterSecureStorage();
    expect(await storage.read(key: kLegacyDbKeyStorageKey), isNull);
    expect(isValidDbKeyHex((await storage.read(key: kDbKeyStorageKey))!), isTrue);
  });

  test('a stored key that is not a key is refused', () async {
    FlutterSecureStorage.setMockInitialValues({kDbKeyStorageKey: 'nope'});
    await expectLater(
      AppDatabase(openExecutor()).customSelect('SELECT 1').get(),
      throwsA(predicate((e) => '$e'.contains('malformed'))),
    );
  });

  test('the key check and set-aside find the documents directory themselves', () async {
    expect(await checkDbKey(), DbKeyStatus.ok);
    File('${docs.path}/$kDbFileName').writeAsBytesSync(List.filled(32, 7));
    expect(await checkDbKey(), DbKeyStatus.lost);
    await setAsideUnreadableData(now: DateTime.utc(2024, 1, 2, 3, 4, 5));
    expect(File('${docs.path}/$kDbFileName.lost-20240102T030405Z').existsSync(), isTrue);
  });

  test('on the web there is no key to lose', () async {
    expect(await web.checkDbKey(), DbKeyStatus.ok);
    await web.setAsideUnreadableData();
  });

  test('the database must be provided at bootstrap', () {
    final container = ProviderContainer(retry: noProviderRetry);
    addTearDown(container.dispose);
    expect(() => container.read(appDatabaseProvider), throwsA(anything));
  });

  test('a database stamped by another schema version still opens', () async {
    final file = File('${docs.path}/stamped.db');
    sqlite3.open(file.path)
      ..execute('PRAGMA user_version = 2')
      ..dispose();
    final db = AppDatabase(NativeDatabase(file));
    addTearDown(db.close);
    expect(await db.customSelect('SELECT id FROM health_profile').get(), isEmpty);
  });

  test('pain sites keyed without the tissue are rebuilt, keeping their tissue', () async {
    final file = File('${docs.path}/pain.db');
    final fresh = AppDatabase(NativeDatabase(file));
    await fresh.customSelect('SELECT 1').get();
    await fresh.close();
    sqlite3.open(file.path)
      ..execute('DROP TABLE check_in_pain_region')
      ..execute('CREATE TABLE check_in_pain_region (check_in_id TEXT NOT NULL, region_id TEXT NOT NULL, '
          'tissue_id TEXT, PRIMARY KEY (check_in_id, region_id))')
      ..execute("INSERT INTO check_in (id, health_profile_id, recorded_at, mood) VALUES ('c', 'p', 't', 1)")
      ..execute("INSERT INTO check_in_pain_region VALUES ('c', 'r1', 'bone'), ('c', 'r2', NULL)")
      ..dispose();
    final db = AppDatabase(NativeDatabase(file));
    addTearDown(db.close);
    final rows = await db.customSelect('SELECT tissue_id FROM check_in_pain_region ORDER BY region_id').get();
    expect(rows.map((r) => r.read<String>('tissue_id')), ['bone', 'muscle']);
  });

  test('only the account holder profile counts as self', () async {
    final db = AppDatabase(NativeDatabase.memory());
    addTearDown(db.close);
    final self = await db.ensureSelfHealthProfile(UserId.uuid());
    expect(await db.isSelfHealthProfile(self), isTrue);
    expect(await db.isSelfHealthProfile(HealthProfileId.uuid()), isFalse);
  });

  test('discarding follows a foreign key that names no parent column, even to a table with no primary key', () async {
    final db = AppDatabase(NativeDatabase.memory());
    addTearDown(db.close);
    await db.customStatement('PRAGMA foreign_keys = OFF');
    await db.customStatement('CREATE TABLE p_keyed (pid TEXT PRIMARY KEY, user_id TEXT)');
    await db.customStatement('CREATE TABLE c_keyed (ref TEXT REFERENCES p_keyed)');
    await db.customStatement('CREATE TABLE p_bare (user_id TEXT)');
    await db.customStatement('CREATE TABLE c_bare (ref INTEGER REFERENCES p_bare)');
    await db.customStatement("INSERT INTO p_keyed VALUES ('k', 'gone'), ('k2', 'stays')");
    await db.customStatement("INSERT INTO c_keyed VALUES ('k'), ('k2')");
    await db.customStatement("INSERT INTO p_bare (rowid, user_id) VALUES (1, 'gone')");
    await db.customStatement('INSERT INTO c_bare VALUES (1)');

    await discardOwner(db, owner: 'gone');

    Future<List<QueryRow>> rows(String table) => db.customSelect('SELECT * FROM $table').get();
    expect((await rows('c_keyed')).map((r) => r.read<String>('ref')), ['k2']);
    expect(await rows('c_bare'), isEmpty);
  });
}
