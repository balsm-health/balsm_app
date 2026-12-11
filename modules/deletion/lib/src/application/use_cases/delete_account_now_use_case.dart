import 'package:balsm_api/balsm_api.dart';
import 'package:core/core.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'deletion_failures.dart';

/// Erases the account now via `POST /deletion/immediate` (dev builds only).
///
/// The server decides whether it is offered: success is `true` on 204 and
/// `false` on 404 (this server does not allow immediate deletion). Takes the
/// same re-authentication as a normal request.
class DeleteAccountNowUseCase {
  DeleteAccountNowUseCase(this._api);

  final DeletionApi _api;

  Future<AppResult<bool>> call({DeletionReauth? reauth}) async {
    try {
      await _api.deleteImmediately(reauth: reauth);
      return AppResult.success(true);
    } on ApiException catch (e) {
      if (e.statusCode == 404) return AppResult.success(false);
      return AppResult.failure(deletionFailureFor(e));
    }
  }
}

final deleteAccountNowUseCaseProvider = Provider<DeleteAccountNowUseCase>((ref) {
  return DeleteAccountNowUseCase(ref.watch(deletionApiProvider));
});
