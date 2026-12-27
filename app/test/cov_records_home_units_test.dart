import 'dart:convert';

import 'package:app/balsm_app/app_state.dart';
import 'package:app/balsm_app/screens/check_in_draft.dart';
import 'package:app/balsm_app/screens/checkin_shared.dart';
import 'package:app/balsm_app/screens/home_widgets.dart';
import 'package:app/balsm_app/screens/metric_drafts.dart';
import 'package:app/balsm_app/screens/quick_log_entry.dart';
import 'package:app/balsm_app/widgets/balsm_mark.dart';
import 'package:app/balsm_app/widgets/body_hit_map.dart';
import 'package:app/balsm_app/widgets/body_map.dart';
import 'package:app/balsm_app/widgets/line_chart.dart';
import 'package:app/balsm_app/widgets/mood_face.dart';
import 'package:app/balsm_app/widgets/select_field.dart';
import 'package:core/core.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show ProviderListenable;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:medications/medications.dart';
import 'package:self_report/self_report.dart';

/// Pure rules and small painters behind Home and the logging forms. All values
/// are invented.
void main() {
  group('metric drafts', () {
    test('blood pressure delete walks back from diastolic into systolic', () {
      var d = const BpDraft(sys: '12');
      expect(d.back().sys, '1');
      expect(const BpDraft().back(), const BpDraft());
      d = const BpDraft(sys: '120', onSys: false);
      expect(d.back().onSys, isTrue);
      expect(const BpDraft(sys: '120', dia: '80', onSys: false).back().dia, '8');
      expect(d.hashCode, const BpDraft(sys: '120', onSys: false).hashCode);
    });

    test('glucose, SpO₂, weight and pulse delete one digit and stay put when empty', () {
      const g = GlucoseDraft(digits: '95');
      expect(g.back().digits, '9');
      expect(const GlucoseDraft().back(), const GlucoseDraft());
      expect(g.hashCode, const GlucoseDraft(digits: '95').hashCode);
      expect(const Spo2Draft('98').back().digits, '9');
      expect(const Spo2Draft().back(), const Spo2Draft());
      expect(const Spo2Draft('98').hashCode, const Spo2Draft('98').hashCode);
      expect(const PulseDraft(digits: '72').back().digits, '7');
      expect(const PulseDraft().back(), const PulseDraft());
      expect(const PulseDraft(digits: '7').hashCode, const PulseDraft(digits: '7').hashCode);
      expect(const WeightDraft(kg: '70').hashCode, const WeightDraft(kg: '70').hashCode);
    });

    test('the date and photo of a form compare by value and identity', () {
      final when = DateTime(2026, 7);
      final a = EntryExtras(when: when);
      expect(a.withWhen(when), a);
      expect(a.withWhen(when).hashCode, a.hashCode);
      expect(a.withPhoto(null), a);
      expect(a.withWhen(DateTime(2026, 7, 2)), isNot(a));
    });

    test('mood, pain and symptom drafts hash by value', () {
      expect(const MoodDraft(3).hashCode, const MoodDraft(3).hashCode);
      expect(PainDraft(level: 4).hashCode, PainDraft(level: 4).hashCode);
      expect(SymptomsDraft(none: true).hashCode, SymptomsDraft(none: true).hashCode);
      expect(OneSymptomDraft().hashCode, OneSymptomDraft().hashCode);
    });

    test('the notifiers forward each key to the draft', () {
      final c = ProviderContainer();
      addTearDown(c.dispose);
      final form = Object();
      final DraftKey key = (form: form, initial: null);
      final CaptureDraftKey capture = (form: form, initial: null);
      T hold<T>(ProviderListenable<T> p) => (c..listen(p, (_, __) {})).read(p);

      hold(glucoseDraftProvider(key));
      c.read(glucoseDraftProvider(key).notifier)
        ..key('9')
        ..key('5')
        ..back()
        ..setContext(GlucoseContext.postMeal);
      expect(c.read(glucoseDraftProvider(key)).digits, '9');
      expect(c.read(glucoseDraftProvider(key)).context, GlucoseContext.postMeal);

      hold(weightDraftProvider(key));
      c.read(weightDraftProvider(key).notifier)
        ..key('7')
        ..dot()
        ..key('5')
        ..back();
      expect(c.read(weightDraftProvider(key)).display, '7.0');

      hold(spo2DraftProvider(key));
      c.read(spo2DraftProvider(key).notifier)
        ..key('9')
        ..back();
      expect(c.read(spo2DraftProvider(key)).digits, isEmpty);

      hold(pulseDraftProvider(key));
      c.read(pulseDraftProvider(key).notifier)
        ..key('7')
        ..back();
      expect(c.read(pulseDraftProvider(key)).digits, isEmpty);

      final ExtrasKey extras = (form: form, when: null, photo: null);
      hold(entryExtrasProvider(extras));
      c.read(entryExtrasProvider(extras).notifier)
        ..setWhen(DateTime(2026, 1, 2))
        ..setPhoto(null);
      expect(c.read(entryExtrasProvider(extras)).when, DateTime(2026, 1, 2));

      hold(symptomsDraftProvider(capture));
      c.read(symptomsDraftProvider(capture).notifier)
        ..select(SymptomId.headache, multi: true)
        ..toggleSite(PainSite(BodyTissue.skin.regions(BodyView.front).first))
        ..toggleNone();
      expect(c.read(symptomsDraftProvider(capture)).none, isTrue);
    });
  });

  test('quick-log entry hashes by value', () {
    expect(const QuickLogEntry().hashCode, const QuickLogEntry().hashCode);
  });

  test('check-in draft skips, marks doses skipped, has no photo, and hashes by value', () {
    final c = ProviderContainer();
    addTearDown(c.dispose);
    final p = checkInDraftProvider(Object());
    c.listen(p, (_, __) {});
    c.read(p.notifier)
      ..toggleSkip('mood')
      ..markSkipped('med-1');
    final draft = c.read(p);
    expect(draft.skipped, {'mood'});
    expect(draft.medMarks.values.single, DoseOutcome.skipped);
    expect(draft.photo, isNull);
    expect(draft.hashCode, draft.hashCode);
  });

  group('labels', () {
    final s = PatientAppState();

    test('every urine colour has a name', () {
      expect({for (final colour in UrineColor.values) urineColorLabel(s, colour)}.length, UrineColor.values.length);
    });

    test('every pain score reads with a band, worst last', () {
      expect(painInfo(s, 8).lbl, s.strings.checkin.pain_sev);
      expect(painInfo(s, 10).lbl, s.strings.checkin.pain_worst);
      expect(painBadgeKind(5), isNotNull);
      expect(painBadgeKind(2), isNot(painBadgeKind(9)));
    });

    test('an unknown symptom falls back to its id', () {
      expect(symptomLabel(s, const SymptomId('made_up')), 'made_up');
    });
  });

  group('check-in history', () {
    CheckIn on(DateTime at) => CheckIn(
          id: CheckInId.uuid(),
          healthProfileId: const HealthProfileId.value('hp-1'),
          recordedAt: at,
          painLevel: PainLevel.none,
          painSites: const {},
          symptoms: const {},
          vitals: Vitals.empty,
        );
    DateTime ago(int days) => DateTime.now().subtract(Duration(days: days));

    test('today is found, or not', () {
      expect(todayCheckIn([on(ago(0))]), isNotNull);
      expect(todayCheckIn([on(ago(2))]), isNull);
    });

    test('the week marks logged days, oldest first', () {
      final days = checkInDays([on(ago(0)), on(ago(6))], 7);
      expect(days, [true, false, false, false, false, false, true]);
    });

    test('a streak survives a day not yet logged, and breaks on a gap', () {
      expect(checkInStreak([on(ago(0)), on(ago(1))]), 2);
      expect(checkInStreak([on(ago(1)), on(ago(2))]), 2);
      expect(checkInStreak([on(ago(3))]), 0);
      expect(checkInStreak(const []), 0);
    });
  });

  test('chart series compare by value', () {
    expect(const ChartSeries([1, 2], Colors.red), ChartSeries(List.of([1, 2]), Colors.red));
    expect(const ChartSeries([1, 2], Colors.red).hashCode, ChartSeries(List.of([1, 2]), Colors.red).hashCode);
    expect(const ChartSeries([1], Colors.red), isNot(const ChartSeries([2], Colors.red)));
  });

  testWidgets('a chart repaints only when its data or direction changes', (tester) async {
    Future<CustomPainter> paint(List<double> data) async {
      await tester.pumpWidget(MaterialApp(home: LineChartView(series: [ChartSeries(data, Colors.red)])));
      return tester
          .widget<CustomPaint>(find.descendant(of: find.byType(LineChartView), matching: find.byType(CustomPaint)))
          .painter!;
    }

    final first = await paint([1, 2]);
    final same = await paint([1, 2]);
    final changed = await paint([1, 3]);
    expect(same.shouldRepaint(first), isFalse);
    expect(changed.shouldRepaint(same), isTrue);
  });

  testWidgets('the mood face button draws the face', (tester) async {
    // Not const, so the constructor runs.
    // ignore: prefer_const_constructors
    await tester.pumpWidget(MaterialApp(home: Center(child: MoodFaceButton(level: 4, color: Colors.green))));
    expect(find.byType(MoodFace), findsOneWidget);
  });

  testWidgets('the loader holds still under reduced motion', (tester) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: MediaQuery(data: MediaQueryData(disableAnimations: true), child: Center(child: MarkSpinner())),
      ),
    );
    await tester.pumpAndSettle(); // would time out if it kept turning
    final painter = tester
        .widget<CustomPaint>(find.descendant(of: find.byType(MarkSpinner), matching: find.byType(CustomPaint)))
        .painter!;
    expect(painter.shouldRepaint(painter), isFalse);
  });

  testWidgets('circle and rect regions are hit-testable, incomplete shapes are skipped', (tester) async {
    const svg = '''
<svg xmlns="http://www.w3.org/2000/svg">
<circle id="region-head" cx="10" cy="10" r="5"/>
<rect id="region-chest" x="20" y="20" width="10" height="10"/>
<rect id="region-neck" width="4" height="4"/>
<circle id="region-l-eye" cx="1"/>
<rect id="region-r-eye" x="1"/>
</svg>''';
    tester.binding.defaultBinaryMessenger.setMockMessageHandler(
      'flutter/assets',
      (_) async => ByteData.sublistView(Uint8List.fromList(utf8.encode(svg))),
    );
    addTearDown(() => tester.binding.defaultBinaryMessenger.setMockMessageHandler('flutter/assets', null));
    final map = await tester.runAsync(() => BodyHitMap.forAsset('cov/shapes.svg'));
    expect(map!.regionsAt(const Offset(10, 10)), ['head']);
    expect(map.regionsAt(const Offset(25, 25)), ['chest']);
    expect(map.regionsAt(const Offset(2, 2)), ['neck']);
    expect(map.regionsAt(const Offset(100, 100)), isEmpty);
  });

  group('body map layers', () {
    for (final tissue in BodyTissue.values) {
      testWidgets('a ${tissue.name} selection locks the map to that layer', (tester) async {
        final s = PatientAppState();
        final site = PainSite(tissue.regions(BodyView.front).first);
        await tester.pumpWidget(
          ProviderScope(
            retry: noProviderRetry,
            child: AppScope(
              state: s,
              child: MaterialApp(
                home: Scaffold(
                  body: SingleChildScrollView(
                    child: BodyMap(selected: {site}, onToggle: (_) {}, gender: Gender.female),
                  ),
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(find.text(s.strings.checkin.body_layer_locked(s.gender)), findsOneWidget);
        expect(find.text(siteLabel(s, site)), findsOneWidget);
      });
    }

    testWidgets('at large text the layer select takes its own line', (tester) async {
      final s = PatientAppState();
      await tester.pumpWidget(
        ProviderScope(
          retry: noProviderRetry,
          child: AppScope(
            state: s,
            child: MaterialApp(
              home: MediaQuery(
                data: const MediaQueryData(textScaler: TextScaler.linear(2)),
                child: Scaffold(
                  body: SingleChildScrollView(
                    child: BodyMap(selected: const {}, onToggle: (_) {}, gender: Gender.male),
                  ),
                ),
              ),
            ),
          ),
        ),
      );
      final front = tester.getBottomLeft(find.text(s.strings.checkin.body_view_front));
      expect(tester.getTopLeft(find.byType(SelectField<BodyTissue>)).dy, greaterThan(front.dy));
    });

    test('the signed-out profile has no gender to draw', () async {
      final c = ProviderContainer(overrides: [currentUserIdProvider.overrideWithValue(null)]);
      addTearDown(c.dispose);
      c.listen(currentProfileGenderProvider, (_, __) {});
      expect(await c.read(currentProfileGenderProvider.future), isNull);
    });
  });
}
