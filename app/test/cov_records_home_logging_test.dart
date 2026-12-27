import 'dart:convert';
import 'dart:typed_data';

import 'package:app/balsm_app/app_state.dart';
import 'package:app/balsm_app/family/profile_family_members.dart';
import 'package:app/balsm_app/flags.dart';
import 'package:app/balsm_app/kit.dart';
import 'package:app/balsm_app/routes.dart';
import 'package:app/balsm_app/screens/checkin_shared.dart';
import 'package:app/balsm_app/screens/day_records_screen.dart';
import 'package:app/balsm_app/screens/home_screen.dart';
import 'package:app/balsm_app/screens/home_widgets.dart';
import 'package:app/balsm_app/screens/quick_log.dart';
import 'package:app/balsm_app/screens/records_screen.dart';
import 'package:app/balsm_app/screens/trends_screen.dart';
import 'package:app/balsm_app/theme.dart';
import 'package:app/balsm_app/vault/memory_file_store.dart';
import 'package:app/balsm_app/widgets/num_pad.dart';
import 'package:app/balsm_app/widgets/photo_attach.dart';
import 'package:core/core.dart';
import 'package:drift/native.dart';
import 'package:emergency_card/emergency_card.dart';
import 'package:family/family.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';
import 'package:medications/medications.dart';
import 'package:records/records.dart';
import 'package:self_report/self_report.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'support/app_fonts.dart';
import 'support/flag_overrides.dart';

