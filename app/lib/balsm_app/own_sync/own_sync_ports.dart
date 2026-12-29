import 'dart:convert';
import 'dart:io';

import 'package:core/core.dart';
import 'package:core/own_sync.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../storage_target.dart';

/// A connection to one of the patient's clouds, for one piece of work.
typedef OwnSyncStore = ({SyncStore store, Future<void> Function() close});

/// What own-cloud sync needs from the phone. Bound at start-up, and by the
/// background task; tests bind a pretend cloud.
@immutable
class OwnSyncPorts {
  const OwnSyncPorts({
    required this.openStore,
    required this.connect,
    required this.vault,
    required this.files,
    required this.fileTemp,
    required this.tokens,
    required this.prefs,
    required this.lock,
    required this.isRestoring,
    required this.mayUseNetwork,
    this.onSwitched = _nothing,
    this.extraTime = _none,
    this.now = DateTime.now,
  });

  /// Never asks the patient anything: it uses the permission they gave.
  final OwnSyncStore Function(StorageTarget cloud) openStore;

  /// Asks the patient for access to `cloud`; false when they said no.
  /// `otherAccount`: they are to choose the account again.
  final Future<bool> Function(StorageTarget cloud, {bool otherAccount}) connect;
  final SyncKeyVault vault;

  /// The encrypted files of the records.
  final UserFileStore files;

  /// Where files on their way to or from a cloud lie, encrypted for it. The
  /// phone may empty it.
  final Directory fileTemp;

  SyncFilePlace get filePlace => SyncFilePlace(vault: files, temp: fileTemp);
  final SecureStorageWrapper tokens;
  final OwnSyncPrefs prefs;

  /// Held while anything is sent or received, by the app or the background
  /// task. A restore waits for it.
  final BackupRunLock Function() lock;

  /// A restore is not settled: its account is still to be set up.
  final Future<bool> Function() isRestoring;

  /// Whether this is Wi-Fi, or the patient allows mobile data.
  final Future<bool> Function() mayUseNetwork;

  /// Sync was turned on or off here: the background task depends on it.
  final Future<void> Function() onSwitched;

  /// Asks iOS for time to finish; gives back how to return it.
  final Future<void Function()> Function() extraTime;
  final DateTime Function() now;

  /// The tag of the account that last used the copy [setId] here.
  Future<String?> ownerOf(String setId) => tokens.readToken('$ownerEntry$setId');
  static const ownerEntry = 'balsm.own_sync.owner.';

  static Future<void> _nothing() async {}
  static Future<void Function()> _none() async => () {};
}

/// Null where sync cannot run at all (the web).
final ownSyncPortsProvider = Provider<OwnSyncPorts?>((_) => null);

/// What sync remembers outside the database, because writing there would make
/// the backup run.
class OwnSyncPrefs extends ModulePreferences {
  const OwnSyncPrefs(super.kv) : super(namespace: 'ownSync');

  /// Whether the background task has anything to sync.
  Future<bool> isOn() async => await read<bool>('on') ?? false;
  Future<void> setOn(bool value) => write('on', value);

  /// "Add new profiles automatically", for clouds set up from here on.
  Future<bool> addsNewProfiles() async => await read<bool>('newProfiles') ?? true;
  Future<void> setAddsNewProfiles(bool value) => write('newProfiles', value);

  /// When the copy [setId] was last the same here and there, and whether its
  /// choices were changed since.
  Future<({DateTime? at, bool isDue})> synced(String setId) async {
    final saved = jsonDecode(await read<String>('synced.$setId') ?? '{}') as Map<String, Object?>;
    return (at: DateTime.tryParse(saved['at'] as String? ?? ''), isDue: saved['due'] as bool? ?? false);
  }

  Future<void> setSynced(String setId, DateTime at) => _keep(setId, at, isDue: false);

  Future<void> setDue(String setId) async => _keep(setId, (await synced(setId)).at, isDue: true);

  Future<void> _keep(String setId, DateTime? at, {required bool isDue}) =>
      write('synced.$setId', jsonEncode({'at': at?.toUtc().toIso8601String(), 'due': isDue}));

  /// The patient was shown what is in the copy [setId].
  Future<bool> isSeen(String setId) async => await read<bool>('seen.$setId') ?? false;
  Future<void> setSeen(String setId) => write('seen.$setId', true);

  /// The copy [setId] was made elsewhere, not on this phone.
  Future<bool> isJoined(String setId) async => await read<bool>('joined.$setId') ?? false;
  Future<void> setJoined(String setId) => write('joined.$setId', true);

  /// Medicines of the same name that the patient wants to keep, by their ids
  /// and never by the name.
  Future<Set<String>> sameKept() async => (await read<String>('sameKept') ?? '').split(' ').toSet()..remove('');
  Future<void> keepSame(String ids) async => write('sameKept', {...await sameKept(), ids}.join(' '));

  /// When files no record uses were last looked for.
  Future<DateTime?> tidiedAt() async => DateTime.tryParse(await read<String>('tidied') ?? '');
  Future<void> setTidied(DateTime at) => write('tidied', at.toUtc().toIso8601String());

  Future<void> forget(String setId) => Future.forEach(const ['synced', 'seen', 'joined'], (k) => remove('$k.$setId'));
}
