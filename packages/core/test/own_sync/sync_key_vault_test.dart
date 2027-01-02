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
    await phone.write('s', keys, owner: 'me');
    expect((await phone.read('s', owner: 'me'))?.master, keys.master);
  });

  test('another copy has another key', () async {
    await phone.write('s', keys, owner: 'me');
    expect(await phone.read('other', owner: 'me'), isNull);
  });

  test('another account on the same phone does not find it', () async {
    await phone.write('s', keys, owner: 'me');
    expect(await phone.read('s', owner: 'somebody'), isNull);
  });

  test("the synced store's entry is never taken for the account's own", () async {
    await phone.write('s', keys, owner: 'me');
    expect(await otherPhone.read('s', owner: 'me'), isNull);
  });

  test('another phone finds it in the synced store', () async {
    await phone.write('s', keys, owner: 'me');
    expect((await otherPhone.readSynced('s'))?.master, keys.master);
  });

  test('a synced store that fails does not stop the phone from keeping it', () async {
    synced.isBroken = true;
    await phone.write('s', keys, owner: 'me');
    expect((await phone.read('s', owner: 'me'))?.master, keys.master);
  });

  test('a synced store that fails reads as no key', () async {
    synced.isBroken = true;
    expect(await otherPhone.readSynced('s'), isNull);
  });

  test('forgetting it here leaves it to the other phones', () async {
    await phone.write('s', keys, owner: 'me');
    await phone.delete('s', owner: 'me', everywhere: false);
    expect(await otherPhone.readSynced('s'), isNotNull);
  });

  test('forgetting it everywhere removes the synced entry', () async {
    await phone.write('s', keys, owner: 'me');
    await phone.delete('s', owner: 'me', everywhere: true);
    expect(synced.entries, isEmpty);
  });

  group('a key that stays on this device', () {
    setUp(() => phone.write('s', keys, owner: 'me', onlyHere: true));

    test('can be read here', () async {
      expect((await phone.read('s', owner: 'me'))?.master, keys.master);
    });

    test('is not in the synced store', () => expect(synced.entries, isEmpty));

    test('nor after it was written again', () async {
      await phone.write('s', keys, owner: 'me');
      expect(synced.entries, isEmpty);
    });

    test('nor after another account here wrote it', () async {
      await phone.write('s', keys, owner: 'somebody');
      expect(synced.entries, isEmpty);
    });

    test('nor when it is written after it was forgotten here', () async {
      await phone.delete('s', owner: 'me', everywhere: false);
      await phone.write('s', keys, owner: 'me');
      expect(synced.entries, isEmpty);
    });

    test('that is known of it', () async => expect(await phone.isOnlyHere('s'), isTrue));

    test('and of no other', () async => expect(await phone.isOnlyHere('other'), isFalse));

    test('another copy still has its key in the synced store', () async {
      await phone.write('other', keys, owner: 'me');
      expect(synced.entries.keys, ['other']);
    });

    test('nothing is left of it once the copy is deleted', () async {
      await phone.delete('s', owner: 'me', everywhere: true);
      expect(await phone.isOnlyHere('s'), isFalse);
    });
  });

  group('where it is not known whether the key is to stay here', () {
    test('it is not put into the synced store', () async {
      await phone.write('s', keys, owner: 'me', onlyHere: null);
      expect(synced.entries, isEmpty);
    });

    test('it is not taken out of there either', () async {
      await phone.write('s', keys, owner: 'me');
      await phone.write('s', keys, owner: 'me', onlyHere: null);
      expect(synced.entries.keys, ['s']);
    });

    test('nothing is noted for later', () async {
      await phone.write('s', keys, owner: 'me', onlyHere: null);
      expect(await phone.isOnlyHere('s'), isFalse);
    });
  });

  test('a key that is to stay here from now on leaves the synced store', () async {
    await phone.write('s', keys, owner: 'me');
    await phone.write('s', keys, owner: 'me', onlyHere: true);
    expect(synced.entries, isEmpty);
  });
}
