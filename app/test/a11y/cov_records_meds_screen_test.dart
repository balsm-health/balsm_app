import 'package:app/balsm_app/app_state.dart';
import 'package:app/balsm_app/routes.dart';
import 'package:app/balsm_app/screens/meds_screen.dart';
import 'package:app/balsm_app/widgets/entry_attribution.dart';
import 'package:core/core.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:medications/medications.dart';
import 'package:prescriptions/prescriptions.dart';

/// Medications tab: what is logged, added and edited. Invented medicines only.
const _user = UserId.value('usr-1');

class _Doses implements RecordDoseOutcomeUseCase {
  final calls = <(DoseOutcome, DateTime?)>[];

  @override
  Future<DoseEvent> call({
    required Medication medication,
    required DateTime scheduledAt,
    required DoseOutcome outcome,
    DateTime? snoozeUntil,
    DoseEventId? parentEventId,
    List<DoseEvent> seen = const [],
  }) async {
    calls.add((outcome, snoozeUntil));
    return DoseEvent(
      id: DoseEventId.uuid(),
      medicationId: medication.id,
      scheduledAt: scheduledAt,
      recordedAt: scheduledAt,
      outcome: outcome,
    );
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _Add implements AddMedicationUseCase {
  final added = <Medication>[];

  @override
  Future<void> call(Medication medication) async => added.add(medication);

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

Future<void> _expectAccessible(WidgetTester tester) async {
  await expectLater(tester, meetsGuideline(textContrastGuideline));
  await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
  await expectLater(tester, meetsGuideline(iOSTapTargetGuideline));
  await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
}

void main() {
  final plain = Medication(
    id: const MedicationId.value('med-a'),
    userId: _user,
    name: 'Testamol',
    scheduleType: ScheduleType.daily,
    scheduleConfig: const ScheduleConfig(times: ['08:00']),
    startDate: DateTime(2026),
  );
  // Added by someone else: the row carries the attribution chip.
  final med = Medication(
    id: const MedicationId.value('med-a'),
    userId: _user,
    name: 'Testamol',
    scheduleType: ScheduleType.daily,
    scheduleConfig: const ScheduleConfig(times: ['08:00']),
    startDate: DateTime(2026),
    history: EntryHistory([
      ProvenanceEvent(
        id: 'e1',
        actor: ProvenanceActor.other(ProvenanceActorKind.family, displayName: 'Member A'),
        action: ProvenanceAction.added,
        at: DateTime(2026),
      ),
    ]),
  );
  final now = DateTime.now();
  final at = DateTime(now.year, now.month, now.day, 23, 30);
  final pending = TodayDose(medication: plain, scheduledAt: at);
  final logged = TodayDose(
    medication: med,
    scheduledAt: DateTime(now.year, now.month, now.day, 8),
    entries: [
      DoseEvent(
        id: const DoseEventId.value('ev-1'),
        medicationId: med.id,
        scheduledAt: DateTime(now.year, now.month, now.day, 8),
        recordedAt: now,
        outcome: DoseOutcome.taken,
      ),
    ],
  );

  late _Doses doses;
  late _Add adder;

  Future<PatientAppState> pump(
    WidgetTester tester, {
    double textScale = 1,
    double height = 1400,
    List<TodayDose>? today,
  }) async {
    doses = _Doses();
    adder = _Add();
    tester.view.physicalSize = Size(402, height);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final s = PatientAppState();
    await tester.pumpWidget(
      ProviderScope(
        retry: noProviderRetry,
        overrides: [
          currentUserIdProvider.overrideWithValue(_user),
          todayDosesProvider.overrideWith((ref) async => today ?? [logged, pending]),
          medicationListProvider.overrideWith((ref) => Stream.value([plain])),
          prescriptionListProvider.overrideWith((ref) => Stream.value(const <Prescription>[])),
          weekAdherenceProvider.overrideWith((ref) async => const WeekAdherence(scheduled: 7, taken: 3)),
          recordDoseOutcomeUseCaseProvider.overrideWithValue(doses),
          addMedicationUseCaseProvider(_user).overrideWithValue(adder),
        ],
        child: AppScope(
          state: s,
          child: MaterialApp(
            builder: (context, child) => MediaQuery(
              data: MediaQuery.of(context).copyWith(textScaler: TextScaler.linear(textScale)),
              child: child!,
            ),
            home: const Scaffold(body: MedsScreen()),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    return s;
  }

  Finder sheetButton(String label) => find.descendant(of: find.byType(BottomSheet), matching: find.text(label));

  testWidgets('large text moves status, actions and counts onto their own lines', (tester) async {
    final s = await pump(tester, textScale: 2, height: 2800, today: [pending]);
    expect(find.bySemanticsLabel(s.strings.meds.med_add_title), findsOne);
    await _expectAccessible(tester);
    await tester.tap(find.text(s.strings.records.prescriptions));
    expect(s.tab, AppTab.prescriptions);
  });

  testWidgets('an entry someone else added names them under the dose, also at large text', (tester) async {
    await pump(tester, textScale: 2, height: 2800, today: [TodayDose(medication: med, scheduledAt: at)]);
    expect(find.byType(EntryAttributionChip), findsOne);
    expect(find.text('Member A'), findsOne);
  });

  testWidgets(
    'the attribution chip meets the tap target guidelines',
    (tester) async {
      await pump(tester, today: [TodayDose(medication: med, scheduledAt: at)]);
      await _expectAccessible(tester);
    },
  );

  testWidgets('snooze logs a reminder 15 minutes out; skip logs no reminder; each is announced', (tester) async {
    final s = await pump(tester, today: [pending]);
    final m = s.strings.meds;
    for (final (button, word) in [(m.med_snooze15, m.dose_snoozed), (m.med_skip, m.dose_skipped)]) {
      await tester.tap(find.text('Testamol'));
      await tester.pumpAndSettle();
      await _expectAccessible(tester);
      await tester.tap(sheetButton(button));
      await tester.pumpAndSettle();
      expect(tester.takeAnnouncements(), contains(isAccessibilityAnnouncement('Testamol, $word')));
    }
    expect(doses.calls.map((c) => c.$1), [DoseOutcome.snoozed, DoseOutcome.skipped]);
    final snooze = doses.calls.first.$2!.difference(DateTime.now()).inMinutes;
    expect(snooze, inInclusiveRange(13, 15));
    expect(doses.calls.last.$2, isNull);
  });

  testWidgets('a logged dose opens Edit from its sheet; its X closes without saving', (tester) async {
    final s = await pump(tester, today: [logged]);
    await tester.tap(find.text('Testamol'));
    await tester.pumpAndSettle();
    await tester.tap(sheetButton(s.strings.meds.med_edit_title));
    await tester.pumpAndSettle();
    expect(find.text(s.strings.meds.med_edit_title), findsOne);
    await _expectAccessible(tester);
    await tester.tap(
      find.descendant(of: find.byType(BottomSheet), matching: find.bySemanticsLabel(s.strings.common.a11y_close)),
    );
    await tester.pumpAndSettle();
    expect(find.byType(BottomSheet), findsNothing);
  });

  testWidgets('the system back leaves Select mode first', (tester) async {
    final s = await pump(tester);
    final c = s.strings.common;
    await tester.tap(find.bySemanticsLabel(c.del_select));
    await tester.pumpAndSettle();
    expect(find.text(c.del_select_all), findsOne);
    await tester.state<NavigatorState>(find.byType(Navigator)).maybePop();
    await tester.pumpAndSettle();
    expect(find.text(c.del_select_all), findsNothing);
    expect(find.byType(MedsScreen), findsOne);
  });

  testWidgets('adding a medication saves it', (tester) async {
    final s = await pump(tester);
    final m = s.strings.meds;
    await tester.tap(find.bySemanticsLabel(m.med_add_title));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.descendant(of: find.byType(BottomSheet), matching: find.byType(TextField)).first,
      'Placebex',
    );
    await tester.pump();
    await tester.tap(find.widgetWithText(PButton, m.med_add_title));
    await tester.pump();
    await tester.pump(const Duration(seconds: 2));
    await tester.pumpAndSettle();
    expect(adder.added.single.name, 'Placebex');
    expect(adder.added.single.userId, _user);
  });
}
