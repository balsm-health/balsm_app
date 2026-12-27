import 'package:app/balsm_app/app_state.dart';
import 'package:app/balsm_app/family/profile_family_members.dart';
import 'package:app/balsm_app/flags.dart';
import 'package:app/balsm_app/routes.dart';
import 'package:app/balsm_app/screens/checkin_shared.dart';
import 'package:app/balsm_app/screens/day_records_screen.dart';
import 'package:app/balsm_app/screens/ecosystem_sheet.dart';
import 'package:app/balsm_app/screens/home_widgets.dart';
import 'package:app/balsm_app/screens/member_home.dart';
import 'package:app/balsm_app/screens/own_card_screen.dart';
import 'package:app/balsm_app/vault/memory_file_store.dart';
import 'package:core/core.dart';
import 'package:drift/native.dart';
import 'package:family/family.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:plugin_platform_interface/plugin_platform_interface.dart';
import 'package:pregnancy/pregnancy.dart';
import 'package:self_report/self_report.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:url_launcher_platform_interface/link.dart';
import 'package:url_launcher_platform_interface/url_launcher_platform_interface.dart';
import 'package:vaccinations/vaccinations.dart';

import 'support/flag_overrides.dart';

/// A family member's Home with readings and logs, the ecosystem sheet's links
/// and the account holder's own emergency card. All invented.
class _Launcher extends UrlLauncherPlatform with MockPlatformInterfaceMixin {
  bool answer = true;
  final urls = <String>[];
  @override
  LinkDelegate? get linkDelegate => null;
  @override
  Future<bool> launchUrl(String url, LaunchOptions options) async {
    urls.add(url);
    return answer;
  }
}

class _Routes extends NavigatorObserver {
  int opened = 0;
  @override
  void didPush(Route<dynamic> route, Route<dynamic>? previousRoute) => opened++;
}

