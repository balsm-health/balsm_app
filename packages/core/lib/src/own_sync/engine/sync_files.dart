import 'dart:io';

import 'package:collection/collection.dart';
import 'package:drift/drift.dart';
import 'package:flutter/foundation.dart';

import '../../data_source/file_store.dart';
import '../../data_source/storage_exceptions.dart';
import '../../data_source/vault_references.dart';
import '../../domain/value_objects/user_id.dart';
import '../crypto/sync_exceptions.dart';
import '../crypto/sync_file_seal.dart';
import '../crypto/sync_keys.dart';
import '../model/sync_entity.dart';
import '../model/sync_table_map.dart';
import '../store/sync_store.dart';
import '../track/change_capture.dart';
import '../track/file_refs.dart';
import '../track/item_states.dart';
import 'cloud_objects.dart';
import 'file_presence.dart';
import 'in_turn.dart';
import 'sync_watch.dart';

/// Where the files of the records are on this phone.
@immutable
class SyncFilePlace {
  const SyncFilePlace({required this.vault, required this.temp});

  /// The encrypted store. A file that arrives is kept like one added here.
  final UserFileStore vault;

  /// For what is on its way, encrypted. Its content may be lost at any time.
  final Directory temp;
}

/// A file that items of the copy name.
@immutable
class WantedFile {
  const WantedFile({required this.hash, required this.size, required this.tag, required this.scopes});

  final String hash;
  final int size;

  /// What it goes by in the cloud: the same for the same content, so it is
  /// there once, however many records have it.
  final String tag;

  /// The kinds of profiles it belongs to.
  final Set<KindOfProfile> scopes;

  bool get isTooLarge => size > kSyncFileLimit;
}

/// The files of one synced copy: sends those that only this phone has,
/// fetches those it lacks, and removes those that no record names any more.
class SyncFiles {
  SyncFiles(
    this._db,
    this._userId,
    this._place, {
    required String cloud,
    required SyncStore store,
    required SyncKeys keys,
    required CloudObjects objects,
    required DateTime Function() now,
    required SyncWatch watch,
    required Future<bool> Function() mayTransfer,
  })  : _cloud = cloud,
        _store = store,
        _keys = keys,
        _objects = objects,
        _now = now,
        _watch = watch,
        _mayTransfer = mayTransfer,
        _refs = FileRefs(_db, _userId),
        _presence = FilePresence(_db, _userId, _place.vault);

  final GeneratedDatabase _db;
  final String _userId;
  final SyncFilePlace _place;
  final String _cloud;
  final SyncStore _store;
  final SyncKeys _keys;
  final CloudObjects _objects;
  final DateTime Function() _now;
  final SyncWatch _watch;

  /// Asked before every file: Wi-Fi may be gone since the run began.
  final Future<bool> Function() _mayTransfer;
  final FileRefs _refs;
  final FilePresence _presence;

  late final SyncFileSeal _seal = SyncFileSeal(_keys);
  UserId get _owner => UserId.value(_userId);

  /// In place of a fingerprint in `own_sync_object`: this one is a file.
  static const _isFile = 'file';

  /// How soon a file that failed is tried again.
  static const _patience = Duration(hours: 1);

  /// From this size on a file could be what a phone ends Balsm for.
  static const int _heavyFrom = 1024 * 1024;

  /// How long a file waits after Balsm was ended in the middle of it.
  static const _rest = Duration(days: 1);

  /// A file nothing explains may belong to an item another phone has not sent
  /// yet. After this long it belongs to none.
  static const orphanedAfter = Duration(days: 7);

  // What is there.

