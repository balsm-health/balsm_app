import 'package:balsm_api/balsm_api.dart';
import 'package:core/core.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Erases the account now via `POST /deletion/immediate` (dev builds only).
///
/// The server decides whether it is offered: success is `true` on 204 and
/// `false` on 404 (this server does not allow immediate deletion).
class DeleteAccountNowUseCase {
  DeleteAccountNowUseCase(this._api);

  final DeletionApi _api;

  Future<AppResult<bool>> call() async {
    try {
      await _api.deleteImmediately();
      return AppResult.success(true);
    } on ApiException catch (e) {
      if (e.statusCode == 404) return AppResult.success(false);
      if (e.isOffline) return AppResult.failure(const OfflineFailure());
      if (e.isUnauthorized) return AppResult.failure(const UnauthorizedFailure());
      return AppResult.failure(const NetworkFailure());
    }
  }
}

final deleteAccountNowUseCaseProvider = Provider<DeleteAccountNowUseCase>((ref) {
  return DeleteAccountNowUseCase(ref.watch(deletionApiProvider));
});
