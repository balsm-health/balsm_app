import 'package:app/balsm_app/own_sync/own_sync.dart';
import 'package:app/balsm_app/screens/meds_screen.dart';
import 'package:app/balsm_app/screens/report_flow.dart';
import 'package:core/core.dart';
import 'package:core/own_sync.dart';
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:medications/medications.dart';
import 'package:self_report/self_report.dart' show trackedCheckInMetricsProvider;

import '../support/sync_screen.dart';

/// Sync was on, doses were logged on two phones and answered; then it was
/// turned off. The list, the sheet, the history and the check-in must not make
/// a taken dose look due. Invented medicines only.
void main() {
  final now = DateTime.now();
  DateTime at(int hour, [int minute = 0]) => DateTime(now.year, now.month, now.day, hour, minute);
  final med = Medication(
    id: const MedicationId.value('med-x'),
    userId: const UserId.value('test-user'),
    name: 'Inventol',
    doseAmount: '5 mg',
    scheduleType: ScheduleType.daily,
    scheduleConfig: const ScheduleConfig(times: ['08:00']),
    startDate: DateTime(2026),
  );
  late AppDatabase db;
  late DriftMedicationsDataSource source;
  late RecordDoseOutcomeUseCase record;

  setUp(() async {
    db = AppDatabase(NativeDatabase.memory());
    source = DriftMedicationsDataSource(db, () => selfId);
    record = RecordDoseOutcomeUseCase(dao: source, bus: EventBus());
    await source.put(med.id, med);
  });
  tearDown(() => db.close());

  DoseEvent entry(DoseOutcome outcome, int minute) => DoseEvent(
        id: DoseEventId.value('e$minute'),
        medicationId: med.id,
        scheduledAt: at(8),
        recordedAt: at(8, minute),
        outcome: outcome,
      );
  final takenTwice = [entry(DoseOutcome.taken, 2), entry(DoseOutcome.taken, 20)];
  final takenAndSkipped = [entry(DoseOutcome.taken, 2), entry(DoseOutcome.skipped, 5)];

  Future<void> oneDose(List<DoseEvent> seen) => record.wasOneDose(med, seen);
  Future<void> taken(List<DoseEvent> seen) =>
      record(medication: med, scheduledAt: at(8), outcome: DoseOutcome.taken, seen: seen);
  Future<void> nothing(List<DoseEvent> _) async {}

  final medicines = (const Scaffold(body: MedsScreen()), const Size(390, 2400));
  final history = (DoseHistoryScreen(medicationId: med.id), const Size(390, 1500));
  final checkIn = (Opener((context) async => openCheckin(context)), const Size(390, 6000));

  Future<void> open(WidgetTester tester, (Widget, Size) screen, {required bool isSyncOn}) => SyncScreen.pump(
        tester,
        syncing(emptyPolicy.all(SyncKind.meds), syncedAt: DateTime.now(), isAllowed: isSyncOn),
        db: db,
        isSyncOn: isSyncOn,
        size: screen.$2,
        overrides: [trackedCheckInMetricsProvider.overrideWithValue(const [])],
        home: (_) => screen.$1,
      );

  for (final (what, entries, answer) in [
    ('taken on both, "It was one dose"', takenTwice, oneDose),
    ('taken on both, not answered', takenTwice, nothing),
    ('taken and skipped, "Taken"', takenAndSkipped, taken),
    ('taken and skipped, not answered', takenAndSkipped, nothing),
  ]) {
    group(what, () {
      setUp(() async {
        for (final e in entries) {
          await source.insertDoseEvent(e);
        }
        await answer(entries);
      });

      for (final (flag, isSyncOn) in [('on', true), ('off', false)]) {
        testWidgets('is taken in the list with the flag $flag', (tester) async {
          await open(tester, medicines, isSyncOn: isSyncOn);
          expect(find.bySemanticsLabel(RegExp('^Inventol, 5 mg, 08:00, Taken')), findsOneWidget);
        });

        testWidgets('cannot be marked taken again in its sheet with the flag $flag', (tester) async {
          await open(tester, medicines, isSyncOn: isSyncOn);
          await tester.tap(find.bySemanticsLabel(RegExp('^Inventol, .*08:00')).first);
          await SyncScreen.settle(tester);
          expect(find.text('Snooze 15 min'), findsNothing);
        });

        testWidgets('is in the history as taken with the flag $flag', (tester) async {
          await open(tester, history, isSyncOn: isSyncOn);
          expect(find.bySemanticsLabel(RegExp(r'^Taken\n08:00', dotAll: true)), findsWidgets);
        });
      }

      testWidgets('is done in the check-in with the flag on', (tester) async {
        await open(tester, checkIn, isSyncOn: true);
        await tapId(tester, 'open');
        expect(find.textContaining('Logged as taken at 08:02', skipOffstage: false), findsOneWidget);
      });

      testWidgets('is not said to be open in the check-in with the flag off', (tester) async {
        await open(tester, checkIn, isSyncOn: false);
        await tapId(tester, 'open');
        expect(find.bySemanticsLabel(RegExp(r'^Inventol, 5 mg$'), skipOffstage: false), findsOneWidget);
      });
    });
  }
}