  /// Notes which content the files of [kinds] have that were never looked at.
  /// One that cannot be read says nothing about its item, and is tried again.
  Future<void> learn(Set<String> kinds) async {
    await _refs.noteEnded();
    final unknown = await inTurn(kSyncEntities.where((e) => e.fileGroup != null), (e) async {
      final column = e.fileGroup!.fileColumn;
      final rows = await _db.customSelect(
        "SELECT t.* FROM ${e.table} t WHERE COALESCE(t.$column, '') <> '' AND ${e.isOwnSql} "
        'AND t.$column NOT IN (SELECT path FROM own_sync_file WHERE user_id = ?) '
        '${e.removal == RowRemoval.markDeletedAt ? 'AND t.deleted_at IS NULL' : ''}',
        variables: [Variable.withString(_userId), Variable.withString(_userId)],
      ).get();
      return rows
          .where((r) => e.fileGroup!.isFile(r.data) && kinds.contains(e.kindOf(r.data).name))
          .map((r) => (table: e.table, id: r.read<String>('id'), path: r.read<String>(column!)));
    });
    await Future.forEach(unknown.expand((u) => u), (row) async {
      await _watch.pause();
      final size = await _sizeOf(row.path);
      final hash = switch (size) {
        null => null,
        > kSyncFileLimit => FileRefs.nameOfLarge(row.path, size),
        _ => await _whole(
            row.path,
            size,
            () async => switch (await _read(row.path)) {
              null => null,
              final bytes => await _hashOf(bytes),
            },
          ),
      };
      if (size == null || hash == null) return;
      await _db.transaction(() async {
        await _refs.keep(
          FileRef(path: row.path, hash: hash, size: size, name: vaultDisplayName(row.path)),
        );
        await _db.customStatement(
          'INSERT OR IGNORE INTO own_sync_dirty (tbl, item_id, at) VALUES (?, ?, ?)',
          [row.table, row.id, ChangeCapture.timeUnknown],
        );
      });
    });
  }

  /// Does [body], which takes a file of [size] into memory whole. Null when
  /// Balsm was ended in the middle of that not long ago ([FileRefs.begin]).
  Future<T?> _whole<T>(String path, int size, Future<T?> Function() body) async {
    if (size < _heavyFrom) return body();
    if (!await _refs.begin(path, now: _now(), rest: _rest)) return null;
    try {
      return await body();
    } finally {
      await _refs.finish(path);
    }
  }

  /// Null when it is not there, or [path] names no file of the store.
  Future<int?> _sizeOf(String path) async {
    try {
      return await _place.vault.sizeOf(path, scope: _owner);
    } on StorageException {
      return null;
    }
  }

  /// Null when it is not there, or cannot be decrypted.
  Future<Uint8List?> _read(String path) async {
    try {
      return await _place.vault.read(path, scope: _owner);
    } on StorageException {
      return null;
    }
  }

  static Future<String> _hashOf(Uint8List bytes) async =>
      bytes.length < 256 * 1024 ? FileRefs.hashOf(bytes) : compute(FileRefs.hashOf, bytes);

  /// Every file that items in [scopes] name, those that wait here or are in
  /// question between two phones included.
  Future<List<WantedFile>> wanted(Set<KindOfProfile> scopes) async {
    final named = (await ItemStates(_db, _userId).filesNamedIn(scopes)).groupListsBy((n) => n.hash);
    return inTurn(
      named.entries,
      (n) async => WantedFile(
        hash: n.key,
        size: n.value.first.size,
        tag: await fileTagOf(_keys, n.key),
        scopes: n.value.map((v) => v.scope).toSet(),
      ),
    );
  }

  /// The files that rows here name and only this cloud can still give, by tag:
  /// whatever became of the record's kind, they stay until they are here.
  Future<Map<String, FileRef>> onlyThere() async =>
      _presence.onlyIn((await _objects.all()).map((o) => o.tag).toSet(), _keys);

  // Sending.

  /// Those of [wanted] that are here and not in the cloud. An item must not
  /// name one of them there yet.
  Future<List<WantedFile>> toSend(List<WantedFile> wanted) async {
    final here = await _presence.here();
    final there = (await _objects.all()).map((o) => o.tag).toSet();
    final waiting = wanted
        .where((w) => !w.isTooLarge && here.containsKey(w.hash) && !there.contains(w.tag))
        .sortedBy<num>((w) => w.size);
    await _refs.setWaiting(_cloud, waiting.map((w) => w.hash));
    return waiting;
  }

  /// Sends [files], small ones first. Carries on with one that broke off. One
  /// that the cloud refuses does not hold up the others.
  Future<void> send(List<WantedFile> files) => Future.forEach(files.indexed, (f) async {
        final (index, file) = f;
        await _watch.report(SyncStep.sendingFiles, index, files.length);
        if (!await _mayTransfer()) return;
        try {
          await _send(file);
        } on SyncStoreFailedException {
          // At the next run.
        }
      });

