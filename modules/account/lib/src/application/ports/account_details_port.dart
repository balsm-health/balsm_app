/// The details a device-only account keeps on this device, as stored: a null
/// field was never given or was cleared. PHI (date of birth, national ID):
/// never log it.
typedef StoredAccountDetails = ({
  String? firstName,
  String? lastName,
  String? handle,
  String? bio,
  String? gender,
  String? nationality,
  String? phone,
  String? dateOfBirth,
  String? nationalId,
});

/// Where the details of device-only accounts are kept, one entry per account.
/// Online accounts have none: theirs are on the server.
abstract interface class AccountDetailsPort {
  Future<StoredAccountDetails?> read(String userId);

  /// Creates or replaces [userId]'s entry.
  Future<void> save(String userId, StoredAccountDetails details);

  /// Creates [userId]'s entry unless it has one, which is newer and stays.
  Future<void> addIfAbsent(String userId, StoredAccountDetails details);

  Future<void> delete(String userId);
}
