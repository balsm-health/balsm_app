import 'package:flutter_riverpod/legacy.dart';

enum SyncState {
  /// Nothing pending; never synced or freshly reset.
  idle,

  /// Snapshot/encrypt/upload in progress.
  syncing,

  /// Last upload succeeded.
  synced,

  /// Upload failed because the device is offline; will retry on reconnect.
  offline,

  /// Upload failed for another reason.
  error,

  /// The cloud store is full; not retried until the next trigger.
  quotaFull,

  /// Another phone now writes this backup; this one stopped backing up.
  ownedElsewhere,

  /// A password must be set before this backup can be written.
  needsPassword,

  /// Too little space on this phone for the database snapshot; the message
  /// carries the bytes needed.
  lowSpace,

  /// Automatic and manual backups are paused (e.g. the phone's data was
  /// removed, so a run would overwrite the cloud copy with nothing).
  paused,
}

class SyncStatus {
  const SyncStatus({this.state = SyncState.idle, this.lastSyncedAt, this.message});

  final SyncState state;
  final DateTime? lastSyncedAt;
  final String? message;

  /// How old a last success may get before the UI warns.
  static const staleAfter = Duration(days: 7);

  /// The last successful backup is more than [staleAfter] old.
  bool get stale => lastSyncedAt != null && DateTime.now().difference(lastSyncedAt!) > staleAfter;

  SyncStatus copyWith({SyncState? state, DateTime? lastSyncedAt, String? message}) => SyncStatus(
        state: state ?? this.state,
        lastSyncedAt: lastSyncedAt ?? this.lastSyncedAt,
        message: message,
      );
}

/// Reactive sync status the UI watches to show "Synced · 2m ago" / "Local
/// only" / "Syncing…" / "Offline — will sync".
class SyncStatusNotifier extends StateNotifier<SyncStatus> {
  SyncStatusNotifier() : super(const SyncStatus());

  void set(SyncState s, {DateTime? lastSyncedAt, String? message}) =>
      state = state.copyWith(state: s, lastSyncedAt: lastSyncedAt, message: message);

  /// The status right now; set it back after a run that did nothing.
  SyncStatus get current => state;
  set current(SyncStatus s) => state = s;
}

/// How the second backup stands ("Also back up here").
final secondBackupStatusProvider = StateNotifierProvider<SyncStatusNotifier, SyncStatus>((ref) => SyncStatusNotifier());

final syncStatusProvider = StateNotifierProvider<SyncStatusNotifier, SyncStatus>((ref) => SyncStatusNotifier());
