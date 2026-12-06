import 'dart:convert';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import 'backup_key_vault.dart';

/// iCloud Keychain copy of the master key. Uses its own synchronizable
/// keychain store; `SecureStorageWrapper`'s store is deliberately untouched.
class ICloudKeychainKeyStore implements CloudKeyStore {
  ICloudKeychainKeyStore({FlutterSecureStorage? storage})
      : _storage = storage ??
            const FlutterSecureStorage(
              iOptions: IOSOptions(synchronizable: true, accessibility: KeychainAccessibility.first_unlock),
            );

  static const _bmkKey = 'balsm.backup.sync.bmk';
  static const _idKey = 'balsm.backup.sync.id';

  final FlutterSecureStorage _storage;

  /// iOS cannot report whether iCloud Keychain is enabled; writes are
  /// harmlessly local-only when it is off.
  @override
  Future<bool> isAvailable() async => true;

  @override
  Future<void> put(VaultedKey key) async {
    await _storage.write(key: _bmkKey, value: base64Encode(key.master));
    await _storage.write(key: _idKey, value: key.backupId);
  }

  @override
  Future<VaultedKey?> get() async {
    final encoded = await _storage.read(key: _bmkKey);
    final id = await _storage.read(key: _idKey);
    if (encoded == null || id == null) return null;
    return VaultedKey(id, base64Decode(encoded));
  }

  @override
  Future<void> delete() async {
    await _storage.delete(key: _bmkKey);
    await _storage.delete(key: _idKey);
  }
}
