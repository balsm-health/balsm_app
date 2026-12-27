import 'package:meta/meta.dart';

import '../status/scope_status.dart';

/// How a run ended. Holds no health data and is safe to log.
@immutable
class SyncRunResult {
  const SyncRunResult({required this.state, this.scopes = const [], this.unknownProfiles = const [], this.syncedAt});

  /// What most needs attention.
  final SyncState state;

  /// Each kind of each profile that syncs in this cloud, and those another
  /// phone turned off.
  final List<ScopeStatus> scopes;

  /// Family profiles in the cloud that may be ones this phone already has:
  /// "Same person?" has to be answered (`OwnSyncEngine.linkProfile`,
  /// `OwnSyncEngine.addProfile`).
  final List<String> unknownProfiles;

  /// By the cloud's clock; null unless all is synced.
  final DateTime? syncedAt;

  @override
  String toString() => 'SyncRunResult(${state.name})';
}
