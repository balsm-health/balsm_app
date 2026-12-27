import 'package:core/core.dart';
import 'package:core/own_sync.dart';
import 'package:flutter_test/flutter_test.dart';

class _Keychain extends SecureStorageWrapper {
  final Map<String, String> data = {};
  @override
  Future<String?> readToken(String key) async => data[key];
  @override
  Future<void> writeToken(String key, String value) async => data[key] = value;
  @override
  Future<void> deleteToken(String key) async => data.remove(key);
}

class _Synced implements CloudKeyStore {
  bool isBroken = false;
  final Map<String, VaultedKey> entries = {};

  Future<T> _do<T>(T Function() body) async => isBroken ? throw Exception('no store') : body();
  @override
  Future<bool> isAvailable() => _do(() => true);
  @override
  Future<void> put(VaultedKey key) => _do(() => entries[key.backupId] = key);
  @override
  Future<VaultedKey?> get(String backupId) => _do(() => entries[backupId]);
  @override
  Future<void> delete(String backupId) => _do(() => entries.remove(backupId));
}

void main() {
  final keys = SyncKeys.generate();
  late _Synced synced;
  late SyncKeyVault phone;
  late SyncKeyVault otherPhone;
  setUp(() {
    synced = _Synced();
    phone = SyncKeyVault(local: _Keychain(), synced: synced);
    otherPhone = SyncKeyVault(local: _Keychain(), synced: synced);
  });

  test('a key can be read back', () async {
    await phone.write('s', keys);
    expect((await phone.read('s'))?.master, keys.master);
  });

  test('another copy has another key', () async {
    await phone.write('s', keys);
    expect(await phone.read('other'), isNull);
  });

  test('another phone finds it in the synced store', () async {
    await phone.write('s', keys);
    expect((await otherPhone.read('s'))?.master, keys.master);
  });

  test('a synced store that fails does not stop the phone from keeping it', () async {
    synced.isBroken = true;
    await phone.write('s', keys);
    expect((await phone.read('s'))?.master, keys.master);
  });

  test('a synced store that fails reads as no key', () async {
    synced.isBroken = true;
    expect(await otherPhone.read('s'), isNull);
  });

  test('forgetting it here leaves it to the other phones', () async {
    await phone.write('s', keys);
    await phone.delete('s', everywhere: false);
    expect(await otherPhone.read('s'), isNotNull);
  });

  test('forgetting it everywhere removes the synced entry', () async {
    await phone.write('s', keys);
    await phone.delete('s', everywhere: true);
    expect(synced.entries, isEmpty);
  });
}
