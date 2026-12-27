import 'package:app/balsm_app/app_state.dart';
import 'package:app/balsm_app/dev/shake_to_dev_config.dart';
import 'package:app/balsm_app/flags.dart';
import 'package:app/balsm_app/kit.dart';
import 'package:app/balsm_app/routes.dart';
import 'package:app/balsm_app/screens/care_team_screen.dart';
import 'package:app/balsm_app/screens/personal_details.dart';
import 'package:app/balsm_app/screens/pregnancy/pregnancy_start_screen.dart';
import 'package:app/balsm_app/screens/profile_screen.dart';
import 'package:app/balsm_app/screens/profile_subscreens.dart';
import 'package:auth/auth.dart';
import 'package:core/core.dart';
import 'package:deletion/deletion.dart';
import 'package:drift/native.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mocktail/mocktail.dart';
import 'package:plugin_platform_interface/plugin_platform_interface.dart';
import 'package:profile/profile.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:url_launcher_platform_interface/link.dart';
import 'package:url_launcher_platform_interface/url_launcher_platform_interface.dart';

import 'support/flag_overrides.dart';

/// Profile and its sub-screens: every row opens its screen, sign-out in both
/// account modes, the medical profile's edits and their failures, the privacy
/// switches and emergency numbers. Every person and value is invented.
class _Launcher extends UrlLauncherPlatform with MockPlatformInterfaceMixin {
  final urls = <String>[];
  @override
  LinkDelegate? get linkDelegate => null;
  @override
  Future<bool> launchUrl(String url, LaunchOptions options) async {
    urls.add(url);
    return true;
  }
}

class _Accounts extends Mock implements ReadAccountRepository {}

const _keychain = MethodChannel('plugins.it_nomads.com/flutter_secure_storage');

class _SignOut extends Mock implements SignOutUseCase {}

class _Update extends Mock implements UpdateHealthProfileUseCase {}

class _AddAllergy extends Mock implements AddAllergyUseCase {}

class _RemoveAllergy extends Mock implements RemoveAllergyUseCase {}

class _AddCondition extends Mock implements AddChronicConditionUseCase {}

class _RemoveCondition extends Mock implements RemoveChronicConditionUseCase {}

