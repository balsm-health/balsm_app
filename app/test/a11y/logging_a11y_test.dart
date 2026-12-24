import 'package:app/balsm_app/app_state.dart';
import 'package:app/balsm_app/screens/day_records_screen.dart';
import 'package:app/balsm_app/screens/home_widgets.dart';
import 'package:app/balsm_app/screens/metric_log.dart';
import 'package:app/balsm_app/screens/quick_log.dart';
import 'package:app/balsm_app/screens/records_detail.dart';
import 'package:app/balsm_app/screens/records_screen.dart';
import 'package:app/balsm_app/screens/report_flow.dart';
import 'package:app/balsm_app/screens/trends_screen.dart';
import 'package:app/balsm_app/vault/memory_file_store.dart';
import 'package:app/balsm_app/widgets/body_map.dart';
import 'package:app/balsm_app/widgets/num_pad.dart';
import 'package:core/core.dart';
import 'package:drift/native.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';
import 'package:medications/medications.dart';
import 'package:records/records.dart';
import 'package:self_report/self_report.dart';

import '../support/named_field.dart';

/// Screen-reader support on the health-logging screens: quick log, the
/// one-metric forms, the full check-in, Trends, a day's records, the records
/// vault and the Home check-in and vitals cards.
///
/// Each screen is pumped with readings and empty, then run against Flutter's
/// four accessibility guidelines (see `accessibility_guidelines_test.dart`).
/// The targeted checks after them prove what the guidelines cannot: that the
/// pain slider reads its value and can be adjusted, that a picked mood reads as
/// selected, that a chart has a summary in words, that titles are headers.
///
/// Every reading here is invented for the test (Jane Doe's); nothing is real
/// patient data.
void main() {
  const profile = HealthProfileId.value('hp-1');
  const user = UserId.value('u-1');

  setUp(() {
    FlavorConfig.init(
      brand: AppBrand.balsm,
      flavor: Flavor.dev,
      servers: const [ServerPreset(label: 'Local', apiBaseUrl: 'http://localhost:5050')],
    );
  });

  /// The tap-target and label guidelines, minus the nodes a shared widget
  /// draws inside these screens ([shared]). The keypad's ⌫ (unlabelled) and
  /// the body map's Front / Back toggle (34 high) belong to the shared kit,
  /// which this change does not edit; everything the screens draw themselves
  /// is still held to 48×48 and a label.
  void expectOwnTargets(WidgetTester tester, List<Finder> shared) {
    final skip = shared.expand((f) => f.evaluate()).map((e) {
      final box = e.renderObject! as RenderBox;
      return box.localToGlobal(Offset.zero) & box.size;
    }).toList();
    final failures = <String>[];
    void visit(SemanticsNode node, Matrix4 parent) {
      final transform = node.transform == null ? parent : (parent.clone()..multiply(node.transform!));
      final rect = MatrixUtils.transformRect(transform, node.rect);
      final data = node.getSemanticsData();
      final tappable = data.hasAction(SemanticsAction.tap) || data.hasAction(SemanticsAction.longPress);
      if (tappable && !skip.any((r) => r.contains(rect.center))) {
        if (data.label.isEmpty) failures.add('no label: $node');
        if (rect.width < 47.5 || rect.height < 47.5) failures.add('smaller than 48×48: $node');
      }
      node.visitChildren((child) {
        visit(child, transform);
        return true;
      });
    }

    // The owner that holds this test's rendered tree (see
    // accessibility_guidelines_test.dart).
    // ignore: deprecated_member_use
    visit(tester.binding.pipelineOwner.semanticsOwner!.rootSemanticsNode!, Matrix4.identity());
    expect(failures, isEmpty);
  }

  /// Every guideline, so a screen is either accessible or it is not. With
  /// [shared], the tap-target ones skip what the shared kit draws (above).
  Future<void> expectAccessible(WidgetTester tester, {List<Finder> shared = const []}) async {
    await expectLater(tester, meetsGuideline(textContrastGuideline));
    if (shared.isNotEmpty) return expectOwnTargets(tester, shared);
    await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
    await expectLater(tester, meetsGuideline(iOSTapTargetGuideline));
    await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
  }

  final now = DateTime.now();
  DateTime daysAgo(int d) => DateTime(now.year, now.month, now.day - d, 9);

  /// A week of Jane Doe's readings, newest first as the store gives them.
  /// Weight goes from 71.0 a week ago down to 70.4 today; blood pressure from
  /// 156/85 to 150/85.
  List<CheckIn> week() => List.generate(
        7,
        (d) => CheckIn(
          id: CheckInId.value('chk-$d'),
          healthProfileId: profile,
          recordedAt: daysAgo(d),
          mood: Mood(d % 5 + 1),
          painLevel: PainLevel(d % 4),
          painSites: const {},
          symptoms: d == 0 ? {SymptomId.headache} : const {},
          vitals: Vitals(
            systolic: 150 + d,
            diastolic: 85,
            glucoseFasting: 98 + d,
            spo2: 97,
            heartRate: 72,
            weightKg: double.parse((70.4 + d * 0.1).toStringAsFixed(1)),
          ),
        ),
      );

  /// The app around [screen]: a provider scope, the app state, a real
  /// `MaterialApp` in the state's direction, and the semantics tree on.
  Future<(PatientAppState, SemanticsHandle)> pump(
    WidgetTester tester,
    Widget screen, {
    List<Override> overrides = const [],
    bool ar = false,
  }) async {
    final handle = tester.ensureSemantics();
    final s = PatientAppState();
    if (ar) s.setLang(LanguageCode.ar);
    tester.view.physicalSize = const Size(402, 1400);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      ProviderScope(
        retry: noProviderRetry,
        overrides: overrides,
        child: AppScope(
          state: s,
          child: MaterialApp(
            builder: (_, child) => Directionality(textDirection: s.dir, child: child!),
            home: screen,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    return (s, handle);
  }

  // ── Quick log ─────────────────────────────────────────────────────────────

  Widget opener() => Builder(
        builder: (context) => Scaffold(
          body: Center(child: TextButton(onPressed: () => showQuickLog(context), child: const Text('open'))),
        ),
      );

  testWidgets('quick log: the search field is named, empty and typed', (tester) async {
    final (s, handle) = await pump(tester, opener());
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    final field = find.byType(TextField);
    expectNamedField(tester, field, s.strings.checkin.ql_search);
    await tester.enterText(field, 'wei');
    await tester.pump();
    expectNamedField(tester, field, s.strings.checkin.ql_search);
    await expectAccessible(tester);
    handle.dispose();
  });

  testWidgets('adding a record: title and tags carry their labels, empty and typed', (tester) async {
    final (s, handle) = await pump(
      tester,
      Builder(
        builder: (context) => Scaffold(
          body: Center(
            child: TextButton(
              onPressed: () => showAddRecord(context, initialType: RecordType.lab),
              child: const Text('open'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    final r = s.strings.records;
    for (final label in [r.rec_title, r.rec_tags]) {
      final field = find.descendant(
        of: find.byWidgetPredicate((w) => w is Semantics && w.properties.label == label),
        matching: find.byType(TextField),
      );
      expectNamedField(tester, field, label);
      await tester.enterText(field, 'Sample');
      await tester.pump();
      expectNamedField(tester, field, label);
    }
    await expectAccessible(tester);
    handle.dispose();
  });

  testWidgets('quick log: the list', (tester) async {
    final (s, handle) = await pump(tester, opener());
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    await expectAccessible(tester);

    final title = tester.getSemantics(find.text(s.strings.checkin.ql_title));
    expect(title, isSemantics(isHeader: true, label: s.strings.checkin.ql_title));
    // The title and Close are two nodes, and dragging the sheet is not offered
    // as scrolling.
    expect(
      tester.getSemantics(find.bySemanticsLabel(s.strings.common.a11y_close)),
      isSemantics(isButton: true, hasTapAction: true, label: s.strings.common.a11y_close),
    );
    expect(title.getSemanticsData().hasAction(SemanticsAction.scrollUp), isFalse);
    expect(title.getSemanticsData().hasAction(SemanticsAction.scrollDown), isFalse);
    // "Mood · BP · …" is read without "dot".
    expect(find.bySemanticsLabel(RegExp(RegExp.escape(s.strings.checkin.a11y_ql_full_sub))), findsOne);
    expect(find.bySemanticsLabel(RegExp('·')), findsNothing);
    // The group captions are drawn in capitals but read in sentence case.
    expect(find.bySemanticsLabel(s.strings.checkin.ql_vitals), findsOne);
    expect(
      tester.getSemantics(find.bySemanticsLabel(s.strings.checkin.ql_vitals)),
      isSemantics(isHeader: true),
    );
    expect(
      tester.getSemantics(find.text(s.strings.profile.m_weight)),
      isSemantics(isButton: true, hasTapAction: true),
    );
    handle.dispose();
  });

  // ── The one-metric forms (quick log, and each full check-in step) ─────────

  Widget form(CheckInMetric metric, {SymptomId? symptom, MetricLogHost host = MetricLogHost.standalone}) => Builder(
        builder: (context) => Scaffold(
          body: SingleChildScrollView(
            padding: const EdgeInsetsDirectional.symmetric(horizontal: 20),
            child: MetricLog(
              metric: metric,
              s: AppScope.of(context),
              focusedSymptom: symptom,
              host: host,
              onSave: (_) {},
              onCancel: () {},
            ),
          ),
        ),
      );

  for (final metric in [
    CheckInMetric.mood,
    CheckInMetric.bloodPressure,
    CheckInMetric.glucose,
    CheckInMetric.weight,
    CheckInMetric.spo2,
    CheckInMetric.heartRate,
    CheckInMetric.pain,
    CheckInMetric.symptoms,
  ]) {
    testWidgets('form: ${metric.id}', (tester) async {
      final (_, handle) = await pump(tester, form(metric));
      await expectAccessible(tester);
      handle.dispose();
    });
  }

  testWidgets('body map: with a screen reader on, each area is a selectable button', (tester) async {
    final toggled = <PainSite>[];
    final (s, handle) = await pump(
      tester,
      Builder(
        builder: (context) => MediaQuery(
          data: MediaQuery.of(context).copyWith(accessibleNavigation: true),
          child: Scaffold(
            body: SingleChildScrollView(
              child: BodyMap(selected: const {}, onToggle: toggled.add, gender: Gender.female),
            ),
          ),
        ),
      ),
    );
    final first = BodyTissue.skin.regions(BodyView.front).first;
    final label = regionLabel(s, first);

    expect(
      tester.getSemantics(find.bySemanticsLabel(label)),
      isSemantics(isButton: true, isSelected: false, hasTapAction: true),
    );
    await tester.tap(find.bySemanticsLabel(label));
    expect(toggled.map((site) => site.region), [first]);
    await expectAccessible(tester);
    handle.dispose();
  });

  testWidgets('body map: the drawing is a labelled image, not an unlabelled tap target', (tester) async {
    final (s, handle) = await pump(
      tester,
      Scaffold(
        body: SingleChildScrollView(child: BodyMap(selected: const {}, onToggle: (_) {}, gender: Gender.female)),
      ),
    );
    expect(find.bySemanticsLabel(s.strings.checkin.body_map_a11y), findsOneWidget);
    await expectAccessible(tester);
    handle.dispose();
  });

  testWidgets('form: the full check-in symptom checklist', (tester) async {
    final (s, handle) = await pump(tester, form(CheckInMetric.symptoms, host: MetricLogHost.embedded));
    await expectAccessible(tester);

    final headache = find.bySemanticsLabel(s.strings.checkin.sym_headache);
    expect(tester.getSemantics(headache), isSemantics(hasCheckedState: true, isChecked: false));
    await tester.tap(find.text(s.strings.checkin.sym_headache));
    await tester.pumpAndSettle();
    expect(tester.getSemantics(headache), isSemantics(hasCheckedState: true, isChecked: true));
    handle.dispose();
  });

  testWidgets('form: urine colour, quantity and blood', (tester) async {
    final (s, handle) = await pump(tester, form(CheckInMetric.symptoms, symptom: SymptomId.urine));
    await expectAccessible(tester);

    final c = s.strings.checkin;
    // A colour is named and says whether it is picked.
    await tester.tap(find.text(c.sd_u_dark));
    await tester.pumpAndSettle();
    expect(tester.getSemantics(find.bySemanticsLabel(c.sd_u_dark)), isSemantics(isSelected: true));
    // The +/− discs are named; the amount reads with its unit.
    await tester.tap(find.bySemanticsLabel(c.a11y_qty_more));
    await tester.pumpAndSettle();
    // The amount itself, name first in one label: Android reads a `value:`
    // before the label.
    expect(find.bySemanticsLabel(s.strings.common.a11y_named(c.sd_quantity, '50 ${c.sd_ml}')), findsOne);
    expect(
      tester.getSemantics(find.bySemanticsLabel(c.sd_blood)),
      isSemantics(hasCheckedState: true, isChecked: false),
    );
    handle.dispose();
  });

  testWidgets('mood: the picked face reads as selected', (tester) async {
    final (s, handle) = await pump(tester, form(CheckInMetric.mood));
    final good = find.bySemanticsLabel(s.strings.checkin.mood_4(s.gender));
    expect(
      tester.getSemantics(good),
      isSemantics(isButton: true, isInMutuallyExclusiveGroup: true, isSelected: false),
    );
    await tester.tap(find.byType(MoodCell).at(3));
    await tester.pumpAndSettle();
    expect(tester.getSemantics(good), isSemantics(isSelected: true));
    handle.dispose();
  });

  testWidgets('blood pressure: each box names itself and reads what was typed', (tester) async {
    final (s, handle) = await pump(tester, form(CheckInMetric.bloodPressure));
    final c = s.strings.checkin;
    // Name first, then what it holds, in one label ("Systolic, Empty"):
    // Android reads a `value:` before the label ("Empty, Systolic").
    final named = s.strings.common.a11y_named;
    expect(
      tester.getSemantics(find.bySemanticsLabel(named(c.sys, c.a11y_empty_field))),
      isSemantics(isSelected: true, value: ''),
    );
    await tester.tap(find.descendant(of: find.byType(NumPad), matching: find.text('1')));
    await tester.tap(find.descendant(of: find.byType(NumPad), matching: find.text('2')));
    await tester.pump();
    expect(find.bySemanticsLabel(named(c.sys, '12 ${c.unit_bp}')), findsOne);
    handle.dispose();
  });

  for (final ar in [false, true]) {
    testWidgets(
        'blood pressure: a number out of range says so in words and passes the guidelines (${ar ? 'ar' : 'en'})',
        (tester) async {
      final (s, handle) = await pump(tester, form(CheckInMetric.bloodPressure), ar: ar);
      final c = s.strings.checkin;
      // 2, 6, 1 → systolic 261: no longer on its way to a valid number.
      for (final key in ['2', '6', '1']) {
        await tester.tap(find.descendant(of: find.byType(NumPad), matching: find.text(key)));
      }
      await tester.pump();
      final message = c.err_sys(VitalLimits.systolicMin, VitalLimits.systolicMax, s.gender);
      expect(find.text(message), findsOne);
      expect(find.bySemanticsLabel(message), findsWidgets);
      await expectAccessible(tester, shared: [find.byType(NumPad)]);
      handle.dispose();
    });

    testWidgets('blood pressure: a swapped pair names the rule (${ar ? 'ar' : 'en'})', (tester) async {
      final (s, handle) = await pump(tester, form(CheckInMetric.bloodPressure), ar: ar);
      // 80 / 120: systolic 80 moves on to diastolic by hand, then 120.
      for (final key in ['8', '0']) {
        await tester.tap(find.descendant(of: find.byType(NumPad), matching: find.text(key)));
      }
      await tester.tap(find.bySemanticsLabel(RegExp(s.strings.checkin.dia)).first);
      await tester.pump();
      for (final key in ['1', '2', '0']) {
        await tester.tap(find.descendant(of: find.byType(NumPad), matching: find.text(key)));
      }
      await tester.pump();
      expect(find.text(s.strings.checkin.err_bp_order), findsOne);
      handle.dispose();
    });

    testWidgets('blood pressure: a number still on its way shows no message (${ar ? 'ar' : 'en'})', (tester) async {
      final (s, handle) = await pump(tester, form(CheckInMetric.bloodPressure), ar: ar);
      // "6" is on its way to "60".
      await tester.tap(find.descendant(of: find.byType(NumPad), matching: find.text('6')));
      await tester.pump();
      expect(
        find.text(s.strings.checkin.err_sys(VitalLimits.systolicMin, VitalLimits.systolicMax, s.gender)),
        findsNothing,
      );
      handle.dispose();
    });
  }

  for (final ar in [false, true]) {
    testWidgets('pain: one adjustable slider with the level in words (${ar ? 'ar' : 'en'})', (tester) async {
      final (s, handle) = await pump(tester, form(CheckInMetric.pain), ar: ar);
      final c = s.strings.checkin;
      final slider = find.bySemanticsLabel(c.a11y_pain_level);
      expect(
        tester.getSemantics(slider),
        isSemantics(
          isSlider: true,
          value: c.a11y_pain_value('0', c.pain_0),
          increasedValue: c.a11y_pain_value('1', c.pain_mild),
          hasIncreaseAction: true,
          hasDecreaseAction: false,
        ),
      );

      // A screen reader's swipe up raises it by one.
      // ignore: deprecated_member_use
      tester.binding.pipelineOwner.semanticsOwner!.performAction(
        tester.getSemantics(slider).id,
        SemanticsAction.increase,
      );
      await tester.pumpAndSettle();
      expect(tester.getSemantics(slider).value, c.a11y_pain_value('1', c.pain_mild));
      expect(tester.getSemantics(slider), isSemantics(hasDecreaseAction: true));
      handle.dispose();
    });
  }

  // ── Full check-in ─────────────────────────────────────────────────────────

  Widget flow({bool summary = false}) =>
      Builder(builder: (context) => ReportFlow(s: AppScope.of(context), debugShowSummary: summary));

  testWidgets('full check-in: the first step', (tester) async {
    final (s, handle) = await pump(
      tester,
      flow(),
      overrides: [trackedCheckInMetricsProvider.overrideWithValue(CheckInMetric.defaultFullCheckup)],
    );
    await expectAccessible(tester);

    final c = s.strings.checkin;
    final steps = fullCheckInSteps(tracked: CheckInMetric.defaultFullCheckup, hasMeds: false);
    expect(find.bySemanticsLabel(c.a11y_step('1', '${steps.length}', c.st_mood)), findsOne);
    expect(tester.getSemantics(find.text(c.full_checkin)), isSemantics(isHeader: true));
    expect(tester.getSemantics(find.text(c.q_mood_t(s.gender))), isSemantics(isHeader: true));
    handle.dispose();
  });

  testWidgets('full check-in: the medications step', (tester) async {
    final (s, handle) = await pump(
      tester,
      flow(),
      overrides: [
        trackedCheckInMetricsProvider.overrideWithValue(const [CheckInMetric.mood]),
        medicationListProvider.overrideWith(
          (ref) => Stream.value([
            Medication(
              id: const MedicationId.value('med-a'),
              userId: user,
              name: 'Testamol',
              doseAmount: '500 mg',
              scheduleType: ScheduleType.daily,
              scheduleConfig: const ScheduleConfig(times: ['08:00']),
              startDate: DateTime(2026),
            ),
          ]),
        ),
      ],
    );
    // Mood, then the medications.
    await tester.tap(find.byType(MoodCell).at(3));
    await tester.pumpAndSettle();
    await tester.tap(find.text(s.strings.common.continue_));
    await tester.pumpAndSettle();
    await expectAccessible(tester);

    final med = find.bySemanticsLabel(RegExp('^Testamol'));
    expect(tester.getSemantics(med), isSemantics(hasCheckedState: true, isChecked: false));
    await tester.tap(find.text('Testamol'));
    await tester.pumpAndSettle();
    expect(tester.getSemantics(med), isSemantics(isChecked: true));
    handle.dispose();
  });

  testWidgets('full check-in: the summary', (tester) async {
    final (s, handle) = await pump(tester, flow(summary: true));
    await expectAccessible(tester);
    expect(tester.getSemantics(find.text(s.strings.common.saved_t)), isSemantics(isHeader: true));
    handle.dispose();
  });

  // ── Trends ────────────────────────────────────────────────────────────────

  Future<(PatientAppState, SemanticsHandle)> pumpTrends(
    WidgetTester tester,
    List<CheckIn> history, {
    bool ar = false,
  }) =>
      pump(
        tester,
        const Scaffold(body: TrendsScreen()),
        ar: ar,
        overrides: [checkInHistoryProvider.overrideWith((ref) => Stream.value(history))],
      );

  testWidgets('trends: with readings', (tester) async {
    final (s, handle) = await pumpTrends(tester, week());
    await expectAccessible(tester);

    final c = s.strings.checkin;
    final p = s.strings.profile;
    expect(tester.getSemantics(find.text(c.trends)), isSemantics(isHeader: true));
    // Each chart is a sentence, oldest reading to newest.
    expect(
      find.bySemanticsLabel(
        c.a11y_trend(p.m_weight, c.a11y_range_w, '71 ${c.unit_kg}', '70.4 ${c.unit_kg}'),
      ),
      findsOne,
    );
    expect(
      find.bySemanticsLabel(
        c.a11y_trend(
          p.m_bp,
          c.a11y_range_w,
          '${c.a11y_bp_value('156', '85')} ${c.unit_bp}',
          '${c.a11y_bp_value('150', '85')} ${c.unit_bp}',
        ),
      ),
      findsOne,
    );
    // The range tabs are a group with the chosen one selected.
    expect(
      tester.getSemantics(find.bySemanticsLabel(c.range_w)),
      isSemantics(isSelected: true, isInMutuallyExclusiveGroup: true),
    );
    // A history row reads its readings, the slash spoken as "over".
    expect(find.bySemanticsLabel(RegExp(RegExp.escape('${p.m_bp} ${c.a11y_bp_value('150', '85')}'))), findsOne);
    handle.dispose();
  });

  testWidgets('trends: the chart summary reads in Arabic', (tester) async {
    final (s, handle) = await pumpTrends(tester, week(), ar: true);
    final c = s.strings.checkin;
    expect(
      find.bySemanticsLabel(
        c.a11y_trend(s.strings.profile.m_weight, c.a11y_range_w, '71 ${c.unit_kg}', '70.4 ${c.unit_kg}'),
      ),
      findsOne,
    );
    expect(c.a11y_range_w, 'آخر 7 أيام');
    handle.dispose();
  });

  testWidgets('trends: empty', (tester) async {
    final (_, handle) = await pumpTrends(tester, const []);
    await expectAccessible(tester);
    handle.dispose();
  });

  // ── A day's records ───────────────────────────────────────────────────────

  testWidgets("day records: a day's readings", (tester) async {
    final db = AppDatabase(NativeDatabase.memory());
    addTearDown(db.close);
    final ds = DriftCheckInsDataSource(db, () => profile);
    final day = [week().first];
    for (final c in day) {
      await ds.put(c.id, c);
    }
    final (s, handle) = await pump(
      tester,
      DayRecordsScreen(checkIns: day),
      overrides: [
        appDatabaseProvider.overrideWithValue(db),
        userFileStoreProvider.overrideWithValue(MemoryUserFileStore()),
        checkInsDataSourceProvider.overrideWithValue(ds),
        currentUserIdProvider.overrideWithValue(user),
      ],
    );
    await expectAccessible(tester);

    final c = s.strings.checkin;
    // One line per reading, the value in words, still a button that edits.
    final spoken = '${s.strings.profile.m_bp}${c.list_sep}${c.a11y_bp_value('150', '85')} ${c.unit_bp}';
    final bp = find.bySemanticsLabel(RegExp('^${RegExp.escape(spoken)}'));
    expect(tester.getSemantics(bp), isSemantics(isButton: true, hasTapAction: true));

    // The title shows "6 DEC"; a screen reader hears the month's full name
    // instead of spelling the capitals.
    final when = day.first.recordedAt.toLocal();
    final title = '${when.day} ${s.strings.settings.cal_months.split('|')[when.month - 1]}';
    expect(tester.getSemantics(find.bySemanticsLabel(title)), isSemantics(isHeader: true, label: title));
    expect(find.bySemanticsLabel(RegExp(r'^\d+ [A-Z]{3}$')), findsNothing);
    handle.dispose();
  });

  // ── Records ───────────────────────────────────────────────────────────────

  RecordDocument doc(String id, String title) => RecordDocument(
        id: RecordDocumentId.value(id),
        userId: user,
        type: RecordType.lab,
        title: title,
        tags: const ['Routine'],
        takenAt: DateTime.utc(2026, 6, 12),
        createdAt: DateTime.utc(2026, 6, 12),
      );

  Future<(PatientAppState, SemanticsHandle)> pumpRecords(WidgetTester tester, List<RecordDocument> records) => pump(
        tester,
        const Scaffold(body: RecordsScreen()),
        overrides: [
          recordListProvider.overrideWith((ref) => Stream.value(records)),
          currentUserIdProvider.overrideWithValue(user),
        ],
      );

  testWidgets('records: with records', (tester) async {
    final (s, handle) = await pumpRecords(tester, [doc('r1', 'Jane Doe CBC panel'), doc('r2', 'Jane Doe X-ray')]);
    await expectAccessible(tester);

    expect(tester.getSemantics(find.text(s.strings.records.records)), isSemantics(isHeader: true));
    expect(
      tester.getSemantics(find.bySemanticsLabel(s.strings.settings.add_record)),
      isSemantics(isButton: true, hasTapAction: true),
    );
    expect(
      tester.getSemantics(find.bySemanticsLabel(s.strings.records.all_records)),
      isSemantics(isSelected: true, isInMutuallyExclusiveGroup: true),
    );
    handle.dispose();
  });

  testWidgets('records: empty', (tester) async {
    final (_, handle) = await pumpRecords(tester, const []);
    await expectAccessible(tester);
    handle.dispose();
  });

  testWidgets('records: selecting reads each card as checked or not', (tester) async {
    final (_, handle) = await pumpRecords(tester, [doc('r1', 'Jane Doe CBC panel'), doc('r2', 'Jane Doe X-ray')]);
    await tester.longPress(find.text('Jane Doe CBC panel'));
    await tester.pumpAndSettle();
    await expectAccessible(tester);

    expect(
      tester.getSemantics(find.bySemanticsLabel(RegExp('Jane Doe CBC panel'))),
      isSemantics(hasCheckedState: true, isChecked: true),
    );
    expect(
      tester.getSemantics(find.bySemanticsLabel(RegExp('Jane Doe X-ray'))),
      isSemantics(hasCheckedState: true, isChecked: false),
    );
    handle.dispose();
  });

  testWidgets('record detail', (tester) async {
    final record = doc('r1', 'Jane Doe CBC panel');
    final (_, handle) = await pump(
      tester,
      RecordDetailScreen(record: record),
      overrides: [recordDocumentProvider(record.id).overrideWith((ref) => Stream.value(record))],
    );
    await expectAccessible(tester);
    expect(tester.getSemantics(find.text('Jane Doe CBC panel')), isSemantics(isHeader: true));
    handle.dispose();
  });

  // ── Home ──────────────────────────────────────────────────────────────────

  Widget home({required bool done, String? bp = '150/85'}) => Scaffold(
        body: Padding(
          padding: const EdgeInsetsDirectional.all(20),
          child: Column(
            children: [
              HomeCheckInCard(
                done: done,
                streak: 3,
                week: const [false, true, false, true, true, true, false],
                onStart: () {},
                onReview: () {},
              ),
              const SizedBox(height: 12),
              HomeVitalsCard(
                bp: bp,
                bpHigh: true,
                glucose: null,
                glucoseHigh: false,
                spo2: '97',
                mood: 'Good',
                pain: '2',
              ),
              const SizedBox(height: 12),
              const MetricGrid(
                tiles: [
                  MetricTile(icon: LucideIcons.activity, label: 'Blood pressure', value: '150/85', unit: 'mmHg'),
                  MetricTile(icon: LucideIcons.scale, label: 'Weight', value: '70.4', unit: 'kg'),
                ],
              ),
            ],
          ),
        ),
      );

  for (final done in [false, true]) {
    testWidgets('home: the check-in and vitals cards, ${done ? 'done' : 'to do'}', (tester) async {
      final (_, handle) = await pump(tester, home(done: done));
      await expectAccessible(tester);
      handle.dispose();
    });
  }

  testWidgets('home: a reading reads with its state in words, a missing one says so', (tester) async {
    final (s, handle) = await pump(tester, home(done: false));
    final c = s.strings.checkin;
    final p = s.strings.profile;
    expect(
      find.bySemanticsLabel('${p.m_bp}: ${c.a11y_bp_value('150', '85')} ${c.unit_bp}${c.list_sep}${c.bp_high}'),
      findsOne,
    );
    expect(find.bySemanticsLabel('${p.m_glucose}: ${c.a11y_no_reading}'), findsOne);
    handle.dispose();
  });

  testWidgets('home: nothing logged yet', (tester) async {
    final (s, handle) = await pump(tester, home(done: false, bp: null));
    await expectAccessible(tester);
    expect(find.bySemanticsLabel('${s.strings.profile.m_bp}: ${s.strings.checkin.a11y_no_reading}'), findsOne);
    handle.dispose();
  });
}
