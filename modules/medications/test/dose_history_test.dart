import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:medications/medications.dart';

/// The history of a medicine: every entry stays, with the amount of its day,
/// and one that no longer counts says so. Invented data only.
void main() {
  const med = MedicationId.value('m');
  final slot = DateTime(2026, 11, 3, 8);

  DoseEvent entry(String id, DoseOutcome outcome, int minute, {String? after, String? dose, String? name}) => DoseEvent(
        id: DoseEventId.value(id),
        medicationId: med,
        scheduledAt: slot,
        recordedAt: slot.add(Duration(minutes: minute)),
        outcome: outcome,
        parentEventId: after == null ? null : DoseEventId.value(after),
        loggedDose: dose,
        loggedName: name,
      );

  Future<void> open(WidgetTester tester, List<DoseEvent> events, {bool isSynced = true}) => tester
      .pumpWidget(
        ProviderScope(
          overrides: [
            syncedDoseRulesProvider.overrideWithValue(isSynced),
            doseHistoryProvider(med).overrideWith((_) async => events),
          ],
          child: const MaterialApp(home: DoseHistoryScreen(medicationId: med)),
        ),
      )
      .then((_) => tester.pumpAndSettle());

  Finder says(String pattern) => find.bySemanticsLabel(RegExp(pattern, dotAll: true));

  testWidgets('one dose logged on two phones shows both times', (tester) async {
    await open(tester, [entry('a', DoseOutcome.taken, 2), entry('b', DoseOutcome.taken, 20)]);
    expect(says(r'^Taken\n08:00.*Logged at 08:(02|20)$'), findsNWidgets(2));
  });

  testWidgets('an entry keeps the amount of its plan', (tester) async {
    await open(tester, [entry('a', DoseOutcome.taken, 2, dose: '5 mg')]);
    expect(says(r'Logged at 08:02 · 5 mg$'), findsOneWidget);
  });

  testWidgets('and the name it had then', (tester) async {
    await open(tester, [entry('a', DoseOutcome.taken, 2, dose: '5 mg', name: 'Oldname')]);
    expect(says(r'Logged at 08:02 · Oldname · 5 mg$'), findsOneWidget);
  });

  testWidgets('without sync it says only what it said before', (tester) async {
    await open(tester, [entry('a', DoseOutcome.taken, 2, dose: '5 mg', name: 'Oldname')], isSynced: false);
    expect(says('Logged at'), findsNothing);
  });

  group('an undone dose', () {
    final events = [entry('a', DoseOutcome.taken, 2), entry('u', DoseOutcome.correction, 6, after: 'a')];

    testWidgets('stays, and says that it no longer counts', (tester) async {
      await open(tester, events);
      expect(says(r'^Taken\n.*No longer counts$'), findsOneWidget);
    });

    testWidgets('has the undo beside it', (tester) async {
      await open(tester, events);
      expect(says(r'^Undone\n08:00.*Logged at 08:06$'), findsOneWidget);
    });
  });

  group('an undone dose, without sync, reads as it did before', () {
    final events = [entry('a', DoseOutcome.taken, 2), entry('u', DoseOutcome.correction, 6, after: 'a')];

    testWidgets('it is called corrected, and says that it is a correction', (tester) async {
      await open(tester, events, isSynced: false);
      expect(says(r'^Corrected\n08:00.*Correction$'), findsOneWidget);
    });

    testWidgets('nothing says that it was undone', (tester) async {
      await open(tester, events, isSynced: false);
      expect(says('Undone'), findsNothing);
    });
  });

  testWidgets('an entry that counts instead of another says so', (tester) async {
    await open(tester, [entry('a', DoseOutcome.snoozed, 2), entry('b', DoseOutcome.taken, 6, after: 'a')]);
    expect(says(r'^Taken\n.*Correction$'), findsOneWidget);
  });
}
