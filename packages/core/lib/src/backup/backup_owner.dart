import '../secure_storage/secure_storage_wrapper.dart';

/// Which account this phone's backup belongs to. Several people can sign in
/// on one phone, one after another; its one backup is only ever one's.
class BackupOwner {
  BackupOwner(this._local);

  static const storageKey = 'balsm.backup.account';

  final SecureStorageWrapper _local;

  /// The account's id; null when none was recorded yet.
  Future<String?> read() async {
    final id = await _local.readToken(storageKey);
    return id == null || id.isEmpty ? null : id;
  }

  Future<void> bind(String id) => _local.writeToken(storageKey, id);

  /// Whether the backup is another account's than [current]; false while
  /// either is unknown (e.g. nobody is signed in).
  Future<bool> isOthers(String? current) async {
    final owner = await read();
    return owner != null && current != null && current.isNotEmpty && owner != current;
  }

  /// The same person's account has a new id: the backup stays theirs.
  Future<void> moved({required String from, required String to}) async {
    if (await read() == from) await bind(to);
  }
}
