import 'dart:convert';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import 'backup_key_vault.dart';

/// iCloud Keychain copies of master keys, one synchronizable item per
/// backupId (`balsm.backup.sync.bmk.<backupId>`), so phones on the same
/// Apple ID never overwrite or delete each other's key. Uses its own
/// synchronizable keychain store; `SecureStorageWrapper`'s store is
/// deliberately untouched.
class ICloudKeychainKeyStore implements CloudKeyStore {
  ICloudKeychainKeyStore({FlutterSecureStorage? storage})
      : _storage = storage ??
            const FlutterSecureStorage(
              iOptions: IOSOptions(synchronizable: true, accessibility: KeychainAccessibility.first_unlock),
            );

  static const _prefix = 'balsm.backup.sync.bmk.';
  static final _validId = RegExp(r'^[A-Za-z0-9-]+$');

  final FlutterSecureStorage _storage;

  /// iOS cannot report whether iCloud Keychain is enabled; writes are
  /// harmlessly local-only when it is off.
  @override
  Future<bool> isAvailable() async => true;

  @override
  Future<void> put(VaultedKey key) => _storage.write(key: _item(key.backupId), value: base64Encode(key.master));

  @override
  Future<VaultedKey?> get(String backupId) async {
    final encoded = await _storage.read(key: _item(backupId));
    return encoded == null ? null : VaultedKey(backupId, base64Decode(encoded));
  }

  @override
  Future<void> delete(String backupId) => _storage.delete(key: _item(backupId));

  static String _item(String backupId) {
    if (!_validId.hasMatch(backupId)) throw ArgumentError('invalid backup id');
    return '$_prefix$backupId';
  }
}
