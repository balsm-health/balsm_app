import 'package:core/core.dart';
import 'package:core/own_sync.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'own_sync_controller.dart';

/// How long a phone may go without a sync before the patient is told that
/// doses may be missing.
const Duration kDosesKnownFor = Duration(hours: 1);

/// Set when the active profile's doses sync and this phone has not synced them
/// for over an hour, so it may not know of one that was taken: when it last
/// did, or never. Null when there is nothing to say.
// ignore: specify_nonobvious_property_types, the provider's type is not exported
final staleDosesProvider = Provider.autoDispose<({DateTime? syncedAt})?>((ref) {
  final sync = ref.watch(ownSyncProvider);
  final profile = ref.watch(currentProfileIdProvider)?.value;
  if (!sync.isAllowed || profile == null) return null;
  final cloudId = sync.profileIds[profile] ?? profile;
  bool isTheirs(String kind, String who) => kind == SyncKind.meds.name && who == cloudId;
  final clouds = sync.clouds.values.where(
    (c) => !const {OwnSyncState.off, OwnSyncState.needsAgreement}
        .contains(c.stateOf(isTheirs, isRunning: false, hasChanges: false)),
  );
  if (clouds.isEmpty) return null;
  if (clouds.any((c) => c.syncedAt == null)) return (syncedAt: null);
  // Another phone may use only one of the clouds: the one that is furthest
  // behind counts.
  final last = clouds.map((c) => c.syncedAt!).reduce((a, b) => a.isBefore(b) ? a : b);
  return DateTime.now().difference(last) > kDosesKnownFor ? (syncedAt: last) : null;
});
