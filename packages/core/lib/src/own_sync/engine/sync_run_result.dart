import 'package:meta/meta.dart';

import '../status/scope_status.dart';

/// How a run ended. Holds no health data and is safe to log.
@immutable
class SyncRunResult {
  const SyncRunResult({
    required this.state,
    this.scopes = const [],
    this.unknownProfiles = const [],
    this.hasNews = false,
    this.hasRead = false,
    this.syncedAt,
    this.error,
  });

  /// What most needs attention.
  final OwnSyncState state;

  /// Each kind of each profile that syncs in this cloud, and those another
  /// phone turned off.
  final List<ScopeStatus> scopes;

  /// Family profiles in the cloud that may be ones this phone already has:
  /// "Same person?" has to be answered (`OwnSyncEngine.linkProfile`,
  /// `OwnSyncEngine.addProfile`).
  final List<String> unknownProfiles;

  /// Whether something from the cloud may have changed this phone's data, so
  /// the screens have to read it again.
  final bool hasNews;

  /// Whether everything in the cloud was read and taken in. A cloud that is
  /// full may still have been.
  final bool hasRead;

  /// By the cloud's clock; null unless all is synced.
  final DateTime? syncedAt;

  /// The kind of an unexpected error, for the logs. Never its message: a
  /// database error quotes the values it was given.
  final Type? error;

  @override
  String toString() => 'SyncRunResult(${state.name}${error == null ? '' : ', $error'})';

  /// The same, when an earlier run of the same round brought something.
  SyncRunResult withNews() => SyncRunResult(
        state: state,
        scopes: scopes,
        unknownProfiles: unknownProfiles,
        hasNews: true,
        hasRead: hasRead,
        syncedAt: syncedAt,
        error: error,
      );
}
