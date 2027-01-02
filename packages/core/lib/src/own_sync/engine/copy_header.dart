import 'dart:async';

import 'package:collection/collection.dart';
import 'package:drift/drift.dart';

import '../crypto/sync_set_header.dart';
import '../store/sync_store.dart';
import 'cloud_objects.dart';
import 'in_turn.dart';
import 'sync_accounts.dart';

/// A header in the cloud; without its content when a newer app version wrote it.
typedef StoredHeader = ({SyncObjectInfo object, SyncSetHeader? header});

/// Replaces the first object of one synced copy. Another phone may do the same
/// at that moment, from the same former one: then what both changed is stored
/// once more.
class CopyHeader {
  CopyHeader(this._db, this._store, {required String userId, required String cloud, required this.setId})
      : _cloud = cloud,
        _accounts = SyncAccounts(_db, userId),
        _objects = CloudObjects(_db, _store, userId: userId, cloud: cloud, setId: setId);

  final GeneratedDatabase _db;
  final SyncStore _store;
  final String _cloud;
  final String setId;
  final SyncAccounts _accounts;
  final CloudObjects _objects;

  /// How often a header is stored when phones keep coming in between.
  static const _tries = 3;

  /// Every header of the copy, the newest last; without its content when a
  /// newer app version wrote it. A damaged one is left out.
  Future<List<StoredHeader>> all() async => (await _store.headers())
      .where((h) => h.setId == setId)
      .map(
        (h) => switch (SyncSetHeader.tryDecode(h.bytes)) {
          (:final header) => (object: h.object, header: header),
          null => null,
        },
      )
      .nonNulls
      .sortedBy((h) => h.object.createdAt);

  /// Null from [change] leaves it as it is.
  Future<void> update(FutureOr<SyncSetHeader?> Function(SyncSetHeader current) change) async =>
      _update(await all(), change);

  Future<void> _update(
    List<StoredHeader> before,
    FutureOr<SyncSetHeader?> Function(SyncSetHeader current) change,
  ) async {
    final current = before.lastOrNull?.header;
    if (current == null) throw const SyncStoreFailedException();
    final header = await change(current);
    if (header == null) return;
    await _put(header, base: current, known: before.map((h) => h.object.name).toSet(), tries: _tries);
  }

  /// Takes the kind of offer that earlier versions of Balsm kept in the header
  /// out of the cloud: it is the key, and its code may have been seen. Each
  /// header is looked at once by each phone.
  Future<void> dropFormerOffer() async {
    if ((await _objects.unseenHeaders()).isEmpty) return;
    final before = await all();
    if (before.any((h) => h.header?.hasFormerOffer ?? false)) {
      if (before.last.header?.hasFormerOffer ?? false) await _update(before, (header) => header.copyWith());
      // Whoever stored them: they go like any that was replaced.
      final former = before.where((h) => h.header?.hasFormerOffer ?? false);
      await inTurn(former, (h) => _objects.rememberHeader(h.object));
    }
    await inTurn(before, (h) => _objects.markHeaderSeen(h.object.name));
  }

  /// Stores [header], made of [base]; and once more when others, not among
  /// [known], were stored meanwhile and the last of them lacks something.
  Future<void> _put(
    SyncSetHeader header, {
    required SyncSetHeader base,
    required Set<String> known,
    required int tries,
  }) async {
    final made = await _store.putNew(
      setId,
      name: await _store.newName(),
      tag: SyncSetHeader.tag,
      bytes: header.encode(),
    );
    await _db.transaction(() async {
      await _objects.rememberHeader(made);
      await _accounts.setSeen(_cloud, header: made.name);
    });
    final since = (await all())
        .where((h) => !known.contains(h.object.name) && h.object.name != made.name)
        .where((h) => h.header?.keyCheck == base.keyCheck);
    if (since.isEmpty || tries <= 1) return;
    final stored = [
      ...since.map((h) => (at: h.object.createdAt, header: h.header!)),
      (at: made.createdAt, header: header),
    ].sortedBy((h) => h.at).map((h) => h.header).toList();
    final merged = stored.reduce((earlier, later) => SyncSetHeader.merged(base, earlier, later));
    if (const ListEquality<int>().equals(merged.encode(), stored.last.encode())) return;
    await _put(merged, base: base, known: known, tries: tries - 1);
  }
}
