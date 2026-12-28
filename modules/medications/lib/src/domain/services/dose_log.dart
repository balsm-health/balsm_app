import 'package:collection/collection.dart';

import '../entities/dose_event.dart';

/// What all the entries for one dose say together, the same on every phone
/// and in whatever order they arrived.
///
/// An entry that was made after seeing another one names it
/// ([DoseEvent.parentEventId]) and counts instead of it. Entries that do not
/// know of each other, from two phones that were apart, all stand: then
/// "taken" counts, because a taken dose that reads as open is taken again.
class DoseLog {
  factory DoseLog(Iterable<DoseEvent> entries) {
    final answered = entries.map((e) => e.parentEventId).nonNulls.toSet();
    return DoseLog._(
      entries.where((e) => e.outcome != DoseOutcome.correction && !answered.contains(e.id)).sorted(
            (a, b) => [
              _weight(a).compareTo(_weight(b)),
              a.recordedAt.compareTo(b.recordedAt),
              a.id.value.compareTo(b.id.value),
            ].firstWhere((order) => order != 0, orElse: () => 0),
          ),
    );
  }

  /// Only the entry that was made last, as Balsm reads a dose where sync with
  /// another phone is not offered.
  factory DoseLog.latest(Iterable<DoseEvent> entries) => DoseLog._(
        entries
            .sorted(
              (a, b) => switch (b.recordedAt.compareTo(a.recordedAt)) {
                // Made in the same moment: the one that answers the other.
                0 => (a.parentEventId == null ? 1 : 0) - (b.parentEventId == null ? 1 : 0),
                final order => order,
              },
            )
            .take(1)
            .where((e) => e.outcome != DoseOutcome.correction)
            .toList(),
      );

  const DoseLog._(this.standing);

  /// The entries that no other one answers, the one that counts first.
  final List<DoseEvent> standing;

  /// The entry that counts; null while the dose is not logged.
  DoseEvent? get entry => standing.firstOrNull;

  DoseOutcome? get outcome => entry?.outcome;

  /// Whether the entries contradict each other. Only the patient knows which
  /// is right.
  bool get isDisputed => standing.map((e) => e.outcome).toSet().length > 1;

  /// Whether it was marked taken more than once: one dose logged on two
  /// phones, or really two.
  bool get isTakenTwice => standing.where((e) => e.outcome == DoseOutcome.taken).length > 1;

  /// Snoozed before skipped: a dose that is still open asks once more.
  static int _weight(DoseEvent e) => switch (e.outcome) {
        DoseOutcome.taken => 0,
        DoseOutcome.snoozed => 1,
        DoseOutcome.skipped => 2,
        DoseOutcome.missed || DoseOutcome.correction => 3,
      };
}
