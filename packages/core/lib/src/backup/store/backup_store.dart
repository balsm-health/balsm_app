import 'dart:typed_data';

/// Path-addressed blob storage for cloud backups. Paths use '/' separators
/// (see [BackupPaths]); implementations store them verbatim.
abstract interface class BackupStore {
  /// Creates or replaces the object at [path].
  Future<void> put(String path, Uint8List bytes);

  /// Returns the bytes at [path], or null when it does not exist.
  Future<Uint8List?> get(String path);

  /// Returns every stored path that starts with [prefix].
  Future<Set<String>> list(String prefix);

  /// Deletes the object at [path]; a missing object is not an error.
  Future<void> delete(String path);

  /// Deletes every object whose path starts with [prefix].
  Future<void> deletePrefix(String prefix);

  /// Releases any connection the store holds (e.g. an HTTP client). The
  /// store stays usable: a later call opens a new one. Calls in flight
  /// finish first.
  Future<void> close();
}

/// The store has no room left for the object being written.
class BackupStoreQuotaException implements Exception {
  const BackupStoreQuotaException();
  @override
  String toString() => 'BackupStoreQuotaException';
}

/// The store cannot be reached or authorized (e.g. no Google Drive session).
class BackupUnavailableException implements Exception {
  const BackupUnavailableException(this.message);
  final String message;
  @override
  String toString() => 'BackupUnavailableException: $message';
}

/// The cloud gives no answer, though the phone is online: iCloud does that
/// while iOS wants the password of the Apple Account. Whether there is a
/// backup is not known then.
class BackupNotAnsweringException implements Exception {
  const BackupNotAnsweringException();
  @override
  String toString() => 'BackupNotAnsweringException';
}

/// Canonical object paths inside a [BackupStore].
abstract final class BackupPaths {
  static String root(String id) => 'backup/$id/';
  static String manifest(String id) => 'backup/$id/manifest';
  static String db(String id, int gen) => 'backup/$id/db/$gen';
  static String file(String id, String obj) => 'backup/$id/files/$obj';
  static const legacyPrefix = 'balsm-backup-';
}
