import 'package:collection/collection.dart';

import '../aggregates/medication.dart';
import '../value_objects/ids.dart';

/// What the answers to "The same medicine twice?" say together, the same on
/// every phone and in whatever order they arrived.
///
/// Each answer stops the others and names the one that was kept. When two
/// phones each kept another one, both are stopped, each because of the other,
/// and the patient would be left without the medicine. Such a circle counts as
/// no answer: one of them runs on, always the same one, and unless their plans
/// are equal the patient is asked again.
///
/// One phone may also have stopped just the one that another phone kept. Then
/// none runs, and nothing is started unasked: see [noneRunning].
class SameMedicine {
  SameMedicine(Iterable<Medication> medications)
      : _all = medications,
        _keptInstead = Map.fromEntries(
          medications.map((m) => (m.id, m.replaced?.by)).where((e) => e.$2 != null).map((e) => MapEntry(e.$1, e.$2!)),
        );

  final Iterable<Medication> _all;

  /// Which one was kept instead of each that was stopped by an answer.
  final Map<MedicationId, MedicationId> _keptInstead;

  /// The medications with one of each circle running.
  List<Medication> get withOneRunning {
    final running = _circles.keys.toSet();
    return _all.map((m) => running.contains(m.id) ? m.asBeforeStopped : m).toList();
  }

  /// Those the patient has to choose from again, each group as its plans were
  /// before they were stopped, and the one that runs on first.
  List<List<Medication>> get undecided => _circles.entries
      .map(
        (circle) => _all
            .where((m) => const SetEquality<MedicationId>().equals(_circleOf(m.id), circle.value))
            .map((m) => m.asBeforeStopped)
            .sorted((a, b) => a.id == circle.key ? -1 : (b.id == circle.key ? 1 : a.id.value.compareTo(b.id.value))),
      )
      .where((group) => group.any((m) => !m.hasPlanOf(group.first)))
      .toList();

  /// Medicines of which none runs although no phone meant that: the one that
  /// was kept was stopped by a phone that did not know what had been stopped
  /// for it. The patient has to say whether that is right. Each group as its
  /// plans were before, and the one that was kept first.
  List<List<Medication>> get noneRunning => _all
      .where((m) => m.replaced == null)
      .map((m) => (kept: m, knowing: m.stopped?.knowing, others: _stoppedFor(m.id).sortedBy((o) => o.id.value)))
      .where(
        (g) => switch (g.knowing) {
          final knowing? => g.others.any((m) => !knowing.contains(m.id)),
          null => false,
        },
      )
      .map((g) => [g.kept, ...g.others].map((m) => m.asBeforeStopped).toList())
      .where((group) => group.any((m) => !m.isExpired()))
      .toList();

  /// Those stopped because [id] was kept, or because one of them was. Only for
  /// one that is not stopped by an answer itself: a circle has no end.
  Iterable<Medication> _stoppedFor(MedicationId id) =>
      _all.where((m) => m.replaced?.by == id).expand((m) => [m, ..._stoppedFor(m.id)]);

  /// The one of [group] to keep when the patient chose [chosen]: of equal
  /// plans always the same one, so that two phones keep the same.
  static Medication toKeep(Iterable<Medication> group, Medication chosen) =>
      group.where((m) => m.hasPlanOf(chosen)).sortedBy((m) => m.id.value).firstOrNull ?? chosen;

  /// Every circle, by the one of it that runs on.
  late final Map<MedicationId, Set<MedicationId>> _circles = Map.fromEntries(
    _keptInstead.keys.map(_circleOf).nonNulls.map((circle) => MapEntry(_runningOf(circle), circle)),
  );

  /// The lowest id whose own time is not over.
  MedicationId _runningOf(Set<MedicationId> circle) {
    final members = _all.where((m) => circle.contains(m.id)).sortedBy((m) => m.id.value);
    return (members.firstWhereOrNull((m) => !m.asBeforeStopped.isExpired()) ?? members.first).id;
  }

  /// The circle that [id] leads into; null when one that was kept is not
  /// stopped by an answer itself.
  Set<MedicationId>? _circleOf(MedicationId id) {
    final path = <MedicationId>[id];
    while (true) {
      final next = _keptInstead[path.last];
      if (next == null) return null;
      final seen = path.indexOf(next);
      if (seen >= 0) return path.skip(seen).toSet();
      path.add(next);
    }
  }
}

extension on Medication {
  /// Whether [other] is the same plan, whoever typed it in and at what time of
  /// the day.
  bool hasPlanOf(Medication other) =>
      other.name.trim().toLowerCase() == name.trim().toLowerCase() &&
      other.copyWith(name: name, startDate: _dayOf(other.startDate)).saysTheSameAs(
            copyWith(startDate: _dayOf(startDate)),
          );

  static DateTime _dayOf(DateTime at) => DateTime(at.year, at.month, at.day);
}
