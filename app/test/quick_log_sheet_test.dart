import 'package:app/balsm_app/app_state.dart';
import 'package:app/balsm_app/flags.dart';
import 'package:app/balsm_app/kit.dart';
import 'package:app/balsm_app/screens/checkin_shared.dart';
import 'package:app/balsm_app/screens/metric_log.dart';
import 'package:app/balsm_app/screens/quick_log.dart';
import 'package:core/core.dart';
import 'package:family/family.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import 'support/flag_overrides.dart';

/// quicklog.jsx `Sheet` — Save in the header and at the bottom, Cancel, and a
/// discard prompt before unsaved input is thrown away.
void main() {
  late PatientAppState s;

  Future<void> openMood(WidgetTester tester) async {
    s = PatientAppState();
    tester.view.physicalSize = const Size(402, 874);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      ProviderScope(
        retry: noProviderRetry,
        child: AppScope(
          state: s,
          child: MaterialApp(
            home: Builder(
              builder: (context) => Scaffold(
                body: Center(child: TextButton(onPressed: () => showQuickLog(context), child: const Text('open'))),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text(s.strings.profile.m_mood));
    await tester.pumpAndSettle();
    await tester.tap(find.text(s.strings.profile.m_mood));
    await tester.pumpAndSettle();
  }

  RoundBtn saveBtn(WidgetTester tester) => tester.widget<RoundBtn>(find.widgetWithIcon(RoundBtn, LucideIcons.check));
  Future<void> pickMood(WidgetTester tester) async {
    await tester.tap(find.byType(MoodCell).at(3));
    await tester.pumpAndSettle();
  }

  testWidgets('Save waits for a complete entry, with a hint until then', (tester) async {
    await openMood(tester);
    expect(find.byIcon(LucideIcons.x), findsNothing);
    expect(saveBtn(tester).onTap, isNull);
    expect(find.text(s.strings.checkin.ql_save), findsOneWidget);
    expect(find.text(s.strings.checkin.ql_save_hint(Gender.other)), findsOneWidget);
    expect(find.text(s.strings.common.cancel), findsOneWidget);

    await pickMood(tester);
    expect(saveBtn(tester).onTap, isNotNull);
    expect(find.text(s.strings.checkin.ql_save_hint(Gender.other)), findsNothing);
  });

  testWidgets('system back steps out of a flow, then closes the sheet', (tester) async {
    await openMood(tester);
    final nav = tester.state<NavigatorState>(find.byType(Navigator).last);
    await nav.maybePop();
    await tester.pumpAndSettle();
    expect(find.byType(MetricLog), findsNothing);
    expect(find.text(s.strings.checkin.ql_title), findsOneWidget);

    await nav.maybePop();
    await tester.pumpAndSettle();
    expect(find.text(s.strings.checkin.ql_title), findsNothing);
  });

  testWidgets('system back with the prompt open dismisses only the prompt', (tester) async {
    await openMood(tester);
    await pickMood(tester);
    final nav = tester.state<NavigatorState>(find.byType(Navigator).last);
    await nav.maybePop();
    await tester.pumpAndSettle();
    expect(find.text(s.strings.checkin.ql_discard_title), findsOneWidget);

    await nav.maybePop();
    await tester.pumpAndSettle();
    expect(find.text(s.strings.checkin.ql_discard_title), findsNothing);
    expect(find.byType(MetricLog), findsOneWidget);
  });

  testWidgets('back with nothing entered returns straight to the list', (tester) async {
    await openMood(tester);
    await tester.tap(find.text(s.strings.common.cancel));
    await tester.pumpAndSettle();
    expect(find.text(s.strings.checkin.ql_discard_title), findsNothing);
    expect(find.text(s.strings.checkin.ql_title), findsOneWidget);
  });

  testWidgets('back with input asks first; Keep editing stays, Discard returns', (tester) async {
    await openMood(tester);
    await pickMood(tester);

    await tester.tap(find.text(s.strings.common.cancel));
    await tester.pumpAndSettle();
    expect(find.text(s.strings.checkin.ql_discard_title), findsOneWidget);

    await tester.tap(find.text(s.strings.checkin.ql_keep_editing));
    await tester.pumpAndSettle();
    expect(find.text(s.strings.checkin.ql_discard_title), findsNothing);
    expect(saveBtn(tester).onTap, isNotNull);

    await tester.tap(find.text(s.strings.common.cancel));
    await tester.pumpAndSettle();
    await tester.tap(find.text(s.strings.checkin.ql_discard));
    await tester.pumpAndSettle();
    expect(find.text(s.strings.checkin.ql_title), findsOneWidget);
    expect(find.byType(MetricLog), findsNothing);
  });

  /// The discard prompt over a sheet with little height left, as with the
  /// keyboard up on a small phone.
  Future<void> askInShortSheet(WidgetTester tester) async {
    await openMood(tester);
    await pickMood(tester);
    await tester.tap(find.text(s.strings.common.cancel));
    await tester.pumpAndSettle();
    tester.view.physicalSize = const Size(402, 560);
    tester.view.viewInsets = const FakeViewPadding(bottom: 400);
    await tester.pumpAndSettle();
  }

  testWidgets('Keep editing can be reached in a short sheet', (tester) async {
    await askInShortSheet(tester);
    await tester.ensureVisible(find.text(s.strings.checkin.ql_keep_editing));
    await tester.pumpAndSettle();
    await tester.tap(find.text(s.strings.checkin.ql_keep_editing));
    await tester.pumpAndSettle();
    expect(find.text(s.strings.checkin.ql_discard_title), findsNothing);
  });

  testWidgets('dismissing the sheet with input asks instead of closing', (tester) async {
    await openMood(tester);
    await pickMood(tester);

    // System back (and the barrier) go through maybePop.
    await tester.state<NavigatorState>(find.byType(Navigator).last).maybePop();
    await tester.pumpAndSettle();
    expect(find.text(s.strings.checkin.ql_discard_title), findsOneWidget);
    expect(find.byType(MetricLog), findsOneWidget);

    await tester.tap(find.text(s.strings.checkin.ql_keep_editing));
    await tester.pumpAndSettle();

    // Drag the sheet down by its grab handle.
    await tester.drag(find.byType(SheetGrab), const Offset(0, 500));
    await tester.pumpAndSettle();
    expect(find.byType(MetricLog), findsOneWidget);
    expect(find.text(s.strings.checkin.ql_discard_title), findsOneWidget);

    await tester.tap(find.text(s.strings.checkin.ql_discard));
    await tester.pumpAndSettle();
    expect(find.text(s.strings.checkin.ql_title), findsNothing);
  });

  testWidgets('dragging the sheet down with nothing entered closes it', (tester) async {
    await openMood(tester);
    await tester.drag(find.byType(SheetGrab), const Offset(0, 300));
    await tester.pumpAndSettle();
    expect(find.byType(MetricLog), findsNothing);
    expect(find.text(s.strings.checkin.ql_title), findsNothing);
  });

  Future<void> openList(WidgetTester tester) async {
    s = PatientAppState();
    tester.view.physicalSize = const Size(402, 2400);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      ProviderScope(
        retry: noProviderRetry,
        child: AppScope(
          state: s,
          child: MaterialApp(
            home: Builder(
              builder: (context) => Scaffold(
                body: Center(child: TextButton(onPressed: () => showQuickLog(context), child: const Text('open'))),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
  }

  double top(WidgetTester tester, String text) => tester.getTopLeft(find.text(text)).dy;

  testWidgets('documents sit in their own group, between Vitals and Wellbeing', (tester) async {
    await openList(tester);
    final c = s.strings.checkin;
    final docs = top(tester, c.ql_add_document(Gender.other).toUpperCase());
    expect(docs, greaterThan(top(tester, s.strings.profile.m_weight)));
    expect(docs, lessThan(top(tester, c.ql_wellbeing.toUpperCase())));
  });

  testWidgets('with Vitals filtered out, documents come last', (tester) async {
    await openList(tester);
    // "Scan"/"Report" style labels match no metric or symptom.
    await tester.enterText(find.byType(TextField), s.strings.records.rec_scan_one);
    await tester.pumpAndSettle();
    expect(find.text(s.strings.checkin.ql_vitals.toUpperCase()), findsNothing);
    expect(find.text(s.strings.checkin.ql_add_document(Gender.other).toUpperCase()), findsOneWidget);
    // The search field and the tile.
    expect(find.text(s.strings.records.rec_scan_one), findsNWidgets(2));
  });

  testWidgets('symptoms are in A–Z order of their label', (tester) async {
    await openList(tester);
    final labels = find
        .descendant(of: find.byType(PCard).last, matching: find.byType(Text))
        .evaluate()
        .map((e) => (e.widget as Text).data!)
        .toList();
    final sorted = [...labels]..sort((a, b) => a.toLowerCase().compareTo(b.toLowerCase()));
    expect(labels, sorted);
  });

  testWidgets('Pulse sits in Vitals right after Oxygen', (tester) async {
    await openList(tester);
    final p = s.strings.profile;
    expect(top(tester, p.m_pulse), greaterThan(top(tester, p.m_o2)));
    expect(top(tester, p.m_pulse), lessThan(top(tester, p.m_weight)));
  });

  group('a family member is the active profile (quicklog.jsx member banner)', () {
    const kid = FamilyMember(
      id: HealthProfileId.value('hp-kid'),
      kind: ProfileKind.dependent,
      displayName: 'Test Kid',
    );

    Future<void> open(WidgetTester tester, {FamilyMember? member, bool ar = false}) async {
      s = PatientAppState()..attachFlags(flagsWith({AppFlags.motherChild: true}));
      if (ar) s.setLang(LanguageCode.ar);
      tester.view.physicalSize = const Size(402, 874);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        ProviderScope(
          retry: noProviderRetry,
          overrides: [activeFamilyMemberProvider.overrideWithValue(member)],
          child: AppScope(
            state: s,
            child: MaterialApp(
              home: Builder(
                builder: (context) => Scaffold(
                  body: Center(child: TextButton(onPressed: () => showQuickLog(context), child: const Text('open'))),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();
    }

    testWidgets('says whose profile it logs to, and how to log for yourself', (tester) async {
      await open(tester, member: kid);
      expect(find.text(s.strings.checkin.ql_self_hint(s.gender)), findsOne);
      expect(find.text('${s.strings.checkin.ql_logging_for(s.gender)}Test', findRichText: true), findsOne);
    });

    testWidgets('logging for yourself shows no hint', (tester) async {
      await open(tester);
      expect(find.text(s.strings.checkin.ql_self_hint(s.gender)), findsNothing);
    });

    testWidgets('the Arabic hint addresses the patient by gender', (tester) async {
      await open(tester, member: kid, ar: true);
      expect(find.text(s.strings.checkin.ql_self_hint(s.gender)), findsOne);
      expect(s.strings.checkin.ql_self_hint(Gender.female), 'لتسجّلي لنفسك، اختاري ملفك من أعلى الشاشة الرئيسية.');
      expect(s.strings.checkin.ql_self_hint(Gender.male), 'لتسجّل لنفسك، اختر ملفك من أعلى الشاشة الرئيسية.');
      expect(s.strings.checkin.ql_logging_for(Gender.female), 'تسجّلين لـ');
    });

    // quicklog.jsx FLAT_ITEMS: a child (under 18) has no blood pressure or
    // glucose rows; an adult member and you keep the full list.
    final now = DateTime.now();
    final child = FamilyMember(
      id: const HealthProfileId.value('hp-child'),
      kind: ProfileKind.dependent,
      displayName: 'Test Child',
      dateOfBirth: DateTime(now.year - 6),
    );
    final grownUp = FamilyMember(
      id: const HealthProfileId.value('hp-adult'),
      kind: ProfileKind.dependent,
      displayName: 'Test Adult',
      dateOfBirth: DateTime(now.year - 40),
    );
    Finder row(String label) => find.text(label, skipOffstage: false);

    testWidgets('a child gets the child readings only', (tester) async {
      await open(tester, member: child);
      final p = s.strings.profile;
      expect(row(p.m_bp), findsNothing);
      expect(row(p.m_glucose), findsNothing);
      for (final l in [p.m_o2, p.m_pulse, p.m_weight, p.m_mood, p.m_pain]) {
        expect(row(l), findsOne, reason: l);
      }
      expect(row(s.strings.checkin.full_checkin), findsNothing, reason: 'its BP/glucose promise is adult');
    });

    for (final (who, m) in [('an adult member', grownUp), ('you', null)]) {
      testWidgets('$who keeps blood pressure and glucose', (tester) async {
        await open(tester, member: m);
        final p = s.strings.profile;
        for (final l in [p.m_bp, p.m_glucose, p.m_o2, p.m_pulse, p.m_weight, p.m_mood, p.m_pain]) {
          expect(row(l), findsOne, reason: l);
        }
        expect(row(s.strings.checkin.full_checkin), findsOne);
      });
    }
  });
}
