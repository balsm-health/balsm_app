import 'package:drift/drift.dart';

import '../../data_source/file_store.dart';
import '../../domain/value_objects/user_id.dart';
import '../engine/file_presence.dart';
import '../track/file_refs.dart';

/// Where a file of a record is, when that is worth saying.
enum FileStanding {
  /// On this phone, and not in the cloud yet.
  uploading(isHere: true),

  /// On this phone, and staying there: [kSyncFileLimit].
  tooLarge(isHere: true),

  /// On this phone; Balsm was ended while it was being sent, and lets it rest.
  setAside(isHere: true),

  /// It comes with one of the next runs.
  notHereYet(isHere: false),

  /// What came was not the file. It is tried again.
  damaged(isHere: false),

  /// Nor does one of the next runs bring it: nothing syncs here any more.
  notHere(isHere: false),

  /// Nor is it in the cloud.
  nowhere(isHere: false),

  /// Balsm was ended while it was being put away here, and lets it rest.
  setAsideThere(isHere: false),

  /// In no cloud, and it stays on the phone it was added on.
  tooLargeElsewhere(isHere: false);

  const FileStanding({required this.isHere});
  final bool isHere;
}

/// Where the file at [path] is, for one that sync knows; null when there is
/// nothing to say: it is here and in the cloud, or it does not sync.
Future<FileStanding?> fileStandingOf(
  GeneratedDatabase db, {
  required String userId,
  required UserFileStore vault,
  required String path,
}) async {
  final refs = FileRefs(db, userId);
  final ref = (await refs.read(paths: [path]))[path];
  final isHere = await vault.exists(path, scope: UserId.value(userId));
  if (await refs.wasEnded(path)) return isHere ? FileStanding.setAside : FileStanding.setAsideThere;
  if (ref == null) return null;
  final isTooLarge = ref.size > kSyncFileLimit;
  if (isHere && ref.problem != FileProblem.unreadableHere) {
    if (isTooLarge) return FileStanding.tooLarge;
    return await refs.isWaiting(ref.hash) ? FileStanding.uploading : null;
  }
  return switch (ref.problem) {
    FileProblem.damagedThere => FileStanding.damaged,
    FileProblem.nowhere => isTooLarge ? FileStanding.tooLargeElsewhere : FileStanding.nowhere,
    FileProblem.unreadableHere || null => FileStanding.notHereYet,
  };
}

/// The contents ([FileRef.hash]) that are on this phone, among the files that
/// sync knows.
Future<Set<String>> syncedFilesHere(
  GeneratedDatabase db, {
  required String userId,
  required UserFileStore vault,
}) async =>
    (await FilePresence(db, userId, vault).here()).keys.toSet();
