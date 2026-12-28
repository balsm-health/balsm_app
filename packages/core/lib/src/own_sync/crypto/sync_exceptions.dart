/// An object in the cloud could not be opened: damaged, swapped with another
/// one, or written with another key. Carries no detail on purpose.
class SyncObjectException implements Exception {
  const SyncObjectException();
  @override
  String toString() => 'SyncObjectException';
}

/// The synced copy was written by a newer app version in a way this one must
/// not touch. Nothing is written.
class SyncTooNewException implements Exception {
  const SyncTooNewException();
  @override
  String toString() => 'SyncTooNewException';
}

/// The password, recovery key or stored key does not open the synced copy.
class SyncWrongKeyException implements Exception {
  const SyncWrongKeyException();
  @override
  String toString() => 'SyncWrongKeyException';
}

/// The code of the other phone opens nothing: it was used, is too old, or was
/// mistyped. Which of them is not known.
class SyncJoinCodeException implements Exception {
  const SyncJoinCodeException();
  @override
  String toString() => 'SyncJoinCodeException';
}

/// The code was the right one, but what it opens is no longer in the cloud: it
/// was taken back, or the connection broke just when this phone used it up.
/// Only a new code helps.
class SyncJoinOfferGoneException extends SyncJoinCodeException {
  const SyncJoinOfferGoneException();
  @override
  String toString() => 'SyncJoinOfferGoneException';
}