  Future<void> _send(WantedFile file) async {
    final path = (await _presence.here())[file.hash]!.first.path;
    final begun = await _begun(file.tag);
    final name = begun?.name ?? await _store.newName();
    if (begun == null) await _keepBegun(file.tag, name);
    final sealed = await _whole(path, file.size, () => _prepare(file, path, name));
    if (sealed == null) return;
    final info = await _store.putFile(
      _objects.setId,
      name: name,
      tag: file.tag,
      file: sealed,
      session: begun?.session,
      onSession: (session) => _keepBegun(file.tag, name, session: session),
      onAlive: _watch.pause,
    );
    await _objects.remember(info, content: _isFile);
    await _forgetBegun(file.tag, name);
    _watch.onNews?.call();
  }

  /// Encrypts [file] for the cloud, unless that was done before an upload
  /// broke off. Null when what is at [path] is not it.
  Future<File?> _prepare(WantedFile file, String path, String name) async {
    final bytes = await _read(path);
    if (bytes == null) {
      await _refs.setProblem(path, FileProblem.unreadableHere, at: _now());
      return null;
    }
    // Another file was put in its place: the next run looks at it anew.
    if (await _hashOf(bytes) != file.hash) {
      await _refs.forget(path);
      return null;
    }
    final sealed = _tempFor(name);
    if (!sealed.existsSync() || sealed.lengthSync() != SyncFileSeal.sealedLength(bytes.length)) {
      await _place.temp.create(recursive: true);
      await _seal.seal(bytes, setId: _objects.setId, name: name, tag: file.tag, into: sealed);
    }
    return sealed;
  }

  // Fetching.

  /// Fetches the files of [wanted] that this phone lacks, and those of kinds
  /// that do not sync any more before they leave the cloud. What it has under
  /// another record is copied. One over [kSyncFileLimit] that an earlier Balsm
  /// sent comes too: it may be the only copy there is.
  Future<void> fetch(List<WantedFile> wanted) async {
    final here = await _presence.here();
    final tags = {
      ...(await onlyThere()).map((tag, ref) => MapEntry(ref.hash, tag)),
      ...Map.fromEntries(wanted.map((w) => MapEntry(w.hash, w.tag))),
    };
    final recent = await _refs.triedSince(_now().subtract(_patience));
    final objects = (await _objects.all()).groupListsBy((o) => o.tag);
    final lacking = (await _presence.lacking(here))
        .where((r) => tags.containsKey(r.hash) && !recent.contains(r.path))
        .where((r) => here.containsKey(r.hash) || objects.containsKey(tags[r.hash]))
        .sortedBy<num>((r) => r.size);
    await Future.forEach(lacking.indexed, (l) async {
      final (index, ref) = l;
      await _watch.report(SyncStep.fetchingFiles, index, lacking.length);
      if (await _refs.isResting(ref.path, now: _now(), rest: _rest)) return;
      final copy = here[ref.hash]?.firstOrNull;
      if (copy != null && (await _whole(ref.path, ref.size, () => _copy(copy, ref)) ?? false)) return;
      if (!await _mayTransfer()) return;
      try {
        await _fetch(ref, objects[tags[ref.hash]] ?? const []);
      } on SyncStoreFailedException {
        // At the next run.
      }
    });
  }

  /// From the first of [objects] that gives it.
  Future<void> _fetch(FileRef ref, List<KnownObject> objects) async {
    if (objects.isEmpty) return;
    final object = objects.first;
    final into = _tempFor(object.name);
    await _place.temp.create(recursive: true);
    if (!await _store.getFile(_objects.setId, object.name, into: into, onAlive: _watch.pause)) {
      return _fetch(ref, objects.sublist(1));
    }
    final isDone = await _whole(ref.path, ref.size, () => _unseal(ref, object, into));
    if (!(isDone ?? true)) return _fetch(ref, objects.sublist(1));
  }

