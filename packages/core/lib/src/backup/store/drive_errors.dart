import 'package:googleapis/drive/v3.dart' as drive;

bool isDriveFull(int? status, Set<String?> reasons) => status == 403 && reasons.contains('storageQuotaExceeded');

bool isDriveBusy(int? status, Set<String?> reasons) =>
    status == 429 || status == 403 && reasons.any(const {'rateLimitExceeded', 'userRateLimitExceeded'}.contains);

/// What Drive means by the errors it gives, for backup and for sync.
extension DriveErrors on drive.DetailedApiRequestError {
  bool get isStorageFull => isDriveFull(status, _reasons);
  bool get isRateLimited => isDriveBusy(status, _reasons);

  Set<String?> get _reasons => errors.map((e) => e.reason).toSet();
}
