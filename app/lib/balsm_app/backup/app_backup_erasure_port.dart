import 'package:core/core.dart';
import 'package:deletion/deletion.dart' show BackupErasurePort;
import 'package:drift/drift.dart' show GeneratedDatabase, Variable;

/// Binds `deletion`'s [BackupErasurePort] to the app's [BackupService].
///
/// The deleted account's rows and files stay on the phone while the deletion
/// can still be cancelled, so nothing is removed locally here: the service
/// leaves the account out of every backup (`BackupEngine.run(purgeAccounts:)`
/// excludes its rows and files, keeping no older copy) until the deletion is
/// cancelled.
class AppBackupErasurePort implements BackupErasurePort {
  AppBackupErasurePort({required BackupService Function() service, required GeneratedDatabase Function() db})
      : _service = service,
        _db = db;

  final BackupService Function() _service;

  /// Read per call: a restore swaps the database underneath.
  final GeneratedDatabase Function() _db;

  /// True unless another account owns rows on this phone.
  @override
  Future<bool> isLastAccount(String userId) async {
    final db = _db();
    final others = await Future.wait(
      (await ownedTables(db)).map(
        (t) => db.customSelect(
          'SELECT 1 FROM "$t" WHERE user_id != ? LIMIT 1',
          variables: [Variable.withString(userId)],
        ).get(),
      ),
    );
    return others.every((rows) => rows.isEmpty);
  }

  @override
  Future<void> eraseAccount(String userId, {required bool lastAccount}) =>
      _service().onAccountDeleted(userId, lastAccount: lastAccount);

  @override
  Future<void> onDeletionCancelled(String userId) => _service().onDeletionCancelled(userId);
}
