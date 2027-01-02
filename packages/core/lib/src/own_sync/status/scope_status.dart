import 'package:meta/meta.dart';

/// What one kind of one profile is doing in one cloud, from the state that
/// most needs the patient's attention to the least (spec section 9). The
/// order is what [ScopeStatus.mostUrgent] picks by.
enum OwnSyncState {
  needsPassword,
  appTooOld,
  copyGone,
  pausedDeletions,
  pausedAccount,
  needsAgreement,
  signedOut,
  otherAccount,

  /// Not in this account. Which one it was in was never kept, so it may be in
  /// another, or deleted.
  notFoundHere,
  notAnswering,
  cloudFull,

  /// This phone has no room left for what arrives.
  phoneFull,
  failed,
  waitingToRemove,
  offline,
  waitingForWifi,
  turnedOffElsewhere,

  /// Up to date, but for something that arrived and that this phone could not
  /// store. It is kept, passed on, and tried again.
  someNotStored,
  notSyncedYet,
  syncing,

  /// The items are the same here and there; files are still to be sent.
  filesUploading,

  /// The same, but for files that are not on this phone yet.
  filesNotHere,
  synced,
  off,
}

/// The state of one scope. No health data: for the screens to put in words.
@immutable
class ScopeStatus {
  const ScopeStatus({
    required this.cloud,
    required this.kind,
    required this.profile,
    required this.state,
  });

  final String cloud;
  final String kind;
  final String profile;
  final OwnSyncState state;

  /// The one a row covering several profiles or clouds shows, and names.
  /// "Synced" only when all that sync are, and "off" only when none does.
  static ScopeStatus? mostUrgent(Iterable<ScopeStatus> all) =>
      all.isEmpty ? null : all.reduce((a, b) => b.state.index < a.state.index ? b : a);
}
