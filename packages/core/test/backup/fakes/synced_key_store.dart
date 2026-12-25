import 'package:core/core.dart';

/// A synced key store (iCloud Keychain / Block Store) shared by every phone
/// on the same account: one entry per backupId.
class SyncedKeyStore implements CloudKeyStore {
  final Map<String, VaultedKey> entries = {};

  @override
  Future<bool> isAvailable() async => true;

  @override
  Future<void> put(VaultedKey key) async => entries[key.backupId] = key;

  @override
  Future<VaultedKey?> get(String backupId) async => entries[backupId];

  @override
  Future<void> delete(String backupId) async => entries.remove(backupId);
}
