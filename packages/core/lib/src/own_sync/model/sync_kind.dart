/// A kind of data that syncs as one choice.
///
/// The ten the patient chooses between ([choices]) are followed by two that
/// travel by themselves, because the other phone cannot show data without
/// knowing whose it is: [card] (a profile's name and details) goes with a
/// profile as soon as any of its kinds syncs, and [groups] (family groups)
/// with a family member's card.
enum SyncKind {
  labs(4),
  scans(4),
  reports(4),
  rx(4),
  meds(32),
  vitals(16),
  checkins(16),
  medical(4),
  care(4),
  appts(4),
  card(1),
  groups(1);

  const SyncKind(this.buckets);

  /// How many buckets one profile's items of this kind are spread over, so a
  /// change rewrites a small object and not the whole history. Written into
  /// the choice list when the kind is turned on, so changing the number here
  /// never moves data already in a cloud.
  final int buckets;

  bool get isChoice => this != card && this != groups;

  /// Whether it goes to one of the patient's clouds at a time, so that two
  /// cannot disagree: the medical profile, which has the personal details and
  /// the app settings with it.
  bool get isInOneCloud => this == medical;

  static final choices = List<SyncKind>.unmodifiable(values.where((k) => k.isChoice));

  /// Null for a kind a newer app version knows and this one does not.
  static SyncKind? tryParse(String name) => values.where((k) => k.name == name).firstOrNull;
}
