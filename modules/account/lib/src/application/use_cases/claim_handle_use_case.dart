import 'package:balsm_api/balsm_api.dart';
import 'package:core/core.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Allowed handle format (the backend's rule): 3-30 chars, lowercase letters, digits and `_`.
final RegExp kHandleFormat = RegExp(r'^[a-z0-9_]{3,30}$');

/// Validates and claims a public handle for the signed-in user.
///
/// POST /account/handle/claim  body: { "handle": "`<value>`" }
/// 409 -> [ConflictFailure] ("Handle taken").
class ClaimHandleUseCase {
  ClaimHandleUseCase(this._api);

  final AccountApi _api;

  Future<AppResult<String>> execute(String handle) async {
    final value = handle.trim();
    if (!kHandleFormat.hasMatch(value)) {
      return AppResult.failure(
        const ValidationFailure(
          'Use 3 to 30 English letters, numbers or _ only.',
        ),
      );
    }

    try {
      final res = await _api.claimHandle(ClaimHandleRequest(handle: value));
      return AppResult.success(res.handle ?? value);
    } on ApiException catch (e) {
      // Ahead of the switch: an offline failure carries a null statusCode, and
      // so does an unmapped one — the switch cannot tell them apart.
      if (e.isOffline) return AppResult.failure(const OfflineFailure());
      return AppResult.failure(
        switch (e.statusCode) {
          409 => const ConflictFailure('Handle taken'),
          401 || 403 => const UnauthorizedFailure(),
          400 || 422 => const ValidationFailure('Invalid handle'),
          _ => const NetworkFailure(),
        },
      );
    }
  }
}

final claimHandleUseCaseProvider = Provider<ClaimHandleUseCase>((ref) {
  return ClaimHandleUseCase(ref.watch(accountApiProvider));
});
