import 'dart:io';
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

  /// May also name objects that were never part of this copy: a cloud does
  /// not say what a removed object was.
  final List<String> removed;
  final String cursor;

  /// Whether this lists everything. An object not in it may still be there:
  /// a listing can lag, or be incomplete.
  final bool isFull;
}

/// A synced copy found in the cloud, by its first object.
@immutable
class FoundHeader {
  const FoundHeader({required this.setId, required this.object, required this.bytes});

  final String setId;
  final SyncObjectInfo object;
  final Uint8List bytes;
}

/// The patient's cloud, as sync needs it. Objects are never edited in place:
/// a change is a new object, then the old one is deleted. No implementation
/// may talk to a server of ours.
abstract interface class SyncStore {
  /// The first object of every synced copy in this cloud.
  Future<List<FoundHeader>> headers();

  /// A name for a new object, never used before. The cloud chooses it, so
  /// that what it later says of the object can be told without a lookup.
  Future<String> newName();

  /// Every change since [cursor], all pages. A null cursor lists everything.
  /// Throws [SyncCursorExpiredException] when the cursor is too old.
  Future<SyncChanges> changes(String setId, String? cursor);

  /// Null when the cloud cannot give the object now. Once does not mean it is
  /// gone.
  Future<Uint8List?> get(String setId, String name);

  /// Whether the cloud can give the object now, without fetching it.
  Future<bool> has(String setId, String name);

  /// [name] is from [newName]. Returns what the cloud stored it as.
  Future<SyncObjectInfo> putNew(String setId, {required String name, required String tag, required Uint8List bytes});

  /// The same for [file], which may be large and is never whole in memory
  /// where the cloud allows that. It must stay as it is until this is done.
  ///
  /// An upload that broke off goes on where it stopped, with the last
  /// [session] that [onSession] was given: neither says anything of the file.
  /// [onAlive] is called between parts; what it throws ends the upload.
  Future<SyncObjectInfo> putFile(
    String setId, {
    required String name,
    required String tag,
    required File file,
    String? session,
    Future<void> Function(String session)? onSession,
    Future<void> Function()? onAlive,
  });

  /// Writes the object into [into]; what is there already is its beginning
  /// and is not fetched again. False when the cloud cannot give it now.
  Future<bool> getFile(String setId, String name, {required File into, Future<void> Function()? onAlive});

  /// A missing object is not an error.
  Future<void> delete(String setId, String name);

  Future<DateTime> serverTime();

  /// Which of the provider's accounts this is, as an id that says nothing
  /// else. The same for the life of a store: one that finds the phone signed
  /// in to another account meanwhile fails instead.
  Future<String> accountId();
}

/// A cloud that can store an object and remove those it replaces in one step:
/// no phone ever sees both, or neither.
abstract interface class ReplacingSyncStore implements SyncStore {
  Future<SyncObjectInfo> replace(
    String setId, {
    required String name,
    required String tag,
    required Uint8List bytes,
    required List<String> removing,
  });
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

/// The cloud did not answer in time. On an iPhone that is how it looks when
/// iOS wants the password of the Apple Account again. Whether a change
/// arrived is not known.
class SyncNotAnsweringException extends SyncStoreException {
  const SyncNotAnsweringException();
}

/// The phone is signed in to an account of the provider that does not have
/// the copy.
class SyncOtherAccountException extends SyncStoreException {
  const SyncOtherAccountException();
}

class SyncStoreFullException extends SyncStoreException {
  const SyncStoreFullException();
}

/// Any other refusal; worth trying again later.
class SyncStoreFailedException extends SyncStoreException {
  const SyncStoreFailedException();
}
