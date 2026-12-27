import 'package:core/core.dart';
import 'package:core/own_sync.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app_state.dart';
import '../own_sync_choices.dart';
import '../own_sync_controller.dart';
import 'own_sync_words.dart';

/// "It also goes from your other phones and from Google Drive", for deleting
/// something of a kind that syncs. Null when it does not.
extension OwnSyncDeletion on WidgetRef {
  String? alsoDeletedBySync(PatientAppState s, SyncKind kind, HealthProfileId? profile) {
    final sync = watch(ownSyncProvider);
    // Switched off, nothing reaches the other phones.
    if (!sync.isAllowed) return null;
    final cloudId = sync.profileIds[profile?.value];
    // Without a profile it is the patient's own.
    final people = {cloudId ?? (profile == null ? SyncPolicy.selfProfile : profile.value)};
    final cloud = OwnSyncChoices(sync, profiles: people).cloudsOf(kind).firstOrNull;
    return cloud == null ? null : s.strings.own_sync.del_also(s.cloudName(cloud));
  }
}
