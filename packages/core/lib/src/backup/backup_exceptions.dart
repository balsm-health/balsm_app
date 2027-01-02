/// Thrown when backup data cannot be decrypted or parsed: wrong password,
/// corrupt, truncated or unsupported-version data.
class BackupDecryptException implements Exception {
  const BackupDecryptException(this.message);
  final String message;
  @override
  String toString() => 'BackupDecryptException: $message';
}

/// The backup was not deleted from the cloud, because another device backs up
/// to it now. This device's own link to it is gone.
class BackupLeftToOtherDeviceException implements Exception {
  const BackupLeftToOtherDeviceException();
  @override
  String toString() => 'BackupLeftToOtherDeviceException';
}
