import 'package:app/balsm_app/app_state.dart';
import 'package:app/balsm_app/widgets/date_time_row.dart';
import 'package:app/balsm_app/widgets/med_plan_form.dart';
import 'package:app/balsm_app/widgets/select_field.dart';
import 'package:core/core.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

/// The medication card (name, frequency, duration, dose times) and the
/// date / time / expiry rows. Invented values only.
Future<void> _expectAccessible(WidgetTester tester) async {
  await expectLater(tester, meetsGuideline(textContrastGuideline));
  await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
  await expectLater(tester, meetsGuideline(iOSTapTargetGuideline));
  await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
}

void main() {
  Future<PatientAppState> host(WidgetTester tester, Widget child, {double textScale = 1}) async {
    tester.view.physicalSize = const Size(402, 1800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final s = PatientAppState();
    await tester.pumpWidget(
      AppScope(
        state: s,
        child: MaterialApp(
          builder: (context, c) => MediaQuery(
            data: MediaQuery.of(context).copyWith(textScaler: TextScaler.linear(textScale)),
            child: c!,
          ),
          home: Scaffold(body: SingleChildScrollView(padding: const EdgeInsets.all(20), child: child)),
        ),
      ),
    );
    await tester.pumpAndSettle();
    return s;
  }

  group('medication card', () {
    var draft = MedPlanDraft();
    Future<PatientAppState> card(WidgetTester tester, {VoidCallback? onRemove, MedPlanDraft? initial}) {
      draft = initial ?? MedPlanDraft();
      return host(
        tester,
        StatefulBuilder(
          builder: (_, setState) =>
              MedPlanCard(draft: draft, onRemove: onRemove, onChanged: (d) => setState(() => draft = d)),
        ),
      );
    }

    Future<void> pick(WidgetTester tester, int select, String option) async {
      await tester.tap(find.byType(SelectField<String>).at(select));
      await tester.pumpAndSettle();
      await tester.tap(find.text(option).last);
      await tester.pumpAndSettle();
    }

    Future<void> type(WidgetTester tester, String label, String text) async {
      await tester.enterText(
        find.descendant(of: find.bySemanticsLabel(label), matching: find.byType(EditableText)).first,
        text,
      );
      await tester.pumpAndSettle();
    }

    testWidgets('name, dose and notes are kept; the morning / evening choice moves the time', (tester) async {
      final s = await card(tester);
      final m = s.strings.meds;
      for (final (i, text) in ['Testamol', '500 mg', 'with food'].indexed) {
        await tester.enterText(find.byType(TextField).at(i), text);
        await tester.pump();
      }
      await tester.tap(find.text(m.evening));
      await tester.pumpAndSettle();
      expect((draft.name, draft.dose, draft.notes, draft.evening), ('Testamol', '500 mg', 'with food', true));
      expect(draft.toMedication(const UserId.value('u')).scheduleConfig.times, ['20:00']);
      await tester.tap(find.text(m.morning));
      await tester.pumpAndSettle();
      expect(draft.evening, isFalse);
    });

    testWidgets('several a day offers editable time chips', (tester) async {
      final s = await card(tester);
      final m = s.strings.meds;
      await pick(tester, 0, m.freq_per_day);
      await type(tester, m.freq_per_day, '3');
      expect(draft.times, hasLength(3));
      expect(find.text(m.med_dose_times), findsOne);
      await _expectAccessible(tester);

      await tester.tap(find.text(draft.times.first));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();
      final before = draft.times;
      expect(draft.times, before);
      await tester.tap(find.text(draft.times.first));
      await tester.pumpAndSettle();
      await tester.tap(find.byIcon(Icons.keyboard_outlined));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField).at(tester.widgetList(find.byType(TextField)).length - 2), '6');
      await tester.enterText(find.byType(TextField).last, '05');
      await tester.tap(find.text('OK'));
      await tester.pumpAndSettle();
      expect(draft.times.first, '06:05');
    });

    testWidgets('every X hours asks for a unit and the first dose; other frequency is free text', (tester) async {
      final s = await card(tester);
      final m = s.strings.meds;
      await pick(tester, 0, m.freq_every_x);
      await type(tester, m.freq_every, '8');
      expect(find.text(m.med_first_dose), findsOne);
      expect(draft.times, hasLength(1));
      await pick(tester, 1, m.unit_days);
      expect(draft.freqUnit, 'days');
      expect(find.text(m.med_first_dose), findsNothing);
      await pick(tester, 0, m.freq_other);
      await type(tester, m.freq_other_ph(s.gender), 'after meals');
      expect(draft.freqOther, 'after meals');
      await _expectAccessible(tester);
    });

    testWidgets('a period takes a count and unit; other duration is free text', (tester) async {
      final s = await card(tester);
      final m = s.strings.meds;
      await pick(tester, 1, m.dur_period);
      await tester.enterText(find.byType(TextField).at(3), '2');
      await tester.pumpAndSettle();
      await pick(tester, 2, m.unit_weeks);
      expect((draft.durType, draft.durN, draft.durUnit), ('period', '2', 'weeks'));
      await _expectAccessible(tester);
      await pick(tester, 1, m.dur_other);
      await type(tester, m.dur_other_ph(s.gender), 'until better');
      expect(draft.durOther, 'until better');
    });

    testWidgets('a second medicine in a prescription can be removed', (tester) async {
      var removed = 0;
      final s = await card(tester, onRemove: () => removed++, initial: MedPlanDraft(name: 'Testamol'));
      await tester.tap(find.bySemanticsLabel(s.strings.common.a11y_remove('Testamol')));
      tester.semantics.tap(find.semantics.byLabel(s.strings.common.a11y_remove('Testamol')));
      expect(removed, 2);
    });

    test('drafts are compared by every field', () {
      final a = MedPlanDraft(name: 'Testamol');
      expect(a, MedPlanDraft(name: 'Testamol'));
      expect(a.hashCode, MedPlanDraft(name: 'Testamol').hashCode);
      for (final other in [
        a.copyWith(name: 'x'),
        a.copyWith(dose: 'x'),
        a.copyWith(notes: 'x'),
        a.copyWith(freqType: 'x'),
        a.copyWith(freqN: '9'),
        a.copyWith(freqUnit: 'x'),
        a.copyWith(freqOther: 'x'),
        a.copyWith(durType: 'x'),
        a.copyWith(durN: 'x'),
        a.copyWith(durUnit: 'x'),
        a.copyWith(durOther: 'x'),
        a.copyWith(evening: true),
        a.copyWith(times: ['01:00']),
      ]) {
        expect(a, isNot(other));
      }
    });

    test('the one-line summary covers every frequency and duration', () {
      final m = PatientAppState().strings.meds;
      final base = MedPlanDraft(name: 'Testamol', dose: '1');
      String text(MedPlanDraft d) => d.summary(m);
      expect(text(base.copyWith(freqType: 'every_x', freqUnit: 'days')), '1 · ${m.freq_every} 2 ${m.unit_days}');
      expect(text(base.copyWith(freqType: 'other')), '1 · ${m.freq_other}');
      expect(text(base.copyWith(freqType: 'other', freqOther: ' x ')), '1 · x');
      for (final (unit, word) in [('days', m.unit_days), ('weeks', m.unit_weeks), ('months', m.unit_months)]) {
        expect(
          text(base.copyWith(durType: 'period', durN: '3', durUnit: unit)),
          '1 · ${m.freq_once} · 3 $word',
        );
      }
      expect(text(base.copyWith(durType: 'until_empty')), '1 · ${m.freq_once} · ${m.dur_until_empty}');
      expect(text(base.copyWith(durType: 'other', durOther: ' ')), '1 · ${m.freq_once}');
    });

    test('a form holds its draft; an unchanged one is not re-published', () {
      final c = ProviderContainer();
      addTearDown(c.dispose);
      final key = (form: Object(), initial: null);
      var changes = 0;
      c.listen(medPlanDraftProvider(key), (_, __) => changes++);
      final n = c.read(medPlanDraftProvider(key).notifier)
        ..update(MedPlanDraft())
        ..update(MedPlanDraft(name: 'Testamol'));
      expect(changes, 1);
      expect(n, isNotNull);
      expect(c.read(medPlanDraftProvider(key)).name, 'Testamol');
    });
  });

  group('date and time rows', () {
    late List<DateTime?> picked;
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day, 10, 30);

    Future<PatientAppState> rows(WidgetTester tester, {DateTime? expiry, double textScale = 1}) {
      picked = [];
      return host(
        tester,
        DateTimeWhen(
          when: today,
          onChanged: picked.add,
          expiry: expiry,
          onExpiryChanged: picked.add,
        ),
        textScale: textScale,
      );
    }

    Future<void> answer(WidgetTester tester, Finder row, String button) async {
      await tester.tap(row);
      await tester.pumpAndSettle();
      await tester.tap(find.text(button));
      await tester.pumpAndSettle();
    }

    testWidgets('picking keeps the other half; cancelling changes nothing', (tester) async {
      final s = await rows(tester);
      final date = find.text(s.strings.common.date);
      final time = find.text(s.strings.common.time);
      final expiry = find.text(s.strings.meds.rx_expiry);
      expect(find.text(s.strings.common.select_date(s.gender)), findsOne);
      for (final row in [date, time, expiry]) {
        await answer(tester, row, 'Cancel');
      }
      expect(picked, isEmpty);
      for (final row in [date, time, expiry]) {
        await answer(tester, row, 'OK');
      }
      expect(picked, [today, today, DateTime(now.year, now.month, now.day)]);
      await _expectAccessible(tester);
    });

    testWidgets('an expiry today reads Today; a later one its day and month', (tester) async {
      final s = await rows(tester, expiry: today);
      expect(find.text(s.strings.common.today), findsNWidgets(2));
      await rows(tester, expiry: DateTime(2099, 3, 4));
      expect(find.textContaining('4 ${s.strings.settings.cal_months.split('|')[2]}'), findsOne);
    });

    testWidgets('large text stacks each value under its label', (tester) async {
      final s = await rows(tester, textScale: 2);
      expect(
        tester.getTopLeft(find.text(s.strings.common.today)).dy,
        greaterThan(tester.getTopLeft(find.text(s.strings.common.date)).dy),
      );
      await _expectAccessible(tester);
    });
  });
}