void main() {
  const user = UserId.value('u-cov-home');
  late AppDatabase db;
  late GlobalKVDataSource kv;
  late _Routes routes;
  final today = DateTime.now();

  setUp(() async {
    db = AppDatabase(NativeDatabase.memory());
    SharedPreferences.setMockInitialValues({});
    kv = await SharedPrefsKVDataSource.create();
    routes = _Routes();
  });
  tearDown(() => db.close());

  PatientAppState appState() => PatientAppState()..attachFlags(flagsWith({AppFlags.motherChild: true}));

  /// Home cards loop animations, so frames are pumped rather than settled.
  Future<void> settle(WidgetTester tester) async {
    for (var round = 0; round < 2; round++) {
      for (var i = 0; i < 12; i++) {
        await tester.pump(const Duration(milliseconds: 100));
      }
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 30)));
    }
    await tester.pump();
  }

  Future<ProviderContainer> pump(
    WidgetTester tester,
    PatientAppState state,
    Widget body, {
    List<Override> overrides = const [],
    Size size = const Size(402, 2200),
  }) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    final c = ProviderContainer(
      retry: noProviderRetry,
      overrides: [
        appDatabaseProvider.overrideWithValue(db),
        currentUserIdProvider.overrideWithValue(user),
        globalKVDataSourceProvider.overrideWithValue(kv),
        familyMembersPortProvider.overrideWith(profileFamilyMembersPort),
        userFileStoreProvider.overrideWithValue(MemoryUserFileStore()),
        accountSummaryProvider.overrideWith(
          (ref) async => const AccountSummary(
            id: user,
            displayName: 'Test Holder',
            countryCode: 'EG',
            preferredLanguage: 'en',
            deletionState: 'ACTIVE',
          ),
        ),
        ...overrides,
      ],
    );
    addTearDown(c.dispose);
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: c,
        child: AppScope(
          state: state,
          child: MaterialApp(
            navigatorObservers: [routes],
            builder: (_, child) => Directionality(textDirection: state.dir, child: child!),
            home: Scaffold(body: body),
          ),
        ),
      ),
    );
    await settle(tester);
    return c;
  }

  Future<void> expectAccessible(WidgetTester tester) async {
    await expectLater(tester, meetsGuideline(textContrastGuideline));
    await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
    await expectLater(tester, meetsGuideline(iOSTapTargetGuideline));
    await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
  }

  /// Runs [act], expects it to open one more route, and closes that route.
  Future<void> opens(WidgetTester tester, VoidCallback act) async {
    final before = routes.opened;
    act();
    await settle(tester);
    expect(routes.opened, greaterThan(before));
    await tester.binding.handlePopRoute();
    await settle(tester);
  }

  group('Member home', () {
    FamilyMember member({required int age}) => FamilyMember(
          id: const HealthProfileId.value('hp-cov-member'),
          kind: ProfileKind.dependent,
          displayName: 'Test Member',
          relationship: age < 18 ? Relationship.child : Relationship.parent,
          dateOfBirth: DateTime(today.year - age),
          sex: Sex.female,
        );

    CheckIn log(FamilyMember m) => CheckIn(
          id: const CheckInId.value('chk-cov'),
          healthProfileId: m.id,
          recordedAt: today,
          painLevel: PainLevel.none,
          painSites: const {},
          symptoms: const {},
          mood: Mood.ok,
          vitals: const Vitals(systolic: 120, diastolic: 80, heartRate: 70, spo2: 98, glucoseFasting: 90),
        );

    Future<void> pumpMember(
      WidgetTester tester,
      PatientAppState state,
      FamilyMember m, {
      bool logged = true,
      bool wide = false,
      List<Override> extra = const [],
    }) =>
        pump(
          tester,
          state,
          SingleChildScrollView(child: MemberHomeBody(member: m, wide: wide)),
          size: wide ? const Size(1100, 2200) : const Size(402, 2200),
          overrides: [
            profileCheckInsProvider(m.id).overrideWith((ref) => Stream.value(logged ? [log(m)] : const [])),
            ...extra,
          ],
        );

    testWidgets('an adult on a wide screen: readings, and every shortcut and log opens', (tester) async {
      final state = appState();
      final m = member(age: 40);
      await pumpMember(tester, state, m, wide: true);
      await expectAccessible(tester);
      expect(find.text('120/80'), findsOne);

      final card = tester.widget<HomeCheckInCard>(find.byType(HomeCheckInCard));
      await opens(tester, card.onReview);
      await opens(tester, card.onStart);
      for (final head in tester.widgetList<HomeSectionHead>(find.byType(HomeSectionHead)).toList()) {
        await opens(tester, head.onAction!);
      }
      await opens(tester, tester.widget<CheckInDayRow>(find.byType(CheckInDayRow)).onTap!);
      expect(find.byType(DayRecordsScreen), findsNothing);

      final tiles = tester.widgetList<HomeShortcutTile>(find.byType(HomeShortcutTile)).toList();
      expect(tiles, hasLength(6));
      // Records and medicines switch tabs; the other four open a screen.
      tiles[2].onTap();
      expect(state.tab, AppTab.records);
      tiles[3].onTap();
      expect(state.tab, AppTab.meds);
      for (final i in [0, 1, 4, 5]) {
        await opens(tester, tiles[i].onTap);
      }
    });

    testWidgets('a child: growth and vaccinations, and Quick log instead of the full check-in', (tester) async {
      final state = appState();
      final m = member(age: 3);
      await pumpMember(
        tester,
        state,
        m,
        extra: [
          growthEntriesProvider(m.id).overrideWith(
            (ref) => Stream.value([
              GrowthEntry(
                id: const GrowthEntryId.value('grw-cov'),
                measuredOn: today,
                createdAt: today,
                weightKg: 14,
                heightCm: 95.5,
              ),
            ]),
          ),
          vaccinationsProvider(m.id).overrideWith(
            (ref) => Stream.value([
              VaccinationRecord(
                id: const VaccinationRecordId.value('vac-cov'),
                vaccine: 'Test vaccine',
                doseNumber: 1,
                administeredOn: today,
                createdAt: today,
                nextDueOn: today.add(const Duration(days: 60)),
              ),
            ]),
          ),
        ],
      );
      await expectAccessible(tester);
      expect(find.textContaining('14', findRichText: true), findsWidgets);
      expect(find.textContaining('95.5', findRichText: true), findsWidgets);

      final tiles = tester.widgetList<HomeShortcutTile>(find.byType(HomeShortcutTile)).toList();
      await opens(tester, tiles[4].onTap);
      await opens(tester, tiles[5].onTap);
      await opens(tester, tester.widget<HomeCheckInCard>(find.byType(HomeCheckInCard)).onStart);
    });

    testWidgets('nothing logged says so, and offers no "see all" for the logs', (tester) async {
      final state = appState();
      final m = member(age: 40);
      await pumpMember(tester, state, m, logged: false);
      await expectAccessible(tester);
      expect(find.text(state.strings.home.member_recent_empty(m.shortName)), findsOne);
      expect(tester.widgetList<HomeSectionHead>(find.byType(HomeSectionHead)).last.onAction, isNull);
    });
  });

  group('Ecosystem sheet', () {
    late _Launcher launcher;
    String? copied;

    setUp(() {
      launcher = _Launcher();
      UrlLauncherPlatform.instance = launcher;
      copied = null;
    });

    Future<PatientAppState> open(WidgetTester tester) async {
      final state = appState();
      final messenger = tester.binding.defaultBinaryMessenger;
      // No share sheet on this device.
      const share = MethodChannel('dev.fluttercommunity.plus/share');
      messenger
        ..setMockMethodCallHandler(SystemChannels.platform, (call) async {
          copied = (call.arguments is Map ? (call.arguments as Map)['text'] as String? : null) ?? copied;
          return null;
        })
        ..setMockMethodCallHandler(share, (_) async => 'dev.fluttercommunity.plus/share/unavailable');
      addTearDown(() {
        messenger
          ..setMockMethodCallHandler(SystemChannels.platform, null)
          ..setMockMethodCallHandler(share, null);
      });
      await pump(
        tester,
        state,
        Builder(
          builder: (context) => TextButton(onPressed: () => showEcosystemSheet(context), child: const Text('open')),
        ),
        size: const Size(402, 3000),
      );
      await tester.tap(find.text('open'));
      await settle(tester);
      return state;
    }

    Future<void> tapText(WidgetTester tester, String text) async {
      await tester.ensureVisible(find.text(text));
      await tester.pump();
      await tester.tap(find.text(text));
      await settle(tester);
    }

    testWidgets('sharing without a share sheet copies the link and says so for a moment', (tester) async {
      final state = await open(tester);
      final e = state.strings.ecosystem;
      await tester.tap(find.text(e.eco_a1h(state.gender)));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));
      expect(copied, contains(e.eco_share_text));
      expect(find.text(e.eco_link_copied), findsOne);
      await tester.pump(const Duration(seconds: 3));
      expect(find.text(e.eco_link_copied), findsNothing);
    });

    testWidgets('outside pages and social accounts open; one that will not is copied', (tester) async {
      final state = await open(tester);
      final e = state.strings.ecosystem;
      await expectAccessible(tester);

      await tapText(tester, e.eco_a3h);
      await tapText(tester, e.eco_a4h);
      expect(launcher.urls, hasLength(2));
      expect(copied, isNull);

      launcher.answer = false;
      final social = find.byWidgetPredicate((w) => w is Semantics && (w.properties.link ?? false));
      await tester.ensureVisible(social.first);
      await tester.tap(social.first);
      await settle(tester);
      expect(copied, launcher.urls.last);
    });

    testWidgets('the feedback row swaps to the feedback sheet; the X closes', (tester) async {
      final state = await open(tester);
      final e = state.strings.ecosystem;
      await tester.tap(find.bySemanticsLabel(state.strings.common.a11y_close));
      await settle(tester);
      expect(find.text(e.eco_title), findsNothing);

      await tester.tap(find.text('open'));
      await settle(tester);
      await tapText(tester, e.eco_a2h(state.gender));
      expect(find.text(e.eco_title), findsNothing);
      expect(find.byType(BottomSheet), findsOne);
    });
  });

  group('Own card', () {
    testWidgets('signed out, the page stays blank', (tester) async {
      final state = appState();
      await pump(
        tester,
        state,
        const OwnCardScreen(),
        overrides: [selfProfileIdProvider.overrideWith((ref) async => null)],
      );
      expect(find.text(state.strings.family.tile_card), findsNothing);
    });

    testWidgets('while pregnant it names the obstetrician', (tester) async {
      final state = appState();
      const self = HealthProfileId.value('hp-cov-own');
      await pump(
        tester,
        state,
        Builder(builder: (context) => TextButton(onPressed: () => openOwnCard(context), child: const Text('open'))),
        overrides: [
          selfProfileIdProvider.overrideWith((ref) async => self),
          activePregnancyOfProvider(null).overrideWithValue(
            Pregnancy(
              id: const PregnancyId.value('preg-cov'),
              motherId: self,
              dueDate: today.add(const Duration(days: 100)),
              obName: 'Test Doctor',
              createdAt: today,
            ),
          ),
        ],
      );
      await tester.tap(find.text('open'));
      await settle(tester);
      expect(find.byType(OwnCardScreen), findsOne);
      expect(find.textContaining('Test Doctor'), findsOne);
      expect(find.text(state.strings.family.own_card_note), findsOne);
      await expectAccessible(tester);
    });
  });
}
