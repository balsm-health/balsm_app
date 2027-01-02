import 'package:collection/collection.dart';
import 'package:drift/drift.dart';

import '../../data_source/file_store.dart';
import '../../data_source/vault_references.dart';
import '../crypto/sync_keys.dart';
import '../track/file_refs.dart';
import 'in_turn.dart';

/// What a file goes by in the cloud: the same for the same content, so it is
/// there once, however many records have it.
Future<String> fileTagOf(SyncKeys keys, String hash) => keys.tagOf('file|$hash');

/// Which files of an account's records are on this phone, and which are not.
class FilePresence {
  FilePresence(this._db, this._userId, this._vault) : _refs = FileRefs(_db, _userId);

  final GeneratedDatabase _db;
  final String _userId;
  final UserFileStore _vault;
  final FileRefs _refs;

  /// By content, as far as the file is there and can be read.
  Future<Map<String, List<FileRef>>> here() async {
    final names = (await _vault.listAll()).where((f) => f.owner == _userId).map((f) => f.fileName).toSet();
    return (await _refs.read())
        .values
        .where((r) => names.contains(vaultFileName(r.path)) && r.problem != FileProblem.unreadableHere)
        .groupListsBy((r) => r.hash);
  }

  /// What rows name and is not on this phone, given what is [here].
  Future<List<FileRef>> lacking(Map<String, List<FileRef>> here) async {
    final inUse = await vaultFilesInUse(_db);
    return (await _refs.read())
        .values
        .where((r) => inUse.contains(vaultFileName(r.path)))
        .whereNot((r) => here[r.hash]?.any((h) => h.path == r.path) ?? false)
        .toList();
  }

  /// The contents that rows here name and only a cloud can still give: the
  /// tags of [there] say what it has. One that came damaged is no copy.
  Future<Map<String, FileRef>> onlyIn(Set<String> there, SyncKeys keys) async {
    if (there.isEmpty) return const {};
    final here = await this.here();
    final missing = (await lacking(here)).where((r) => !here.containsKey(r.hash)).groupListsBy((r) => r.hash);
    final whole = missing.values.where((same) => same.every((r) => r.problem != FileProblem.damagedThere));
    final tagged = await inTurn(whole, (same) async => MapEntry(await fileTagOf(keys, same.first.hash), same.first));
    return Map.fromEntries(tagged.where((t) => there.contains(t.key)));
  }
}
