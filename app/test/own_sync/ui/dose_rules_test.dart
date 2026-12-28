import 'package:app/balsm_app/own_sync/own_sync.dart';
import 'package:app/balsm_app/screens/meds_screen.dart';
import 'package:app/balsm_app/screens/report_flow.dart';
import 'package:core/core.dart';
import 'package:core/own_sync.dart';
import 'package:drift/native.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:medications/medications.dart';
import 'package:self_report/self_report.dart' show trackedCheckInMetricsProvider;

import '../support/sync_reviews.dart';
import '../support/sync_screen.dart';

/// Where a dose is logged when two phones log it: nothing that may be taken
/// already reads as missed, and nothing is changed without being asked.
/// Without sync, the screens are as they were. Invented medicines only.
void main() {
  final now = DateTime.now();
  DateTime at(int hour, [int minute = 0]) => DateTime(now.year, now.month, now.day, hour, minute);
  Medication medicine(String id, String name, {String dose = '5 mg'}) => Medication(
        id: MedicationId.value(id),
        userId: const UserId.value('test-user'),
        name: name,
        doseAmount: dose,
        scheduleType: ScheduleType.daily,
        scheduleConfig: const ScheduleConfig(times: ['08:00']),
        startDate: DateTime(2026),
      );
  final med = medicine('med-x', 'Inventol');
  final twin = medicine('med-y', 'Inventol', dose: '10 mg');
  late AppDatabase db;
  late DriftMedicationsDataSource source;

  setUp(() async {
    db = AppDatabase(NativeDatabase.memory());
    source = DriftMedicationsDataSource(db, () => selfId);
    await source.put(med.id, med);
  });
  tearDown(() => db.close());

  var made = 0;
  DoseEvent entry(
    DoseOutcome outcome,
    DateTime recorded, {
    Medication? of,
    DateTime? slot,
    String? name,
    String? dose,
  }) =>
      DoseEvent(
        id: DoseEventId.value('e${made++}'),
        medicationId: (of ?? med).id,
        scheduledAt: slot ?? at(8),
        recordedAt: recorded,
        outcome: outcome,
        loggedName: name,
        loggedDose: dose,
      );
  Future<DoseLog> log() async => DoseLog(await source.getDoseEvents(med.id));

  OwnSync synced({List<SyncReview> reviews = const []}) =>
      syncing(emptyPolicy.all(SyncKind.meds), reviews: reviews, syncedAt: DateTime.now());

  Future<SyncScreen> open(
    WidgetTester tester, {
    List<SyncReview> reviews = const [],
    LanguageCode lang = LanguageCode.en,
    bool isSyncOn = true,
    List<Override> overrides = const [],
  }) =>
      SyncScreen.pump(
        tester,
        isSyncOn ? synced(reviews: reviews) : const OwnSync(),
        db: db,
        lang: lang,
        isSyncOn: isSyncOn,
        size: const Size(390, 2400),
        overrides: overrides,
        home: (_) => const Scaffold(body: MedsScreen()),
      );

  Future<void> openCheckIn(
    WidgetTester tester, {
    bool isSyncOn = true,
    List<SyncReview> reviews = const [],
    LanguageCode lang = LanguageCode.en,
  }) async {
    await SyncScreen.pump(
      tester,
      isSyncOn ? synced(reviews: reviews) : const OwnSync(),
      db: db,
      isSyncOn: isSyncOn,
      lang: lang,
      size: const Size(390, 6000),
      overrides: [trackedCheckInMetricsProvider.overrideWithValue(const [])],
      home: (_) => Opener((context) async => openCheckin(context)),
    );
    await tapId(tester, 'open');
  }

  Future<void> tapDose(WidgetTester tester) async {
    await tester.tap(find.bySemanticsLabel(RegExp('^Inventol, .*08:00')).first);
    await SyncScreen.settle(tester);
  }

  Finder inSheet(String text) => find.descendant(of: find.byType(BottomSheet), matching: find.text(text));

  group('a dose that is over an hour late', () {
    final late = now.subtract(const Duration(hours: 2));
    TodayDose dose({List<TakenDose> logged = const [], List<TakenDose> alike = const []}) =>
        TodayDose(medication: med, scheduledAt: late, logged: logged, alike: alike);
    final taken = TakenDose(medication: med, entry: entry(DoseOutcome.taken, at(10, 17), slot: at(10, 17)));
    final other = TakenDose(medication: twin, entry: entry(DoseOutcome.taken, at(8, 2), of: twin));

    for (final (what, shown, word) in [
      ('is missed when nothing was logged', dose(), 'Missed'),
      ('is to be checked when one was logged outside the plan', dose(logged: [taken]), 'Check: logged at 10:17'),
      ('is to be checked when one of the same name was', dose(alike: [other]), 'Check: logged at 08:02'),
    ]) {
      testWidgets(what, (tester) async {
        await open(
          tester,
          overrides: [
            todayDosesProvider.overrideWith((_) async => [shown]),
          ],
        );
        expect(find.text(word), findsOneWidget);
      });
    }

    for (final guideline in [
      textContrastGuideline,
      androidTapTargetGuideline,
      iOSTapTargetGuideline,
      labeledTapTargetGuideline,
    ]) {
      testWidgets('to be checked meets: ${guideline.description}', (tester) async {
        await open(
          tester,
          overrides: [
            todayDosesProvider.overrideWith(
              (_) async => [
                dose(logged: [taken]),
              ],
            ),
          ],
        );
        await expectLater(tester, meetsGuideline(guideline));
      });
    }
  });

  testWidgets('the count of a part of the day is of planned doses', (tester) async {
    await source.insertDoseEvent(entry(DoseOutcome.taken, at(10, 17), slot: at(10, 17)));
    await open(tester);
    expect(find.bySemanticsLabel('Morning, 1 dose'), findsOneWidget);
  });

  group('in the check-in, a medicine that was taken today', () {
    setUp(() => source.insertDoseEvent(entry(DoseOutcome.taken, at(8, 2))));

    testWidgets('is done, with when it was logged', (tester) async {
      await openCheckIn(tester);
      expect(find.text('Logged as taken at 08:02', skipOffstage: false), findsOneWidget);
    });

    testWidgets('cannot be marked at once', (tester) async {
      await openCheckIn(tester);
      expect(find.bySemanticsLabel('Skip', skipOffstage: false), findsNothing);
    });

    testWidgets('can after "Another dose?"', (tester) async {
      await openCheckIn(tester);
      await tester.ensureVisible(find.text('Another dose?', skipOffstage: false));
      await tester.pump();
      await tester.tap(find.text('Another dose?'));
      await SyncScreen.settle(tester);
      expect(find.bySemanticsLabel(RegExp('^Inventol, 5 mg, Logged as taken at 08:02')), findsOneWidget);
    });
  });

  group('in the check-in, a medicine that was taken and skipped', () {
    setUp(() async {
      await source.insertDoseEvent(entry(DoseOutcome.taken, at(8, 2)));
      await source.insertDoseEvent(entry(DoseOutcome.skipped, at(8, 5)));
    });

    for (final (lang, note) in [
      (LanguageCode.en, 'Recorded differently: Taken 08:02, Skipped 08:05'),
      (LanguageCode.ar, 'مسجلة بشكل مختلف'),
    ]) {
      testWidgets('${lang.value}: says that it was recorded differently', (tester) async {
        await openCheckIn(tester, lang: lang);
        expect(find.textContaining(note, skipOffstage: false), findsOneWidget);
      });
    }

    testWidgets('says it to a screen reader with its name', (tester) async {
      await openCheckIn(tester);
      expect(
        find.bySemanticsLabel(RegExp('^Inventol\n.*Recorded differently: Taken 08:02', dotAll: true)),
        findsOneWidget,
      );
    });

    for (final guideline in [
      textContrastGuideline,
      androidTapTargetGuideline,
      iOSTapTargetGuideline,
      labeledTapTargetGuideline,
    ]) {
      testWidgets('meets: ${guideline.description}', (tester) async {
        await openCheckIn(tester);
        await expectLater(tester, meetsGuideline(guideline));
      });
    }
  });

  group('logged three times', () {
    setUp(() async {
      await source.insertDoseEvent(entry(DoseOutcome.taken, at(8, 2)));
      await source.insertDoseEvent(entry(DoseOutcome.taken, at(8, 20)));
      await source.insertDoseEvent(entry(DoseOutcome.skipped, at(8, 30)));
    });

    for (final (lang, undo) in [(LanguageCode.en, 'Undo all'), (LanguageCode.ar, 'التراجع عن الكل')]) {
      testWidgets('${lang.value}: all of it is undone, not both', (tester) async {
        await open(tester, lang: lang);
        await tapDose(tester);
        expect(inSheet(undo), findsOneWidget);
      });
    }

    testWidgets('that is asked first', (tester) async {
      await open(tester);
      await tapDose(tester);
      await tester.tap(inSheet('Undo all'));
      await SyncScreen.settle(tester);
      expect(inSheet('Undo all entries?'), findsOneWidget);
    });

    testWidgets('and then done', (tester) async {
      await open(tester);
      await tapDose(tester);
      await tester.tap(inSheet('Undo all'));
      await SyncScreen.settle(tester);
      await tester.tap(inSheet('Undo all').last);
      await SyncScreen.settle(tester);
      expect((await log()).standing, isEmpty);
    });
  });

  group('taken on one phone and skipped on the other', () {
    for (final (first, second) in [
      (DoseOutcome.snoozed, DoseOutcome.skipped),
      (DoseOutcome.taken, DoseOutcome.snoozed),
      (DoseOutcome.taken, DoseOutcome.skipped),
    ]) {
      for (final answer in ['Taken', 'Skip']) {
        testWidgets('(${first.name}, ${second.name}): "$answer" can be said', (tester) async {
          await source.insertDoseEvent(entry(first, at(8, 2)));
          await source.insertDoseEvent(entry(second, at(8, 5)));
          await open(tester);
          await tapDose(tester);
          expect(inSheet(answer), findsOneWidget);
        });
      }
    }

    testWidgets('"Taken" keeps the time it was taken at', (tester) async {
      await source.insertDoseEvent(entry(DoseOutcome.taken, at(8, 2)));
      await source.insertDoseEvent(entry(DoseOutcome.skipped, at(8, 5)));
      await open(tester);
      await tapDose(tester);
      await tester.tap(inSheet('Taken'));
      await SyncScreen.settle(tester);
      expect((await log()).standing.map((e) => e.recordedAt), [at(8, 2)]);
    });
  });

  group('logged as taken on both phones', () {
    setUp(() async {
      await source.insertDoseEvent(entry(DoseOutcome.taken, at(8, 2)));
      await source.insertDoseEvent(entry(DoseOutcome.taken, at(8, 20)));
    });

    Future<void> answer(WidgetTester tester, String text) async {
      await tester.tap(inSheet(text).last);
      await SyncScreen.settle(tester);
    }

    testWidgets('"It was one dose" keeps the first', (tester) async {
      await open(tester);
      await tapDose(tester);
      await answer(tester, 'It was one dose');
      expect((await log()).standing.map((e) => e.recordedAt), [at(8, 2)]);
    });

    testWidgets('undoing both is asked first', (tester) async {
      await open(tester);
      await tapDose(tester);
      await answer(tester, 'Undo both');
      expect((await log()).standing, hasLength(2));
    });

    testWidgets('and then done', (tester) async {
      await open(tester);
      await tapDose(tester);
      await answer(tester, 'Undo both');
      await answer(tester, 'Undo both');
      expect((await log()).standing, isEmpty);
    });
  });

  group('a medicine typed in on both phones', () {
    setUp(() async {
      await source.put(twin.id, twin);
      await source.insertDoseEvent(entry(DoseOutcome.taken, at(8, 2), of: twin, name: 'Inventol', dose: '10 mg'));
    });

    testWidgets('says on the open dose that the other one was taken', (tester) async {
      await open(tester);
      expect(
        find.bySemanticsLabel(RegExp('^Inventol, 5 mg, .*Inventol 10 mg was logged as taken today: 08:02')),
        findsOneWidget,
      );
    });

    testWidgets('also when that one was deleted since', (tester) async {
      await source.delete(twin.id);
      await open(tester);
      expect(find.bySemanticsLabel(RegExp('Inventol 10 mg was logged as taken today: 08:02')), findsOneWidget);
    });

    testWidgets('is pointed out', (tester) async {
      await open(tester);
      expect(find.text('The same medicine twice?'), findsOneWidget);
    });

    testWidgets('is stopped once when one is kept', (tester) async {
      await open(tester);
      await tapId(tester, 'ownSync.card.same.med-x.med-x');
      expect((await source.findAll(scope: selfId)).where((m) => !m.isExpired()).map((m) => m.id), [med.id]);
    });

    testWidgets('is not pointed out where medicines do not sync', (tester) async {
      await open(tester, isSyncOn: false);
      expect(find.text('The same medicine twice?'), findsNothing);
    });

    for (final guideline in [
      textContrastGuideline,
      androidTapTargetGuideline,
      iOSTapTargetGuideline,
      labeledTapTargetGuideline,
    ]) {
      testWidgets('is pointed out within: ${guideline.description}', (tester) async {
        await open(tester);
        await expectLater(tester, meetsGuideline(guideline));
      });
    }
  });

  group('a medicine of which each phone kept another plan', () {
    setUp(() async {
      await source.put(twin.id, twin);
      await source.keepInstead(med.id, of: [twin.id]);
      await db.customStatement(
        "UPDATE medications SET end_date = '2026-01-01T00:00:00.000', replaced_by = 'med-y' WHERE id = 'med-x'",
      );
    });

    testWidgets('has one dose to take', (tester) async {
      await open(tester);
      expect(find.bySemanticsLabel(RegExp('^Inventol, .*08:00')), findsOneWidget);
    });

    for (final (lang, body) in [
      (LanguageCode.en, 'You kept a different Inventol on each phone.'),
      (LanguageCode.ar, 'على كل هاتف احتُفظ بـ«Inventol» مختلف.'),
    ]) {
      testWidgets('${lang.value}: is asked about', (tester) async {
        await open(tester, lang: lang);
        expect(find.textContaining(body), findsOneWidget);
      });
    }

    testWidgets('shows both plans as they were, none as stopped', (tester) async {
      await open(tester);
      expect(find.textContaining(RegExp('Inventol · (5|10) mg.*No end date', dotAll: true)), findsNWidgets(2));
    });

    for (final kept in ['med-x', 'med-y']) {
      testWidgets('keeps the one that is chosen: $kept', (tester) async {
        await open(tester);
        await tapId(tester, 'ownSync.card.same.med-x.$kept');
        expect((await source.findAll(scope: selfId)).where((m) => !m.isExpired()).map((m) => m.id.value), [kept]);
      });
    }

    testWidgets('has the list say so at once', (tester) async {
      await open(tester);
      await tapId(tester, 'ownSync.card.same.med-x.med-y');
      expect(find.bySemanticsLabel(RegExp('^Inventol, 10 mg, .*08:00')), findsOneWidget);
    });

    testWidgets('and the question is gone', (tester) async {
      await open(tester);
      await tapId(tester, 'ownSync.card.same.med-x.med-y');
      expect(find.text('The same medicine twice?'), findsNothing);
    });

    testWidgets('has both when they are all kept', (tester) async {
      await open(tester);
      await tapId(tester, 'ownSync.card.same.med-x.all');
      expect((await source.findAll(scope: selfId)).where((m) => !m.isExpired()), hasLength(2));
    });

    testWidgets('still has its dose when sync is off', (tester) async {
      await open(tester, isSyncOn: false);
      expect(find.bySemanticsLabel(RegExp('^Inventol, .*08:00')), findsOneWidget);
    });

    for (final guideline in [
      textContrastGuideline,
      androidTapTargetGuideline,
      iOSTapTargetGuideline,
      labeledTapTargetGuideline,
    ]) {
      testWidgets('is asked about within: ${guideline.description}', (tester) async {
        await open(tester);
        await expectLater(tester, meetsGuideline(guideline));
      });
    }
  });

  group('a medicine that was kept on one phone and stopped on the other', () {
    setUp(() async {
      await source.put(twin.id, twin);
      await source.delete(med.id);
      await db.customStatement(
        "UPDATE medications SET end_date = '2026-01-01T00:00:00.000', replaced_by = 'med-x' WHERE id = 'med-y'",
      );
    });
    Future<Iterable<String>> running() async =>
        (await source.findAll(scope: selfId)).where((m) => !m.isExpired()).map((m) => m.id.value);

    for (final (lang, texts) in [
      (
        LanguageCode.en,
        [
          'Is this medicine stopped?',
          'and your phones stopped different ones. Now none of them is in your list. Is that right?',
          'Yes, they are all stopped',
        ]
      ),
      (
        LanguageCode.ar,
        [
          'هل هذا الدواء متوقف؟',
          'وأوقف كل هاتف واحدًا مختلفًا. لا يوجد أي منها في قائمتك الآن. هل هذا صحيح؟',
          'نعم، كلها متوقفة',
        ]
      ),
    ]) {
      for (final (i, text) in texts.indexed) {
        testWidgets('${lang.value}: is asked about, text ${i + 1}', (tester) async {
          await open(tester, lang: lang);
          expect(find.textContaining(text), findsOneWidget);
        });
      }
    }

    testWidgets('has the question as a heading', (tester) async {
      await open(tester);
      expect(
        tester.getSemantics(find.text('Is this medicine stopped?')),
        isSemantics(label: 'Is this medicine stopped?', isHeader: true),
      );
    });

    testWidgets('offers each plan as it was', (tester) async {
      await open(tester);
      expect(find.textContaining(RegExp('Inventol · (5|10) mg.*No end date', dotAll: true)), findsNWidgets(2));
    });

    for (final what in ['yes', 'med-x', 'med-y']) {
      testWidgets('has a button for: $what', (tester) async {
        await open(tester);
        expect(
          tester.getSemantics(
            find.descendant(
              of: find.bySemanticsIdentifier('ownSync.card.none.med-x.$what'),
              matching: find.byType(InkWell),
            ),
          ),
          isSemantics(isButton: true, isEnabled: true, hasTapAction: true),
        );
      });
    }

    for (final (answer, left) in [
      ('yes', <String>[]),
      ('med-x', ['med-x']),
      ('med-y', ['med-y']),
    ]) {
      testWidgets('after "$answer", what runs is $left', (tester) async {
        await open(tester);
        await tapId(tester, 'ownSync.card.none.med-x.$answer');
        expect(await running(), left);
      });

      testWidgets('and the question is gone after "$answer"', (tester) async {
        await open(tester);
        await tapId(tester, 'ownSync.card.none.med-x.$answer');
        expect(find.text('Is this medicine stopped?'), findsNothing);
      });
    }

    for (final (lang, answer, said) in [
      (LanguageCode.en, 'yes', 'Inventol stays stopped'),
      (LanguageCode.en, 'med-y', 'Inventol is in your list again'),
      (LanguageCode.ar, 'yes', 'يبقى «Inventol» متوقفًا'),
      (LanguageCode.ar, 'med-y', 'عاد «Inventol» إلى قائمتك'),
    ]) {
      testWidgets('${lang.value}: what came of "$answer" is spoken', (tester) async {
        await open(tester, lang: lang);
        await tapId(tester, 'ownSync.card.none.med-x.$answer');
        expect(tester.takeAnnouncements(), contains(isAccessibilityAnnouncement(said)));
      });
    }

    testWidgets('has its dose again once it is back', (tester) async {
      await open(tester);
      await tapId(tester, 'ownSync.card.none.med-x.med-y');
      expect(find.bySemanticsLabel(RegExp('^Inventol, 10 mg, .*08:00')), findsOneWidget);
    });

    testWidgets('is not asked about where medicines do not sync', (tester) async {
      await open(tester, isSyncOn: false);
      expect(find.text('Is this medicine stopped?'), findsNothing);
    });

    for (final lang in [LanguageCode.en, LanguageCode.ar]) {
      for (final guideline in [
        textContrastGuideline,
        androidTapTargetGuideline,
        iOSTapTargetGuideline,
        labeledTapTargetGuideline,
      ]) {
        testWidgets('${lang.value}: is asked about within: ${guideline.description}', (tester) async {
          await open(tester, lang: lang);
          await expectLater(tester, meetsGuideline(guideline));
        });
      }
    }
  });

  testWidgets('a dose keeps the name and amount it was logged with', (tester) async {
    await source.insertDoseEvent(entry(DoseOutcome.taken, at(8, 2), name: 'Oldname', dose: '2 mg'));
    await open(tester);
    expect(find.bySemanticsLabel('Oldname, 2 mg, 08:00, Taken, Now called Inventol'), findsOneWidget);
  });

  group('two versions of a plan', () {
    final review = planReview(planOf(), planOf({'dose_amount': '10 mg'}));
    const note = 'Two versions of this medicine. Choose the right one on the Medicines screen.';

    testWidgets('are said where the dose is logged', (tester) async {
      await open(tester, reviews: [review]);
      await tapDose(tester);
      expect(inSheet(note), findsOneWidget);
    });

    testWidgets('are said in the check-in', (tester) async {
      await openCheckIn(tester, reviews: [review]);
      expect(find.text(note, skipOffstage: false), findsOneWidget);
    });
  });

  group('a plan and a note that both phones changed', () {
    final review = planReview(planOf(), planOf({'dose_amount': '10 mg'}), notes: ('two tablets', 'one tablet'));

    for (final pair in ['5 mg\nEvery day.*Note: two tablets', '10 mg\nEvery day.*Note: one tablet']) {
      testWidgets('are shown together: ${pair.split('\n').first}', (tester) async {
        await open(tester, reviews: [review]);
        expect(find.textContaining(RegExp('Inventol · $pair', dotAll: true)), findsOneWidget);
      });
    }

    testWidgets('are answered together', (tester) async {
      final screen = await open(tester, reviews: [review]);
      await tapId(tester, 'ownSync.card.review.med-x.1');
      expect(screen.sync.asked.single, allOf(contains('10 mg'), endsWith('+ one tablet')));
    });
  });

  group('a medicine that was deleted on one phone', () {
    final review = SyncReview(
      key: (entity: 'medication', itemId: med.id.value),
      kind: 'meds',
      profile: SyncPolicy.selfProfile,
      versions: const {},
      deletedAt: DateTime.utc(2026, 3, 2),
    );

    testWidgets('says so on its dose', (tester) async {
      await open(tester, reviews: [review]);
      expect(find.text('Deleted on one phone. Keep it or delete it above.'), findsOneWidget);
    });

    testWidgets('is shown in the question', (tester) async {
      await open(tester, reviews: [review]);
      expect(find.textContaining('Inventol · 5 mg\nEvery day at 08:00'), findsOneWidget);
    });
  });

  testWidgets('snoozing says that Balsm does not ring', (tester) async {
    await open(tester);
    await tapDose(tester);
    expect(inSheet('Balsm doesn’t ring. It won’t remind you of this dose.'), findsOneWidget);
  });

  group('in Arabic, the amount stays in one piece', () {
    final amount = find.textContaining(isolated('5 mg', TextDirection.rtl));

    testWidgets('in the list', (tester) async {
      await open(tester, lang: LanguageCode.ar);
      expect(amount, findsOneWidget);
    });

    testWidgets('beside its time', (tester) async {
      await open(tester, lang: LanguageCode.ar);
      expect(find.textContaining(isolated('08:00', TextDirection.rtl)), findsWidgets);
    });

    testWidgets('where a dose is logged', (tester) async {
      await open(tester, lang: LanguageCode.ar);
      await tapDose(tester);
      expect(find.descendant(of: find.byType(BottomSheet), matching: amount), findsOneWidget);
    });

    testWidgets('in the check-in', (tester) async {
      await openCheckIn(tester, lang: LanguageCode.ar);
      expect(amount, findsOneWidget);
    });
  });

  testWidgets('a dose that could not be stored here is said to be missing', (tester) async {
    const lost = SetAsideItem(
      key: (entity: 'dose_event', itemId: 'e'),
      kind: 'meds',
      profile: 'self',
      values: {},
      needsNewerApp: false,
    );
    await SyncScreen.pump(
      tester,
      syncing(emptyPolicy.all(SyncKind.meds), syncedAt: DateTime.now(), setAside: [lost]),
      db: db,
      size: const Size(390, 2400),
      home: (_) => const Scaffold(body: MedsScreen()),
    );
    expect(find.text('Doses logged on your other phone may be missing.'), findsOneWidget);
  });

  group('without own-cloud sync', () {
    testWidgets('a logged dose opens Edit', (tester) async {
      await source.insertDoseEvent(entry(DoseOutcome.taken, at(8, 2)));
      await open(tester, isSyncOn: false);
      await tapDose(tester);
      expect(inSheet('Edit medication'), findsOneWidget);
    });

    testWidgets('a dose from the check-in is not in the list', (tester) async {
      await source.insertDoseEvent(entry(DoseOutcome.taken, at(10, 17), slot: at(10, 17)));
      await open(tester, isSyncOn: false);
      expect(find.bySemanticsLabel(RegExp('^Inventol, .*10:17')), findsNothing);
    });

    testWidgets('nor said on the open one', (tester) async {
      await source.insertDoseEvent(entry(DoseOutcome.taken, at(10, 17), slot: at(10, 17)));
      await open(tester, isSyncOn: false);
      expect(find.textContaining('Also logged'), findsNothing);
    });

    testWidgets('the check-in says nothing of doses logged before', (tester) async {
      await source.insertDoseEvent(entry(DoseOutcome.taken, at(8, 2)));
      await openCheckIn(tester, isSyncOn: false);
      expect(find.bySemanticsLabel(RegExp(r'^Inventol, 5 mg$'), skipOffstage: false), findsOneWidget);
    });

    testWidgets('an open dose has no history to open', (tester) async {
      await open(tester, isSyncOn: false);
      await tapDose(tester);
      expect(inSheet('Dose history'), findsNothing);
    });

    testWidgets('snoozing says that Balsm does not ring too', (tester) async {
      await open(tester, isSyncOn: false);
      await tapDose(tester);
      expect(inSheet('Balsm doesn’t ring. It won’t remind you of this dose.'), findsOneWidget);
    });
  });
}
