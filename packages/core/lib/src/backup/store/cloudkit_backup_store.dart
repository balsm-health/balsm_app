import 'dart:io' show SocketException;

import 'package:flutter/services.dart';

import 'backup_store.dart';

/// [BackupStore] over the user's private CloudKit database, through the iOS
/// `CloudKitBackupPlugin`. Native `quota` and `noAccount` errors surface as the
/// store's own exceptions and `network` as a [SocketException]; any other [PlatformException] propagates.
class CloudKitBackupStore implements BackupStore {
  CloudKitBackupStore({MethodChannel? channel}) : _channel = channel ?? const MethodChannel('balsm/cloudkit');

  final MethodChannel _channel;

  @override
  Future<void> put(String path, Uint8List bytes) =>
      _guard(() => _channel.invokeMethod<void>('put', {'path': path, 'bytes': bytes}));

  @override
  Future<Uint8List?> get(String path) => _guard(() => _channel.invokeMethod<Uint8List>('get', {'path': path}));

  @override
  Future<Set<String>> list(String prefix) => _guard(() async {
        final paths = await _channel.invokeListMethod<String>('list', {'prefix': prefix});
        return (paths ?? const <String>[]).toSet();
      });

  @override
  Future<void> delete(String path) => _guard(() => _channel.invokeMethod<void>('delete', {'path': path}));

  @override
  Future<void> deletePrefix(String prefix) =>
      _guard(() => _channel.invokeMethod<void>('deletePrefix', {'prefix': prefix}));

  /// The platform channel holds no connection.
  @override
  Future<void> close() async {}

  /// 'available', 'noAccount', 'restricted' or 'temporarilyUnavailable'.
  Future<String> accountStatus() => _guard(() async => (await _channel.invokeMethod<String>('accountStatus'))!);

  Future<T> _guard<T>(Future<T> Function() call) async {
    try {
      return await call();
    } on PlatformException catch (e) {
      throw switch (e.code) {
        'quota' => const BackupStoreQuotaException(),
        'noAccount' => BackupUnavailableException(e.message ?? 'No iCloud account'),
        'network' => SocketException(e.message ?? 'iCloud cannot be reached'),
        _ => e,
      };
    }
  }
}
