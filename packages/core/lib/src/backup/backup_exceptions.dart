/// Thrown when backup data cannot be decrypted or parsed: wrong password,
/// corrupt, truncated or unsupported-version data.
class BackupDecryptException implements Exception {
  const BackupDecryptException(this.message);
  final String message;
  @override
  String toString() => 'BackupDecryptException: $message';
}
