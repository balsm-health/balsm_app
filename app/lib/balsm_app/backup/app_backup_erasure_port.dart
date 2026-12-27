import 'package:core/core.dart';
import 'package:deletion/deletion.dart' show BackupErasurePort;

/// Binds `deletion`'s [BackupErasurePort] to the app's [BackupService].
///
/// The deleted account's rows and files stay on the phone while the deletion
/// can still be cancelled, so nothing is removed locally here: the service
/// leaves a pending-deletion account out of every backup until the deletion
/// is cancelled or the account's data is gone from the phone:
/// `BackupEngine.run(purgeAccounts:)` uploads none of its vault files, and
/// `DbSnapshotter.export(excludeOwners:)` erases its rows (and every row
/// keyed to its profiles) from the uploaded database snapshot, keeping no
/// older generation. Both calls return once recorded; the backup run happens
/// in the background.
class AppBackupErasurePort implements BackupErasurePort {
  AppBackupErasurePort({
    required BackupService Function() service,
    Future<void> Function(String userId)? endSync,
  })  : _service = service,
        _endSync = endSync;

  final BackupService Function() _service;

  /// Ends own-cloud sync and deletes its copies, now or as soon as their
  /// clouds can be reached. Cancelling the deletion does not turn it on again.
  final Future<void> Function(String userId)? _endSync;

  @override
  Future<void> eraseAccount(String userId) async {
    await _service().onAccountDeleted(userId);
    await _endSync?.call(userId);
  }

  @override
  Future<void> onDeletionCancelled(String userId) => _service().onDeletionCancelled(userId);
}
