import 'package:drift/drift.dart';
import 'package:meta/meta.dart';

import '../crypto/sync_join_offer.dart';
import '../crypto/sync_set_header.dart';
import '../merge/item_state.dart';
import '../store/sync_store.dart';
import 'in_turn.dart';
import 'join_offer.dart';

/// An object known to be in the cloud.
@immutable
class KnownObject {
  const KnownObject({
    required this.name,
    required this.tag,
    required this.createdAt,
    required this.isMerged,
    required this.content,
    required this.revision,
    this.unexplainedSince,
  });

  final String name;
  final String tag;
  final DateTime createdAt;

  /// Whether its content is in this phone's data.
  final bool isMerged;

  /// [fingerprint] of what it holds.
  final String? content;

  /// The newest change known to be in it.
  final int revision;

  /// When this phone first found nothing that it belongs to.
  final DateTime? unexplainedSince;
}

/// How long a cloud may take to list what was written.
const listingDelay = Duration(minutes: 10);

/// What a listing said of the copy's header, as far as it was known.
enum ListedHeader {
  asBefore,

  /// Not in a full listing. It may well be there.
  leftOut,

  /// Named as removed.
  removed,
}

/// The objects of one synced copy, as `own_sync_object` remembers them, and
/// the writing of new ones.
class CloudObjects {
  const CloudObjects(this._db, this._store, {required String userId, required String cloud, required this.setId})
      : _userId = userId,
        _cloud = cloud;

  final GeneratedDatabase _db;
  final SyncStore _store;
  final String _userId;
  final String _cloud;
  final String setId;

  /// Asks the cloud what changed since the last time and remembers it.
  ///
  /// A full listing that leaves an object out does not prove it is gone, so
  /// the cloud is asked for it. The copy's header is never forgotten that
  /// way: the caller decides about it. [relist] also lists everything again.
  Future<ListedHeader> refresh(String? cursor, {required DateTime cloudTime, bool relist = false}) async {
    final changes = await _changesSince(cursor, relist: relist);
    final known = await all();
    final present = changes.present.map((o) => o.name).toSet();
    final names = known.map((o) => o.name).toSet();
    final removed = changes.removed.toSet().difference(present).intersection(names);
    final leftOut = changes.isFull
        ? known
            .where((o) => !present.contains(o.name) && !removed.contains(o.name))
            .where((o) => cloudTime.difference(o.createdAt) > listingDelay)
            .toList()
        : const <KnownObject>[];
    final absent = await inTurn(
      leftOut.where((o) => o.tag != SyncSetHeader.tag),
      (o) async => await _store.has(setId, o.name) ? null : o.name,
    );
    final gone = {...removed, ...absent.nonNulls};
    final headers = known.where((o) => o.tag == SyncSetHeader.tag);
    final listed = headers.any((h) => removed.contains(h.name))
        ? ListedHeader.removed
        : headers.any(leftOut.contains)
            ? ListedHeader.leftOut
            : ListedHeader.asBefore;
    final added = changes.present.where((o) => !names.contains(o.name)).toList();
    if (gone.isEmpty && added.isEmpty && cursor != null && !changes.isFull) return listed;
    await _db.transaction(() async {
      await Future.forEach(gone, forget);
      await Future.forEach(added, (o) => _remember(o, isMerged: false, content: null, revision: -1));
      await _db.customStatement(
        'UPDATE own_sync_cloud SET cursor = ? WHERE user_id = ? AND cloud = ? AND cursor IS NOT ?',
        [changes.cursor, _userId, _cloud, changes.cursor],
      );
      if (changes.isFull) {
        await _db.customStatement(
          'UPDATE own_sync_cloud SET listed_at = ? WHERE user_id = ? AND cloud = ?',
          [cloudTime.millisecondsSinceEpoch, _userId, _cloud],
        );
      }
    });
    return listed;
  }

  Future<SyncChanges> _changesSince(String? cursor, {required bool relist}) async {
    try {
      final since = await _store.changes(setId, cursor);
      if (!relist || since.isFull) return since;
      final all = await _store.changes(setId, null);
      // Only the list of changes names what was removed.
      return SyncChanges(
        present: all.present,
        removed: [...since.removed, ...all.removed],
        cursor: all.cursor,
        isFull: true,
      );
    } on SyncCursorExpiredException {
      return _store.changes(setId, null);
    }
  }

  Future<List<KnownObject>> all() => _select('', const []);

  Future<List<KnownObject>> tagged(String tag) => _select('AND tag = ?', [Variable.withString(tag)]);

  Future<List<KnownObject>> _select(String where, List<Variable<Object>> variables) async => (await _db.customSelect(
        'SELECT name, tag, created_at, merged, content, rev, unexplained_since FROM own_sync_object '
        'WHERE user_id = ? AND cloud = ? $where ORDER BY name',
        variables: [Variable.withString(_userId), Variable.withString(_cloud), ...variables],
      ).get())
          .map(
            (r) => KnownObject(
              name: r.read<String>('name'),
              tag: r.read<String>('tag'),
              createdAt: DateTime.fromMillisecondsSinceEpoch(r.read<int>('created_at'), isUtc: true),
              isMerged: r.read<bool>('merged'),
              content: r.readNullable<String>('content'),
              revision: r.read<int>('rev'),
              unexplainedSince: switch (r.readNullable<int>('unexplained_since')) {
                final ms? => DateTime.fromMillisecondsSinceEpoch(ms, isUtc: true),
                null => null,
              },
            ),
          )
          .toList();

  Future<Uint8List?> bytesOf(KnownObject object) => _store.get(setId, object.name);

