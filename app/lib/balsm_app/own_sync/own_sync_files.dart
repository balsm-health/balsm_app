import 'package:core/core.dart';
import 'package:core/own_sync.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart';

import 'own_sync_controller.dart';
import 'own_sync_ports.dart';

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
  return isOn || standing?.isHere != true ? standing : null;
});

/// Whether the file at a path is on another phone only.
final ProviderFamily<bool, String> fileIsAwayProvider = Provider.autoDispose
    .family<bool, String>((ref, path) => ref.watch(fileStandingProvider(path)).value?.isHere == false);
