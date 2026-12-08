import 'package:flutter/services.dart';

import 'backup_key_vault.dart';

/// Android Block Store copies of master keys, one entry per backupId
/// (`balsm.backup.bmk.<backupId>`), restored silently on a new device.
/// PlatformExceptions from the native side propagate to the caller.
class BlockStoreKeyStore implements CloudKeyStore {
  BlockStoreKeyStore({MethodChannel? channel}) : _channel = channel ?? const MethodChannel('balsm/blockstore');

  static const _prefix = 'balsm.backup.bmk.';
  static final _validId = RegExp(r'^[A-Za-z0-9-]+$');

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

  @override
  Future<void> put(VaultedKey key) =>
      _channel.invokeMethod<void>('store', {'key': _entry(key.backupId), 'bytes': key.master});

  @override
  Future<VaultedKey?> get(String backupId) async {
    final bytes = await _channel.invokeMethod<Uint8List>('retrieve', {'key': _entry(backupId)});
    return bytes == null ? null : VaultedKey(backupId, bytes);
  }

  @override
  Future<void> delete(String backupId) => _channel.invokeMethod<void>('delete', {'key': _entry(backupId)});

  static String _entry(String backupId) {
    if (!_validId.hasMatch(backupId)) throw ArgumentError('invalid backup id');
    return '$_prefix$backupId';
  }
}
