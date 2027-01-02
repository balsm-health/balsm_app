import 'package:app/balsm_app/own_sync/own_sync.dart';
import 'package:app/balsm_app/screens/meds_screen.dart';
import 'package:app/balsm_app/screens/report_flow.dart';
import 'package:core/core.dart';
import 'package:core/own_sync.dart';
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:medications/medications.dart';

import '../own_sync/support/sync_reviews.dart';
import '../own_sync/support/sync_screen.dart';
import '../support/app_fonts.dart';

/// The medicines tab, a dose's sheet, its history and the check-in's medicines
/// while sync has something to say about them. Invented medicines only.
void main() {
  setUpAll(loadSolidFonts);
  final now = DateTime.now();
  DateTime at(int hour, int minute) => DateTime(now.year, now.month, now.day, hour, minute);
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
  setUp(() => db = AppDatabase(NativeDatabase.memory()));
  tearDown(() => db.close());

  Future<void> fill() async {
    final source = DriftMedicationsDataSource(db, () => selfId);
    await source.put(med.id, med);
    await Future.forEach(
      [
        ('a', at(8, 0), DoseOutcome.taken, at(8, 2)),
        ('b', at(8, 0), DoseOutcome.skipped, at(8, 5)),
        ('c', at(10, 17), DoseOutcome.taken, at(10, 17)),
      ],
      (e) => source.insertDoseEvent(
        DoseEvent(
          id: DoseEventId.value(e.$1),
          medicationId: med.id,
          scheduledAt: e.$2,
          outcome: e.$3,
          recordedAt: e.$4,
          loggedDose: '5 mg',
        ),
      ),
    );
  }

  OwnSync stale(List<SyncReview> reviews) => syncing(
        emptyPolicy.all(SyncKind.meds),
        syncedAt: now.subtract(const Duration(hours: 3)),
        reviews: reviews,
      );
  final asking = stale([
    planReview(planOf(), planOf({'dose_amount': '10 mg', 'end_date': '2099-05-11T00:00:00.000', 'is_controlled': 1})),
  ]);

  Finder row(String time) => find.bySemanticsLabel(RegExp('^Inventol, .*$time'));
  Future<void> openRow(WidgetTester tester) async {
    await tester.tap(row('08:00').first);
    await SyncScreen.settle(tester);
  }

  Future<void> openHistory(WidgetTester tester) async {
    await openRow(tester);
    final history = find.textContaining(RegExp('^(Dose history|سجل الجرعات)'));
    await tester.ensureVisible(history);
    await tester.tap(history);
    await SyncScreen.settle(tester);
  }

  Future<void> nothing(WidgetTester tester) async {}

  final screens = <(String, Future<void> Function(), OwnSync, Widget, Future<void> Function(WidgetTester))>[
    ('the medicines, with two plans', fill, asking, const MedsScreen(), nothing),
    ('the medicines, empty', () async {}, stale(const []), const MedsScreen(), nothing),
    ('a dose two phones do not agree on', fill, stale(const []), const MedsScreen(), openRow),
    ('the dose history', fill, stale(const []), const MedsScreen(), openHistory),
    (
      'the medicines of the check-in',
      fill,
      stale(const []),
      Opener((context) async => openCheckin(context)),
      (tester) => tapId(tester, 'open'),
    ),
  ];

  for (final lang in [LanguageCode.en, LanguageCode.ar]) {
    for (final (name, prepare, sync, home, act) in screens) {
      group('${lang.value}: $name', () {
        setUp(prepare);

        Future<SemanticsHandle> open(WidgetTester tester, {double textScale = 1, Size? size}) async {
          final handle = tester.ensureSemantics();
          await SyncScreen.pump(
            tester,
            sync,
            db: db,
            lang: lang,
            textScale: textScale,
            size: size ?? const Size(390, 2400),
            home: (_) => Scaffold(backgroundColor: AppColors.cream50, body: home),
          );
          await act(tester);
          return handle;
        }

        for (final (what, guideline) in [
          ('contrast', textContrastGuideline),
          ('Android tap targets', androidTapTargetGuideline),
          ('iOS tap targets', iOSTapTargetGuideline),
          ('labelled tap targets', labeledTapTargetGuideline),
        ]) {
          testWidgets(what, (tester) async {
            final handle = await open(tester);
            await expectLater(tester, meetsGuideline(guideline));
            handle.dispose();
          });
        }

        testWidgets('lays out at the largest text on a small phone', (tester) async {
          final handle = await open(tester, textScale: 2, size: const Size(320, 2400));
          expect(tester.takeException(), isNull);
          handle.dispose();
        });
      });
    }
  }

  group('what is promised to a screen reader', () {
    setUp(fill);

    Future<SemanticsHandle> open(WidgetTester tester) async {
      final handle = tester.ensureSemantics();
      await SyncScreen.pump(
        tester,
        asking,
        db: db,
        size: const Size(390, 2400),
        home: (_) => const Scaffold(body: MedsScreen()),
      );
      return handle;
    }

    testWidgets('"Last synced" is a heading', (tester) async {
      final handle = await open(tester);
      expect(
        tester.getSemantics(byId('ownSync.card.staleDoses')),
        isSemantics(label: 'Last synced 3 hours ago', isHeader: true),
      );
      handle.dispose();
    });

    testWidgets('and comes before the doses', (tester) async {
      final handle = await open(tester);
      final top = tester.getTopLeft(byId('ownSync.card.staleDoses')).dy;
      expect(top, lessThan(tester.getTopLeft(row('08:00').first).dy));
      handle.dispose();
    });

    testWidgets('a plan is one button with all of the plan', (tester) async {
      final handle = await open(tester);
      expect(
        tester.getSemantics(byId('ownSync.card.review.med-x.0')),
        isSemantics(
          label: 'Inventol · 5 mg\nEvery day at 08:00, 20:00\nFirst day: May 3, 2026\nNo end date',
          isButton: true,
          hasTapAction: true,
        ),
      );
      handle.dispose();
    });

    testWidgets('a dose is one button with what differs in words', (tester) async {
      final handle = await open(tester);
      expect(
        tester.getSemantics(row('08:00').first),
        isSemantics(
          label: 'Inventol, 5 mg, 08:00, Taken, Recorded differently: Taken 08:02, Skipped 08:05, '
              'Two versions. Choose the right one above.',
          isButton: true,
          hasTapAction: true,
        ),
      );
      handle.dispose();
    });
  });
}