  /// Takes [ref] out of [from], as [object] gave it. False when that could not
  /// be opened, and another object may give it.
  Future<bool> _unseal(FileRef ref, KnownObject object, File from) async {
    try {
      final bytes = await _seal.open(from, setId: _objects.setId, name: object.name, tag: object.tag);
      if (await _isIt(bytes, ref)) {
        await _keep(ref, bytes);
      } else {
        await _refs.setProblem(ref.path, FileProblem.damagedThere, at: _now());
      }
      return true;
    } on SyncObjectException {
      await _refs.setProblem(ref.path, FileProblem.damagedThere, at: _now());
      return false;
    } on SyncTooNewException {
      // Whole, but only a newer Balsm can open it.
      await _refs.setProblem(ref.path, null, at: _now());
      return true;
    } finally {
      await from.delete();
    }
  }

  /// Keeps what [copy] has as [ref], too. False when it is not that.
  Future<bool> _copy(FileRef copy, FileRef ref) async {
    final bytes = await _read(copy.path);
    if (bytes == null || !await _isIt(bytes, ref)) return false;
    await _keep(ref, bytes);
    return true;
  }

  static Future<bool> _isIt(Uint8List bytes, FileRef ref) async =>
      bytes.length == ref.size && await _hashOf(bytes) == ref.hash;

  Future<void> _keep(FileRef ref, Uint8List bytes) async {
    await _place.vault.save(vaultFileName(ref.path), bytes, scope: _owner);
    await _refs.setProblem(ref.path, null);
    _watch.onNews?.call();
  }

  /// Notes the files that no cloud can give any more, for the screens to say
  /// so. With a second cloud, that one may have them.
  Future<void> noteNowhere() async {
    final clouds = await _db.customSelect(
      'SELECT cloud FROM own_sync_cloud WHERE user_id = ?',
      variables: [Variable.withString(_userId)],
    ).get();
    final there = (await _objects.all()).map((o) => o.tag).toSet();
    final lacking = (await _presence.lacking(await _presence.here()))
        .where((r) => r.problem == null || r.problem == FileProblem.nowhere);
    final tags = Map.fromEntries(
      await inTurn(lacking, (r) async => MapEntry(r.hash, await fileTagOf(_keys, r.hash))),
    );
    await _refs.setNowhere(
      lacking,
      // One too large was hardly ever sent: only what was seen counts.
      isThere: (r) => there.contains(tags[r.hash]) || (clouds.length > 1 && r.size <= kSyncFileLimit),
    );
  }

  // Removing.

  /// Removes from the cloud the files that were named and are not any more,
  /// what of an upload nobody wants is left, and second copies of one file.
  /// [wanted] names all that belong to the copy, whether they may sync now or
  /// not. Only when everything was read: a record that was not may name one.
  ///
  /// A file goes at once only if it is on this phone, or the record that had
  /// it here is gone. Any other may be the only copy there is: it stays while
  /// a record here waits for it, and else for [orphanedAfter] ([removeOrphans]).
  Future<void> removeUnwanted(List<WantedFile> wanted) async {
    final tags = wanted.map((w) => w.tag).toSet();
    final begun = await _allBegun();
    await inTurn(begun.where((b) => !tags.contains(b.tag)), (b) async {
      if (b.setId == _objects.setId) await _store.delete(b.setId, b.name);
      await _forgetBegun(b.tag, b.name);
    });
    final all = await _objects.all();
    final unwanted = all.where((o) => o.isMerged && o.content == _isFile && !tags.contains(o.tag)).toList();
    final free = unwanted.isEmpty ? const <String>{} : await _mayGo();
    await inTurn(unwanted.where((o) => free.contains(o.tag)), _objects.remove);
    final named = all.where((o) => tags.contains(o.tag)).toList();
    await inTurn(
      named.where((o) => !o.isMerged || o.content != _isFile),
      (o) => _objects.markMerged(o, content: _isFile),
    );
    // Every phone keeps the same one.
    final doubles = named.groupListsBy((o) => o.tag).values.expand(
          (same) => same.sorted((a, b) {
            final byAge = a.createdAt.compareTo(b.createdAt);
            return byAge == 0 ? a.name.compareTo(b.name) : byAge;
          }).skip(1),
        );
    await inTurn(doubles, _objects.remove);
    await _tidyTemp(tags);
  }

