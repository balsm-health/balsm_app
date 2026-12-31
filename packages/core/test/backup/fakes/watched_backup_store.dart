import 'dart:typed_data';

import 'in_memory_backup_store.dart';

typedef StoreStep = ({String op, String path});

/// Lets something else happen right after a chosen store call: another device
/// writing the same backup, or another account signing in.
class WatchedBackupStore extends InMemoryBackupStore {
  bool Function(StoreStep step)? _when;
  Future<void> Function()? _then;

  /// Runs [then] once, right after the first call that [when] accepts.
  void after(bool Function(StoreStep step) when, Future<void> Function() then) {
    _when = when;
    _then = then;
  }

  Future<void> _did(String op, String path) async {
    final then = _then;
    if (then == null || !(_when?.call((op: op, path: path)) ?? false)) return;
    _then = null;
    await then();
  }

  @override
  Future<void> put(String path, Uint8List bytes) async {
    await super.put(path, bytes);
    await _did('put', path);
  }

  @override
  Future<Uint8List?> get(String path) async {
    final found = await super.get(path);
    await _did('get', path);
    return found;
  }
}
