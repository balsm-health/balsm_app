import 'package:core/core.dart';
import 'package:core/own_sync.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart';

import 'own_sync_controller.dart';
import 'own_sync_ports.dart';
import 'ui/own_sync_people.dart';

/// Where the vault file at a path is, when sync has something to say of it;
/// null when it has not: the file is here and in the cloud, or does not sync.
final FutureProviderFamily<FileStanding?, String> fileStandingProvider =
    FutureProvider.autoDispose.family<FileStanding?, String>((ref, path) async {
  final ports = ref.watch(ownSyncPortsProvider);
  final userId = ref.watch(currentUserIdProvider)?.value;
  if (ports == null || userId == null || path.isEmpty) return null;
  final isOn = ref.watch(ownSyncProvider.select((v) => v.isOn));
  // A file came or went, or a run ended.
  ref
    ..watch(ownSyncProvider.select((v) => v.runningIn))
    ..watch(dataRevisionProvider);
  final standing = await fileStandingOf(ref.watch(appDatabaseProvider), userId: userId, vault: ports.files, path: path);
  // Where nothing is sent any more, nothing is on its way out.
  if (isOn || standing == null) return standing;
  return standing.isHere ? null : FileStanding.notHere;
});

/// Where the file of a record is that came without one: on its way, or not
/// coming because nothing syncs here any more.
final Provider<FileStanding> fileToComeProvider = Provider.autoDispose(
  (ref) => ref.watch(ownSyncProvider.select((v) => v.isOn)) ? FileStanding.notHereYet : FileStanding.notHere,
);

/// Whose files, and of which kinds. Nobody named: everyone's.
@immutable
class OwnSyncFilesOf {
  OwnSyncFilesOf(Iterable<SyncKind> kinds, Iterable<OwnSyncPerson> people)
      : kinds = kinds.toSet(),
        profiles = people.map((p) => p.profile).toSet();

  final Set<SyncKind> kinds;
  final Set<String> profiles;

  @override
  bool operator ==(Object other) =>
      other is OwnSyncFilesOf && setEquals(other.kinds, kinds) && setEquals(other.profiles, profiles);

  @override
  int get hashCode => Object.hash(Object.hashAllUnordered(kinds), Object.hashAllUnordered(profiles));
}

/// How much of their files on this phone syncs.
final FutureProviderFamily<int, OwnSyncFilesOf> ownSyncFileBytesProvider =
    FutureProvider.autoDispose.family<int, OwnSyncFilesOf>((ref, of) async {
  final userId = ref.watch(currentUserIdProvider)?.value;
  if (userId == null) return 0;
  ref.watch(dataRevisionProvider);
  return syncFileBytes(
    ref.watch(appDatabaseProvider),
    userId: userId,
    vault: ref.watch(userFileStoreProvider),
    kinds: of.kinds,
    profiles: of.profiles,
  );
});

/// The clouds each record has reached, by the record's id.
final FutureProvider<Map<String, Set<String>>> recordCloudsProvider = FutureProvider.autoDispose((ref) async {
  final userId = ref.watch(currentUserIdProvider)?.value;
  if (userId == null || !ref.watch(ownSyncProvider.select((v) => v.isOn))) return const {};
  // A record was added or changed, or a run ended.
  ref
    ..watch(ownSyncProvider.select((v) => v.runningIn))
    ..watch(dataRevisionProvider);
  return recordClouds(ref.watch(appDatabaseProvider), userId: userId);
});

/// Whether the file at a path is on another phone only.
final ProviderFamily<bool, String> fileIsAwayProvider = Provider.autoDispose
    .family<bool, String>((ref, path) => ref.watch(fileStandingProvider(path)).value?.isHere == false);
