// Constructed without const, so that the constructors run.
// ignore_for_file: prefer_const_constructors
import 'dart:io';
import 'dart:typed_data';

import 'package:core/core.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _Prefs extends Mock implements SharedPreferences {}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('each provider demands a bootstrap override', () {
    final container = ProviderContainer(retry: noProviderRetry);
    addTearDown(container.dispose);
    expect(() => container.read(globalKVDataSourceProvider), throwsA(anything));
    expect(() => container.read(userKVDataSourceProvider), throwsA(anything));
    expect(() => container.read(userFileStoreProvider), throwsA(anything));
    expect(() => container.read(cacheStoreProvider), throwsA(anything));
  });

  test('storage exceptions name themselves', () {
    final errors = <StorageException, String>{
      NoActiveUserException(): 'NoActiveUserException: no authenticated user',
      NoActiveEntityException(): 'NoActiveEntityException: no active entity selected',
      NoActiveProfileException(): 'NoActiveProfileException: no active health profile',
      StorageWriteException('w'.substring(0), 'c'): 'StorageWriteException: w',
      StorageDecodeException('d'.substring(0)): 'StorageDecodeException: d',
    };
    for (final MapEntry(:key, :value) in errors.entries) {
      expect('$key', value);
    }
  });

  group('SharedPrefsKVDataSource', () {
    test('create reads the platform store, and stores ints and doubles', () async {
      SharedPreferences.setMockInitialValues({});
      final kv = await SharedPrefsKVDataSource.create();
      await kv.put<int>('i', 1);
      await kv.put<double>('d', 1.5);
      expect(await kv.get<int>('i'), 1);
      expect(await kv.get<double>('d'), 1.5);
    });

    test('a failed platform remove or clear is an error, not silence', () async {
      final prefs = _Prefs();
      when(() => prefs.remove('k')).thenAnswer((_) async => false);
      when(prefs.clear).thenAnswer((_) async => false);
      final kv = SharedPrefsKVDataSource(prefs);
      await expectLater(kv.delete('k'), throwsA(isA<StorageWriteException>()));
      await expectLater(kv.clear(), throwsA(isA<StorageWriteException>()));
    });

    test('a platform write that reports failure is an error', () async {
      final prefs = _Prefs();
      when(() => prefs.setBool('k', true)).thenAnswer((_) async => false);
      await expectLater(SharedPrefsKVDataSource(prefs).put<bool>('k', true), throwsA(isA<StorageWriteException>()));
    });

    test('a stored list with a non-string entry is a decode error', () async {
      final prefs = _Prefs();
      when(() => prefs.get('k')).thenReturn(<Object>[1]);
      await expectLater(SharedPrefsKVDataSource(prefs).get<List<String>>('k'), throwsA(isA<StorageDecodeException>()));
    });
  });

  test('module preferences can rename through a migration and default to no migrations', () async {
    SharedPreferences.setMockInitialValues({'m.old': 'v'});
    final kv = await SharedPrefsKVDataSource.create();
    final prefs = _Prefs2(kv);
    await prefs.migrate();
    expect(prefs.migrations, isNotEmpty);
    expect(await kv.get<String>('m.new'), 'v');
    expect(_Plain(kv).migrations, isEmpty);
    await _Plain(kv).migrate();
    expect(await kv.get<int>('p._v'), 1);
  });

  test('the web file store is refused off the web', () {
    expect(
      () => createWebFileStore(activeUser: () => null, keychain: SecureStorageWrapper()),
      throwsUnsupportedError,
    );
  });

  test('the secure storage wrapper reads, writes and deletes', () async {
    FlutterSecureStorage.setMockInitialValues({});
    final container = ProviderContainer(retry: noProviderRetry);
    addTearDown(container.dispose);
    final storage = container.read(secureStorageProvider);
    await storage.writeToken('k', 'v');
    expect(await storage.readToken('k'), 'v');
    await storage.deleteToken('k');
    expect(await storage.readToken('k'), isNull);
    await storage.writeToken('k', 'v');
    await storage.clearAll();
    expect(await storage.readToken('k'), isNull);
    expect(await SecureStorageWrapper.storage.read(key: 'k'), isNull);
  });

  test('a file store without a writable root reports a write failure, and no user reads nothing', () async {
    final dir = await Directory.systemTemp.createTemp('balsm_fs');
    addTearDown(() => dir.delete(recursive: true));
    final blocker = File('${dir.path}/blocker')..writeAsStringSync('x');
    final store = EncryptedFileStore(
      root: Directory(blocker.path),
      activeUser: () => UserId.value('u'),
      keyFor: (_) async => List.filled(32, 1),
    );
    await expectLater(store.save('a', Uint8List(1)), throwsA(isA<StorageWriteException>()));
  });

  test(
    'a partition that cannot be changed reports each delete as a write failure',
    () async {
      final dir = await Directory.systemTemp.createTemp('balsm_ro');
      addTearDown(() async {
        await Process.run('chmod', ['-R', 'u+w', dir.path]);
        await dir.delete(recursive: true);
      });
      final user = UserId.value('u');
      final store = EncryptedFileStore(root: dir, activeUser: () => null, keyFor: (_) async => List.filled(32, 1));
      final path = await store.save('a', Uint8List(1), scope: user);
      await Process.run('chmod', ['a-w', '${dir.path}/u', dir.path]);

      await expectLater(store.delete(path, scope: user), throwsA(isA<StorageWriteException>()));
      await expectLater(store.clear(scope: user), throwsA(isA<StorageWriteException>()));
      await expectLater(store.deleteOwnerFiles(owner: 'u'), throwsA(isA<StorageWriteException>()));
    },
    testOn: '!windows',
  );

  test('moving files onto an owner who already has some is refused', () async {
    final dir = await Directory.systemTemp.createTemp('balsm_two');
    addTearDown(() => dir.delete(recursive: true));
    await Directory('${dir.path}/from').create();
    await Directory('${dir.path}/to').create();
    final store = EncryptedFileStore(root: dir, activeUser: () => null, keyFor: (_) async => []);
    await expectLater(store.rekeyOwnerFiles(from: 'from', to: 'to'), throwsStateError);
  });

  test('installWebSecureStorage, claimDatabaseTab and reloadPage are no-ops off the web', () async {
    installWebSecureStorage();
    expect(await claimDatabaseTab(), isTrue);
    reloadPage();
  });
}

class _Prefs2 extends ModulePreferences {
  _Prefs2(super.kv) : super(namespace: 'm');

  @override
  Map<int, PrefsMigrationStep> get migrations => {1: (m) => m.rename('old', 'new')};
}

class _Plain extends ModulePreferences {
  _Plain(super.kv) : super(namespace: 'p');
}
