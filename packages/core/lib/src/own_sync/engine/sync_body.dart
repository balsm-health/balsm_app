import 'package:meta/meta.dart';

import '../crypto/sync_exceptions.dart';
import '../merge/item_merge.dart';
import '../merge/item_state.dart';
import '../model/sync_table_map.dart';
import '../policy/sync_policy.dart';
import '../track/item_states.dart';

/// What an encrypted object holds once opened: the items of one bucket, or
/// the choice list.
@immutable
class SyncBody {
  const SyncBody._();

  static const _format = 1;

  /// The bucket that holds the choice list.
  static const policyBucket = 'policy';

  static const Map<String, Object?> _header = {
    'f': _format,
    // The oldest format that may read and rewrite it.
    'r': _format,
  };

  static Map<String, Object?> ofPolicy(SyncPolicy policy) => {..._header, 'policy': policy.toJson()};

  static Map<String, Object?> ofBucket(SyncScope scope, int index, Iterable<StoredItem> items) => {
        ..._header,
        's': scope.id,
        'k': scope.kind,
        'p': scope.profile,
        'b': index,
        'i': Map.fromEntries(
          items.map((i) => MapEntry('${i.entity}/${i.itemId}', _sent(i.state).toJson(forCloud: true))),
        ),
      };

  /// An item that left this kind goes as a mark alone; a phone that does not
  /// sync the kind it went to keeps its own copy.
  static ItemState _sent(ItemState state) =>
      state.isWithdrawn ? ItemState(deleted: state.deleted, withdrawn: state.withdrawn) : state;

  /// Throws [SyncTooNewException] for a format this app must not touch.
  /// No choice counts as made later than [writtenAt], when it was uploaded.
  static SyncPolicy policyFrom(Map<String, Object?> body, {required DateTime writtenAt}) =>
      _reading(body, () => SyncPolicy.fromJson(body['policy']! as Map<String, Object?>).clampedTo(writtenAt));

  /// The items of bucket [index] of [scope], which [body] was fetched as.
  /// [isOn]: whether a kind of that profile syncs too, so that an item may go
  /// there.
  ///
  /// Throws [SyncTooNewException] for a format this app must not touch, and
  /// [SyncObjectException] when it says it is something else, or holds what
  /// cannot be there: what is off, or another person's, is never changed.
  static List<StoredItem> itemsFrom(
    Map<String, Object?> body, {
    required SyncScope scope,
    required int index,
    required bool Function(String kind) isOn,
    required DateTime writtenAt,
  }) =>
      _reading(body, () {
        final items = (body['i']! as Map<String, Object?>).entries.map((e) {
          final slash = e.key.indexOf('/');
          return StoredItem(
            entity: e.key.substring(0, slash),
            itemId: e.key.substring(slash + 1),
            kind: scope.kind,
            profile: scope.profile,
            state: ItemState.fromJson(e.value).clampedTo(writtenAt),
          );
        }).toList();
        final isItsPlace = body['k'] == scope.kind &&
            body['p'] == scope.profile &&
            (body['s'] ?? scope.id) == scope.id &&
            (body['b'] ?? index) == index;
        return isItsPlace && items.every((i) => _mayBeThere(i, isOn)) ? items : throw const SyncObjectException();
      });

  /// Nothing is known of an item that only a newer app has: it is passed on.
  static bool _mayBeThere(StoredItem item, bool Function(String kind) isOn) {
    final entity = syncEntityNamed(item.entity);
    if (entity == null) return true;
    if (!entity.kinds.any((k) => k.name == item.kind)) return false;
    if (entity.isOnePerProfile && item.itemId != item.profile) return false;
    final kind = ItemMerge(entity).resolve({item.kind: item.state}).kind;
    return kind == null || kind == item.kind || isOn(kind);
  }

  static T _reading<T>(Map<String, Object?> body, T Function() read) {
    try {
      if ((body['r']! as int) > _format) throw const SyncTooNewException();
      return read();
    } on SyncTooNewException {
      rethrow;
    } on Object {
      throw const SyncObjectException();
    }
  }

  /// Equal for bodies that mean the same. The least of a parent row that an
  /// item carries is not a change of the item.
  static String fingerprintOf(Map<String, Object?> body) => fingerprint({
        ...body,
        if (body['i'] case final Map<String, Object?> items)
          'i': items.map((k, v) => MapEntry(k, {...v! as Map<String, Object?>}..remove(ItemState.carriedKey))),
      });
}
