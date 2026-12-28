import 'package:core/core.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:medications/medications.dart';
import 'package:medications/src/i18n/strings.dart';
import 'package:mocktail/mocktail.dart';

import 'support.dart';

/// Behaviour of the module's screens over a mocked data source.
void main() {
  late MockDao dao;
  final now = DateTime.now();
  DateTime today(int h, [int m = 0]) => DateTime(now.year, now.month, now.day, h, m);

  setUpAll(() {
    registerFallbackValue(testMed('fallback'));
    registerFallbackValue(const MedicationId.value('fallback'));
    registerFallbackValue(testEvent('fallback', testMed('fallback'), DateTime(2026), DoseOutcome.taken));
  });

  setUp(() {
    dao = MockDao();
    when(() => dao.put(any(), any())).thenAnswer((_) async {});
    when(() => dao.insertDoseEvent(any())).thenAnswer((_) async {});
    when(() => dao.watchAll(scope: testProfile)).thenAnswer((_) => Stream.value(const []));
  });

  Future<GoRouter> pumpAt(
    WidgetTester tester,
    String location, {
    UserId? user = testUser,
    List<Override> overrides = const [],
  }) async {
    tester.view
      ..physicalSize = const Size(402, 1400)
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final router = GoRouter(initialLocation: location, routes: medicationRoutes);
    addTearDown(router.dispose);
    await tester.pumpWidget(
      ProviderScope(
        retry: noProviderRetry,
        overrides: [
          medicationsDataSourceProvider.overrideWithValue(dao),
          currentUserIdProvider.overrideWithValue(user),
          currentProfileIdProvider.overrideWithValue(testProfile),
          syncedDoseRulesProvider.overrideWithValue(true),
          ...overrides,
        ],
        child: MaterialApp.router(routerConfig: router),
      ),
    );
    await tester.pumpAndSettle();
    return router;
  }

  String path(GoRouter router) => router.routerDelegate.currentConfiguration.uri.path;

  Future<void> tapAndSettle(WidgetTester tester, Finder finder) async {
    await tester.tap(finder);
    await tester.pumpAndSettle();
  }

  Medication saved() => verify(() => dao.put(any(), captureAny())).captured.single as Medication;

  group('add', () {
    Future<void> save(WidgetTester tester) => tapAndSettle(tester, find.text('Save medication'));

    testWidgets('saves what the form holds and returns to the list', (tester) async {
      final router = await pumpAt(tester, '/medications/add');
      await tester.enterText(find.byType(TextField).at(0), ' Testamol ');
      await tester.enterText(find.byType(TextField).at(1), ' 1 unit ');
      await tapAndSettle(tester, find.byType(SwitchListTile));
      await save(tester);

      final med = saved();
      expect((med.name, med.doseAmount, med.isControlled), ('Testamol', '1 unit', true));
      expect(med.scheduleConfig, const ScheduleConfig(times: ['08:00']));
      expect(med.endDate, isNull);
      expect(path(router), '/medications');
    });

    testWidgets('a weekly schedule saves its days sorted, and needs at least one', (tester) async {
      await pumpAt(tester, '/medications/add');
      await tester.enterText(find.byType(TextField).at(0), 'Testamol');
      await tapAndSettle(tester, find.text('Custom'));
      for (final day in ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun']) {
        await tapAndSettle(tester, find.bySemanticsLabel(day));
      }
      await save(tester);
      expect(find.text('Select at least one day'), findsOne);
      verifyNever(() => dao.put(any(), any()));

      await tapAndSettle(tester, find.bySemanticsLabel('Fri'));
      await tapAndSettle(tester, find.bySemanticsLabel('Mon'));
      await save(tester);

      final med = saved();
      expect(med.doseAmount, isNull);
      expect(med.scheduleType, ScheduleType.custom);
      expect(med.scheduleConfig.days, [1, 5]);
    });

    testWidgets('reminder times can be added, edited and removed; a cancelled picker changes nothing', (tester) async {
      await pumpAt(tester, '/medications/add');
      final rows = find.byIcon(Icons.schedule);
      expect(find.byTooltip('Remove time'), findsNothing);

      await tapAndSettle(tester, find.text('Add time'));
      await tapAndSettle(tester, find.text('Cancel'));
      expect(rows, findsOne);

      await tapAndSettle(tester, find.text('Add time'));
      await tapAndSettle(tester, find.text('OK'));
      expect(rows, findsNWidgets(2));

      await tapAndSettle(tester, rows.first);
      await tapAndSettle(tester, find.text('Cancel'));
      await tapAndSettle(tester, rows.first);
      await tapAndSettle(tester, find.text('OK'));
      expect(rows, findsNWidgets(2));

      await tapAndSettle(tester, find.byTooltip('Remove time').last);
      expect(rows, findsOne);
      expect(find.byTooltip('Remove time'), findsNothing);
    });

    testWidgets('start and end dates are picked and the end date can be cleared', (tester) async {
      await pumpAt(tester, '/medications/add');
      await tester.enterText(find.byType(TextField).at(0), 'Testamol');
      String iso(DateTime d) => '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';
      Future<void> pick(Finder button, String day) async {
        await tapAndSettle(tester, button);
        await tapAndSettle(tester, find.text(day).last);
        await tapAndSettle(tester, find.text('Confirm'));
      }

      await pick(find.text(iso(now)), '1');
      expect(find.text(iso(DateTime(now.year, now.month))), findsOne);

      await tapAndSettle(tester, find.text('Not set'));
      await tapAndSettle(tester, find.bySemanticsLabel('Close'));
      expect(find.text('Not set'), findsOne);

      await pick(find.text('Not set'), '28');
      expect(find.text(iso(DateTime(now.year, now.month, 28))), findsOne);
      await tapAndSettle(tester, find.byTooltip('Clear'));
      expect(find.text('Not set'), findsOne);

      await pick(find.text('Not set'), '28');
      await tapAndSettle(tester, find.text('Save medication'));
      final med = saved();
      expect(med.startDate, DateTime(now.year, now.month));
      expect(med.endDate, DateTime(now.year, now.month, 28));
    });

    testWidgets('a failed save says so and the button works again', (tester) async {
      when(() => dao.put(any(), any())).thenThrow(const StorageWriteException('no'));
      final router = await pumpAt(tester, '/medications/add');
      await tester.enterText(find.byType(TextField).at(0), 'Testamol');
      await save(tester);

      expect(find.text("Couldn't save this medicine. Try again."), findsOne);
      expect(path(router), '/medications/add');
      expect(tester.widget<BalsmButton>(find.byType(BalsmButton)).loading, isFalse);
    });

    testWidgets('signed out, nothing is saved', (tester) async {
      await pumpAt(tester, '/medications/add', user: null);
      await tester.enterText(find.byType(TextField).at(0), 'Testamol');
      await save(tester);
      verifyNever(() => dao.put(any(), any()));
      expect(tester.widget<BalsmButton>(find.byType(BalsmButton)).loading, isFalse);
    });
  });

  group('list', () {
    testWidgets('the add button and a row navigate; rows show dose, schedule and status', (tester) async {
      when(() => dao.watchAll(scope: testProfile)).thenAnswer(
        (_) => Stream.value([
          testMed('a', dose: '1 unit'),
          testMed('b', name: 'Placebex', end: DateTime(2001)),
        ]),
      );
      when(() => dao.getDoseEvents(any())).thenAnswer((_) async => const []);
      final router = await pumpAt(tester, '/medications');
      final m = medicationsMessagesOf('en');

      expect(find.textContaining('1 unit · ${m.scheduleDailyAt('08:00')}'), findsOne);
      expect(find.text(m.active), findsOne);
      expect(find.text(m.inactive), findsOne);

      await tapAndSettle(tester, find.text('Testamol'));
      expect(find.text(m.historyTitle), findsOne);
      expect(find.text(m.historyEmpty), findsOne);

      router.go('/medications');
      await tester.pumpAndSettle();
      await tapAndSettle(tester, find.byType(FloatingActionButton));
      expect(path(router), '/medications/add');
    });

    testWidgets('a load failure can be retried', (tester) async {
      when(() => dao.watchAll(scope: testProfile)).thenAnswer((_) => Stream.error(StateError('x')));
      await pumpAt(tester, '/medications');
      final m = medicationsMessagesOf('en');
      expect(find.text(m.listLoadError), findsOne);

      when(() => dao.watchAll(scope: testProfile)).thenAnswer((_) => Stream.value(const []));
      await tapAndSettle(tester, find.text('Retry'));
      expect(find.text(m.list.empty), findsOne);
    });
  });

  group('history', () {
    testWidgets('shows every outcome, a snooze time and a correction', (tester) async {
      final med = testMed('a');
      when(() => dao.getDoseEvents(med.id)).thenAnswer(
        (_) async => [
          testEvent('1', med, today(8), DoseOutcome.taken),
          testEvent('2', med, today(8), DoseOutcome.skipped),
          testEvent('3', med, today(8), DoseOutcome.missed),
          testEvent('4', med, today(8), DoseOutcome.snoozed, snoozeUntil: today(9, 30)),
          testEvent('5', med, today(8), DoseOutcome.correction, parent: const DoseEventId.value('1')),
        ],
      );
      await pumpAt(tester, '/medications/${Uri.encodeComponent(med.id.storeKey())}/history');
      final m = medicationsMessagesOf('en');

      for (final label in [
        m.outcome.taken,
        m.outcome.skipped,
        m.outcome.missed,
        m.outcome.snoozed,
        m.outcome.corrected,
      ]) {
        expect(find.text(label), findsOne);
      }
      expect(find.text(m.snoozedUntil('09:30')), findsOne);
      expect(find.text(m.noLongerCounts), findsOne);
    });

    testWidgets('a load failure can be retried', (tester) async {
      final med = testMed('a');
      when(() => dao.getDoseEvents(med.id)).thenAnswer((_) async => throw StateError('x'));
      await pumpAt(tester, '/medications/${Uri.encodeComponent(med.id.storeKey())}/history');
      final m = medicationsMessagesOf('en');
      expect(find.text(m.historyLoadError), findsOne);

      when(() => dao.getDoseEvents(med.id)).thenAnswer((_) async => const []);
      await tapAndSettle(tester, find.text('Retry'));
      expect(find.text(m.historyEmpty), findsOne);
    });
  });

  group('today', () {
    final med = testMed('a', dose: '1 unit');
    final m = medicationsMessagesOf('en');

    void stubDoses(List<DoseEvent> events, {Medication? medication}) {
      final item = medication ?? med;
      when(() => dao.findAll(scope: testProfile)).thenAnswer((_) async => [item]);
      when(() => dao.getDoseEvents(item.id, from: any(named: 'from'), to: any(named: 'to')))
          .thenAnswer((_) async => events);
    }

    DoseEvent recorded() => verify(() => dao.insertDoseEvent(captureAny())).captured.single as DoseEvent;

    for (final (action, outcome) in [
      ('Take', DoseOutcome.taken),
      ('Skip', DoseOutcome.skipped),
      ('Snooze', DoseOutcome.snoozed),
    ]) {
      testWidgets('$action records that outcome for the slot and announces it', (tester) async {
        stubDoses(const []);
        await pumpAt(tester, '/medications/today');
        final before = DateTime.now();
        await tapAndSettle(tester, find.byTooltip(action));

        final event = recorded();
        expect((event.outcome, event.scheduledAt, event.medicationId), (outcome, today(8), med.id));
        expect(tester.takeAnnouncements().single.message, startsWith('Testamol, '));
        final snooze = event.snoozeUntil?.difference(before).inMinutes;
        expect(snooze, outcome == DoseOutcome.snoozed ? 30 : null);
      });
    }

    testWidgets('a failed record says so', (tester) async {
      stubDoses(const []);
      when(() => dao.insertDoseEvent(any())).thenThrow(const StorageWriteException('no'));
      await pumpAt(tester, '/medications/today');
      await tapAndSettle(tester, find.byTooltip('Take'));
      expect(find.text(m.recordError), findsOne);
    });

    for (final (outcome, label) in [
      (DoseOutcome.taken, m.outcome.taken),
      (DoseOutcome.skipped, m.outcome.skipped),
      (DoseOutcome.snoozed, m.outcome.snoozed),
    ]) {
      testWidgets('a $outcome dose shows its state and no actions', (tester) async {
        stubDoses([testEvent('1', med, today(8), outcome)]);
        await pumpAt(tester, '/medications/today');
        expect(find.text(label), findsOne);
        expect(find.byTooltip('Take'), findsNothing);
        expect(find.text(m.missedBanner), findsNothing);
      });
    }

    testWidgets('an undone dose is offered again', (tester) async {
      stubDoses([
        testEvent('1', med, today(8), DoseOutcome.taken),
        testEvent('2', med, today(8), DoseOutcome.correction, parent: const DoseEventId.value('1')),
      ]);
      await pumpAt(tester, '/medications/today');
      expect(find.byTooltip('Take'), findsOne);
    });

    testWidgets('a missed dose raises the banner', (tester) async {
      stubDoses([testEvent('1', med, today(8), DoseOutcome.missed)]);
      await pumpAt(tester, '/medications/today');
      expect(find.text(m.missedBanner), findsOne);
    });

    testWidgets('a load failure can be retried, and pulling down reloads', (tester) async {
      when(() => dao.findAll(scope: testProfile)).thenAnswer((_) async => throw StateError('x'));
      await pumpAt(tester, '/medications/today');
      expect(find.text(m.todayLoadError), findsOne);

      when(() => dao.findAll(scope: testProfile)).thenAnswer((_) async => []);
      await tapAndSettle(tester, find.text('Retry'));
      expect(find.text(m.todayEmpty), findsOne);
      clearInteractions(dao);

      await tester.fling(find.byType(SingleChildScrollView), const Offset(0, 400), 1000);
      await tester.pumpAndSettle();
      verify(() => dao.findAll(scope: testProfile)).called(1);
    });

    testWidgets('the dedup notice stays dismissed', (tester) async {
      stubDoses(const []);
      await pumpAt(tester, '/medications/today');
      await tapAndSettle(tester, find.byTooltip('Dismiss'));
      expect(find.text(m.dedupBody), findsNothing);
    });

    testWidgets('a deep-linked dose is scrolled to, highlighted, then released', (tester) async {
      final times = List.generate(14, (i) => '${(i + 1).toString().padLeft(2, '0')}:00');
      stubDoses(const [], medication: testMed('a', config: ScheduleConfig(times: times)));
      final slot = 'a@${today(9).toIso8601String()}';
      // Short enough that the 09:00 row starts below the fold.
      tester.view
        ..physicalSize = const Size(402, 500)
        ..devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        ProviderScope(
          retry: noProviderRetry,
          overrides: [
            medicationsDataSourceProvider.overrideWithValue(dao),
            currentProfileIdProvider.overrideWithValue(testProfile),
          ],
          child: MaterialApp(home: TodayScreen(highlightDoseId: slot)),
        ),
      );
      await tester.pumpAndSettle();

      Finder highlighted() => find.byWidgetPredicate(
            (w) => w is AnimatedContainer && (w.decoration as BoxDecoration?)?.border != null,
          );
      expect(highlighted(), findsOne);
      expect(tester.state<ScrollableState>(find.byType(Scrollable)).position.pixels, greaterThan(0));

      await tester.pump(const Duration(seconds: 3));
      await tester.pumpAndSettle();
      expect(highlighted(), findsNothing);
    });

    testWidgets('the today route passes the deep-linked dose id', (tester) async {
      stubDoses(const []);
      await pumpAt(tester, '/medications/today?highlightDoseId=unknown');
      expect(tester.widget<TodayScreen>(find.byType(TodayScreen)).highlightDoseId, 'unknown');
    });
  });
}
