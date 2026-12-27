import 'dart:typed_data';

import 'package:meta/meta.dart';

/// One object in the cloud, without its content.
@immutable
class SyncObjectInfo {
  const SyncObjectInfo({required this.name, required this.tag, required this.createdAt});

  final String name;
  final String tag;

  /// By the cloud's own clock.
  final DateTime createdAt;
}

/// What happened in a synced copy since a cursor.
@immutable
class SyncChanges {
  const SyncChanges({required this.present, required this.removed, required this.cursor, required this.isFull});

  /// Objects added since the cursor, or every object when [isFull].
  final List<SyncObjectInfo> present;
  final List<String> removed;
  final String cursor;

  /// Whether this lists everything, so an object not in it is gone.
  final bool isFull;
}

/// The patient's cloud, as sync needs it. Objects are never edited in place:
/// a change is a new object, then the old one is deleted. No implementation
/// may talk to a server of ours.
abstract interface class SyncStore {
  /// Every change since [cursor], all pages. A null cursor lists everything.
  /// Throws [SyncCursorExpiredException] when the cursor is too old.
  Future<SyncChanges> changes(String setId, String? cursor);

  /// Null when the cloud cannot give the object now. That does not mean it is
  /// gone: only [changes] says that.
  Future<Uint8List?> get(String setId, String name);

  /// [name] is new and random. Returns what the cloud stored it as.
  Future<SyncObjectInfo> putNew(String setId, {required String name, required String tag, required Uint8List bytes});

  /// A missing object is not an error.
  Future<void> delete(String setId, String name);

  Future<DateTime> serverTime();
}

class SyncCursorExpiredException implements Exception {
  const SyncCursorExpiredException();
}

/// The cloud cannot be used now. The engine turns each into a state the
/// patient reads; none carries a detail that could hold health data.
sealed class SyncStoreException implements Exception {
  const SyncStoreException();
}

class SyncOfflineException extends SyncStoreException {
  const SyncOfflineException();
}

class SyncSignedOutException extends SyncStoreException {
  const SyncSignedOutException();
}

class SyncStoreFullException extends SyncStoreException {
  const SyncStoreFullException();
}

/// Any other refusal; worth trying again later.
class SyncStoreFailedException extends SyncStoreException {
  const SyncStoreFailedException();
}
