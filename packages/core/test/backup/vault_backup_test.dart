import 'dart:io';
import 'dart:typed_data';

import 'package:core/core.dart';
import 'package:flutter_test/flutter_test.dart';

import 'fakes/in_memory_backup_store.dart';

class _CountingStore extends InMemoryBackupStore {
  int puts = 0;
  final List<String> gets = [];

  @override
  Future<void> put(String path, Uint8List bytes) {
    puts++;
    return super.put(path, bytes);
  }

  @override
  Future<Uint8List?> get(String path) {
    gets.add(path);
    return super.get(path);
  }
}

/// Lists a file that read() then reports as gone.
class _GhostVault extends EncryptedFileStore {
  _GhostVault(EncryptedFileStore inner) : super(root: inner.root, activeUser: inner.activeUser, keyFor: inner.keyFor);

  @override
  Future<Uint8List?> read(String path, {UserId? scope}) async => null;
}

void main() {
  late Directory root;
  late Directory cache;
  late EncryptedFileStore vault;
  late _CountingStore store;
  late BackupKeys keys;

  Future<List<int>> keyFor(UserId u) async => List<int>.generate(32, (i) => (i + u.value.length) & 0xff);
  Uint8List bytesOf(String s) => Uint8List.fromList(s.codeUnits);

  const u1 = UserId.value('u1');
  const u2 = UserId.value('u2');

  setUp(() async {
    root = await Directory.systemTemp.createTemp('vault_backup_root');
    cache = await Directory.systemTemp.createTemp('vault_backup_cache');
    vault = EncryptedFileStore(root: root, activeUser: () => u1, keyFor: keyFor);
    store = _CountingStore();
    keys = BackupKeys.generate();
  });

  tearDown(() async {
    await root.delete(recursive: true);
    await cache.delete(recursive: true);
  });

  Future<Map<String, FileRef>> upload({
    Set<String> already = const {},
    Set<String> exclude = const {},
    Set<String> leaveOut = const {},
  }) =>
      uploadVault(
        vault: vault,
        store: store,
        backupId: 'b1',
        keys: keys,
        alreadyUploaded: already,
        excludeOwners: exclude,
        leaveOut: leaveOut,
      );

  Future<EncryptedFileStore> freshVault() async {
    final fresh = await Directory.systemTemp.createTemp('vault_backup_fresh');
    addTearDown(() => fresh.delete(recursive: true));
    return EncryptedFileStore(root: fresh, activeUser: () => null, keyFor: keyFor);
  }

  test('uploads each file once across owners; second pass skips them', () async {
    await vault.save('a.pdf', bytesOf('alpha-content'), scope: u1);
    await vault.save('b.pdf', bytesOf('bravo-content'), scope: u1);
    await vault.save('c.pdf', bytesOf('charlie-content'), scope: u2);
    final progress = <(int, int)>[];
    final refs = await uploadVault(
      vault: vault,
      store: store,
      backupId: 'b1',
      keys: keys,
      alreadyUploaded: {},
      onProgress: (d, t) => progress.add((d, t)),
    );
    expect(store.puts, 3);
    expect(refs.keys.toSet(), {'u1/a.pdf', 'u1/b.pdf', 'u2/c.pdf'});
    expect(refs['u1/a.pdf']!.owner, 'u1');
    expect(refs['u1/a.pdf']!.fileName, 'a.pdf');
    expect(refs['u1/a.pdf']!.bytes, 'alpha-content'.length);
    expect(progress.length, 3);
    expect(progress.last, (3, 3));

    final before = store.puts;
    final again = await upload(already: refs.values.map((r) => r.objectName).toSet());
    expect(store.puts, before);
    expect(again.keys.toSet(), refs.keys.toSet());
  });

  test('identical bytes share one object and both restore', () async {
    await vault.save('x.pdf', bytesOf('same-bytes'), scope: u1);
    await vault.save('y.pdf', bytesOf('same-bytes'), scope: u1);
    final refs = await upload();
    expect(store.puts, 1);
    expect(refs['u1/x.pdf']!.objectName, refs['u1/y.pdf']!.objectName);

    final target = await freshVault();
    await restoreVault(files: refs, vault: target, store: store, backupId: 'b1', keys: keys, cacheDir: cache);
    expect(await target.read('u1/x.pdf.enc', scope: u1), bytesOf('same-bytes'));
    expect(await target.read('u1/y.pdf.enc', scope: u1), bytesOf('same-bytes'));
  });

  test('excludeOwners leaves those owners out', () async {
    await vault.save('a.pdf', bytesOf('alpha'), scope: u1);
    await vault.save('c.pdf', bytesOf('charlie'), scope: u2);
    final refs = await upload(exclude: {'u2'});
    expect(refs.keys, ['u1/a.pdf']);
    expect(store.puts, 1);
  });

  test('a file no record uses any more is left out', () async {
    await vault.save('a.pdf', bytesOf('used'));
    await vault.save('b.pdf', bytesOf('left'));
    expect((await upload(leaveOut: {'u1/b.pdf'})).keys, ['u1/a.pdf']);
  });

  test('restore into an empty vault returns the original bytes and clears the cache', () async {
    await vault.save('a.pdf', bytesOf('alpha-content'), scope: u1);
    await vault.save('c.pdf', bytesOf('charlie-content'), scope: u2);
    final refs = await upload();

    final target = await freshVault();
    await restoreVault(files: refs, vault: target, store: store, backupId: 'b1', keys: keys, cacheDir: cache);
    expect(await target.read('u1/a.pdf.enc', scope: u1), bytesOf('alpha-content'));
    expect(await target.read('u2/c.pdf.enc', scope: u2), bytesOf('charlie-content'));
    expect(cache.listSync(), isEmpty);
  });

  test('restore uses a cached object instead of downloading it', () async {
    await vault.save('a.pdf', bytesOf('alpha-content'), scope: u1);
    final refs = await upload();
    final ref = refs['u1/a.pdf']!;
    final cached = store.objects[BackupPaths.file('b1', ref.objectName)]!;
    await File('${cache.path}/${ref.objectName}').writeAsBytes(cached);
    store.gets.clear();

    final target = await freshVault();
    await restoreVault(files: refs, vault: target, store: store, backupId: 'b1', keys: keys, cacheDir: cache);
    expect(store.gets, isEmpty);
    expect(await target.read('u1/a.pdf.enc', scope: u1), bytesOf('alpha-content'));
  });

  test('uploadVault throws when a listed file cannot be read', () async {
    await vault.save('a.pdf', bytesOf('alpha'), scope: u1);
    final ghost = _GhostVault(vault);
    expect(
      () => uploadVault(vault: ghost, store: store, backupId: 'b1', keys: keys, alreadyUploaded: {}),
      throwsStateError,
    );
  });

  test('restore re-downloads when the cached object is truncated', () async {
    await vault.save('a.pdf', bytesOf('alpha-content'), scope: u1);
    final refs = await upload();
    final ref = refs['u1/a.pdf']!;
    final full = store.objects[BackupPaths.file('b1', ref.objectName)]!;
    await File('${cache.path}/${ref.objectName}').writeAsBytes(full.sublist(0, 10));
    store.gets.clear();

    final target = await freshVault();
    await restoreVault(files: refs, vault: target, store: store, backupId: 'b1', keys: keys, cacheDir: cache);
    expect(store.gets, hasLength(1));
    expect(await target.read('u1/a.pdf.enc', scope: u1), bytesOf('alpha-content'));
  });

  group('an object that holds another file', () {
    late Map<String, FileRef> refs;
    late String wanted;
    late String other;

    setUp(() async {
      await vault.save('a.pdf', bytesOf('alpha-content'), scope: u1);
      await vault.save('b.pdf', bytesOf('bravo-content'), scope: u1);
      refs = await upload();
      wanted = refs['u1/a.pdf']!.objectName;
      other = refs['u1/b.pdf']!.objectName;
    });

    Future<EncryptedFileStore> restoreA() async {
      final target = await freshVault();
      await restoreVault(
        files: {'u1/a.pdf': refs['u1/a.pdf']!},
        vault: target,
        store: store,
        backupId: 'b1',
        keys: keys,
        cacheDir: cache,
      );
      return target;
    }

    test('is not restored in its place', () async {
      store.objects[BackupPaths.file('b1', wanted)] = store.objects[BackupPaths.file('b1', other)]!;
      await expectLater(restoreA(), throwsA(isA<BackupDecryptException>()));
    });

    test('in the cache is fetched again', () async {
      await File('${cache.path}/$wanted').writeAsBytes(store.objects[BackupPaths.file('b1', other)]!);
      expect(await (await restoreA()).read('u1/a.pdf.enc', scope: u1), bytesOf('alpha-content'));
    });
  });

  test('restore rejects an object name that is not a hash', () async {
    const bad = FileRef(owner: 'u1', fileName: 'a.pdf', bytes: 1, objectName: '../escape');
    final target = await freshVault();
    expect(
      () => restoreVault(
        files: {'u1/a.pdf': bad},
        vault: target,
        store: store,
        backupId: 'b1',
        keys: keys,
        cacheDir: cache,
      ),
      throwsA(isA<BackupDecryptException>()),
    );
  });

  test('stored objects contain no plaintext', () async {
    const secret = 'TOP-SECRET-LAB-RESULT-0123456789';
    await vault.save('a.pdf', bytesOf(secret), scope: u1);
    await upload();
    final stored = store.objects.entries.single;
    expect(stored.key, startsWith('backup/b1/files/'));
    expect(String.fromCharCodes(stored.value).contains(secret), isFalse);
    expect(stored.value.length, secret.length + 12 + 16);
  });
}
