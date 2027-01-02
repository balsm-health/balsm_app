import 'package:core/core.dart';
import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:medications/medications.dart';

import 'support.dart';

/// Own-cloud sync may be turned off from afar, for a reason that has nothing
/// to do with doses. What was logged and answered while it was on has to read
/// the same afterwards: a taken dose that reads as open is taken again.
/// Invented medicines only.
void main() {
  final now = DateTime.now();
  DateTime at(int hour, [int minute = 0]) => DateTime(now.year, now.month, now.day, hour, minute);
  final med = testMed('m', dose: '5 mg');
  late AppDatabase db;

  setUp(() async {
    db = AppDatabase(NativeDatabase.memory());
  });
  tearDown(() => db.close());

  /// The app with the flag [isOn], over the same data.
  ProviderContainer app({required bool isOn}) {
    final container = ProviderContainer(
      retry: noProviderRetry,
      overrides: [
        appDatabaseProvider.overrideWithValue(db),
        currentUserIdProvider.overrideWithValue(testUser),
        currentProfileIdProvider.overrideWithValue(testProfile),
        syncedDoseRulesProvider.overrideWithValue(isOn),
      ],
    );
    addTearDown(container.dispose);
    return container;
  }

  Future<List<DoseEvent>> standing(ProviderContainer app) async =>
      (await app.read(todayDosesProvider.future)).single.log.standing;

  DoseEvent entry(String id, DoseOutcome outcome, int minute, {String? after}) => testEvent(
        id,
        med,
        at(8),
        outcome,
        recordedAt: at(8, minute),
        parent: after == null ? null : DoseEventId.value(after),
      );

  Future<void> store(List<DoseEvent> entries) async {
    final dao = app(isOn: true).read(medicationsDataSourceProvider);
    await dao.put(med.id, med);
    for (final e in entries) {
      await dao.insertDoseEvent(e);
    }
  }

  Future<void> Function(RecordDoseOutcomeUseCase, List<DoseEvent>) says(DoseOutcome outcome) =>
      (record, seen) => record(
            medication: med,
            scheduledAt: at(8),
            outcome: outcome,
            snoozeUntil: at(9),
            seen: seen,
          );
  Future<void> undoAll(RecordDoseOutcomeUseCase record, List<DoseEvent> seen) => record.undo(med, seen);
  Future<void> oneDose(RecordDoseOutcomeUseCase record, List<DoseEvent> seen) => record.wasOneDose(med, seen);
  Future<void> nothing(RecordDoseOutcomeUseCase _, List<DoseEvent> __) async {}

  final taken = entry('t', DoseOutcome.taken, 2);
  final takenToo = entry('t2', DoseOutcome.taken, 20);
  final skipped = entry('s', DoseOutcome.skipped, 5);
  final snoozed = entry('z', DoseOutcome.snoozed, 7);

  for (final (what, entries, answer, outcome, week) in [
    ('taken on both, not answered', [taken, takenToo], nothing, DoseOutcome.taken, 1),
    ('taken on both, "It was one dose"', [taken, takenToo], oneDose, DoseOutcome.taken, 1),
    ('taken on both, undone', [taken, takenToo], undoAll, null, 0),
    ('taken and skipped, not answered', [taken, skipped], nothing, DoseOutcome.taken, 1),
    ('taken and skipped, "Taken"', [taken, skipped], says(DoseOutcome.taken), DoseOutcome.taken, 1),
    ('taken and skipped, "Skip"', [taken, skipped], says(DoseOutcome.skipped), DoseOutcome.skipped, 0),
    ('taken and skipped, undone', [taken, skipped], undoAll, null, 0),
    ('taken and snoozed, not answered', [taken, snoozed], nothing, DoseOutcome.taken, 1),
    ('taken and snoozed, "Taken"', [taken, snoozed], says(DoseOutcome.taken), DoseOutcome.taken, 1),
    ('taken and snoozed, "Snooze"', [taken, snoozed], says(DoseOutcome.snoozed), DoseOutcome.snoozed, 0),
    ('snoozed and skipped, "Taken"', [snoozed, skipped], says(DoseOutcome.taken), DoseOutcome.taken, 1),
    ('snoozed and skipped, "Skip"', [snoozed, skipped], says(DoseOutcome.skipped), DoseOutcome.skipped, 0),
    ('three entries, "Taken"', [taken, takenToo, skipped], says(DoseOutcome.taken), DoseOutcome.taken, 1),
  ]) {
    group(what, () {
      setUp(() async {
        await store(entries);
        final before = app(isOn: true);
        await answer(before.read(recordDoseOutcomeUseCaseProvider), await standing(before));
      });

      for (final (flag, isOn) in [('on', true), ('off', false)]) {
        test('reads so in the list with the flag $flag', () async {
          expect((await app(isOn: isOn).read(todayDosesProvider.future)).single.log.outcome, outcome);
        });

        test('counts so in the week with the flag $flag', () async {
          expect((await app(isOn: isOn).read(weekAdherenceProvider.future)).taken, week);
        });
      }

      test('keeps every entry in the history', () async {
        final history = await app(isOn: false).read(doseHistoryProvider(med.id).future);
        expect(history.map((e) => e.id), containsAll(entries.map((e) => e.id)));
      });
    });
  }

  // The answer of a phone whose clock is behind is older than what it answers.
  for (final (what, entries, outcome) in [
    ('"Taken"', [entry('s', DoseOutcome.skipped, 30), entry('t', DoseOutcome.taken, 5, after: 's')], DoseOutcome.taken),
    ('undo', [entry('t', DoseOutcome.taken, 30), entry('u', DoseOutcome.correction, 5, after: 't')], null),
  ]) {
    test('$what from a phone whose clock is behind counts with the flag off', () async {
      await store(entries);
      expect((await app(isOn: false).read(todayDosesProvider.future)).single.log.outcome, outcome);
    });
  }

  for (final outcome in [DoseOutcome.taken, DoseOutcome.skipped]) {
    test('a dose logged once as ${outcome.name}, as Balsm did before sync, reads as it did', () async {
      await store([entry('a', outcome, 2)]);
      expect((await app(isOn: false).read(todayDosesProvider.future)).single.log.outcome, outcome);
    });
  }
}
