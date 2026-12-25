import 'package:deletion/deletion.dart';

/// Records what deletion asked the backup to do.
class FakeBackupErasure implements BackupErasurePort {
  FakeBackupErasure({this.failing = false});

  /// Every call throws, like a backup that cannot be reached.
  bool failing;

  final erased = <String>[];
  final cancelled = <String>[];

  @override
  Future<void> eraseAccount(String userId) async {
    if (failing) throw StateError('backup unreachable');
    erased.add(userId);
  }

  @override
  Future<void> onDeletionCancelled(String userId) async {
    if (failing) throw StateError('backup unreachable');
    cancelled.add(userId);
  }
}
