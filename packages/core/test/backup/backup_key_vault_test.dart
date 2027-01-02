import 'dart:typed_data';

import 'package:core/core.dart';
import 'package:flutter_test/flutter_test.dart';

class _MemKeychain extends SecureStorageWrapper {
  final Map<String, String> data = {};
  @override
  Future<String?> readToken(String key) async => data[key];
  @override
  Future<void> writeToken(String key, String value) async => data[key] = value;
  @override
  Future<void> deleteToken(String key) async => data.remove(key);
}

/// One synced store shared by every phone on the account, an entry per id.
class _FakeCloudKeyStore implements CloudKeyStore {
  _FakeCloudKeyStore({required this.available});
  bool available;
  final Map<String, VaultedKey> entries = {};
  @override
  Future<bool> isAvailable() async => available;
  @override
  Future<void> put(VaultedKey key) async => entries[key.backupId] = key;
  @override
  Future<VaultedKey?> get(String backupId) async => entries[backupId];
  @override
  Future<void> delete(String backupId) async => entries.remove(backupId);
}

void main() {
  final master = Uint8List.fromList(List.generate(32, (i) => i));
  final otherMaster = Uint8List.fromList(List.generate(32, (i) => 31 - i));
  late _MemKeychain local;

  setUp(() => local = _MemKeychain());

  test('write stores locally and in its own cloud entry when available', () async {
    final cloud = _FakeCloudKeyStore(available: true);
    final vault = BackupKeyVault(local: local, cloud: cloud);
    await vault.write(VaultedKey('b1', master));

    expect(local.data['balsm.backup.id'], 'b1');
    expect(local.data['balsm.backup.bmk'], isNotNull);
    final read = (await vault.read())!;
    expect(read.backupId, 'b1');
    expect(read.master, master);
    expect(cloud.entries.keys, ['b1']);
    expect(await vault.cloudCopyAvailable(), isTrue);
  });

  test('write skips cloud when unavailable', () async {
    final cloud = _FakeCloudKeyStore(available: false);
    final vault = BackupKeyVault(local: local, cloud: cloud);
    await vault.write(VaultedKey('b1', master));

    expect(cloud.entries, isEmpty);
    expect((await vault.read())!.backupId, 'b1');
    expect(await vault.cloudCopyAvailable(), isFalse);
  });

  test("read is this phone's key only: another phone's synced entry is never adopted", () async {
    final cloud = _FakeCloudKeyStore(available: true);
    await cloud.put(VaultedKey('b1', master));
    expect(await BackupKeyVault(local: local, cloud: cloud).read(), isNull);
    expect(local.data, isEmpty);
  });

  test('readFor returns the synced entry of the named backup only, without caching it', () async {
    final cloud = _FakeCloudKeyStore(available: true);
    final vault = BackupKeyVault(local: local, cloud: cloud);
    await cloud.put(VaultedKey('b1', master));

    final read = (await vault.readFor('b1'))!;
    expect(read.backupId, 'b1');
    expect(read.master, master);
    expect(await vault.readFor('b2'), isNull);
    expect(local.data, isEmpty);
  });

  test("readFor prefers this phone's own key for its backup", () async {
    final cloud = _FakeCloudKeyStore(available: false);
    final vault = BackupKeyVault(local: local, cloud: cloud);
    await vault.write(VaultedKey('b1', master));
    expect((await vault.readFor('b1'))!.master, master);
  });

  test('two backups coexist in the synced store: each phone writes its own entry', () async {
    final cloud = _FakeCloudKeyStore(available: true);
    final phoneA = BackupKeyVault(local: local, cloud: cloud);
    final phoneB = BackupKeyVault(local: _MemKeychain(), cloud: cloud);
    await phoneA.write(VaultedKey('a', master));
    await phoneB.write(VaultedKey('b', otherMaster));

    expect((await phoneB.readFor('a'))!.master, master);
    expect((await phoneA.readFor('b'))!.master, otherMaster);
  });

  test("delete removes this phone's key and only its synced entry", () async {
    final cloud = _FakeCloudKeyStore(available: true);
    final phoneA = BackupKeyVault(local: local, cloud: cloud);
    final phoneB = BackupKeyVault(local: _MemKeychain(), cloud: cloud);
    await phoneA.write(VaultedKey('a', master));
    await phoneB.write(VaultedKey('b', otherMaster));

    await phoneA.delete();

    expect(await phoneA.read(), isNull);
    expect(local.data, isEmpty);
    expect(cloud.entries.keys, ['b']);
    expect((await phoneB.read())!.backupId, 'b');
  });

  test("writing a new key leaves the previous backup's synced entry in place", () async {
    final cloud = _FakeCloudKeyStore(available: true);
    final vault = BackupKeyVault(local: local, cloud: cloud);
    await vault.write(VaultedKey('old', master));
    await vault.write(VaultedKey('new', otherMaster));

    expect(cloud.entries.keys, unorderedEquals(['old', 'new']));
    expect((await vault.read())!.backupId, 'new');
  });

  test("deleteFor removes another backup's synced entry and keeps this phone's key", () async {
    final cloud = _FakeCloudKeyStore(available: true);
    final vault = BackupKeyVault(local: local, cloud: cloud);
    await vault.write(VaultedKey('old', master));
    await vault.write(VaultedKey('new', otherMaster));

    await vault.deleteFor('old');
    expect(cloud.entries.keys, ['new']);
    expect((await vault.read())!.backupId, 'new');

    await vault.deleteFor('new');
    expect(cloud.entries, isEmpty);
    expect(await vault.read(), isNull);
  });

  test('read returns null with nothing stored and no cloud', () async {
    expect(await BackupKeyVault(local: local).read(), isNull);
    expect(await BackupKeyVault(local: local).readFor('b1'), isNull);
    expect(await BackupKeyVault(local: local).cloudCopyAvailable(), isFalse);
  });

  group('keepSynced', () {
    test('false with no synced store, or one that is off', () async {
      expect(await BackupKeyVault(local: local).keepSynced(), isFalse);
      final off = _FakeCloudKeyStore(available: false);
      final vault = BackupKeyVault(local: local, cloud: off);
      await vault.write(VaultedKey('b1', master));
      expect(await vault.keepSynced(), isFalse);
      expect(off.entries, isEmpty);
    });

    test('true with no key yet when the store is on', () async {
      expect(await BackupKeyVault(local: local, cloud: _FakeCloudKeyStore(available: true)).keepSynced(), isTrue);
    });

    test('a key made while the store was off is mirrored once it is on', () async {
      final cloud = _FakeCloudKeyStore(available: false);
      final vault = BackupKeyVault(local: local, cloud: cloud);
      await vault.write(VaultedKey('b1', master));
      expect(cloud.entries, isEmpty);

      cloud.available = true;
      expect(await vault.keepSynced(), isTrue);
      expect(cloud.entries['b1']!.master, master);
    });

    test("a stale synced entry is replaced; other backups' entries are untouched", () async {
      final cloud = _FakeCloudKeyStore(available: true);
      await cloud.put(VaultedKey('b1', otherMaster));
      await cloud.put(VaultedKey('b2', otherMaster));
      local.data['balsm.backup.id'] = 'b1';
      local.data['balsm.backup.bmk'] = 'AAECAwQFBgcICQoLDA0ODxAREhMUFRYXGBkaGxwdHh8=';
      expect(await BackupKeyVault(local: local, cloud: cloud).keepSynced(), isTrue);
      expect(cloud.entries['b1']!.master, master);
      expect(cloud.entries['b2']!.master, otherMaster);
    });
  });
}