  Future<void> markMerged(KnownObject object, {required String content}) => _db.customStatement(
        'UPDATE own_sync_object SET merged = 1, content = ? WHERE user_id = ? AND cloud = ? AND name = ?',
        [content, _userId, _cloud, object.name],
      );

  /// Nothing explains [object] since [missingSince]; null: something does.
  Future<void> explain(KnownObject object, {DateTime? missingSince}) => _db.customStatement(
        'UPDATE own_sync_object SET unexplained_since = ? WHERE user_id = ? AND cloud = ? AND name = ?',
        [missingSince?.millisecondsSinceEpoch, _userId, _cloud, object.name],
      );

  Future<void> forget(String name) => _db.customStatement(
        'DELETE FROM own_sync_object WHERE user_id = ? AND cloud = ? AND name = ?',
        [_userId, _cloud, name],
      );

  /// Whether the cloud holds [revision] of a bucket in one object, from the
  /// objects under its tag.
  /// Objects that could not be read are left out of the count.
  static bool isUpToDate(Iterable<KnownObject> tagged, int revision) {
    final merged = tagged.where((o) => o.isMerged).toList();
    return merged.length == 1 && merged.single.revision >= revision;
  }

  /// Makes [content] the one object under [tag]. An equal one that is there
  /// is kept, the same one by every phone; otherwise a new one is written
  /// first, and only then are those already merged removed.
  Future<void> keepOnly(
    String tag, {
    required String content,
    required int revision,
    required Future<Uint8List> Function(String name) seal,
  }) async {
    final merged = (await tagged(tag)).where((o) => o.isMerged).toList();
    final same = merged.where((o) => o.content == content).firstOrNull;
    if (same == null) return _replace(merged, tag, content: content, revision: revision, seal: seal);
    if (same.revision < revision) {
      await _db.customStatement(
        'UPDATE own_sync_object SET rev = ? WHERE user_id = ? AND cloud = ? AND name = ?',
        [revision, _userId, _cloud, same.name],
      );
    }
    await inTurn(merged.where((o) => o.name != same.name), remove);
  }

  Future<void> _replace(
    List<KnownObject> merged,
    String tag, {
    required String content,
    required int revision,
    required Future<Uint8List> Function(String name) seal,
  }) async {
    final store = _store;
    if (store is! ReplacingSyncStore || merged.isEmpty) {
      await put(tag, content: content, revision: revision, seal: seal);
      await inTurn(merged, remove);
      return;
    }
    final name = await store.newName();
    final info = await store.replace(
      setId,
      name: name,
      tag: tag,
      bytes: await seal(name),
      removing: merged.map((o) => o.name).toList(),
    );
    await _db.transaction(() async {
      await _remember(info, isMerged: true, content: content, revision: revision);
      await Future.forEach(merged, (o) => forget(o.name));
    });
  }

  Future<void> put(
    String tag, {
    required String content,
    required int revision,
    required Future<Uint8List> Function(String name) seal,
  }) async {
    final name = await _store.newName();
    final info = await _store.putNew(setId, name: name, tag: tag, bytes: await seal(name));
    await _remember(info, isMerged: true, content: content, revision: revision);
  }

  /// Remembers what this phone stored that is no bucket.
  Future<void> remember(SyncObjectInfo object, {required String content}) =>
      _remember(object, isMerged: true, content: content, revision: 0);

  /// Remembers the header this phone wrote, so a listing that lags does not
  /// make the copy look gone.
  Future<void> rememberHeader(SyncObjectInfo header) => _remember(header, isMerged: true, content: '', revision: 0);

  /// In place of a fingerprint in `own_sync_object`: this phone looked at what
  /// is in the header.
  static const _seenHeader = 'seen';

  Future<List<KnownObject>> unseenHeaders() async =>
      (await tagged(SyncSetHeader.tag)).where((h) => h.content != _seenHeader).toList();

  Future<void> markHeaderSeen(String name) => _db.customStatement(
        'UPDATE own_sync_object SET content = ? WHERE user_id = ? AND cloud = ? AND name = ?',
        [_seenHeader, _userId, _cloud, name],
      );

  /// Headers replaced by a newer one, once every phone can have found that.
  /// Removed sooner, the copy would look deleted to a phone whose listing
  /// lags.
  Future<void> removeFormerHeaders({required DateTime cloudTime}) async {
    final headers = (await tagged(SyncSetHeader.tag)).where((h) => h.isMerged).toList()
      ..sort((a, b) => b.createdAt.compareTo(a.createdAt));
    if (headers.length < 2 || cloudTime.difference(headers.first.createdAt) < listingDelay) return;
    if (await bytesOf(headers.first) == null) return;
    await inTurn(headers.skip(1), remove);
  }

  /// What a code for another phone left there. With [cloudTime] only what is
  /// older than such a code lasts: a phone may be showing one just now.
  Future<void> removeOffers({DateTime? cloudTime}) async {
    final all = await tagged(SyncJoinOffer.tag);
    await inTurn(
      all.where((o) => cloudTime == null || cloudTime.difference(o.createdAt) > kJoinCodeLasts),
      remove,
    );
  }

  Future<void> remove(KnownObject object) async {
    await _store.delete(setId, object.name);
    await forget(object.name);
  }

  Future<void> _remember(SyncObjectInfo o, {required bool isMerged, required String? content, required int revision}) =>
      _db.customStatement(
        'INSERT OR REPLACE INTO own_sync_object (user_id, cloud, name, tag, created_at, merged, content, rev) '
        'VALUES (?, ?, ?, ?, ?, ?, ?, ?)',
        [
          _userId,
          _cloud,
          o.name,
          o.tag,
          o.createdAt.millisecondsSinceEpoch,
          if (isMerged) 1 else 0,
          content,
          revision,
        ],
      );
}
