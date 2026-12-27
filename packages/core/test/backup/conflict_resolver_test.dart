import 'package:core/core.dart';
import 'package:flutter_test/flutter_test.dart';

class _Row implements Updatable {
  _Row(this.updatedAt);
  @override
  final DateTime updatedAt;
}

void main() {
  final noon = DateTime.utc(2026, 1, 1, 12);
  DoseEventRecord dose(DateTime at, {String med = 'm1', String outcome = 'taken'}) =>
      DoseEventRecord(medicationId: med, scheduledAt: at, outcome: outcome);

  test('the newer aggregate wins; a tie takes the incoming one', () {
    final older = _Row(noon);
    final newer = _Row(noon.add(const Duration(seconds: 1)));
    expect(ConflictResolver.mergeAggregate(older, newer), same(newer));
    expect(ConflictResolver.mergeAggregate(newer, older), same(newer));
    final tie = _Row(noon);
    expect(ConflictResolver.mergeAggregate(older, tie), same(tie));
  });

  test('dose streams are united, deduplicated within five minutes and sorted', () {
    final merged = ConflictResolver.mergeDoseStreams(
      [dose(noon)],
      [
        dose(noon.add(const Duration(minutes: 5))), // same dose
        dose(noon.add(const Duration(minutes: 6))),
        dose(noon, med: 'm2'),
        dose(noon.subtract(const Duration(hours: 1)), outcome: 'skipped'),
      ],
    );
    expect(merged.map((e) => (e.medicationId, e.outcome, e.scheduledAt.difference(noon).inMinutes, e.isDuplicate)), [
      ('m1', 'skipped', -60, false),
      ('m1', 'taken', 0, false),
      ('m2', 'taken', 0, false),
      ('m1', 'taken', 6, false),
    ]);
  });
}
