import 'dart:typed_data';

import 'package:core/src/backup/store/backup_store.dart';

/// Test-only [BackupStore] backed by a map.
class InMemoryBackupStore implements BackupStore {
  final Map<String, Uint8List> objects = {};
  final List<({String prefix, Object error})> _failures = [];

  /// Makes the next [put] whose path starts with [pathPrefix] throw [error], once.
  void failNextPutAt(String pathPrefix, Object error) => _failures.add((prefix: pathPrefix, error: error));

  @override
  Future<void> put(String path, Uint8List bytes) async {
    final i = _failures.indexWhere((f) => path.startsWith(f.prefix));
    // Injected failures may be any object, by design of the test hook.
    // ignore: only_throw_errors
    if (i >= 0) throw _failures.removeAt(i).error;
    objects[path] = Uint8List.fromList(bytes);
  }

  @override
  Future<Uint8List?> get(String path) async => objects[path];

  @override
  Future<Set<String>> list(String prefix) async => objects.keys.where((k) => k.startsWith(prefix)).toSet();

  @override
  Future<void> delete(String path) async => objects.remove(path);

  @override
  Future<void> deletePrefix(String prefix) async => objects.removeWhere((k, _) => k.startsWith(prefix));

  int closes = 0;

  @override
  Future<void> close() async => closes++;
}
