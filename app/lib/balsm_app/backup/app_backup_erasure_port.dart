import 'package:core/core.dart';
import 'package:deletion/deletion.dart' show BackupErasurePort;

/// Binds `deletion`'s [BackupErasurePort] to the app's [BackupService].
///
/// The deleted account's rows and files stay on the phone while the deletion
/// can still be cancelled, so nothing is removed locally here: the service
/// leaves a pending-deletion account out of every backup
/// (`BackupEngine.run(purgeAccounts:)` excludes its rows and files, keeping
/// no older copy) until the deletion is cancelled or the account's data is
/// gone from the phone. Both calls return once recorded; the backup run
/// happens in the background.
class AppBackupErasurePort implements BackupErasurePort {
  AppBackupErasurePort({required BackupService Function() service}) : _service = service;

  final BackupService Function() _service;

  @override
  Future<void> eraseAccount(String userId) => _service().onAccountDeleted(userId);

  @override
  Future<void> onDeletionCancelled(String userId) => _service().onDeletionCancelled(userId);
}
