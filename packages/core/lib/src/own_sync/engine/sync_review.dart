import 'package:meta/meta.dart';

import '../clock/sync_stamp.dart';
import '../merge/item_state.dart';
import '../track/item_states.dart';

/// "Changed on two phones": an item the patient has to decide about.
/// Holds health data; never log one.
@immutable
class SyncReview {
  const SyncReview({
    required this.key,
    required this.kind,
    required this.profile,
    required this.versions,
    required this.deletedAt,
    this.content,
  });

  final ItemKey key;
  final String kind;

  /// The profile's id in the cloud.
  final String profile;

  /// The groups of fields with more than one version, oldest first.
  final Map<String, List<ReviewVersion>> versions;

  /// When it was deleted on one phone while the other edited it; null when it
  /// was not.
  final DateTime? deletedAt;

  /// For a deleted item: a fingerprint of all it held when this was asked, so
  /// that "delete" never takes away something newer.
  final String? content;

  /// Whether [other], about the same item, asks the same: the same values to
  /// choose from, and the same deletion.
  bool asksTheSame(SyncReview other) =>
      deletedAt == other.deletedAt &&
      content == other.content &&
      canonicalJson(versions.map(_said)) == canonicalJson(other.versions.map(_said));

  static MapEntry<String, List<String>> _said(String group, List<ReviewVersion> versions) =>
      MapEntry(group, distinctValues(versions.map((v) => v.value)));

  @override
  String toString() => 'SyncReview(hidden)';
}

/// One version of a group of fields, and when it was made.
@immutable
class ReviewVersion {
  const ReviewVersion({required this.stamp, required this.value, required this.isInUse, this.isFromHere});

  final SyncStamp stamp;
  final Values value;
  final bool isInUse;

  /// Whether it was made on this phone; null for what was there before sync
  /// was turned on, which says nothing of the phone.
  final bool? isFromHere;

  /// Null for what was there before sync was turned on.
  DateTime? get changedAt => stamp.isStarting ? null : stamp.time;

  @override
  String toString() => 'ReviewVersion(hidden)';
}

/// Something that arrived and is not in the app's tables: kept, passed on, and
/// tried again.
@immutable
class SetAsideItem {
  const SetAsideItem({
    required this.key,
    required this.kind,
    required this.profile,
    required this.values,
    required this.needsNewerApp,
  });

  final ItemKey key;
  final String kind;

  /// The profile's id in the cloud.
  final String profile;

  /// What it holds, for the screens to name it by.
  final Values values;

  /// Whether only a newer Balsm knows what it is. Else this phone could not
  /// store it.
  final bool needsNewerApp;

  @override
  String toString() => 'SetAsideItem(hidden)';
}
