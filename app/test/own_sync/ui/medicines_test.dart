import 'package:app/balsm_app/app_state.dart';
import 'package:app/balsm_app/own_sync/own_sync.dart';
import 'package:app/balsm_app/own_sync/ui/own_sync_attention.dart';
import 'package:app/balsm_app/screens/meds_screen.dart';
import 'package:app/balsm_app/screens/report_flow.dart';
import 'package:core/core.dart';
import 'package:core/own_sync.dart';
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:medications/medications.dart';

import '../support/sync_reviews.dart';
import '../support/sync_screen.dart';

/// The medicines tab with sync: two plans, doses the phones do not agree on,
/// and a phone that may not know of a dose. Invented medicines only.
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

  setUp(() async {
    db = AppDatabase(NativeDatabase.memory());
    source = DriftMedicationsDataSource(db, () => selfId);
    await source.put(med.id, med);
  });
  tearDown(() => db.close());

  var entries = 0;
  Future<void> logged(DoseOutcome outcome, DateTime recorded, {DateTime? slot, String? dose}) => source.insertDoseEvent(
        DoseEvent(
          id: DoseEventId.value('e${entries++}'),
          medicationId: med.id,
          scheduledAt: slot ?? at(8),
          recordedAt: recorded,
          outcome: outcome,
          loggedDose: dose,
        ),
      );

  final medsSync = emptyPolicy.all(SyncKind.meds);
  OwnSync synced({Duration ago = const Duration(minutes: 5), List<SyncReview> reviews = const []}) =>
      syncing(medsSync, syncedAt: DateTime.now().subtract(ago), reviews: reviews);

  Future<SyncScreen> open(WidgetTester tester, OwnSync sync, {LanguageCode lang = LanguageCode.en}) => SyncScreen.pump(
        tester,
        sync,
        db: db,
        lang: lang,
        size: const Size(390, 2200),
        home: (_) => const Scaffold(body: MedsScreen()),
      );

  Future<SyncScreen> openDose(WidgetTester tester, OwnSync sync) async {
    final screen = await open(tester, sync);
    await tester.tap(find.bySemanticsLabel(RegExp('^Inventol, .*08:00')));
    await SyncScreen.settle(tester);
    return screen;
  }

  Future<List<DoseEvent>> stored() => source.getDoseEvents(med.id);
  Future<DoseLog> log() async => DoseLog(await stored());

  group('a phone that has not synced for', () {
    const warning = 'Doses logged on your other phone may be missing.';

    for (final (what, ago, title) in const [
      ('over an hour', Duration(hours: 1, minutes: 1), 'Last synced 1 hour ago'),
      ('three hours', Duration(hours: 3, minutes: 1), 'Last synced 3 hours ago'),
      ('days', Duration(days: 4), 'Last synced 4 days ago'),
    ]) {
      testWidgets('$what says when it last did', (tester) async {
        await open(tester, synced(ago: ago));
        expect(find.text(title), findsOneWidget);
      });
    }

    testWidgets('three hours says what may be missing', (tester) async {
      await open(tester, synced(ago: const Duration(hours: 3)));
      expect(find.text(warning), findsOneWidget);
    });

    testWidgets('three hours says it where a dose is logged too', (tester) async {
      await openDose(tester, synced(ago: const Duration(hours: 3)));
      expect(find.descendant(of: find.byType(BottomSheet), matching: find.text(warning)), findsOneWidget);
    });

    testWidgets('three hours still logs the dose', (tester) async {
      await openDose(tester, synced(ago: const Duration(hours: 3)));
      await tester.tap(find.text('Taken'));
      await SyncScreen.settle(tester);
      expect((await log()).outcome, DoseOutcome.taken);
    });

    testWidgets('three hours can sync from there', (tester) async {
      final screen = await open(tester, synced(ago: const Duration(hours: 3)));
      await tapId(tester, 'ownSync.card.staleDoses.sync');
      expect(screen.sync.asked, ['sync now']);
    });

    testWidgets('fifty-nine minutes says nothing', (tester) async {
      await open(tester, synced(ago: const Duration(minutes: 59)));
      expect(find.text(warning), findsNothing);
    });

    testWidgets('fifty-nine minutes says it once the hour has passed', (tester) async {
      await open(tester, synced(ago: const Duration(minutes: 59, seconds: 59)));
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 1100)));
      await tester.pump(const Duration(minutes: 1));
      await tester.pump();
      expect(find.text(warning), findsOneWidget);
    });

    testWidgets('days says nothing when only other kinds sync', (tester) async {
      await open(tester, syncing(careForAll, syncedAt: now.subtract(const Duration(days: 4))));
      expect(find.text(warning), findsNothing);
    });
  });

  group('the check-in', () {
    Future<void> openIt(WidgetTester tester, {Duration ago = const Duration(minutes: 5)}) async {
      await SyncScreen.pump(
        tester,
        synced(ago: ago),
        db: db,
        size: const Size(390, 6000),
        home: (_) => Opener((context) async => openCheckin(context)),
      );
      await tapId(tester, 'open');
    }

    testWidgets('warns before a dose is marked too', (tester) async {
      await openIt(tester, ago: const Duration(hours: 3));
      expect(
        find.text('Doses logged on your other phone may be missing.', skipOffstage: false),
        findsOneWidget,
      );
    });

    testWidgets('says when a medicine was logged as taken', (tester) async {
      await logged(DoseOutcome.taken, at(8, 2));
      await openIt(tester);
      expect(find.text('Logged as taken at 08:02', skipOffstage: false), findsOneWidget);
    });

    testWidgets('asks about a medicine that is taken', (tester) async {
      await openIt(tester);
      expect(find.text('Inventol', skipOffstage: false), findsOneWidget);
    });

    testWidgets('does not ask about a stopped one', (tester) async {
      await source.delete(med.id);
      await openIt(tester);
      expect(find.text('Inventol', skipOffstage: false), findsNothing);
    });
  });

  group('two plans', () {
    final review = planReview(
      planOf(),
      planOf({
        'dose_amount': '10 mg',
        'schedule_type': 'everyHours',
        'schedule_config': '{"times":["06:00"],"interval":6}',
        'end_date': '2099-05-11T00:00:00.000',
        'is_controlled': 1,
      }),
    );
    const one = 'Inventol · 5 mg\nEvery day at 08:00, 20:00\nFirst day: May 3, 2026\nNo end date';
    const two = 'Inventol · 10 mg\nEvery 6 hours from 06:00\nFirst day: May 3, 2026\nLast day: May 10, 2099\n'
        'Controlled medicine';

    for (final (where, home) in <(String, Widget Function(PatientAppState))>[
      ('on the medicines screen', (_) => const Scaffold(body: MedsScreen())),
      ('in Storage & cloud', (s) => Scaffold(body: SingleChildScrollView(child: OwnSyncAttention(s: s)))),
    ]) {
      for (final plan in [one, two]) {
        testWidgets('${plan.split('\n').first} is shown in full $where', (tester) async {
          await SyncScreen.pump(
            tester,
            synced(reviews: [review]),
            db: db,
            size: const Size(390, 2400),
            home: home,
          );
          expect(find.text(plan), findsOneWidget);
        });
      }
    }

    testWidgets('say what differs', (tester) async {
      await open(tester, synced(reviews: [review]));
      expect(find.textContaining('What differs: amount, times, dates, controlled medicine'), findsOneWidget);
    });

    testWidgets('are said on each dose of the medicine', (tester) async {
      await open(tester, synced(reviews: [review]));
      expect(find.bySemanticsLabel(RegExp('^Inventol, .*Two versions. Choose the right one above.')), findsOneWidget);
    });

    testWidgets('end with the plan that was chosen', (tester) async {
      final screen = await open(tester, synced(reviews: [review]));
      await tapId(tester, 'ownSync.card.review.med-x.1');
      expect(screen.sync.asked.single, startsWith('use Inventol, 10 mg, everyHours'));
    });

    testWidgets("of a family member are not on the patient's screen", (tester) async {
      final childs = SyncReview(
        key: review.key,
        kind: review.kind,
        profile: 'test-child',
        versions: review.versions,
        deletedAt: null,
      );
      await open(tester, synced(reviews: [childs]));
      expect(find.text('Changed on two phones'), findsNothing);
    });

    testWidgets('of which one was stopped say so', (tester) async {
      final stopped = planReview(planOf(), planOf({'end_date': '2026-05-05T10:00:00.000'}));
      await open(tester, synced(reviews: [stopped]));
      expect(find.textContaining('Stopped. Last day: May 5, 2026'), findsOneWidget);
    });
  });

  group('taken on one phone and skipped on the other', () {
    setUp(() async {
      await logged(DoseOutcome.taken, at(8, 2));
      await logged(DoseOutcome.skipped, at(8, 5));
    });

    testWidgets('reads as taken, with both', (tester) async {
      await open(tester, synced());
      expect(
        find.bySemanticsLabel('Inventol, 5 mg, 08:00, Taken, Recorded differently: Taken 08:02, Skipped 08:05'),
        findsOneWidget,
      );
    });

    testWidgets('asks which is right', (tester) async {
      await openDose(tester, synced());
      expect(
        find.text('This dose was recorded differently, maybe on two phones. What happened?'),
        findsOneWidget,
      );
    });

    testWidgets('is settled by the answer', (tester) async {
      await openDose(tester, synced());
      await tester.tap(find.text('Skip'));
      await SyncScreen.settle(tester);
      final settled = await log();
      expect((settled.outcome, settled.isDisputed), (DoseOutcome.skipped, false));
    });
  });

  testWidgets('taken on both phones is one row with both times', (tester) async {
    await logged(DoseOutcome.taken, at(8, 2));
    await logged(DoseOutcome.taken, at(8, 20));
    await open(tester, synced());
    expect(
      find.bySemanticsLabel('Inventol, 5 mg, 08:00, Taken, Logged as taken more than once: 08:02, 08:20'),
      findsOneWidget,
    );
  });

  testWidgets('taken outside its times is a row of its own', (tester) async {
    await logged(DoseOutcome.taken, at(10, 17), slot: at(10, 17), dose: '2 mg');
    await open(tester, synced());
    expect(find.bySemanticsLabel('Inventol, 2 mg, 10:17, Taken, Logged outside its dose times'), findsOneWidget);
  });

  testWidgets('and is said on the dose that is still open', (tester) async {
    await logged(DoseOutcome.taken, at(10, 17), slot: at(10, 17));
    await open(tester, synced());
    expect(
      find.bySemanticsLabel(RegExp('^Inventol, 5 mg, 08:00, .*(Also logged as taken today|Check: logged at):? 10:17')),
      findsOneWidget,
    );
  });

  group('undo', () {
    Future<void> undo(WidgetTester tester) async {
      await logged(DoseOutcome.taken, at(8, 2));
      await openDose(tester, synced());
      await tester.tap(find.text('Undo, it’s not logged'));
      await SyncScreen.settle(tester);
      await tester.pump();
    }

    testWidgets('opens the dose again', (tester) async {
      await undo(tester);
      expect((await log()).outcome, isNull);
    });

    testWidgets('is announced', (tester) async {
      await undo(tester);
      expect(tester.takeAnnouncements(), contains(isAccessibilityAnnouncement('Inventol, No longer logged')));
    });
  });

  testWidgets('a snoozed dose can be logged as taken', (tester) async {
    await logged(DoseOutcome.snoozed, at(8, 2));
    await openDose(tester, synced());
    expect(find.descendant(of: find.byType(BottomSheet), matching: find.text('Taken')), findsOneWidget);
  });

  testWidgets('the history opens from the dose, with when each was logged', (tester) async {
    await logged(DoseOutcome.taken, at(8, 2), dose: '2 mg');
    await openDose(tester, synced());
    await tester.tap(find.text('Dose history'));
    await SyncScreen.settle(tester);
    expect(find.text('Logged at 08:02 · 2 mg'), findsOneWidget);
  });

  testWidgets('opened again on another day, the list is read again', (tester) async {
    await open(tester, synced());
    await logged(DoseOutcome.taken, at(8, 2));
    [AppLifecycleState.inactive, AppLifecycleState.hidden, AppLifecycleState.paused]
        .followedBy([AppLifecycleState.hidden, AppLifecycleState.inactive, AppLifecycleState.resumed]).forEach(
      tester.binding.handleAppLifecycleStateChanged,
    );
    await SyncScreen.settle(tester);
    expect(find.bySemanticsLabel('Inventol, 5 mg, 08:00, Taken'), findsOneWidget);
  });

  testWidgets('in Arabic, both plans are in Arabic words', (tester) async {
    final review = planReview(planOf(), planOf({'dose_amount': '10 mg'}));
    await open(tester, synced(reviews: [review]), lang: LanguageCode.ar);
    expect(find.textContaining('كل يوم الساعة \u206808:00\u2069، \u206820:00\u2069'), findsNWidgets(2));
  });
}
