import 'dart:convert';

import 'package:cryptography/dart.dart';
import 'package:drift/drift.dart';
import 'package:meta/meta.dart';

import '../../data_source/vault_references.dart';
import '../merge/item_state.dart';
import '../model/sync_entity.dart';

/// Why a file is not to be had, as `own_sync_file` keeps it.
enum FileProblem {
  /// It is on this phone, and cannot be read.
  unreadableHere(1),

  /// What the cloud gave is not the file.
  damagedThere(2),

  /// It is not here, and the only cloud there is does not have it.
  nowhere(3);

  const FileProblem(this.stored);
  final int stored;
}

/// What a path of this phone stands for: a content, wherever it is.
@immutable
class FileRef {
  const FileRef({required this.path, required this.hash, required this.size, required this.name, this.problem});

  final String path;

  /// SHA-256 of the content.
  final String hash;
  final int size;

  /// What the patient knows the file as. Encrypted like everything else.
  final String name;
  final FileProblem? problem;

  /// What the item says of it in the cloud.
  Map<String, Object?> get sent => {'hash': hash, 'size': size, 'name': name};
}

/// Files larger than this do not sync: they pass through the phone's memory
/// whole when they are encrypted, several times over, and a phone that runs
/// out of it ends Balsm.
const int kSyncFileLimit = kSyncFileLimitMb * 1024 * 1024;

/// The same, for the texts that say it.
const int kSyncFileLimitMb = 25;

/// `own_sync_file`: which content each file path of an account's records
/// stands for, whether the file is on this phone yet or not.
class FileRefs {
  const FileRefs(this._db, this._userId);

  final GeneratedDatabase _db;
  final String _userId;

  /// By path; only [paths] when given.
  Future<Map<String, FileRef>> read({Iterable<String>? paths}) async => Map.fromEntries(
        (await _db.customSelect(
          'SELECT path, hash, size, name, problem FROM own_sync_file WHERE user_id = ?'
          '${paths == null ? '' : ' AND path IN (SELECT value FROM json_each(?))'}',
          variables: [Variable.withString(_userId), if (paths != null) Variable.withString(jsonEncode(paths.toList()))],
        ).get())
            .map(
          (r) => MapEntry(
            r.read<String>('path'),
            FileRef(
              path: r.read<String>('path'),
              hash: r.read<String>('hash'),
              size: r.read<int>('size'),
              name: r.read<String>('name'),
              problem: FileProblem.values.where((p) => p.stored == r.read<int>('problem')).firstOrNull,
            ),
          ),
        ),
      );

  Future<void> keep(FileRef ref) => _db.customStatement(
        'INSERT OR REPLACE INTO own_sync_file (user_id, path, hash, size, name) VALUES (?, ?, ?, ?, ?)',
        [_userId, ref.path, ref.hash, ref.size, ref.name],
      );

  Future<void> setProblem(String path, FileProblem? problem, {DateTime? at}) => _db.customStatement(
        'UPDATE own_sync_file SET problem = ?, tried_at = ? WHERE user_id = ? AND path = ?',
        [problem?.stored ?? 0, at?.millisecondsSinceEpoch ?? 0, _userId, path],
      );

  /// Notes that the files [hashes], and no others, still have to be sent to
  /// [cloud].
  Future<void> setWaiting(String cloud, Iterable<String> hashes) => _db.transaction(() async {
        await _db.customStatement('DELETE FROM own_sync_waiting WHERE user_id = ? AND cloud = ?', [_userId, cloud]);
        await _db.customStatement(
          'INSERT INTO own_sync_waiting (user_id, cloud, hash) SELECT ?, ?, value FROM json_each(?)',
          [_userId, cloud, jsonEncode(hashes.toList())],
        );
      });

  /// Notes which of the files that are not here ([lacking]) are in no cloud.
  Future<void> setNowhere(Iterable<FileRef> lacking, {required bool Function(FileRef ref) isThere}) => Future.forEach(
        lacking.where((r) => isThere(r) == (r.problem == FileProblem.nowhere)),
        (r) => setProblem(r.path, isThere(r) ? null : FileProblem.nowhere),
      );

  Future<bool> isWaiting(String hash) async => (await _db.customSelect(
        'SELECT 1 FROM own_sync_waiting WHERE user_id = ? AND hash = ?',
        variables: [Variable.withString(_userId), Variable.withString(hash)],
      ).get())
          .isNotEmpty;

  Future<void> forget(String path) =>
      _db.customStatement('DELETE FROM own_sync_file WHERE user_id = ? AND path = ?', [_userId, path]);

  /// Those that failed so short a time ago that trying again is not worth it.
  Future<Set<String>> triedSince(DateTime time) async => (await _db.customSelect(
        'SELECT path FROM own_sync_file WHERE user_id = ? AND tried_at > ?',
        variables: [Variable.withString(_userId), Variable.withInt(time.millisecondsSinceEpoch)],
      ).get())
          .map((r) => r.read<String>('path'))
          .toSet();

