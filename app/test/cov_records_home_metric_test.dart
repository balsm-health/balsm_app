import 'dart:convert';

import 'package:app/balsm_app/app_state.dart';
import 'package:app/balsm_app/screens/metric_drafts.dart';
import 'package:app/balsm_app/screens/metric_log.dart';
import 'package:app/balsm_app/widgets/body_map.dart';
import 'package:app/balsm_app/widgets/date_time_row.dart';
import 'package:core/core.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:self_report/self_report.dart';

/// Each one-metric form on its own: what it reports and saves. All values are
/// invented.
void main() {
  final s = PatientAppState();
  late List<MetricLogCapture> saved;
  late List<MetricLogCapture> seen;

  Future<void> pump(
    WidgetTester tester,
    CheckInMetric metric, {
    MetricLogCapture? initial,
    SymptomId? symptom,
  }) async {
    saved = [];
    seen = [];
    tester.view.physicalSize = const Size(402, 3000);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      ProviderScope(
        retry: noProviderRetry,
        overrides: [currentUserIdProvider.overrideWithValue(null)],
        child: AppScope(
          state: s,
          child: MaterialApp(
            home: Scaffold(
              body: SingleChildScrollView(
                child: MetricLog(
                  metric: metric,
                  focusedSymptom: symptom,
                  s: s,
                  host: MetricLogHost.standalone,
                  initial: initial,
                  onSave: saved.add,
                  onChanged: (c, {required valid}) => seen.add(c),
                ),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  Future<void> save(WidgetTester tester) async {
    await tester.ensureVisible(find.text(s.strings.checkin.ql_save));
    await tester.tap(find.text(s.strings.checkin.ql_save));
  }

  final stored = {
    CheckInMetric.bloodPressure: const MetricLogCapture(vitals: Vitals(systolic: 120, diastolic: 80)),
    CheckInMetric.glucose: const MetricLogCapture(vitals: Vitals(glucoseFasting: 90)),
    CheckInMetric.weight: const MetricLogCapture(vitals: Vitals(weightKg: 70)),
    CheckInMetric.spo2: const MetricLogCapture(vitals: Vitals(spo2: 98)),
    CheckInMetric.heartRate: const MetricLogCapture(vitals: Vitals(heartRate: 70)),
    CheckInMetric.mood: const MetricLogCapture(mood: Mood.low),
  };

  for (final MapEntry(key: metric, value: initial) in stored.entries) {
    testWidgets('${metric.id} saves the stored reading it opened on', (tester) async {
      await pump(tester, metric, initial: initial);
      await save(tester);
      expect(saved.single.vitals, initial.vitals);
      expect(saved.single.mood, initial.mood);
    });
  }

  testWidgets('pain saves its level and site, and the slider follows a drag', (tester) async {
    final site = PainSite(BodyTissue.skin.regions(BodyView.front).first);
    await pump(
      tester,
      CheckInMetric.pain,
      initial: MetricLogCapture(painLevel: const PainLevel(4), painSites: {site}),
    );
    await save(tester);
    expect(saved.single.painLevel.value, 4);
    expect(saved.single.summary, s.strings.checkin.pain_n_where('4', siteLabel(s, site)));

    await tester.drag(find.byType(PainSlider), const Offset(300, 0));
    await tester.pumpAndSettle();
    expect(seen.last.painLevel.value, greaterThan(4));
  });

  testWidgets('pain without a site says only the number', (tester) async {
    await pump(tester, CheckInMetric.pain, initial: const MetricLogCapture(painLevel: PainLevel(2)));
    await save(tester);
    expect(saved.single.summary, s.strings.checkin.pain_n('2'));
  });

  testWidgets('a located symptom shows the body map and saves the site', (tester) async {
    await pump(tester, CheckInMetric.symptoms);
    await tester.tap(find.text(s.strings.checkin.sym_itching));
    await tester.pumpAndSettle();
    final map = tester.widget<BodyMap>(find.byType(BodyMap));
    final site = PainSite(BodyTissue.skin.regions(BodyView.front).first);
    map.onToggle(site);
    await tester.pumpAndSettle();
    await save(tester);
    expect(saved.single.symptoms, {SymptomId.itching});
    expect(saved.single.painSites, {site});
    expect(saved.single.summary, contains(siteLabel(s, site)));
  });

  testWidgets('"No symptoms" saves as none', (tester) async {
    await pump(tester, CheckInMetric.symptoms);
    await tester.ensureVisible(find.text(s.strings.checkin.s_none));
    await tester.tap(find.text(s.strings.checkin.s_none));
    await tester.pumpAndSettle();
    await save(tester);
    expect(saved.single.symptoms, isEmpty);
    expect(saved.single.summary, s.strings.checkin.s_none);
  });

  testWidgets('a single located symptom saves its site', (tester) async {
    await pump(tester, CheckInMetric.symptoms, symptom: SymptomId.itching);
    final site = PainSite(BodyTissue.skin.regions(BodyView.front).first);
    tester.widget<BodyMap>(find.byType(BodyMap)).onToggle(site);
    await tester.pumpAndSettle();
    await save(tester);
    expect(saved.single.painSites, {site});
  });

  testWidgets('blood in stool is ticked by a tap and by a screen reader', (tester) async {
    final handle = tester.ensureSemantics();
    await pump(tester, CheckInMetric.symptoms, symptom: SymptomId.stool);
    await tester.tap(find.text(s.strings.checkin.sd_blood));
    await tester.pumpAndSettle();
    expect(seen.last.symptomDetails[SymptomId.stool]?.blood, isTrue);
    tester.semantics.tap(find.semantics.byLabel(s.strings.checkin.sd_blood));
    await tester.pumpAndSettle();
    expect(seen.last.symptomDetails[SymptomId.stool]?.blood, isNot(isTrue));
    handle.dispose();
  });

  testWidgets('the systolic box can be picked again and the glucose timing changed', (tester) async {
    await pump(tester, CheckInMetric.bloodPressure, initial: stored[CheckInMetric.bloodPressure]);
    final handle = tester.ensureSemantics();
    await tester.tap(find.text('120'));
    await tester.pumpAndSettle();
    await save(tester);
    expect(saved.single.vitals.systolic, 120);
    handle.dispose();

    await pump(tester, CheckInMetric.glucose, initial: stored[CheckInMetric.glucose]);
    await tester.tap(find.text(s.strings.checkin.glu_meal));
    await tester.pumpAndSettle();
    await save(tester);
    expect(saved.single.vitals.glucosePostMeal, 90);
  });

  testWidgets('the date picked and a stored photo are kept', (tester) async {
    final png = base64Decode(
      'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR4nGNgYGD4DwABBAEAfbLI3wAAAABJRU5ErkJggg==',
    );
    await pump(
      tester,
      CheckInMetric.mood,
      initial: MetricLogCapture(mood: Mood.low, photoBytes: png.toList()),
    );
    final when = DateTime(2026, 7, 1, 9);
    tester.widget<DateTimeWhen>(find.byType(DateTimeWhen)).onChanged(when);
    await tester.pumpAndSettle();
    await save(tester);
    expect(saved.single.when, when);
    expect(saved.single.photoBytes, png);
  });

  testWidgets('a metric with no form of its own shows nothing', (tester) async {
    await pump(tester, CheckInMetric.temperature);
    expect(find.byType(DateTimeWhen), findsNothing);
  });

  test('symptom sites only toggle within one tissue', () {
    final skin = PainSite(BodyTissue.skin.regions(BodyView.front).first);
    final bone = PainSite(BodyTissue.bone.regions(BodyView.front).first);
    final draft = OneSymptomDraft().toggleSite(skin);
    expect(draft.sites, {skin});
    expect(draft.toggleSite(bone), same(draft));
  });
}
