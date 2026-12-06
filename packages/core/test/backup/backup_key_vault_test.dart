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

class _FakeCloudKeyStore implements CloudKeyStore {
  _FakeCloudKeyStore({required this.available});
  final bool available;
  VaultedKey? stored;
  @override
  Future<bool> isAvailable() async => available;
  @override
  Future<void> put(VaultedKey key) async => stored = key;
  @override
  Future<VaultedKey?> get() async => stored;
  @override
  Future<void> delete() async => stored = null;
}

void main() {
  final master = Uint8List.fromList(List.generate(32, (i) => i));
  late _MemKeychain local;

  setUp(() => local = _MemKeychain());

  test('write stores locally and in cloud when available', () async {
    final cloud = _FakeCloudKeyStore(available: true);
    final vault = BackupKeyVault(local: local, cloud: cloud);
    await vault.write(VaultedKey('b1', master));

    expect(local.data['balsm.backup.id'], 'b1');
    expect(local.data['balsm.backup.bmk'], isNotNull);
    final read = (await vault.read())!;
    expect(read.backupId, 'b1');
    expect(read.master, master);
    expect((await cloud.get())!.backupId, 'b1');
    expect(await vault.cloudCopyAvailable(), isTrue);
  });

  test('write skips cloud when unavailable', () async {
    final cloud = _FakeCloudKeyStore(available: false);
    final vault = BackupKeyVault(local: local, cloud: cloud);
    await vault.write(VaultedKey('b1', master));

    expect(await cloud.get(), isNull);
    expect((await vault.read())!.backupId, 'b1');
    expect(await vault.cloudCopyAvailable(), isFalse);
  });

  test('read falls back to cloud and caches locally', () async {
    final cloud = _FakeCloudKeyStore(available: true);
    final vault = BackupKeyVault(local: local, cloud: cloud);
    await cloud.put(VaultedKey('b1', master));

    final read = (await vault.read())!;
    expect(read.backupId, 'b1');
    expect(read.master, master);
    expect(await local.readToken('balsm.backup.id'), 'b1');
    expect(await local.readToken('balsm.backup.bmk'), isNotNull);
  });

  test('read returns null with nothing stored and no cloud', () async {
    expect(await BackupKeyVault(local: local).read(), isNull);
    expect(await BackupKeyVault(local: local).cloudCopyAvailable(), isFalse);
  });

  test('delete clears both copies', () async {
    final cloud = _FakeCloudKeyStore(available: true);
    final vault = BackupKeyVault(local: local, cloud: cloud);
    await vault.write(VaultedKey('b1', master));
    await vault.delete();

    expect(await vault.read(), isNull);
    expect(await cloud.get(), isNull);
    expect(local.data, isEmpty);
  });
}
