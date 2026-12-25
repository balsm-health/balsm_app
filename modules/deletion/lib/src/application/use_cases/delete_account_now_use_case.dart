import 'package:balsm_api/balsm_api.dart';
import 'package:core/core.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../ports/backup_erasure_port.dart';
import 'deletion_failures.dart';

/// Erases the account now via `POST /deletion/immediate` (dev builds only).
///
/// The server decides whether it is offered: success is `true` on 204 and
/// `false` on 404 (this server does not allow immediate deletion). Takes the
/// same re-authentication as a normal request. On success the account is
/// erased from the encrypted cloud backup.
class DeleteAccountNowUseCase {
  DeleteAccountNowUseCase(this._api, this._backup, this._userId);

  final DeletionApi _api;
  final BackupErasurePort _backup;

  /// The signed-in account.
  final String? Function() _userId;

  Future<AppResult<bool>> call({DeletionReauth? reauth}) async {
    final userId = _userId();
    try {
      await _api.deleteImmediately(reauth: reauth);
      await eraseFromBackup(_backup, userId);
      return AppResult.success(true);
    } on ApiException catch (e) {
      if (e.statusCode == 404) return AppResult.success(false);
      return AppResult.failure(deletionFailureFor(e));
    }
  }
}

final deleteAccountNowUseCaseProvider = Provider<DeleteAccountNowUseCase>((ref) {
  return DeleteAccountNowUseCase(
    ref.watch(deletionApiProvider),
    ref.watch(backupErasurePortProvider),
    () => ref.read(currentUserIdProvider)?.value,
  );
});
