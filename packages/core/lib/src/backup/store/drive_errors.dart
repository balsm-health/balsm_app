import 'package:googleapis/drive/v3.dart' as drive;

/// What Drive means by the errors it gives, for backup and for sync.
extension DriveErrors on drive.DetailedApiRequestError {
  bool get isStorageFull => status == 403 && _hasReason(const {'storageQuotaExceeded'});

  bool get isRateLimited =>
      status == 429 || (status == 403 && _hasReason(const {'rateLimitExceeded', 'userRateLimitExceeded'}));

  bool _hasReason(Set<String> reasons) => errors.any((e) => reasons.contains(e.reason));
}