  /// Notes that the file at [path] is about to be taken into memory whole.
  /// False when Balsm was ended in the middle of that less than [rest] ago:
  /// it might be again, at every start.
  Future<bool> begin(String path, {required DateTime now, required Duration rest}) async {
    if (await isResting(path, now: now, rest: rest)) return false;
    await _db.customStatement(
      'INSERT OR REPLACE INTO own_sync_attempt (user_id, path, at) VALUES (?, ?, ?)',
      [_userId, path, now.millisecondsSinceEpoch],
    );
    return true;
  }

  Future<bool> isResting(String path, {required DateTime now, required Duration rest}) async =>
      switch (await _endedAt(path)) { null => false, final at => now.difference(at).abs() < rest };

  /// The attempt at [path] came to an end, whichever.
  Future<void> finish(String path) =>
      _db.customStatement('DELETE FROM own_sync_attempt WHERE user_id = ? AND path = ?', [_userId, path]);

  /// What is under way when a run begins never came to an end.
  Future<void> noteEnded() =>
      _db.customStatement('UPDATE own_sync_attempt SET is_ended = 1 WHERE user_id = ?', [_userId]);

  /// Whether Balsm was ended in the middle of the last attempt at [path].
  Future<bool> wasEnded(String path) async => await _endedAt(path) != null;

  Future<DateTime?> _endedAt(String path) async {
    final row = await _db.customSelect(
      'SELECT at FROM own_sync_attempt WHERE user_id = ? AND path = ? AND is_ended = 1',
      variables: [Variable.withString(_userId), Variable.withString(path)],
    ).getSingleOrNull();
    return row == null ? null : DateTime.fromMillisecondsSinceEpoch(row.read<int>('at'));
  }

  /// In place of the hash of a file that is too large to be read for it. The
  /// same for the same file on a phone restored from a backup.
  static String nameOfLarge(String path, int size) => hashOf(utf8.encode('large|${vaultFileName(path)}|$size'));

  /// What [row] says of its file: null when that is not known yet, because
  /// the file was not read so far.
  static Values? valueOf(SyncGroup group, Map<String, Object?> row, Map<String, FileRef> refs) {
    final path = row[group.fileColumn] as String?;
    if (path == null || path.isEmpty) return const {SyncGroup.file: null, SyncGroup.text: null};
    if (!group.isFile(row)) return {SyncGroup.file: null, SyncGroup.text: path};
    final ref = refs[path];
    return ref == null ? null : {SyncGroup.file: ref.sent, SyncGroup.text: null};
  }

  /// What the file column of a row says when its item has [value]. [current]
  /// is what it says now, and stays when it stands for the same content. Else
  /// the row gets a path of its own at once; the file follows. [isFile]:
  /// whether the row has a file there, and not a link.
  ///
  /// Throws [FormatException] for what is neither: a path is only ever made
  /// here, never taken from elsewhere.
  Future<String?> place(String itemId, Values value, {required String? current, required bool isFile}) async {
    final ref = _refIn(value, path: '');
    if (ref == null) {
      return switch ((value[SyncGroup.file], value[SyncGroup.text])) {
        (null, null) => null,
        (null, final String link) when !isFile => link,
        _ => throw const FormatException('neither a file nor a link'),
      };
    }
    final here = current == null ? null : (await read(paths: [current]))[current];
    final path = here?.hash == ref.hash ? current! : _pathFor(itemId, ref);
    if (here?.path != path || here?.name != ref.name) {
      await _db.customStatement(
        'INSERT INTO own_sync_file (user_id, path, hash, size, name) VALUES (?, ?, ?, ?, ?) '
        'ON CONFLICT (user_id, path) DO UPDATE SET name = excluded.name',
        [_userId, path, ref.hash, ref.size, ref.name],
      );
    }
    return path;
  }

  /// The file an item's value names; null for none, or a link.
  static FileRef? _refIn(Values? value, {required String path}) => switch (value?[SyncGroup.file]) {
        {'hash': final String hash, 'size': final int size, 'name': final String name} =>
          FileRef(path: path, hash: hash, size: size, name: name),
        _ => null,
      };

  static ({String hash, int size})? namedBy(Values? value) => switch (_refIn(value, path: '')) {
        final ref? => (hash: ref.hash, size: ref.size),
        null => null,
      };

  /// The same for the same item and content, and different for all others.
  String _pathFor(String itemId, FileRef ref) {
    final id = hashOf(utf8.encode('$itemId|${ref.hash}'));
    final unique = [(0, 8), (8, 12), (12, 16), (16, 20), (20, 32)].map((p) => id.substring(p.$1, p.$2)).join('-');
    return '$_userId/${uniqueVaultName(unique, ref.name)}.enc';
  }

  static String hashOf(List<int> bytes) =>
      const DartSha256().hashSync(bytes).bytes.map((b) => b.toRadixString(16).padLeft(2, '0')).join();
}
