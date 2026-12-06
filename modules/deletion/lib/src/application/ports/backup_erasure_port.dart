import 'package:flutter_riverpod/flutter_riverpod.dart';

/// What deletion needs from the encrypted cloud backup (GDPR erasure).
///
/// `deletion` cannot depend on the backup's owner, so it states what it needs
/// here and the app shell binds the real implementation.
abstract interface class BackupErasurePort {
  /// Whether [userId] is the only account whose data is on this phone, so
  /// erasing it means erasing the whole backup.
  Future<bool> isLastAccount(String userId);

  /// The server accepted [userId]'s deletion: remove that account from the
  /// backup. [lastAccount] deletes the whole backup instead. Owed erasure
  /// survives a failure and is retried later by the owner.
  Future<void> eraseAccount(String userId, {required bool lastAccount});

  /// [userId]'s deletion was cancelled: the account is backed up again, and
  /// the data, still here, is backed up now.
  Future<void> onDeletionCancelled(String userId);
}

class _NoBackupErasurePort implements BackupErasurePort {
  const _NoBackupErasurePort();

  @override
  Future<bool> isLastAccount(String userId) async => true;

  @override
  Future<void> eraseAccount(String userId, {required bool lastAccount}) async {}

  @override
  Future<void> onDeletionCancelled(String userId) async {}
}

/// Overridden by the app shell; the default does nothing (no backup here).
final backupErasurePortProvider = Provider<BackupErasurePort>((ref) => const _NoBackupErasurePort());

/// Runs [erase] after the server already answered: a backup problem must never
/// turn an accepted deletion into a failure (the owner keeps pending
/// deletions and retries them).
Future<void> settleBackupErasure(Future<void> Function() erase) async {
  try {
    await erase();
  } on Object {
    // Intentionally ignored, see above.
  }
}

/// Erases [userId] from the backup via [port]; no-op without a signed-in user
/// (the public deletion entries have no account on this phone).
Future<void> eraseFromBackup(BackupErasurePort port, String? userId) async {
  if (userId == null || userId.isEmpty) return;
  await settleBackupErasure(() async => port.eraseAccount(userId, lastAccount: await port.isLastAccount(userId)));
}