/// Home's navigation, Trends' controls and the quick-log saves. All values are
/// invented.
void main() {
  const user = UserId.value('u-cov-log');
  const profile = HealthProfileId.value('hp-cov-log');

  CheckIn checkIn(DateTime at, {Vitals vitals = Vitals.empty, PainLevel pain = PainLevel.none, String? photo}) =>
      CheckIn(
        id: CheckInId.uuid(),
        healthProfileId: profile,
        recordedAt: at,
        painLevel: pain,
        painSites: const {},
        symptoms: const {},
        vitals: vitals,
        photoRecordId: photo,
      );

  late AppDatabase db;
  late PatientAppState s;
  late DriftCheckInsDataSource checkIns;
  late _Pushes pushes;

  setUpAll(loadAppFonts);
  setUp(() {
    SharedPreferences.setMockInitialValues(const {});
    db = AppDatabase(NativeDatabase.memory());
    checkIns = DriftCheckInsDataSource(db, () => profile);
    s = PatientAppState();
    pushes = _Pushes();
  });
  tearDown(() => db.close());

  Future<ProviderContainer> pump(
    WidgetTester tester, {
    required Widget home,
    List<CheckIn> history = const [],
    Size size = const Size(402, 2400),
    double textScale = 1,
    ProviderContainer? container,
  }) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    final c = container ??
        ProviderContainer(
          retry: noProviderRetry,
          overrides: [
            appDatabaseProvider.overrideWithValue(db),
            currentUserIdProvider.overrideWithValue(user),
            userFileStoreProvider.overrideWithValue(MemoryUserFileStore()),
            checkInsDataSourceProvider.overrideWithValue(checkIns),
            activeProfileProvider.overrideWith((ref) async => profile),
            checkInHistoryProvider.overrideWith((ref) => Stream.value(history)),
            medicationListProvider.overrideWith((ref) => Stream.value(const <Medication>[])),
            emergencySnapshotReaderProvider.overrideWithValue(_NoCard()),
            accountSummaryProvider.overrideWith(
              (ref) async => const AccountSummary(
                id: user,
                countryCode: 'EG',
                preferredLanguage: 'en',
                deletionState: 'ACTIVE',
              ),
            ),
          ],
        );
    addTearDown(c.dispose);
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: c,
        child: AppScope(
          state: s,
          child: MaterialApp(
            theme: balsmTheme(),
            navigatorObservers: [pushes],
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
    return c;
  }

  Future<void> tapShown(WidgetTester tester, Finder f) async {
    await tester.ensureVisible(f);
    await settle(tester);
    await tester.tap(f);
  }

  group('Home', () {
    // The pushed screens have their own tests: the route is popped before it
    // builds.
    Future<void> opens(WidgetTester tester, Finder f) async {
      final before = pushes.count;
      await tapShown(tester, f);
      expect(pushes.count, before + 1);
      pushes.navigator!.pop();
      await settle(tester);
    }

    testWidgets('the avatar, nudges, check-in and care team each open a screen', (tester) async {
      await pump(tester, home: const HomeScreen());
      await opens(tester, find.bySemanticsLabel(s.strings.home.a11y_accounts));
      await opens(tester, find.text(s.strings.home.nudge_handle));
      await opens(tester, find.text(s.strings.home.nudge_ec(s.gender)));
      await opens(tester, find.text(s.strings.profile.p_care));
      final card = tester.widget<HomeCheckInCard>(find.byType(HomeCheckInCard));
      final before = pushes.count;
      card.onStart();
      expect(pushes.count, before + 1);
    });

    testWidgets('a high sugar reading is flagged in words', (tester) async {
      await pump(
        tester,
        home: const HomeScreen(),
        history: [checkIn(DateTime.now(), vitals: const Vitals(glucoseRandom: 300))],
      );
      expect(find.text(s.strings.checkin.bp_high), findsOneWidget);
    });

    testWidgets("a child's weight carries the day it was measured", (tester) async {
      await pump(
        tester,
        home: const HomeVitalsCard.child(
          weight: '14',
          weighedOn: '01/07',
          height: '95',
          pulse: null,
          spo2: null,
          pain: null,
        ),
      );
      expect(find.text('01/07'), findsOneWidget);
    });
  });

  group('Trends', () {
    final history = [
      for (final days in [1, 2])
        checkIn(
          DateTime.now().subtract(Duration(days: days)),
          vitals: const Vitals(systolic: 120, diastolic: 80, glucoseFasting: 90, weightKg: 70),
          pain: const PainLevel(3),
        ),
    ];

    Finder trigger() => find.bySemanticsLabel(RegExp(s.strings.checkin.a11y_metrics_shown('.*')));

    testWidgets('the ranges are selectable and the metric menu hides and restores a chart', (tester) async {
      final handle = tester.ensureSemantics();
      await pump(tester, home: const TrendsScreen(), history: history);
      final tabs = find.descendant(of: find.byType(Wrap).first, matching: find.byType(GestureDetector));
      await tester.tap(tabs.at(1));
      await settle(tester);
      tester.semantics.tap(find.semantics.byLabel(s.strings.checkin.range_3m));
      await settle(tester);

      await tester.tap(trigger());
      await settle(tester);
      final pain = find.widgetWithText(MenuItemButton, s.strings.profile.m_pain);
      await tester.tap(pain);
      await settle(tester);
      expect(find.textContaining('/10'), findsNothing);
      await tester.tap(pain);
      await settle(tester);
      expect(find.textContaining('/10'), findsOneWidget);
      await tester.tap(trigger());
      await settle(tester);
      expect(pain, findsNothing);

      tester.semantics
          .tap(find.semantics.byLabel(s.strings.checkin.a11y_metrics_shown(s.strings.checkin.trend_all_metrics)));
      await settle(tester);
      expect(pain, findsOneWidget);
      tester.semantics
          .tap(find.semantics.byLabel(s.strings.checkin.a11y_metrics_shown(s.strings.checkin.trend_all_metrics)));
      await settle(tester);
      expect(pain, findsNothing);
      handle.dispose();
    });

    testWidgets('Back goes Home and a day opens its records', (tester) async {
      s.setTab(AppTab.trends);
      await pump(tester, home: const TrendsScreen(), history: history);
      await tester.tap(find.byWidgetPredicate((w) => w is RoundBtn && w.semanticLabel == s.strings.common.a11y_back));
      expect(s.tab, AppTab.home);
      await tapShown(tester, find.byType(CheckInDayRow).first);
      await settle(tester);
      expect(find.byType(DayRecordsScreen), findsOneWidget);
    });

    testWidgets('large text stacks the storage pill and filter', (tester) async {
      await pump(tester, home: const TrendsScreen(), history: history, size: const Size(402, 6000), textScale: 2);
      expect(trigger(), findsOneWidget);
    });

    testWidgets("a member's Trends opens as its own page", (tester) async {
      await pump(
        tester,
        home: Builder(
          builder: (context) => TextButton(
            onPressed: () => openMemberTrends(
              context,
              const FamilyMember(id: HealthProfileId.value('hp-kid'), kind: ProfileKind.dependent, displayName: 'Kid'),
            ),
            child: const Text('go'),
          ),
        ),
      );
      final before = pushes.count;
      await tester.tap(find.text('go'));
      expect(pushes.count, before + 1);
      await settle(tester);
    });

    testWidgets('large check-in steps name the current step in full', (tester) async {
      await pump(tester, home: CheckInSteps(s: s, steps: const ['mood', 'pain'], current: 0), textScale: 2);
      expect(
        find.text(s.strings.checkin.a11y_step('1', '2', checkInStepLabel(s, 'mood'))),
        findsOneWidget,
      );
    });
  });

  group('quick log', () {
    Widget opener() => Builder(
          builder: (context) => TextButton(onPressed: () => showQuickLog(context), child: const Text('open')),
        );

    Future<void> openSheet(WidgetTester tester, {double textScale = 1}) async {
      await pump(tester, home: opener(), textScale: textScale, size: Size(402, textScale > 1 ? 6000 : 2400));
      await tester.tap(find.text('open'));
      await settle(tester);
    }

    Future<void> key(WidgetTester tester, String digits) async {
      for (final d in digits.split('')) {
        final k = find.descendant(of: find.byType(NumPad), matching: find.text(d));
        await tester.ensureVisible(k);
        await tester.tap(k);
        await tester.pump();
      }
    }

    testWidgets('saving a pulse stores it and says so, then the toast leaves', (tester) async {
      await openSheet(tester);
      await tapShown(tester, find.text(s.strings.profile.m_pulse));
      await settle(tester);
      await key(tester, '72');
      await tester.tap(find.widgetWithIcon(RoundBtn, LucideIcons.check));
      await settle(tester);
      expect((await checkIns.findAll()).single.vitals.heartRate, 72);
      expect(find.text(s.strings.checkin.ql_saved), findsOneWidget);
      await tester.pump(const Duration(seconds: 3));
      await settle(tester);
      expect(find.text(s.strings.checkin.ql_saved), findsNothing);
    });

    testWidgets('a symptom row opens its own form', (tester) async {
      await openSheet(tester);
      await tapShown(tester, find.text(s.strings.checkin.sym_headache));
      await settle(tester);
      expect(find.text(s.strings.checkin.ql_save), findsWidgets);
    });

    testWidgets('keeping the entry closes the discard prompt', (tester) async {
      await openSheet(tester);
      await tapShown(tester, find.text(s.strings.profile.m_pulse));
      await settle(tester);
      await key(tester, '72');
      await tester.tap(find.byWidgetPredicate((w) => w is RoundBtn && w.semanticLabel == s.strings.common.a11y_back));
      await settle(tester);
      await tester.tap(find.text(s.strings.checkin.ql_discard_title));
      await settle(tester);
      expect(find.text(s.strings.checkin.ql_discard_title), findsOneWidget);
    });

    testWidgets('the close button, full check-in and a document shortcut leave the sheet', (tester) async {
      await openSheet(tester);
      await tester.tap(find.widgetWithIcon(RoundBtn, LucideIcons.x));
      await settle(tester);
      expect(find.text(s.strings.checkin.ql_title), findsNothing);

      await tester.tap(find.text('open'));
      await settle(tester);
      var before = pushes.count;
      await tapShown(tester, find.text(s.strings.checkin.full_checkin));
      expect(pushes.count, before + 1);
      pushes.navigator!.pop();
      await settle(tester);

      await tester.tap(find.text('open'));
      await settle(tester);
      before = pushes.count;
      await tapShown(tester, find.text(recordTypeLabelOne(s, RecordType.lab)).first);
      expect(pushes.count, before + 1);
      pushes.navigator!.pop();
      await settle(tester);
    });

    testWidgets('at large text the document shortcuts wrap', (tester) async {
      await openSheet(tester, textScale: 2);
      expect(find.text(s.strings.checkin.ql_add_document(s.gender).toUpperCase()), findsOneWidget);
    });

    Widget editor(CheckIn entry, {Uint8List? photo, VoidCallback? onDelete}) => Builder(
          builder: (context) => TextButton(
            onPressed: () => showEditReading(
              context,
              checkIn: entry,
              metric: CheckInMetric.heartRate,
              photoBytes: photo,
              onDelete: onDelete,
            ),
            child: const Text('edit'),
          ),
        );

    testWidgets('Delete this entry closes the form, then deletes', (tester) async {
      var deleted = false;
      await pump(
        tester,
        home: editor(checkIn(DateTime.now(), vitals: const Vitals(heartRate: 70)), onDelete: () => deleted = true),
      );
      await tester.tap(find.text('edit'));
      await settle(tester);
      await tapShown(tester, find.text(s.strings.checkin.ql_delete_entry));
      await settle(tester);
      expect(deleted, isTrue);
      expect(find.byType(NumPad), findsNothing);
    });
  });

  group('quick log photos', () {
    final png = base64Decode(
      'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR4nGNgYGD4DwABBAEAfbLI3wAAAABJRU5ErkJggg==',
    );

    Future<List<RecordDocument>> vault(WidgetTester tester, HealthProfileId id) async => (await tester.runAsync(
          () => DriftRecordsDataSource(db, () => id).findAll(scope: id),
        ))!;

    // A real health profile, so the vault accepts the photo.
    Future<(ProviderContainer, HealthProfileId)> signedIn(WidgetTester tester) async {
      final c = ProviderContainer(
        retry: noProviderRetry,
        overrides: [
          appDatabaseProvider.overrideWithValue(db),
          currentUserIdProvider.overrideWithValue(user),
          userFileStoreProvider.overrideWithValue(MemoryUserFileStore()),
          checkInHistoryProvider.overrideWith((ref) => Stream.value(const [])),
        ],
      )..listen(activeProfileProvider, (_, __) {});
      final id = (await tester.runAsync(() => c.read(activeProfileProvider.future)))!;
      checkIns = DriftCheckInsDataSource(db, () => id);
      return (c, id);
    }

    Widget opener(void Function(BuildContext) open) => Builder(
          builder: (context) => TextButton(onPressed: () => open(context), child: const Text('open')),
        );

    void attach(WidgetTester tester, PickedAttach? photo) =>
        tester.widget<NotePhotoAttach>(find.byType(NotePhotoAttach)).onChanged(photo);

    Future<void> save(WidgetTester tester) async {
      await tester.tap(find.widgetWithIcon(RoundBtn, LucideIcons.check));
      await settle(tester, async: true);
      await settle(tester, async: true);
    }

    testWidgets('a photo is kept in the vault and linked; removing it on edit drops it', (tester) async {
      final (c, _) = await signedIn(tester);
      await pump(tester, home: opener(showQuickLog), container: c);
      await tester.tap(find.text('open'));
      await settle(tester);
      await tapShown(tester, find.text(s.strings.profile.m_mood));
      await settle(tester);
      await tester.tap(find.byType(MoodCell).at(2));
      attach(tester, PickedAttach(kind: 'image', bytes: png));
      await settle(tester, async: true);
      await save(tester);
      final stored = (await checkIns.findAll()).single;
      expect(stored.photoRecordId, isNotNull);
      await tester.tap(find.widgetWithIcon(RoundBtn, LucideIcons.x));
      await settle(tester);

      await pump(
        tester,
        container: c,
        home: opener(
          (context) => showEditReading(context, checkIn: stored, metric: CheckInMetric.mood, photoBytes: png),
        ),
      );
      await tester.tap(find.text('open'));
      await settle(tester);
      attach(tester, null);
      await settle(tester, async: true);
      await save(tester);
      expect((await checkIns.findAll()).single.photoRecordId, isNull);
    });

    testWidgets('a photo added on edit is stored', (tester) async {
      final (c, id) = await signedIn(tester);
      final entry = CheckIn(
        id: CheckInId.uuid(),
        healthProfileId: id,
        recordedAt: DateTime.now(),
        painLevel: PainLevel.none,
        painSites: const {},
        symptoms: const {},
        vitals: const Vitals(heartRate: 70),
      );
      await checkIns.put(entry.id, entry);
      await pump(
        tester,
        container: c,
        home: opener((context) => showEditReading(context, checkIn: entry, metric: CheckInMetric.heartRate)),
      );
      await tester.tap(find.text('open'));
      await settle(tester);
      attach(tester, PickedAttach(kind: 'image', bytes: png));
      await settle(tester, async: true);
      await save(tester);
      expect((await checkIns.findAll()).single.photoRecordId, isNotNull);
      expect(await vault(tester, id), hasLength(1));
    });

    testWidgets('without a health profile nothing is stored', (tester) async {
      final c = ProviderContainer(
        retry: noProviderRetry,
        overrides: [
          appDatabaseProvider.overrideWithValue(db),
          currentUserIdProvider.overrideWithValue(user),
          activeProfileProvider.overrideWith((ref) async => null),
        ],
      );
      await pump(tester, home: opener(showQuickLog), container: c);
      await tester.tap(find.text('open'));
      await settle(tester);
      await tapShown(tester, find.text(s.strings.profile.m_mood));
      await settle(tester);
      await tester.tap(find.byType(MoodCell).at(2));
      await settle(tester);
      await save(tester);
      expect(await checkIns.findAll(), isEmpty);
      expect(find.text(s.strings.checkin.ql_saved), findsNothing);
    });
  });

  group('member quick log', () {
    testWidgets("a child's weight goes to the growth log, not to check-ins", (tester) async {
      s.attachFlags(flagsWith({AppFlags.motherChild: true}));
      final c = ProviderContainer(
        retry: noProviderRetry,
        overrides: [
          appDatabaseProvider.overrideWithValue(db),
          currentUserIdProvider.overrideWithValue(user),
          userFileStoreProvider.overrideWithValue(MemoryUserFileStore()),
          familyMembersPortProvider.overrideWith(profileFamilyMembersPort),
          checkInHistoryProvider.overrideWith((ref) => Stream.value(const [])),
        ],
      );
      final today = DateTime.now();
      final kid = (await c.read(saveFamilyMemberUseCaseProvider).add(
                MemberDraft(
                  displayName: 'Test Kid',
                  relationship: Relationship.child,
                  dateOfBirth: DateTime(today.year - 3),
                  sex: Sex.male,
                ),
                userId: user,
                now: today,
              ))
          .value;
      await c.read(activeProfileSwitcherProvider).select(kid.id);
      await pump(
        tester,
        container: c,
        home: Builder(
          builder: (context) => TextButton(onPressed: () => showQuickLog(context), child: const Text('open')),
        ),
      );
      await tester.tap(find.text('open'));
      await settle(tester, async: true);
      await tapShown(tester, find.text(s.strings.profile.m_weight));
      await settle(tester, async: true);
      for (final d in ['1', '4']) {
        await tapShown(tester, find.descendant(of: find.byType(NumPad), matching: find.text(d)));
        await tester.pump();
      }
      await tester.tap(find.widgetWithIcon(RoundBtn, LucideIcons.check));
      await settle(tester, async: true);
      expect(find.text(s.strings.checkin.ql_saved), findsOneWidget);
      final growth = (await tester.runAsync(() async {
        c.listen(growthEntriesProvider(kid.id), (_, __) {});
        return c.read(growthEntriesProvider(kid.id).future);
      }))!;
      expect(growth.single.weightKg, 14);
      expect(await DriftCheckInsDataSource(db, () => kid.id).findAll(), isEmpty);
      await tester.pump(const Duration(seconds: 3));
    });
  });
}

/// Home's loader and map previews loop, so pumpAndSettle would not return.
Future<void> settle(WidgetTester tester, {bool async = false}) async {
  for (var i = 0; i < 12; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
  await tester.runAsync(() => Future<void>.delayed(Duration(milliseconds: async ? 100 : 1)));
  for (var i = 0; i < 4; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

class _Pushes extends NavigatorObserver {
  int count = 0;

  @override
  void didPush(Route<dynamic> route, Route<dynamic>? previousRoute) => count++;
}

class _NoCard implements EmergencySnapshotReader {
  @override
  Future<EmergencyCardSnapshot?> readSnapshot() async => null;
}
