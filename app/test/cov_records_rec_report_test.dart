import 'dart:typed_data';

import 'package:app/balsm_app/app_state.dart';
import 'package:app/balsm_app/flags.dart';
import 'package:app/balsm_app/kit.dart';
import 'package:app/balsm_app/routes.dart';
import 'package:app/balsm_app/screens/metric_log.dart';
import 'package:app/balsm_app/screens/report_flow.dart';
import 'package:app/balsm_app/vault/memory_file_store.dart';
import 'package:core/core.dart';
import 'package:drift/native.dart';
import 'package:family/family.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';
import 'package:medications/medications.dart';
import 'package:records/records.dart';
import 'package:self_report/self_report.dart';

import 'support/flag_overrides.dart';

/// The full check-in wizard end to end: moving through the steps, leaving,
/// saving and the closing summary. Every value is invented by the test.
const _user = UserId.value('u-1');

const List<CheckInMetric> _allSteps = [
  CheckInMetric.mood,
  CheckInMetric.bloodPressure,
  CheckInMetric.glucose,
  CheckInMetric.weight,
  CheckInMetric.spo2,
  CheckInMetric.pain,
  CheckInMetric.symptoms,
];

Medication _med(String id, {String? dose}) => Medication(
      id: MedicationId.value(id),
      userId: _user,
      name: 'Test med $id',
      doseAmount: dose,
      scheduleType: ScheduleType.daily,
      scheduleConfig: const ScheduleConfig(times: ['08:00']),
      startDate: DateTime(2026),
    );