void main() {
  const user = UserId.value('u-cov-profile');
  const self = HealthProfileId.value('hp-cov-profile');
  final at = DateTime(2025);
  late AppDatabase db;
  late GlobalKVDataSource kv;
  late AnalyticsConsent consent;
  late ReplayConsent replay;
  late _Accounts accounts;

  setUpAll(() {
    registerFallbackValue(user);
    registerFallbackValue(const AllergyId.value('fallback'));
    registerFallbackValue(const ChronicConditionId.value('fallback'));
  });

  setUp(() async {
    FlavorConfig.init(
      brand: AppBrand.balsm,
      flavor: Flavor.dev,
      servers: const [ServerPreset(label: 'Local', apiBaseUrl: 'http://localhost:5050')],
    );
    db = AppDatabase(NativeDatabase.memory());
    SharedPreferences.setMockInitialValues({});
    kv = await SharedPrefsKVDataSource.create();
    consent = await AnalyticsConsent.load(kv);
    replay = await ReplayConsent.load(kv);
    accounts = _Accounts();
  });
  tearDown(() => db.close());

  const summary = AccountSummary(
    id: user,
    handle: 'test_holder',
    displayName: 'Test Holder',
    countryCode: 'EG',
    preferredLanguage: 'en',
    deletionState: 'ACTIVE',
  );

  HealthProfile profile({BloodType? blood = BloodType.oPositive, bool full = true}) => HealthProfile(
        id: self,
        userId: user,
        bloodType: blood,
        weightKg: full ? 70 : null,
        heightCm: full ? 170.5 : null,
        allergies: full
            ? [
                Allergy(
                  id: const AllergyId.value('alg'),
                  healthProfileId: self,
                  name: 'Test allergen',
                  severity: 'mild',
                  isControlledSubstance: false,
                  createdAt: at,
                ),
              ]
            : const [],
        conditions: full
            ? [
                ChronicCondition(
                  id: const ChronicConditionId.value('cnd'),
                  healthProfileId: self,
                  name: 'Test condition',
                  icd10Code: 'Z00',
                  onsetYear: 2020,
                  createdAt: at,
                ),
              ]
            : const [],
        emergencyContacts: const [],
        updatedAt: at,
        displayName: 'Test Holder',
      );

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
    Widget Function(BuildContext context) screen, {
    PatientAppState? state,
    List<Override> overrides = const [],
    Future<AccountSummary?> Function()? account,
  }) async {
    tester.view.physicalSize = const Size(402, 2600);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    final s = state ?? PatientAppState();
    // The permanent QR code reads the keychain directly.
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(_keychain, (_) async => null);
    addTearDown(() => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(_keychain, null));
    when(() => accounts.refresh('self')).thenAnswer((_) async {});
    final c = ProviderContainer(
      retry: noProviderRetry,
      overrides: [
        appDatabaseProvider.overrideWithValue(db),
        currentUserIdProvider.overrideWithValue(user),
        globalKVDataSourceProvider.overrideWithValue(kv),
        analyticsConsentProvider.overrideWith((ref) => consent),
        replayConsentProvider.overrideWith((ref) => replay),
        secureStorageProvider.overrideWithValue(FakeSecureStorage()),
        readAccountRepositoryProvider.overrideWithValue(accounts),
        balsmApiControllerProvider.overrideWith(
          (ref) => balsmApiControllerFor(ref, storage: const FlutterSecureStorage()),
        ),
        accountSummaryProvider.overrideWith((ref) async => account == null ? summary : await account()),
        ...overrides,
      ],
    );
    addTearDown(c.dispose);
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: c,
        child: AppScope(
          state: s,
          child: AccentScope(
            accent: s.accent,
            child: MaterialApp(
              builder: (_, child) => Directionality(textDirection: s.dir, child: child!),
              home: Scaffold(body: Builder(builder: screen)),
            ),
          ),
        ),
      ),
    );
    await settle(tester);
    return c;
  }

  Future<void> tap(WidgetTester tester, Finder finder) async {
    await tester.ensureVisible(finder);
    await tester.pump();
    await tester.tap(finder);
    await settle(tester);
  }

  Future<void> tapText(WidgetTester tester, String text) => tap(tester, find.text(text).last);

  Future<void> back(WidgetTester tester) async {
    await tester.binding.handlePopRoute();
    await settle(tester);
  }

  Future<void> expectAccessible(WidgetTester tester) async {
    await expectLater(tester, meetsGuideline(textContrastGuideline));
    await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
    await expectLater(tester, meetsGuideline(iOSTapTargetGuideline));
    await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
  }

  PatientAppState flagged([Map<FeatureFlag, bool> flags = const {}]) =>
      PatientAppState()..attachFlags(flagsWith(flags));

  group('Profile rows', () {
    for (final (row, opens) in <(String, Type)>[
      ('profile.p_personal', PersonalDetailsScreen),
      ('profile.p_cond', MedicalProfileScreen),
      ('profile.p_care', CareTeamScreen),
      ('profile.p_emergency', EmergencyScreen),
      ('profile.p_privacy', PrivacyDataScreen),
      ('profile.p_help', StatusScreen),
      ('feedback.fb_row', BottomSheet),
      ('ecosystem.eco_row', BottomSheet),
    ]) {
      testWidgets('$row opens its screen', (tester) async {
        final state = PatientAppState();
        await pump(tester, (_) => const ProfileScreen(), state: state);
        await tapText(tester, state.t(row));
        expect(find.byType(opens), findsOneWidget);
      });
    }

    testWidgets('the QR button, the country sheet and the language sheet', (tester) async {
      final state = PatientAppState();
      await pump(tester, (_) => const ProfileScreen(), state: state);
      final st = state.strings;

      await tester.tap(find.bySemanticsLabel(st.profile.pd_share_qr).first);
      await settle(tester);
      expect(find.byType(BottomSheet), findsOneWidget);
      await back(tester);

      await tapText(tester, st.profile.p_country);
      expect(find.text(st.settings.choose_country), findsOneWidget);
      expect(find.text(st.settings.travel_help), findsOneWidget);
      await expectAccessible(tester);
      final other = CountryCode.known.firstWhere((c) => c != state.country);
      await tapText(tester, other.name(kCatalog, locale: state.lang.value));
      expect(state.country, other);

      await tapText(tester, state.t('profile.p_lang'));
      await tapText(tester, LanguageCode.ar.nativeName);
      expect(state.lang, LanguageCode.ar);
    });

    testWidgets('storage and sync, service status, and the pregnancy row', (tester) async {
      final state = flagged({AppFlags.motherChild: true});
      await pump(tester, (_) => const ProfileScreen(), state: state);

      await tapText(tester, state.strings.storage.storage);
      expect(find.byType(BottomSheet), findsOneWidget);
      await back(tester);
      await tapText(tester, state.strings.nav.gov_status);
      expect(find.byType(StatusScreen), findsOneWidget);
      await back(tester);
      await tapText(tester, state.strings.pregnancy.title);
      expect(find.byType(PregnancyStartScreen), findsOneWidget);
    });

    testWidgets('a device-only account can go online, sign out (lock) or be removed', (tester) async {
      final state = PatientAppState()
        ..route = AppRoutes.app
        ..setAccountMode(AccountMode.deviceOnly);
      await pump(tester, (_) => const ProfileScreen(), state: state);
      await expectAccessible(tester);

      await tapText(tester, state.strings.offline.go_row);
      expect(find.byType(BottomSheet), findsOneWidget);
      await back(tester);

      await tapText(tester, state.strings.auth.remove_device_account);
      await tapText(tester, state.strings.common.cancel);
      expect(state.route, AppRoutes.app);

      // No remover is bound, so removing fails and says so.
      await tapText(tester, state.strings.auth.remove_device_account);
      await tapText(tester, state.strings.auth.remove_device_confirm_btn);
      expect(find.text(state.strings.offline.merge_failed(state.gender)), findsOneWidget);
      expect(state.accountMode, AccountMode.deviceOnly);

      await tapText(tester, state.strings.profile.p_signout);
      expect(state.route, AppRoutes.unlock);
    });

    testWidgets('signing out of an online account calls the use case and returns to Welcome', (tester) async {
      final signOut = _SignOut();
      when(signOut.call).thenAnswer((_) async => AppResult.success(null));
      final state = PatientAppState()..route = AppRoutes.app;
      await pump(
        tester,
        (_) => const ProfileScreen(),
        state: state,
        overrides: [signOutUseCaseProvider.overrideWithValue(signOut)],
      );

      await tapText(tester, state.strings.profile.p_signout);

      verify(signOut.call).called(1);
      expect(state.route, AppRoutes.welcome);
    });

    testWidgets('an account that cannot be loaded offers a retry', (tester) async {
      var fail = true;
      final state = PatientAppState();
      await pump(
        tester,
        (_) => const ProfileScreen(),
        state: state,
        account: () async {
          if (fail) throw StateError('offline');
          return summary;
        },
      );
      expect(find.text(state.strings.profile.acct_load_failed), findsOneWidget);
      await expectAccessible(tester);

      fail = false;
      await tapText(tester, state.strings.profile.acct_retry);
      expect(find.text('Test Holder'), findsOneWidget);
    });

    testWidgets('conditions show as chips; missing blood type alone leads to the medical profile', (tester) async {
      final state = PatientAppState();
      await pump(
        tester,
        (_) => const ProfileScreen(),
        state: state,
        overrides: [
          healthProfileProvider.overrideWith((ref) async => profile()),
          profileGapsProvider.overrideWith((ref) async => {ProfileGap.bloodType}),
        ],
      );
      expect(find.text('Test condition'), findsOneWidget);
      await expectAccessible(tester);
      await tapText(tester, state.strings.profile.pc_title(state.gender));
      expect(find.byType(MedicalProfileScreen), findsOneWidget);
    });

    testWidgets('other gaps lead to personal details', (tester) async {
      final state = PatientAppState();
      await pump(
        tester,
        (_) => const ProfileScreen(),
        state: state,
        overrides: [profileGapsProvider.overrideWith((ref) async => ProfileGap.values.toSet())],
      );
      final st = state.strings.profile;
      expect(
        find.text(
          st.pc_missing([st.pc_f_name, st.pc_f_dob, st.pc_f_gender, st.pc_f_blood].join(state.lang.listSeparator)),
        ),
        findsOneWidget,
      );
      await tapText(tester, st.pc_title(state.gender));
      expect(find.byType(PersonalDetailsScreen), findsOneWidget);
    });

    testWidgets('a dev build without a shake sensor offers the server switcher', (tester) async {
      await pump(
        tester,
        (_) => const ProfileScreen(),
        overrides: [canShakeProvider.overrideWith((ref) async => false)],
      );
      await tapText(tester, 'Switch server (dev)');
      expect(find.byType(ServerSelectorScreen), findsOneWidget);
    });
  });

  group('Account deletion', () {
    Future<PatientAppState> openDeletion(WidgetTester tester, {List<Override> overrides = const []}) async {
      final state = flagged({AppFlags.accountDeleteNow: true})..route = AppRoutes.app;
      await pump(tester, (_) => const ProfileScreen(), state: state, overrides: overrides);
      await tapText(tester, state.strings.nav.gov_delete);
      expect(find.byType(DeleteAccountScreen), findsOneWidget);
      return state;
    }

    GoRouter router(WidgetTester tester) => GoRouter.of(tester.element(find.byType(DeleteAccountScreen)));

    testWidgets('leaving the request returns to Profile', (tester) async {
      await openDeletion(tester);
      router(tester).pop();
      await settle(tester);
      expect(find.byType(DeleteAccountScreen), findsNothing);
      expect(find.byType(ProfileScreen), findsOneWidget);
    });

    testWidgets('the cancelled page is inside the same flow', (tester) async {
      await openDeletion(tester);
      router(tester).go('/deletion/request/cancelled');
      await settle(tester);
      expect(find.byType(DeletionCancelledScreen), findsOneWidget);
    });

    testWidgets('"Delete now" signs out locally and returns to Welcome', (tester) async {
      final signOut = _SignOut();
      when(() => signOut.call(serverSignOut: false)).thenAnswer((_) async => AppResult.success(null));
      final state = await openDeletion(tester, overrides: [signOutUseCaseProvider.overrideWithValue(signOut)]);
      router(tester).go('/deletion/request/confirm');
      await settle(tester);
      final confirm = tester.widget<DeletionConfirmScreen>(find.byType(DeletionConfirmScreen));
      expect(confirm.deleteNowEnabled, isTrue);

      await tester.runAsync(() async => confirm.onDeletedNow!());
      await settle(tester);

      verify(() => signOut.call(serverSignOut: false)).called(1);
      expect(state.route, AppRoutes.welcome);
      expect(find.byType(DeletionConfirmScreen), findsNothing);
    });

    testWidgets('the privacy screen reaches the same flow', (tester) async {
      final state = PatientAppState();
      await pump(tester, (_) => const ProfileScreen(), state: state);
      await tapText(tester, state.strings.profile.p_privacy);
      await tapText(tester, state.strings.privacy.pv_delete);
      expect(find.byType(DeleteAccountScreen), findsOneWidget);
    });
  });

  group('Medical profile', () {
    Future<PatientAppState> open(
      WidgetTester tester, {
      HealthProfile? stored,
      List<Override> overrides = const [],
    }) async {
      final state = PatientAppState();
      await pump(
        tester,
        (_) => MedicalProfileScreen(s: state),
        state: state,
        overrides: [healthProfileProvider.overrideWith((ref) async => stored ?? profile()), ...overrides],
      );
      return state;
    }

    testWidgets('BMI, allergies and conditions are shown; every edit goes to its use case', (tester) async {
      final update = _Update();
      final addA = _AddAllergy();
      final removeA = _RemoveAllergy();
      final addC = _AddCondition();
      final removeC = _RemoveCondition();
      final failure = AppResult.failure<HealthProfile>(const StorageFailure('test failure'));
      when(
        () => update.execute(
          userId: any(named: 'userId'),
          profileId: any(named: 'profileId'),
          bloodType: any(named: 'bloodType'),
          clearBloodType: any(named: 'clearBloodType'),
          weightKg: any(named: 'weightKg'),
          clearWeight: any(named: 'clearWeight'),
          heightCm: any(named: 'heightCm'),
          clearHeight: any(named: 'clearHeight'),
        ),
      ).thenAnswer((_) async => failure);
      when(
        () => addA.execute(
          userId: any(named: 'userId'),
          profileId: any(named: 'profileId'),
          name: any(named: 'name'),
          severity: any(named: 'severity'),
        ),
      ).thenAnswer((_) async => failure);
      when(
        () => removeA.execute(
          userId: any(named: 'userId'),
          profileId: any(named: 'profileId'),
          allergyId: any(named: 'allergyId'),
        ),
      ).thenAnswer((_) async => failure);
      when(
        () => addC.execute(
          userId: any(named: 'userId'),
          profileId: any(named: 'profileId'),
          name: any(named: 'name'),
          icd10Code: any(named: 'icd10Code'),
          onsetYear: any(named: 'onsetYear'),
        ),
      ).thenAnswer((_) async => failure);
      when(
        () => removeC.execute(
          userId: any(named: 'userId'),
          profileId: any(named: 'profileId'),
          conditionId: any(named: 'conditionId'),
        ),
      ).thenAnswer((_) async => failure);

      final state = await open(
        tester,
        overrides: [
          updateHealthProfileUseCaseProvider.overrideWithValue(update),
          addAllergyUseCaseProvider.overrideWithValue(addA),
          removeAllergyUseCaseProvider.overrideWithValue(removeA),
          addChronicConditionUseCaseProvider.overrideWithValue(addC),
          removeChronicConditionUseCaseProvider.overrideWithValue(removeC),
        ],
      );
      final st = state.strings;
      expect(find.text('24.1'), findsOneWidget);
      expect(find.text('Test allergen'), findsOneWidget);
      expect(find.text('Z00 · 2020'), findsOneWidget);
      await expectAccessible(tester);

      /// The failure is said, then cleared for the next check.
      Future<void> said() async {
        expect(find.text('test failure'), findsOneWidget);
        ScaffoldMessenger.of(tester.element(find.byType(MedicalProfileScreen))).removeCurrentSnackBar();
        await settle(tester);
      }

      await tapText(tester, 'A+');
      await said();
      await tap(tester, find.bySemanticsLabel(st.common.a11y_remove('Test allergen')));
      await said();
      await tap(tester, find.bySemanticsLabel(st.common.a11y_remove('Test condition')));
      await said();
      // In screen order: condition name, code and year, the new allergy, weight, height.
      final fields = find.byType(TextField);
      await tester.ensureVisible(fields.at(3));
      await tester.enterText(fields.at(3), 'Another allergen');
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await settle(tester);
      await said();
      await tester.enterText(fields.at(0), 'Another condition');
      await tester.enterText(fields.at(1), 'Z01');
      await tester.enterText(fields.at(2), '2021');
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await settle(tester);
      await said();
      verify(
        () => addC.execute(
          userId: user,
          name: 'Another condition',
          icd10Code: 'Z01',
          onsetYear: 2021,
        ),
      ).called(1);
      await tapText(tester, st.profile.pd_save);
      await said();
    });

    testWidgets('bad numbers are refused; good ones are saved and said so', (tester) async {
      final state = PatientAppState();
      await pump(tester, (_) => MedicalProfileScreen(s: state), state: state);
      final st = state.strings;
      final fields = find.byType(TextField);

      await tester.enterText(fields.at(4), '1.2.3');
      await tapText(tester, st.profile.pd_save);
      expect(find.text(st.profile.pd_number_invalid(state.gender)), findsOneWidget);
      ScaffoldMessenger.of(tester.element(find.byType(MedicalProfileScreen))).removeCurrentSnackBar();
      await settle(tester);
      await tester.enterText(fields.at(4), '');
      await tester.enterText(fields.at(5), '1.2.3');
      await tapText(tester, st.profile.pd_save);
      expect(find.text(st.profile.pd_number_invalid(state.gender)), findsOneWidget);

      await tester.enterText(fields.at(4), '70');
      await tester.enterText(fields.at(5), '170.5');
      await settle(tester);
      // Not settled: "Saved" clears itself after two seconds.
      await tester.tap(find.text(st.profile.pd_save));
      for (var i = 0; i < 5; i++) {
        await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 30)));
        await tester.pump(const Duration(milliseconds: 100));
      }
      expect(find.text(st.profile.pd_saved), findsWidgets);
      await tester.pump(const Duration(seconds: 3));
      expect(find.text(st.profile.pd_saved), findsNothing);
    });

    for (final (name, weight) in [('under', 45.0), ('over', 80.0), ('obese', 100.0)]) {
      testWidgets('BMI says $name in words', (tester) async {
        final base = profile();
        final state = await open(
          tester,
          stored: HealthProfile(
            id: self,
            userId: user,
            bloodType: null,
            weightKg: weight,
            heightCm: base.heightCm,
            allergies: const [],
            conditions: const [],
            emergencyContacts: const [],
            updatedAt: at,
          ),
        );
        expect(find.text(state.t('profile.bmi_$name')), findsOneWidget);
      });
    }
  });

  group('Privacy', () {
    testWidgets('switches flip; analytics and recordings record consent; the support code copies', (tester) async {
      final state = PatientAppState();
      String? copied;
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
        copied = (call.arguments is Map ? (call.arguments as Map)['text'] as String? : null) ?? copied;
        return null;
      });
      addTearDown(() => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform, null));
      await pump(
        tester,
        (_) => PrivacyDataScreen(s: state),
        state: state,
      );
      final p = state.strings.privacy;
      Finder toggle(String label) => find.bySemanticsLabel(RegExp('^${RegExp.escape(label)}'));
      Finder flip(String label) => find.descendant(
            of: find.ancestor(of: find.text(label), matching: find.byType(MergeSemantics)).first,
            matching: find.byType(PSwitch),
          );

      for (final label in [p.pv_share_team, p.pv_research, p.pv_bio, p.pv_pin]) {
        final before = tester.getSemantics(toggle(label)).flagsCollection.isToggled;
        await tap(tester, flip(label));
        expect(tester.getSemantics(toggle(label)).flagsCollection.isToggled, isNot(before), reason: label);
      }
      expect(find.text(p.pv_replay_restart_h(state.gender)), findsNothing);
      await tap(tester, flip(p.pv_replay));
      expect(replay.enabled, isTrue);
      expect(find.text(p.pv_replay_restart_h(state.gender)), findsOneWidget);
      await expectAccessible(tester);
      await tap(tester, find.byKey(const ValueKey('support-code-copy')));
      expect(copied, replay.supportCode);
      expect(find.text(p.pv_replay_code_copied), findsOneWidget);

      await tap(tester, flip(p.pv_analytics));
      expect(consent.enabled, isFalse);
      // Analytics off takes recordings with it: the switch does nothing.
      final was = replay.enabled;
      await tap(tester, flip(p.pv_replay));
      expect(replay.enabled, was);
    });
  });

  group('Emergency numbers', () {
    testWidgets('a number is dialled by tap; Back leaves the screen', (tester) async {
      final launcher = _Launcher();
      UrlLauncherPlatform.instance = launcher;
      final state = PatientAppState()..country = CountryCode.egypt;
      await pump(
        tester,
        (context) => TextButton(onPressed: () => openEmergency(context), child: const Text('open')),
        state: state,
      );
      await tapText(tester, 'open');
      await tapText(tester, CountryCode.egypt.emergencyNumber);
      expect(launcher.urls.single, 'tel:${CountryCode.egypt.emergencyNumber}');
      await tester.tap(find.bySemanticsLabel(state.strings.common.a11y_back));
      await settle(tester);
      expect(find.byType(EmergencyScreen), findsNothing);
    });
  });

  group('More paths', () {
    testWidgets('the handle pill on the account card opens the QR share too', (tester) async {
      final state = PatientAppState();
      await pump(tester, (_) => const ProfileScreen(), state: state);
      await tester.tap(find.textContaining('test_holder').first);
      await settle(tester);
      expect(find.byType(BottomSheet), findsOneWidget);
    });

    testWidgets('real edits are stored: blood type, an allergy and a condition, then removed', (tester) async {
      final state = PatientAppState();
      final c = await pump(tester, (_) => MedicalProfileScreen(s: state), state: state);
      Future<HealthProfile> stored() async =>
          (await tester.runAsync(() async => (await c.read(healthProfileProvider.future))!))!;
      final fields = find.byType(TextField);

      await tapText(tester, 'A+');
      expect((await stored()).bloodType, BloodType.aPositive);
      await tester.enterText(fields.at(3), 'Test allergen');
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await settle(tester);
      await tester.enterText(fields.at(0), 'Test condition');
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await settle(tester);
      expect((await stored()).allergies.single.name, 'Test allergen');
      expect((await stored()).conditions.single.name, 'Test condition');

      await tap(tester, find.bySemanticsLabel(state.strings.common.a11y_remove('Test allergen')));
      await tap(tester, find.bySemanticsLabel(state.strings.common.a11y_remove('Test condition')));
      expect((await stored()).allergies, isEmpty);
      expect((await stored()).conditions, isEmpty);
    });

    testWidgets("a member's medical profile reads that member's own record", (tester) async {
      final state = PatientAppState();
      await pump(
        tester,
        (_) => MedicalProfileScreen(s: state, profileId: self, title: 'Test Member'),
        state: state,
        overrides: [memberHealthProfileProvider(self).overrideWith((ref) async => profile())],
      );
      expect(find.text('Test Member'), findsOneWidget);
      expect(find.text('Test allergen'), findsOneWidget);
    });

    testWidgets('a launch that is recording says so', (tester) async {
      replay.markRecording();
      await tester.runAsync(() => replay.set(true));
      final state = PatientAppState();
      await pump(tester, (_) => PrivacyDataScreen(s: state), state: state);
      expect(find.text(state.strings.privacy.pv_replay_on_h), findsOneWidget);
    });

    for (final (country, numbers) in [(CountryCode.saudi_arabia, 1), (CountryCode.fromCode('AQ'), 0)]) {
      testWidgets('${country.value} lists its own national number, or none', (tester) async {
        final launcher = _Launcher();
        UrlLauncherPlatform.instance = launcher;
        final state = PatientAppState()..country = country;
        await pump(tester, (_) => EmergencyScreen(s: state), state: state);
        final label = state.strings.emergency.a11y_number(state.strings.emergency.em_national, country.emergencyNumber);
        expect(find.bySemanticsLabel(label), findsNWidgets(numbers));
        for (var i = 0; i < numbers; i++) {
          tester.semantics.tap(find.semantics.byLabel(label));
        }
        expect(launcher.urls, hasLength(numbers));
        await expectAccessible(tester);
      });
    }

    testWidgets('a sub-screen given a refresh can be pulled to run it', (tester) async {
      var refreshed = 0;
      final state = PatientAppState();
      await pump(
        tester,
        (_) => SubScreen(s: state, title: 'Test', onRefresh: () async => refreshed++, children: const [Text('row')]),
        state: state,
      );
      await tester.fling(find.text('row'), const Offset(0, 1200), 2000);
      await settle(tester);
      expect(refreshed, 1);
    });
  });
}
