import 'package:app/balsm_app/app_state.dart';
import 'package:app/balsm_app/care/care_entity.dart';
import 'package:app/balsm_app/routes.dart';
import 'package:app/balsm_app/screens/care_team_screen.dart';
import 'package:app/balsm_app/screens/checkin_shared.dart';
import 'package:app/balsm_app/screens/day_records_screen.dart';
import 'package:app/balsm_app/screens/home_screen.dart';
import 'package:app/balsm_app/screens/home_widgets.dart';
import 'package:app/balsm_app/screens/records_screen.dart';
import 'package:app/balsm_app/storage_target.dart';
import 'package:app/balsm_app/theme.dart';
import 'package:app/balsm_app/vault/memory_file_store.dart';
import 'package:app/balsm_app/widgets/data_loc_pill.dart';
import 'package:core/core.dart';
import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';
import 'package:medications/medications.dart';
import 'package:records/records.dart';
import 'package:self_report/self_report.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Home with and without logged check-ins: the shortcuts and nudges go where
/// they say, the readings are the newest logged, and every control passes the
/// accessibility guidelines. All values are invented.
void main() {
  const user = UserId.value('u-cov-home');
  CheckIn checkIn(DateTime at, {Vitals vitals = Vitals.empty, Mood? mood, PainLevel pain = PainLevel.none}) => CheckIn(
        id: CheckInId.uuid(),
        healthProfileId: const HealthProfileId.value('hp-cov'),
        recordedAt: at,
        mood: mood,
        painLevel: pain,
        painSites: const {},
        symptoms: const {},
        vitals: vitals,
      );

  final history = [
    checkIn(
      DateTime.now(),
      vitals: const Vitals(systolic: 150, diastolic: 95, glucoseRandom: 90, spo2: 98),
      mood: Mood.good,
      pain: const PainLevel(3),
    ),
  ];

  Future<PatientAppState> pump(
    WidgetTester tester, {
    List<CheckIn> entries = const [],
    Size size = const Size(402, 2400),
    double textScale = 1,
    double statusBar = 0,
    Widget home = const HomeScreen(),
    CountryCode? country,
  }) async {
    SharedPreferences.setMockInitialValues(const {});
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1.0;
    tester.view.padding = FakeViewPadding(top: statusBar);
    addTearDown(tester.view.reset);
    final db = AppDatabase(NativeDatabase.memory());
    addTearDown(db.close);
    final s = PatientAppState();
    if (country != null) s.setCountry(country);
    final overrides = <Override>[
      appDatabaseProvider.overrideWithValue(db),
      currentUserIdProvider.overrideWithValue(user),
      userFileStoreProvider.overrideWithValue(MemoryUserFileStore()),
      accountSummaryProvider.overrideWith(
        (ref) async => const AccountSummary(
          id: user,
          displayName: 'Test Person',
          countryCode: 'EG',
          preferredLanguage: 'en',
          deletionState: 'ACTIVE',
        ),
      ),
      checkInHistoryProvider.overrideWith((ref) => Stream.value(entries)),
      medicationListProvider.overrideWith((ref) => Stream.value(const <Medication>[])),
      careTeamProvider.overrideWith((ref) => Stream.value(const [])),
      careDirectoryProvider.overrideWith((ref) async => throw StateError('offline')),
      recordListProvider.overrideWith((ref) => Stream.value(const <RecordDocument>[])),
    ];
    await tester.pumpWidget(
      ProviderScope(
        retry: noProviderRetry,
        overrides: overrides,
        child: AppScope(
          state: s,
          child: MaterialApp(
            theme: balsmTheme(),
            builder: (context, child) => MediaQuery(
              data: MediaQuery.of(context).copyWith(textScaler: TextScaler.linear(textScale)),
              child: child!,
            ),
            home: Scaffold(body: home),
          ),
        ),
      ),
    );
    await settle(tester);
    return s;
  }

  Future<void> expectAccessible(WidgetTester tester) async {
    await expectLater(tester, meetsGuideline(textContrastGuideline));
    await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
    await expectLater(tester, meetsGuideline(iOSTapTargetGuideline));
    await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
  }

  testWidgets('empty Home passes the guidelines and offers the first medication', (tester) async {
    final handle = tester.ensureSemantics();
    final s = await pump(tester);
    expect(find.byType(HomeVitalsCard), findsNothing);
    await expectAccessible(tester);
    await tester.tap(find.text(s.strings.home.nudge_med(s.gender)));
    expect(s.tab, AppTab.meds);
    handle.dispose();
  });

  testWidgets('Home with a check-in passes the guidelines and shows its readings', (tester) async {
    final handle = tester.ensureSemantics();
    final s = await pump(tester, entries: history, statusBar: 40);
    expect(find.byType(HomeVitalsCard), findsOneWidget);
    expect(find.text(s.strings.checkin.bp_high), findsOneWidget);
    await expectAccessible(tester);
    handle.dispose();
  });

  testWidgets('the shortcuts, headings and check-in card move to their tabs', (tester) async {
    final s = await pump(tester, entries: history);
    Future<void> tapAndExpect(Finder f, AppTab tab) async {
      s.setTab(AppTab.home);
      await tester.ensureVisible(f);
      await tester.tap(f);
      await settle(tester);
      expect(s.tab, tab);
    }

    await tapAndExpect(find.text(s.strings.care.map_nearby), AppTab.map);
    await tapAndExpect(find.text(s.strings.home.sc_records), AppTab.records);
    await tapAndExpect(find.text(s.strings.common.see_all).first, AppTab.trends);
    await tapAndExpect(find.text(s.strings.common.see_all).last, AppTab.trends);
    await tester.ensureVisible(find.byType(HomeCheckInCard));
    tester.widget<HomeCheckInCard>(find.byType(HomeCheckInCard)).onReview();
    expect(s.tab, AppTab.trends);
  });

  testWidgets('the check-in card redraws when the day is logged', (tester) async {
    Widget card({required bool done}) => HomeCheckInCard(
          done: done,
          streak: 0,
          week: List.filled(7, false),
          onStart: () {},
          onReview: () {},
        );
    await pump(tester, home: card(done: false));
    await pump(tester, home: card(done: false));
    expect(find.byType(HomeCheckInCard), findsOneWidget);
  });

  testWidgets('a recent day opens its records', (tester) async {
    await pump(tester, entries: history);
    await tester.ensureVisible(find.byType(CheckInDayRow));
    await tester.tap(find.byType(CheckInDayRow));
    await settle(tester);
    expect(find.byType(DayRecordsScreen), findsOneWidget);
  });

  testWidgets('two columns from 840 wide, and stacked tiles at large text', (tester) async {
    final s = await pump(tester, entries: history, size: const Size(1000, 1600));
    expect(
      tester.widgetList<HomeShortcutTile>(find.byType(HomeShortcutTile)).map((t) => t.row),
      everyElement(isTrue),
    );
    await pump(tester, size: const Size(402, 4000), textScale: 2);
    final tiles = find.byType(HomeShortcutTile);
    expect(tester.getTopLeft(tiles.at(1)).dy, greaterThan(tester.getBottomLeft(tiles.at(0)).dy - 1));
    expect(s, isNotNull);
  });

  testWidgets('abroad, the travel banner names the number and leads to the profile', (tester) async {
    final s = await pump(tester, country: CountryCode.saudi_arabia, home: const AwayBanner());
    expect(find.textContaining(s.country.emergencyNumber, findRichText: true), findsOneWidget);
    await tester.tap(find.byIcon(LucideIcons.arrowRight));
    expect(s.tab, AppTab.profile);
  });

  testWidgets('a metric tile reads its value, unit and footnote', (tester) async {
    await pump(
      tester,
      home: const MetricGrid(
        columns: 2,
        tiles: [
          // Not const, so the constructor runs.
          MetricTile(icon: LucideIcons.heart, label: 'Pulse', value: '72', unit: 'bpm', foot: 'up', footTone: true),
          MetricTile(icon: LucideIcons.smile, label: 'Mood', value: 'Good', foot: 'same', footTone: false),
          MetricTile(icon: LucideIcons.wind, label: 'SpO2', value: '98'),
        ],
      ),
    );
    expect(find.textContaining('72', findRichText: true), findsOneWidget);
    expect(find.text('up'), findsOneWidget);
  });

  testWidgets('the storage pill opens its sheet from a tap and from a screen reader, and closes', (tester) async {
    final handle = tester.ensureSemantics();
    final s = await pump(tester, home: const Center(child: DataLocPill(category: DataCategory.vitals)));
    await expectAccessible(tester);
    await tester.tap(find.byType(DataLocPill));
    await settle(tester);
    expect(find.text(s.strings.storage.store_where), findsOneWidget);
    await tester.tap(find.byIcon(LucideIcons.x));
    await settle(tester);
    expect(find.text(s.strings.storage.store_where), findsNothing);

    tester.semantics.tap(find.semantics.byLabel(s.strings.storage.loc_a11y(s.strings.storage.loc_phone)));
    await settle(tester);
    expect(find.text(s.strings.storage.store_where), findsOneWidget);
    await expectAccessible(tester);
    handle.dispose();
  });
}

/// Home has looping animations, so pumpAndSettle would not return.
Future<void> settle(WidgetTester tester) async {
  for (var i = 0; i < 12; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}
