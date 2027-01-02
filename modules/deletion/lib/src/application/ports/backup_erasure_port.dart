import 'package:flutter_riverpod/flutter_riverpod.dart';

/// What deletion needs from the encrypted cloud backup (GDPR erasure).
///
/// `deletion` cannot depend on the backup's owner, so it states what it needs
/// here and the app shell binds the real implementation.
abstract interface class BackupErasurePort {
  /// The server accepted [userId]'s deletion: keep that account out of the
  /// backup from now on (and remove it from the cloud copy). Returns once
  /// recorded, without waiting for the backup run; the owner retries a run
  /// that fails.
  Future<void> eraseAccount(String userId);

  /// [userId]'s deletion was cancelled: the account is backed up again, and
  /// the data, still here, is backed up now.
  Future<void> onDeletionCancelled(String userId);
}

class _NoBackupErasurePort implements BackupErasurePort {
  const _NoBackupErasurePort();

  @override
  Future<void> eraseAccount(String userId) async {}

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
  await settleBackupErasure(() => port.eraseAccount(userId));
}