  /// The tags of files this phone knows that nobody can miss when they leave
  /// the cloud: it has them, or had a record with them that is gone.
  Future<Set<String>> _mayGo() async {
    final here = await _presence.here();
    final awaited = (await _presence.lacking(here)).map((r) => r.hash).toSet();
    final known = (await _refs.read()).values.map((r) => r.hash).toSet();
    final free = {...here.keys, ...known.difference(awaited)};
    return (await inTurn(free, (hash) => fileTagOf(_keys, hash))).toSet();
  }

  /// Removes objects that nothing explains: left by a phone that broke off an
  /// upload and never came back, or files whose record is nowhere to be found.
  /// Only when all there is was read and understood: [explained] are the tags
  /// of everything that may be there. The time counts from when this phone
  /// first found nothing, however old the object is.
  Future<void> removeOrphans(Set<String> explained, {required DateTime cloudTime}) async {
    final stays = {...explained, ...(await onlyThere()).keys};
    final all = await _objects.all();
    await inTurn(all.where((o) => stays.contains(o.tag) && o.unexplainedSince != null), _objects.explain);
    final orphans = all.where((o) => !stays.contains(o.tag)).toList();
    await inTurn(
      orphans.where((o) => o.unexplainedSince == null),
      (o) => _objects.explain(o, missingSince: cloudTime),
    );
    await inTurn(
      orphans.where((o) => cloudTime.difference(o.unexplainedSince ?? cloudTime) > orphanedAfter),
      _objects.remove,
    );
  }

  // What to say.

  /// The kinds of profiles that have files still to be sent, and those that
  /// have some that are not on this phone.
  Future<({Set<KindOfProfile> toSend, Set<KindOfProfile> notHere})> left(List<WantedFile> wanted) async {
    final lacking = (await _presence.lacking(await _presence.here())).map((r) => r.hash).toSet();
    return (
      toSend: (await toSend(wanted)).expand((f) => f.scopes).toSet(),
      notHere: wanted.where((w) => !w.isTooLarge && lacking.contains(w.hash)).expand((f) => f.scopes).toSet(),
    );
  }

  // Uploads that were begun.

  File _tempFor(String name) => File('${_place.temp.path}/$name');

  /// What is left of files that arrived, or that nobody wants.
  Future<void> _tidyTemp(Set<String> tags) async {
    if (!_place.temp.existsSync()) return;
    final names = {
      ...(await _allBegun()).map((b) => b.name),
      ...(await _objects.all()).where((o) => tags.contains(o.tag)).map((o) => o.name),
    };
    await Future.forEach(
      _place.temp.listSync().whereType<File>().whereNot((f) => names.contains(f.uri.pathSegments.last)),
      (f) => f.delete(),
    );
  }

  Future<List<({String tag, String name, String setId, String? session})>> _allBegun() async => (await _db.customSelect(
        'SELECT tag, name, set_id, session FROM own_sync_upload WHERE user_id = ? AND cloud = ?',
        variables: [Variable.withString(_userId), Variable.withString(_cloud)],
      ).get())
          .map(
            (r) => (
              tag: r.read<String>('tag'),
              name: r.read<String>('name'),
              setId: r.read<String>('set_id'),
              session: r.readNullable<String>('session'),
            ),
          )
          .toList();

  /// The upload under [tag] that broke off in this copy.
  Future<({String name, String? session})?> _begun(String tag) async => (await _allBegun())
      .where((b) => b.tag == tag && b.setId == _objects.setId)
      .map((b) => (name: b.name, session: b.session))
      .firstOrNull;

  /// Kept before anything is sent, so that nothing is left in the cloud that
  /// this phone does not know of.
  Future<void> _keepBegun(String tag, String name, {String? session}) => _db.customStatement(
        'INSERT OR REPLACE INTO own_sync_upload (user_id, cloud, tag, set_id, name, session) VALUES (?, ?, ?, ?, ?, ?)',
        [_userId, _cloud, tag, _objects.setId, name, session],
      );

  Future<void> _forgetBegun(String tag, String name) async {
    await _db.customStatement(
      'DELETE FROM own_sync_upload WHERE user_id = ? AND cloud = ? AND tag = ?',
      [_userId, _cloud, tag],
    );
    final sealed = _tempFor(name);
    if (sealed.existsSync()) await sealed.delete();
  }
}
