import 'package:flutter/services.dart';

import 'backup_key_vault.dart';

/// Android Block Store copy of the master key, restored silently on a new
/// device. PlatformExceptions from the native side propagate to the caller.
class BlockStoreKeyStore implements CloudKeyStore {
  BlockStoreKeyStore({MethodChannel? channel}) : _channel = channel ?? const MethodChannel('balsm/blockstore');

  static const _bmkKey = 'balsm.backup.bmk';

  final MethodChannel _channel;

  /// False when the device has no screen lock (end-to-end encryption needs it).
  @override
  Future<bool> isAvailable() async {
    try {
      return await _channel.invokeMethod<bool>('isE2EEncryptionAvailable') ?? false;
    } on PlatformException {
      return false; // e.g. no Google Play services: unavailable, not an error.
    } on MissingPluginException {
      return false;
    }
  }

  /// Two writes (bmk, then id); if it fails, callers should retry `put`.
  @override
  Future<void> put(VaultedKey key) => _channel.invokeMethod<void>('store', {
        'key': _bmkKey,
        'bytes': key.master,
        'backupId': key.backupId,
      });

  @override
  Future<VaultedKey?> get() async {
    final reply = await _channel.invokeMapMethod<String, Object?>('retrieve');
    if (reply == null) return null;
    return VaultedKey(reply['backupId']! as String, reply['bytes']! as Uint8List);
  }

  @override
  Future<void> delete() => _channel.invokeMethod<void>('delete');
}