void main() {
  late AppDatabase db;
  late HealthProfileId profile;
  late ProviderContainer container;
  late PatientAppState s;

  Future<void> expectAccessible(WidgetTester tester) async {
    await expectLater(tester, meetsGuideline(textContrastGuideline));
    await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
    await expectLater(tester, meetsGuideline(iOSTapTargetGuideline));
    await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
  }

  Future<void> pump(
    WidgetTester tester, {
    List<CheckInMetric> metrics = _allSteps,
    List<Medication> meds = const [],
    Size size = const Size(402, 874),
    double textScale = 1,
    bool noProfile = false,
    FamilyMember? member,
    Widget Function(BuildContext)? home,
  }) async {
    s = PatientAppState();
    if (member != null) s.attachFlags(flagsWith({AppFlags.motherChild: true}));
    db = AppDatabase(NativeDatabase.memory());
    addTearDown(db.close);
    profile = await db.ensureSelfHealthProfile(_user);
    container = ProviderContainer(
      retry: noProviderRetry,
      overrides: [
        appDatabaseProvider.overrideWithValue(db),
        currentUserIdProvider.overrideWithValue(_user),
        currentProfileIdProvider.overrideWithValue(profile),
        activeProfileProvider.overrideWith((ref) async => noProfile ? null : profile),
        userFileStoreProvider.overrideWithValue(MemoryUserFileStore()),
        activeFamilyMemberProvider.overrideWithValue(member),
        trackedCheckInMetricsProvider.overrideWithValue(metrics),
        medicationListProvider.overrideWith((ref) => Stream.value(meds)),
      ],
    );
    addTearDown(container.dispose);
    for (final m in meds) {
      await container.read(medicationsDataSourceProvider).put(m.id, m);
    }
    // Resolved before the first frame, so the wizard opens on its final steps.
    container.listen(medicationListProvider, (_, __) {});
    await container.read(medicationListProvider.future);
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: AppScope(
          state: s,
          child: MaterialApp(
            builder: (context, child) => MediaQuery(
              data: MediaQuery.of(context).copyWith(textScaler: TextScaler.linear(textScale)),
              child: child!,
            ),
            home: Builder(builder: home ?? (_) => ReportFlow(s: s)),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  Finder roundBtn(String label) => find.byWidgetPredicate((w) => w is RoundBtn && w.semanticLabel == label);

  /// Reports [capture] from the step on screen, as its form would.
  Future<void> capture(WidgetTester tester, MetricLogCapture c) async {
    tester.widget<MetricLog>(find.byType(MetricLog)).onChanged!(c, valid: true);
    await tester.pumpAndSettle();
  }

  Future<void> tapNext(WidgetTester tester) async {
    await tester.tap(find.widgetWithText(PButton, s.strings.common.continue_));
    await tester.pumpAndSettle();
  }

  Future<List<CheckIn>> saved() => container.read(checkInsDataSourceProvider).findAll(scope: profile);

  testWidgets('every step captures, the summary lists them and the check-in is stored', (tester) async {
    await pump(tester, meds: [_med('a', dose: '5 mg'), _med('b'), _med('c')]);
    final c = s.strings.checkin;
    expect(find.text(c.continue_blocked(s.gender)), findsNothing);
    await capture(
      tester,
      MetricLogCapture(summary: 'Good', mood: Mood.good, photoBytes: Uint8List.fromList([1, 2, 3])),
    );
    await expectAccessible(tester);
    await tapNext(tester);
    await capture(tester, const MetricLogCapture(summary: '118/76', vitals: Vitals(systolic: 118, diastolic: 76)));
    await tapNext(tester);
    await capture(tester, const MetricLogCapture(summary: '95', vitals: Vitals(glucoseRandom: 95)));
    await tapNext(tester);
    await capture(tester, const MetricLogCapture(summary: '70 kg', vitals: Vitals(weightKg: 70)));
    await tapNext(tester);
    await capture(tester, const MetricLogCapture(summary: '98%', vitals: Vitals(spo2: 98)));
    await tapNext(tester);

    // The medicines step: take one (twice toggles off), skip another.
    expect(find.text(c.q_med_t(s.gender)), findsOne);
    await expectAccessible(tester);
    await tester.tap(find.text('Test med a'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Test med a'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Test med a'));
    await tester.pumpAndSettle();
    await tester.tap(find.bySemanticsLabel(s.strings.meds.mark_skip).at(1));
    await tester.pumpAndSettle();
    expect(find.bySemanticsLabel(RegExp('Test med b.*${s.strings.meds.skipped}')), findsOne);
    await expectAccessible(tester);
    await tapNext(tester);

    await capture(tester, const MetricLogCapture(summary: '3/10', painLevel: PainLevel(3)));
    await tapNext(tester);
    await capture(tester, const MetricLogCapture(summary: 'Cough', note: ' hi '));
    await tester.tap(find.widgetWithText(PButton, s.strings.common.finish));
    await tester.pumpAndSettle();

    expect(find.text(s.strings.common.saved_t), findsOne);
    for (final line in ['Good', '118/76', '95', '70 kg', '98%', '3/10', 'Cough', '1/3 ${s.strings.meds.meds_taken}']) {
      expect(find.text(line), findsOne, reason: line);
    }
    await expectAccessible(tester);
    final checkIn = (await saved()).single;
    expect(checkIn.vitals.spo2, 98);
    expect(checkIn.note, 'hi');
    expect(checkIn.photoRecordId, isNotNull);
    final photos = await container.read(recordsDataSourceProvider).findAll(scope: profile);
    expect(photos.single.source, RecordSource.checkIn);
  });

  testWidgets('a vital can be skipped and nothing of it is kept', (tester) async {
    await pump(tester, metrics: const [CheckInMetric.bloodPressure], size: const Size(402, 1600));
    expect(find.text(s.strings.common.continue_), findsNothing);
    await tester.ensureVisible(find.text(s.strings.meds.skip_q));
    await tester.tap(find.text(s.strings.meds.skip_q));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(PButton, s.strings.common.finish));
    await tester.pumpAndSettle();
    expect((await saved()).single.vitals.isEmpty, isTrue);
  });

  testWidgets('a number step meets the guidelines', (tester) async {
    await pump(tester, metrics: const [CheckInMetric.bloodPressure]);
    await expectAccessible(tester);
  });

  testWidgets('the summary tabs leave the flow and open that tab', (tester) async {
    await pump(
      tester,
      home: (context) => TextButton(onPressed: () => openCheckin(context), child: const Text('open')),
      metrics: const [CheckInMetric.bloodPressure],
    );
    for (final (label, tab) in [(0, AppTab.trends), (1, AppTab.home)]) {
      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text(s.strings.meds.skip_q));
      await tester.tap(find.text(s.strings.meds.skip_q));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(PButton, s.strings.common.finish));
      await tester.pumpAndSettle();
      final buttons = [s.strings.checkin.view_trends, s.strings.care.to_home];
      await tester.tap(find.text(buttons[label]));
      await tester.pumpAndSettle();
      expect(find.byType(ReportFlow), findsNothing);
      expect(s.tab, tab);
    }
  });

  testWidgets('on a tablet the check-in opens as a card over the screen', (tester) async {
    await pump(
      tester,
      size: const Size(900, 1000),
      home: (context) => TextButton(onPressed: () => openCheckin(context), child: const Text('open')),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    expect(find.byType(Dialog), findsNothing);
    expect(tester.getSize(find.byType(ReportFlow)), const Size(BalsmWindow.modalMaxWLg, 820));
    await expectAccessible(tester);
    await tester.tap(roundBtn(s.strings.common.a11y_close));
    await tester.pumpAndSettle();
    await tester.tap(find.text(s.strings.checkin.ql_discard));
    await tester.pumpAndSettle();
    expect(find.byType(ReportFlow), findsNothing);
  });

  testWidgets('Back steps back, and leaving with entries asks first', (tester) async {
    await pump(
      tester,
      home: (context) => TextButton(onPressed: () => openCheckin(context), child: const Text('open')),
    );
    final c = s.strings.checkin;
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    await capture(tester, const MetricLogCapture(summary: 'Good', mood: Mood.good));
    await tapNext(tester);
    await tester.tap(roundBtn(s.strings.common.a11y_back));
    await tester.pumpAndSettle();
    expect(find.text(c.q_mood_t(s.gender)), findsOne);

    await tester.tap(roundBtn(s.strings.common.a11y_close));
    await tester.pumpAndSettle();
    expect(find.text(c.ql_discard_title), findsOne);
    await expectAccessible(tester);
    await tester.tap(find.text(c.ql_keep_editing));
    await tester.pumpAndSettle();
    expect(find.byType(ReportFlow), findsOne);

    // Android Back does the same as the button.
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    await tester.tap(find.text(c.ql_discard));
    await tester.pumpAndSettle();
    expect(find.byType(ReportFlow), findsNothing);
  });

  testWidgets('leaving an untouched check-in just closes it', (tester) async {
    // A medicines-only check-in: a metric form reports a capture as it mounts.
    await pump(
      tester,
      metrics: const [],
      meds: [_med('a')],
      home: (context) => TextButton(onPressed: () => openCheckin(context), child: const Text('open')),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    await tester.tap(roundBtn(s.strings.common.a11y_close));
    await tester.pumpAndSettle();
    expect(find.byType(ReportFlow), findsNothing);
  });

  testWidgets('with no profile resolved, finishing stores nothing and stays put', (tester) async {
    await pump(tester, metrics: const [CheckInMetric.mood], noProfile: true);
    await capture(tester, const MetricLogCapture(summary: 'Good', mood: Mood.good));
    await tester.tap(find.widgetWithText(PButton, s.strings.common.finish));
    await tester.pumpAndSettle();
    expect(find.text(s.strings.common.saved_t), findsNothing);
    expect(await saved(), isEmpty);
  });

  testWidgets('tracking nothing the wizard can show falls back to the default set', (tester) async {
    await pump(tester, metrics: const [CheckInMetric.heartRate]);
    expect(find.text(s.strings.checkin.q_mood_t(s.gender)), findsOne);
  });

  testWidgets("a member's later steps are asked about them", (tester) async {
    const member = FamilyMember(
      id: HealthProfileId.value('hp-child'),
      kind: ProfileKind.dependent,
      displayName: 'Test Child',
      sex: Sex.female,
    );
    await pump(tester, member: member, meds: [_med('a')]);
    final c = s.strings.checkin;
    final n = member.shortName;
    await capture(tester, const MetricLogCapture(summary: 'Good', mood: Mood.good));
    await tapNext(tester);
    expect(find.text(c.m_q_bp_t(n)), findsOne);
    await capture(tester, const MetricLogCapture(summary: '1'));
    await tapNext(tester);
    expect(find.text(c.m_q_glu_t(n)), findsOne);
    await capture(tester, const MetricLogCapture(summary: '1'));
    await tapNext(tester);
    expect(find.text(c.m_q_vitals_t(n)), findsOne);
    await capture(tester, const MetricLogCapture(summary: '1'));
    await tapNext(tester);
    await capture(tester, const MetricLogCapture(summary: '1'));
    await tapNext(tester);
    expect(find.text(c.m_q_med_t(n)), findsOne);
    tester.semantics.tap(find.semantics.byLabel(s.strings.meds.mark_skip));
    await tester.pumpAndSettle();
    await tapNext(tester);
    expect(find.text(c.m_q_sym_t(n)), findsOne);
    await expectAccessible(tester);
    await capture(tester, const MetricLogCapture(summary: '1'));
    await tapNext(tester);
    await capture(tester, const MetricLogCapture(summary: '1'));
    await tester.tap(find.widgetWithText(PButton, s.strings.common.finish));
    await tester.pumpAndSettle();
    expect(find.text(c.m_saved_t(n)), findsOne);
  });

  testWidgets('large text puts Skip under the medicine name', (tester) async {
    await pump(tester, metrics: const [], meds: [_med('a', dose: '5 mg')], textScale: 2);
    await expectAccessible(tester);
  });

  testWidgets('a single step shows its position in the header', (tester) async {
    await pump(tester, metrics: const [CheckInMetric.glucose]);
    expect(find.text('1 ${s.strings.common.step_of} 1'), findsOne);
    expect(find.byIcon(LucideIcons.x), findsOne);
  });
}
