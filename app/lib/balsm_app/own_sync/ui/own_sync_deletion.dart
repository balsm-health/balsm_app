import 'package:core/core.dart';
import 'package:core/own_sync.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:records/records.dart';

import '../../app_state.dart';
import '../../storage_target.dart';
import '../../widgets/storage_locations.dart';
import '../own_sync_choices.dart';
import '../own_sync_controller.dart';
import '../own_sync_files.dart';
import 'own_sync_words.dart';

extension OwnSyncOfRecord on RecordType {
  /// The kind of data it is among where data is listed by kind.
  DataCategory get category => DataCategory.values.byName(syncKind.name);

  /// The kind of data a record of this type syncs with.
  SyncKind get syncKind => switch (this) {
        RecordType.lab => SyncKind.labs,
        RecordType.scan => SyncKind.scans,
        RecordType.report => SyncKind.reports,
      };
}

extension OwnSyncOfProfile on WidgetRef {
  /// The clouds [kind] of [profile] syncs to; without a profile, the
  /// patient's own. Switched off, nothing reaches the other phones.
  Set<StorageTarget> syncedClouds(SyncKind kind, HealthProfileId? profile) {
    final sync = watch(ownSyncProvider);
    if (!sync.isAllowed) return const {};
    final cloudId = sync.profileIds[profile?.value];
    final people = {cloudId ?? (profile == null ? SyncPolicy.selfProfile : profile.value)};
    return OwnSyncChoices(sync, profiles: people).cloudsOf(kind);
  }

  /// The clouds that have [record] as it is now, and not only will.
  Set<StorageTarget> placesOfRecord(RecordDocument record) {
    final reached = watch(recordCloudsProvider).value?[record.id.value] ?? const <String>{};
    return syncedClouds(record.type.syncKind, watch(currentProfileIdProvider))
        .where((c) => reached.contains(c.id))
        .toSet();
  }

  /// The clouds whose backup has [record] as it is now: made after its last
  /// change, and still this device's.
  Set<StorageTarget> backupsOfRecord(PatientAppState s, RecordDocument record) {
    final changedAt = record.history.events.map((e) => e.at).fold(record.createdAt, (a, b) => b.isAfter(a) ? b : a);
    bool has(SyncStatus status) => !backupStopsHere(status) && (status.lastSyncedAt?.isAfter(changedAt) ?? false);
    final (main, other) = (watch(syncStatusProvider), watch(secondBackupStatusProvider));
    if (!s.backup.active) return const {};
    return {
      if (has(main)) storageTargetFor(s.backup.target),
      if (s.backup.second case final second? when has(other)) storageTargetFor(second),
    };
  }

  /// "It also goes from your other phones and from Google Drive", for deleting
  /// something of a kind that syncs. Null when it does not.
  String? alsoDeletedBySync(PatientAppState s, SyncKind kind, HealthProfileId? profile) =>
      alsoDeletedAll(s, [kind], profile);

  /// The same for [count] things of several [kinds]. Each kind is named when
  /// they do not all sync alike.
  String? alsoDeletedAll(PatientAppState s, Iterable<SyncKind> kinds, HealthProfileId? profile, {int count = 1}) {
    final t = s.strings.own_sync;
    final places = Map.fromEntries(
      kinds.toSet().map((k) => MapEntry(k, s.cloudNames(syncedClouds(k, profile)))),
    );
    final names = places.values.toSet();
    if (names.length == 1) {
      return switch (names.single) {
        null => null,
        final clouds => count == 1 ? t.del_also(clouds) : t.del_also_n(clouds),
      };
    }
    String called(SyncKind kind) => DataCategory.values.firstWhere((c) => c.name == kind.name).label(s.strings.storage);
    return places.entries
        .map(
          (p) => switch (p.value) {
            null => null,
            final clouds => t.del_also_kind(called(p.key), clouds),
          },
        )
        .nonNulls
        .join(' ');
  }
}
