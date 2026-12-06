import 'package:deletion/deletion.dart';

/// Records what deletion asked the backup to do.
class FakeBackupErasure implements BackupErasurePort {
  FakeBackupErasure({this.lastAccount = true, this.failing = false});

  bool lastAccount;

  /// Every call throws, like a backup that cannot be reached.
  bool failing;

  final erased = <({String userId, bool lastAccount})>[];
  final cancelled = <String>[];

  @override
  Future<bool> isLastAccount(String userId) async => lastAccount;

  @override
  Future<void> eraseAccount(String userId, {required bool lastAccount}) async {
    if (failing) throw StateError('backup unreachable');
    erased.add((userId: userId, lastAccount: lastAccount));
  }

  @override
  Future<void> onDeletionCancelled(String userId) async {
    if (failing) throw StateError('backup unreachable');
    cancelled.add(userId);
  }
}
