import 'package:flutter_test/flutter_test.dart';
import 'package:medications/medications.dart';

import 'support.dart';

/// What several entries for one dose say together. Invented medicines only.
void main() {
  final med = testMed('m');
  final slot = DateTime(2026, 5, 3, 8);
  DateTime at(int minute) => DateTime(2026, 5, 3, 8, minute);
  DoseEvent entry(String id, DoseOutcome outcome, int minute, {String? after}) => testEvent(
        id,
        med,
        slot,
        outcome,
        recordedAt: at(minute),
        parent: after == null ? null : DoseEventId.value(after),
      );
  final taken = entry('t', DoseOutcome.taken, 2);
  final skipped = entry('s', DoseOutcome.skipped, 5);

  group('two phones that did not know of each other', () {
    for (final (what, other) in [
      ('skipped later', skipped),
      ('skipped earlier', entry('s', DoseOutcome.skipped, 1)),
      ('snoozed', entry('z', DoseOutcome.snoozed, 5)),
      ('missed', entry('m', DoseOutcome.missed, 5)),
    ]) {
      test('taken beats $what', () => expect(DoseLog([other, taken]).outcome, DoseOutcome.taken));
      test('and $what is said to differ', () => expect(DoseLog([other, taken]).isDisputed, isTrue));
    }

    test('snoozed is still open, so it beats skipped', () {
      expect(DoseLog([skipped, entry('z', DoseOutcome.snoozed, 1)]).outcome, DoseOutcome.snoozed);
    });

    test('taken on both is one dose', () {
      expect(DoseLog([taken, entry('t2', DoseOutcome.taken, 20)]).outcome, DoseOutcome.taken);
    });

    test('and not a difference', () {
      expect(DoseLog([taken, entry('t2', DoseOutcome.taken, 20)]).isDisputed, isFalse);
    });

    test('with both times kept, first one first', () {
      expect(DoseLog([entry('t2', DoseOutcome.taken, 20), taken]).standing.map((e) => e.recordedAt), [at(2), at(20)]);
    });
  });

  test('every order of the same entries reads the same', () {
    final all = [taken, skipped, entry('z', DoseOutcome.snoozed, 3)];
    final read = [
      for (final a in all)
        for (final b in all.where((e) => e != a)) DoseLog([a, b, ...all.where((e) => e != a && e != b)]),
    ].map((l) => l.standing.map((e) => e.id.value).join());
    expect(read.toSet(), {'tzs'});
  });

  group('an entry made after seeing the other', () {
    test('counts instead of it', () {
      expect(DoseLog([taken, entry('s', DoseOutcome.skipped, 5, after: 't')]).outcome, DoseOutcome.skipped);
    });

    test('also when this phone has the newer one alone', () {
      expect(DoseLog([entry('s', DoseOutcome.skipped, 5, after: 't')]).outcome, DoseOutcome.skipped);
    });

    test('but not instead of a third that nobody had seen', () {
      final other = entry('t2', DoseOutcome.taken, 1);
      expect(DoseLog([taken, entry('s', DoseOutcome.skipped, 5, after: 't'), other]).outcome, DoseOutcome.taken);
    });
  });

  group('undone', () {
    final undo = entry('u', DoseOutcome.correction, 6, after: 't');

    test('a dose is not logged any more', () => expect(DoseLog([taken, undo]).outcome, isNull));

    test('one of two leaves the other', () {
      expect(DoseLog([taken, undo, entry('t2', DoseOutcome.taken, 20)]).standing.map((e) => e.id.value), ['t2']);
    });

    test('what it had replaced does not come back', () {
      final all = [
        taken,
        entry('s', DoseOutcome.skipped, 5, after: 't'),
        entry('u', DoseOutcome.correction, 6, after: 's'),
      ];
      expect(DoseLog(all).outcome, isNull);
    });
  });

  test('nothing logged is nothing', () => expect(DoseLog(const []).outcome, isNull));
}
