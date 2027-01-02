import 'dart:typed_data';

import 'package:core/core.dart';

/// In-memory [UserFileStore] for web / tests. Not durable.
class MemoryUserFileStore implements UserFileStore {
  final _files = <String, Uint8List>{};

  /// Not partitioned by owner and not durable, so there is nothing to back up.
  @override
  Future<List<VaultFile>> listAll() async => [];

  @override
  Future<String> save(String fileName, Uint8List bytes, {UserId? scope}) async {
    final path = 'mem/$fileName';
    _files[path] = bytes;
    return path;
  }

  @override
  Future<Uint8List?> read(String path, {UserId? scope}) async => _files[path];

  @override
  Future<int?> sizeOf(String path, {UserId? scope}) async => _files[path]?.length;

  @override
  Future<bool> exists(String path, {UserId? scope}) async => _files.containsKey(path);

  @override
  Future<void> delete(String path, {UserId? scope}) async {
    _files.remove(path);
  }

  @override
  Future<void> clear({UserId? scope}) async => _files.clear();

  /// Not partitioned by owner, so there is nothing to move.
  @override
  Future<void> rekeyOwnerFiles({required String from, required String to}) async {}

  /// Not partitioned by owner, so there is nothing to merge.
  @override
  Future<void> mergeOwnerFiles({required String from, required String to}) async {}

  /// Not partitioned by owner: the files can't be told apart, and on web the
  /// store is not durable anyway.
  @override
  Future<void> deleteOwnerFiles({required String owner}) async {}
}
