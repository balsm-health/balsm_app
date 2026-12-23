import 'dart:convert';

import 'package:app/balsm_app/app_state.dart';
import 'package:app/balsm_app/family/profile_family_members.dart';
import 'package:app/balsm_app/flags.dart';
import 'package:app/balsm_app/pregnancy/profile_pregnancy_babies.dart';
import 'package:app/balsm_app/routes.dart';
import 'package:app/balsm_app/screens/family/add_member_screen.dart';
import 'package:app/balsm_app/screens/family/family_account_sheet.dart';
import 'package:app/balsm_app/screens/family/family_kit.dart';
import 'package:app/balsm_app/screens/family/family_link_kit.dart';
import 'package:app/balsm_app/screens/family/family_screen.dart';
import 'package:app/balsm_app/screens/family/growth_draft.dart';
import 'package:app/balsm_app/screens/family/growth_screen.dart';
import 'package:app/balsm_app/screens/family/link_scan_draft.dart';
import 'package:app/balsm_app/screens/family/link_scan_screen.dart';
import 'package:app/balsm_app/screens/family/linked_member_screen.dart';
import 'package:app/balsm_app/screens/family/medical_summary_draft.dart';
import 'package:app/balsm_app/screens/family/member_card_screen.dart';
import 'package:app/balsm_app/screens/family/member_form.dart';
import 'package:app/balsm_app/screens/family/member_medical_screen.dart';
import 'package:app/balsm_app/screens/family/member_screen.dart';
import 'package:app/balsm_app/screens/family/vaccination_draft.dart';
import 'package:app/balsm_app/screens/family/vaccinations_screen.dart';
import 'package:app/balsm_app/widgets/family_qr_scan.dart';
import 'package:balsm_api/balsm_api.dart';
import 'package:core/core.dart';
import 'package:drift/native.dart';
import 'package:emergency_card/emergency_card.dart';
import 'package:family/family.dart';
import 'package:family_link/family_link.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:plugin_platform_interface/plugin_platform_interface.dart';
import 'package:pregnancy/pregnancy.dart';
import 'package:url_launcher_platform_interface/link.dart';
import 'package:url_launcher_platform_interface/url_launcher_platform_interface.dart';

import 'support/flag_overrides.dart';

/// Family screens: the paths the other family suites do not take — editing and
/// closing a member, the consent step, contacts, the member menu and tiles,
/// failures that only show a message, and the scan-to-link flow. Every name is
/// invented.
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

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const user = UserId.value('00000000-0000-0000-0000-000000000001');
  const other = '00000000-0000-0000-0000-000000000002';
  const linkId = '00000000-0000-0000-0000-0000000000a1';
  late AppDatabase db;
  late FakeFamilyLinksApi api;
  late FakeSecureStorage storage;

  setUp(() {
    // No camera in a test: the scanner's channels answer with nothing.
    final messenger = TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    const channel = 'dev.steenbakker.mobile_scanner/scanner';
    messenger.setMockMethodCallHandler(const MethodChannel('$channel/method'), (_) async => null);
    for (final name in ['$channel/event', '$channel/deviceOrientation']) {
      messenger.setMockStreamHandler(EventChannel(name), MockStreamHandler.inline(onListen: (_, __) {}));
    }
    db = AppDatabase(NativeDatabase.memory());
    api = FakeFamilyLinksApi();
    storage = FakeSecureStorage();
  });
  tearDown(() => db.close());

  PatientAppState appState() =>
      PatientAppState()..attachFlags(flagsWith({AppFlags.motherChild: true, AppFlags.familyLink: true}));

  ProviderContainer container([List<Override> overrides = const []]) {
    final c = ProviderContainer(
      retry: noProviderRetry,
      overrides: [
        appDatabaseProvider.overrideWithValue(db),
        currentUserIdProvider.overrideWithValue(user),
        secureStorageProvider.overrideWithValue(storage),
        familyLinksApiProvider.overrideWithValue(api),
        familyMembersPortProvider.overrideWith(profileFamilyMembersPort),
        pregnancyBabiesPortProvider.overrideWith(profilePregnancyBabiesPort),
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
    return c;
  }

  Future<FamilyMember> seed(
    ProviderContainer c, {
    String name = 'Test Kid',
    Relationship rel = Relationship.child,
    int age = 3,
    Sex? sex = Sex.female,
  }) async =>
      (await c.read(saveFamilyMemberUseCaseProvider).add(
                MemberDraft(
                  displayName: name,
                  relationship: rel,
                  dateOfBirth: DateTime(DateTime.now().year - age, 1, 15),
                  sex: sex,
                ),
                userId: user,
                now: DateTime.now(),
              ))
          .value;

  /// Some screens loop an animation (the scan line), so frames are pumped
  /// rather than settled.
  Future<void> settle(WidgetTester tester) async {
    for (var round = 0; round < 2; round++) {
      for (var i = 0; i < 12; i++) {
        await tester.pump(const Duration(milliseconds: 100));
      }
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 30)));
    }
    await tester.pump();
  }

  Future<void> back(WidgetTester tester) async {
    await tester.binding.handlePopRoute();
    await settle(tester);
  }

  /// Opens [open] from a plain home page, so closing the screen can be seen.
  Future<void> pumpHome(
    WidgetTester tester,
    ProviderContainer c,
    PatientAppState state,
    void Function(BuildContext context, WidgetRef ref) open,
  ) async {
    tester.view.physicalSize = const Size(402, 1800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: c,
        child: AppScope(
          state: state,
          child: MaterialApp(
            builder: (_, child) => Directionality(textDirection: state.dir, child: child!),
            home: Scaffold(
              body: Consumer(
                builder: (context, ref, _) =>
                    TextButton(onPressed: () => open(context, ref), child: const Text('open')),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await settle(tester);
  }

  Future<void> tapText(WidgetTester tester, String text) async {
    await tester.ensureVisible(find.text(text).last);
    await tester.pump();
    await tester.tap(find.text(text).last);
    await settle(tester);
  }

  Future<void> expectAccessible(WidgetTester tester) async {
    await expectLater(tester, meetsGuideline(textContrastGuideline));
    await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
    await expectLater(tester, meetsGuideline(iOSTapTargetGuideline));
    await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
  }

  group('Labels', () {
    final s = PatientAppState();
    final f = s.strings.family;

    test('the other relations, and the mint tone', () {
      expect(
        [
          Relationship.friend,
          Relationship.neighbour,
          Relationship.guardian,
          Relationship.caregiver,
          Relationship.other,
          null,
        ].map((r) => relationLabel(s, r, null)),
        [f.rel_friend, f.rel_neighbour, f.rel_guardian, f.rel_caregiver, f.rel_other, f.rel_other],
      );
      expect(toneColors(MemberTone.mint).c, AppColors.hueMint);
    });

    test('a relation by sex, including when the sex is unknown', () {
      expect(
        [Sex.male, Sex.female, null].map((x) => relationLabel(s, Relationship.sibling, x)),
        [f.rel_brother, f.rel_sister, f.rel_sibling],
      );
      expect(
        [Sex.female, Sex.male, null].map((x) => relationLabel(s, Relationship.spouse, x)),
        [f.rel_wife, f.rel_husband, f.rel_spouse(s.gender)],
      );
    });

    test('every link relation has its own chip and sentence label', () {
      expect(LinkRelation.values.map((r) => linkRelationPick(s, r)).toSet(), hasLength(LinkRelation.values.length));
      expect(LinkRelation.values.map((r) => linkRelationLabel(s, r)).toSet(), hasLength(LinkRelation.values.length));
    });

    test('a failed link action says why, and whether it was a send', () {
      expect(linkFailureText(s, const OfflineFailure()), f.link_offline(s.gender));
      expect(linkFailureText(s, const NotFoundFailure('x'), sending: true), f.link_not_found(s.gender));
      expect(linkFailureText(s, const ConflictFailure('x'), sending: true), f.link_exists(s.gender));
      expect(linkFailureText(s, const StorageFailure('x'), sending: true), f.link_failed(s.gender));
      expect(linkFailureText(s, const NotFoundFailure('x')), f.link_action_failed(s.gender));
    });

    test('every gap in the member form has its own reason', () {
      expect(MemberDraftViolation.values.map((v) => memberGapText(s, v)), everyElement(isNotEmpty));
    });

    test('equal drafts hash alike', () {
      final day = DateTime(2025);
      expect(GrowthDraft(day: day).hashCode, GrowthDraft(day: day).hashCode);
      expect(const LinkScanDraft().hashCode, const LinkScanDraft().hashCode);
      final medical = MedicalSummaryDraft(allergies: const ['a']);
      expect(medical.hashCode, MedicalSummaryDraft(allergies: const ['a']).hashCode);
      expect(VaccinationDraft(dose: 1, given: day).hashCode, VaccinationDraft(dose: 1, given: day).hashCode);
    });
  });

  group('Editing a member', () {
    testWidgets('saves over the same profile, with the medical row and the close button', (tester) async {
      final c = container();
      final state = appState();
      final f = state.strings.family;
      final kid = await seed(c);
      await pumpHome(tester, c, state, (context, _) => openAddMember(context, editing: kid));

      expect(find.text(f.edit_title), findsOne);
      expect(find.text(f.close_member('Test')), findsOne);
      await expectAccessible(tester);

      await tester.enterText(find.byType(TextField).first, 'Renamed Kid');
      await settle(tester);
      expect(find.text(f.close_member('Renamed')), findsOne);
      await tapText(tester, f.tile_medical);
      expect(find.byType(MemberMedicalScreen), findsOne);
      await back(tester);

      await tapText(tester, f.save_changes);

      expect(find.byType(AddMemberScreen), findsNothing);
      final members = await c.read(familyMembersPortProvider).listMembers();
      expect(members.map((m) => (m.id, m.displayName)), [(kid.id, 'Renamed Kid')]);
    });

    testWidgets('a profile closed meanwhile cannot be saved over, and says so', (tester) async {
      final c = container();
      final state = appState();
      final kid = await seed(c);
      await pumpHome(tester, c, state, (context, _) => openAddMember(context, editing: kid));
      await tester.runAsync(() => c.read(familyMembersPortProvider).closeMember(kid.id, now: DateTime.now()));
      await settle(tester);

      await tapText(tester, state.strings.family.save_changes);

      expect(find.byType(AddMemberScreen), findsOne);
      expect(find.text(state.strings.family.save_failed(state.gender)), findsOne);
    });

    testWidgets('closing asks first; confirming closes the profile and leaves the form', (tester) async {
      final c = container();
      final state = appState();
      final f = state.strings.family;
      final kid = await seed(c);
      await pumpHome(tester, c, state, (context, _) => openAddMember(context, editing: kid));

      await tapText(tester, f.close_member('Test'));
      expect(find.text(f.close_confirm_t(kid.shortName)), findsOne);
      await expectAccessible(tester);
      await tester.tap(find.bySemanticsLabel(state.strings.common.a11y_close));
      await settle(tester);
      expect(find.byType(AddMemberScreen), findsOne);

      await tapText(tester, f.close_member('Test'));
      await tapText(tester, f.close_profile);

      expect(find.byType(AddMemberScreen), findsNothing);
      expect(find.text(f.closed_toast(kid.shortName)), findsOne);
      expect(await c.read(familyMembersPortProvider).listMembers(), isEmpty);
    });
  });

  /// Answers the date picker that is up with [day].
  Future<void> pickDate(WidgetTester tester, PatientAppState state, DateTime day) async {
    Navigator.of(tester.element(find.text(state.strings.onboarding.dob_confirm))).pop(day);
    await settle(tester);
  }

  group('Adding an adult', () {
    for (final (who, female) in [('a woman', true), ('a man', false)]) {
      testWidgets('$who: a consent step whose box must be ticked, then saved', (tester) async {
        final c = container();
        final state = appState();
        final f = state.strings.family;
        await pumpHome(tester, c, state, (context, _) => openAddMember(context));
        await tester.enterText(find.byType(TextField).first, 'Test Elder');
        await tapText(tester, f.pick_friend);
        await tapText(tester, female ? f.sex_female : f.sex_male);
        await tester.tap(find.bySemanticsLabel(RegExp('^${f.f_dob}')));
        await settle(tester);
        await pickDate(tester, state, DateTime(DateTime.now().year - 40));
        await tapText(tester, '+ ${f.new_group}');
        await tester.enterText(find.byType(TextField).last, 'Test Group');
        await tapText(tester, f.group_family);
        await tapText(tester, 'O+');

        await tapText(tester, f.next);
        expect(find.text(f.consent_title('Test', state.gender)), findsOne);
        expect(
          find.text(female ? f.consent_body_f('Test', state.gender) : f.consent_body_m('Test', state.gender)),
          findsOne,
        );
        await expectAccessible(tester);
        await tester.tap(find.bySemanticsLabel(state.strings.common.a11y_back));
        await settle(tester);
        await tapText(tester, f.next);
        await tapText(tester, f.add_cta('Test'));
        expect(find.byType(AddMemberScreen), findsOne, reason: 'not consented yet');

        await tapText(tester, female ? f.consent_check_f('Test') : f.consent_check_m('Test'));
        await tapText(tester, f.add_cta('Test'));

        expect(find.byType(AddMemberScreen), findsNothing);
        final member = (await c.read(familyMembersPortProvider).listMembers()).single;
        expect((member.displayName, member.bloodType), ('Test Elder', BloodType.oPositive));
      });
    }
  });

  group('Member screen', () {
    Future<(ProviderContainer, FamilyMember)> open(WidgetTester tester, PatientAppState state, {int age = 3}) async {
      final c = container();
      final m = await seed(c, age: age, rel: age > 17 ? Relationship.spouse : Relationship.child);
      await c.read(activeProfileSwitcherProvider).select(m.id);
      await pumpHome(tester, c, state, (context, _) => openMember(context, m.id));
      return (c, m);
    }

    testWidgets('the menu edits details and medical details', (tester) async {
      final state = appState();
      final f = state.strings.family;
      await open(tester, state);
      await expectAccessible(tester);

      await tester.tap(find.bySemanticsLabel(f.member_menu));
      await settle(tester);
      await expectAccessible(tester);
      await tapText(tester, f.edit_details);
      expect(find.byType(AddMemberScreen), findsOne);
      await back(tester);

      await tester.tap(find.bySemanticsLabel(f.member_menu));
      await settle(tester);
      await tapText(tester, f.edit_medical);
      expect(find.byType(MemberMedicalScreen), findsOne);
    });

    testWidgets('closing from the menu leaves the member screen', (tester) async {
      final state = appState();
      final f = state.strings.family;
      await open(tester, state);

      await tester.tap(find.bySemanticsLabel(f.member_menu));
      await settle(tester);
      await tapText(tester, f.close_profile);
      await tapText(tester, f.close_profile);

      expect(find.byType(MemberScreen), findsNothing);
    });

    testWidgets('closing from the edit form leaves both screens', (tester) async {
      final state = appState();
      final f = state.strings.family;
      await open(tester, state);

      await tester.tap(find.bySemanticsLabel(f.member_menu));
      await settle(tester);
      await tapText(tester, f.edit_details);
      await tapText(tester, f.close_member('Test'));
      await tapText(tester, f.close_profile);

      expect(find.byType(AddMemberScreen), findsNothing);
      expect(find.byType(MemberScreen), findsNothing);
    });

    for (final (name, tile, screen) in [
      ('emergency card', (PatientAppState s) => s.strings.family.tile_card, MemberCardScreen),
      ('medical profile', (PatientAppState s) => s.strings.family.tile_medical, MemberMedicalScreen),
      ('vaccinations', (PatientAppState s) => s.strings.vacc.title, VaccinationsScreen),
      ('growth', (PatientAppState s) => s.strings.growth.title, GrowthScreen),
    ]) {
      testWidgets('the $name tile opens it', (tester) async {
        final state = appState();
        await open(tester, state);
        await tapText(tester, tile(state));
        expect(find.byType(screen), findsOne);
      });
    }

    for (final (name, tile, tab) in [
      ('records', (PatientAppState s) => s.strings.family.tile_records, AppTab.records),
      ('medications', (PatientAppState s) => s.strings.family.tile_meds, AppTab.meds),
    ]) {
      testWidgets('the $name tile switches to that tab for the member', (tester) async {
        final state = appState();
        final (c, m) = await open(tester, state);
        await tapText(tester, tile(state));
        expect(find.byType(MemberScreen), findsNothing);
        expect(state.tab, tab);
        expect(c.read(currentProfileIdProvider), m.id);
      });
    }

    testWidgets('the pregnancy tile of a woman opens pregnancy, and the trends tile trends', (tester) async {
      final state = appState();
      final f = state.strings.family;
      await open(tester, state, age: 30);
      await tapText(tester, f.tile_trends);
      expect(find.byType(MemberScreen), findsNothing);
      await back(tester);
      await tapText(tester, state.strings.pregnancy.title);
      expect(find.byType(MemberScreen), findsNothing);
    });
  });

  group('Member card', () {
    testWidgets('a contact is added, can be called, and a pregnancy shows her doctor', (tester) async {
      final launcher = _Launcher();
      UrlLauncherPlatform.instance = launcher;
      final c = container();
      final state = appState();
      final f = state.strings.family;
      final wife = await seed(c, name: 'Test Wife', rel: Relationship.spouse, age: 30);
      await c.read(activeProfileSwitcherProvider).select(wife.id);
      await c.read(startPregnancyUseCaseProvider).call(
            motherId: wife.id,
            dueDate: DateTime.now().add(const Duration(days: 100)),
            babyCount: 1,
            now: DateTime.now(),
            obName: 'Test Obstetrician',
            obPhone: '000 111',
          );
      await pumpHome(tester, c, state, (context, _) => openMemberCard(context, wife.id));
      expect(find.textContaining('Test Obstetrician'), findsOne);

      await tapText(tester, f.add_contact);
      await expectAccessible(tester);
      await tester.enterText(find.byType(TextField).first, 'Test Contact');
      await tester.enterText(find.byType(TextField).last, '000 222');
      await settle(tester);
      await tapText(tester, f.contact_add);
      expect(find.text('Test Contact'), findsOne);
      await expectAccessible(tester);

      await tester.tap(find.bySemanticsLabel(f.a11y_call('Test Contact')));
      await settle(tester);
      expect(launcher.urls, ['tel:000222']);

      await tapText(tester, f.edit_medical);
      expect(find.byType(MemberMedicalScreen), findsOne);
      await back(tester);
      expect(find.byType(MemberCardScreen), findsOne);
    });

    testWidgets('a contact that cannot be saved says so and the sheet stays', (tester) async {
      final c = container();
      final state = appState();
      final f = state.strings.family;
      final kid = await seed(c);
      await pumpHome(tester, c, state, (context, _) => openMemberCard(context, kid.id));
      await tapText(tester, f.add_contact);
      await tester.runAsync(() => c.read(familyMembersPortProvider).closeMember(kid.id, now: DateTime.now()));
      await tester.enterText(find.byType(TextField).first, 'Test Contact');
      await tester.enterText(find.byType(TextField).last, '000 222');
      await settle(tester);
      await tapText(tester, f.contact_add);

      expect(find.text(f.save_failed(state.gender)), findsOne);
    });
  });

  group('Medical profile', () {
    testWidgets('an allergy can be removed, and a failed save says so', (tester) async {
      final c = container();
      final state = appState();
      final f = state.strings.family;
      final kid = await seed(c);
      await pumpHome(tester, c, state, (context, _) => openMemberMedical(context, kid));

      await tester.enterText(find.byType(TextField).first, 'Test allergen');
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await settle(tester);
      expect(find.text('Test allergen'), findsOne);
      await tester.tap(find.bySemanticsLabel(f.medical_remove('Test allergen')));
      await settle(tester);
      expect(find.text('Test allergen'), findsNothing);

      await tester.runAsync(() => c.read(familyMembersPortProvider).closeMember(kid.id, now: DateTime.now()));
      await tapText(tester, f.save);
      expect(find.text(f.save_failed(state.gender)), findsOne);
    });

    testWidgets('a closed profile is read only', (tester) async {
      final seeding = container();
      final kid = await seed(seeding);
      final closed = FamilyMember(
        id: kid.id,
        kind: kid.kind,
        displayName: kid.displayName,
        relationship: kid.relationship,
        dateOfBirth: kid.dateOfBirth,
        sex: kid.sex,
        tone: kid.tone,
        status: ProfileStatus.closed,
      );
      final c = container([
        familyMembersProvider.overrideWith((ref) => Stream.value([closed])),
      ]);
      final state = appState();
      await pumpHome(tester, c, state, (context, _) => openMemberMedical(context, closed));

      expect(find.text(state.strings.family.medical_locked), findsOne);
      expect(find.text(state.strings.family.save), findsNothing);
      await expectAccessible(tester);
    });
  });

  group('Vaccinations', () {
    Future<(ProviderContainer, FamilyMember)> open(WidgetTester tester, PatientAppState state) async {
      final c = container();
      final kid = await seed(c);
      await c.read(activeProfileSwitcherProvider).select(kid.id);
      await pumpHome(
        tester,
        c,
        state,
        (context, _) => pushFamilyScreen<void>(context, name: 'v', (_) => VaccinationsScreen(id: kid.id)),
      );
      await tapText(tester, state.strings.vacc.add);
      await tester.enterText(find.byType(TextField).first, 'Test vaccine');
      await settle(tester);
      return (c, kid);
    }

    testWidgets('the given and next days are picked, and the next one cleared', (tester) async {
      final state = appState();
      final v = state.strings.vacc;
      await open(tester, state);

      await tester.tap(find.bySemanticsLabel(RegExp('^${v.f_date}')).first);
      await settle(tester);
      await pickDate(tester, state, DateTime(2025, 2, 3));
      expect(find.text('03/02/2025'), findsOne);
      await tester.tap(find.bySemanticsLabel(RegExp('^${v.f_next}')).first);
      await settle(tester);
      await pickDate(tester, state, DateTime(2030, 4, 5));
      expect(find.text('05/04/2030'), findsOne);
      await tester.tap(find.bySemanticsLabel(v.f_next_clear));
      await settle(tester);
      expect(find.text('05/04/2030'), findsNothing);
    });

    testWidgets('a dose that cannot be saved, or deleted, says so', (tester) async {
      final state = appState();
      final v = state.strings.vacc;
      final (c, kid) = await open(tester, state);
      await tapText(tester, v.save);
      await tapText(tester, 'Test vaccine');
      await tester.runAsync(() => c.read(familyMembersPortProvider).closeMember(kid.id, now: DateTime.now()));

      await tapText(tester, v.save_changes);
      expect(find.text(state.strings.family.save_failed(state.gender)), findsOne);
      ScaffoldMessenger.of(tester.element(find.byType(AddVaccinationScreen))).removeCurrentSnackBar();
      await settle(tester);
      await tapText(tester, v.delete);
      await tapText(tester, state.strings.common.del);
      expect(find.text(state.strings.family.save_failed(state.gender)), findsOne);
    });
  });

  group('Growth', () {
    Future<(ProviderContainer, FamilyMember)> open(WidgetTester tester, PatientAppState state) async {
      final c = container();
      final kid = await seed(c);
      await c.read(activeProfileSwitcherProvider).select(kid.id);
      await pumpHome(tester, c, state, (context, _) => openGrowth(context, kid.id));
      return (c, kid);
    }

    testWidgets('a day is picked; text that is not a number is refused', (tester) async {
      final state = appState();
      final g = state.strings.growth;
      await open(tester, state);

      await tester.tap(find.bySemanticsLabel(g.date).first);
      await settle(tester);
      await pickDate(tester, state, DateTime(2025, 2, 3));
      expect(find.text('03/02/2025'), findsOne);

      await tester.enterText(find.byType(TextField).first, '..');
      await settle(tester);
      await tapText(tester, g.add);
      expect(find.text(g.invalid(state.gender)), findsOne);
    });

    testWidgets('an entry that cannot be saved, or deleted, says so', (tester) async {
      final state = appState();
      final g = state.strings.growth;
      final (c, kid) = await open(tester, state);
      await tester.enterText(find.byType(TextField).first, '12');
      await settle(tester);
      await tapText(tester, g.add);
      await tester.runAsync(() => c.read(familyMembersPortProvider).closeMember(kid.id, now: DateTime.now()));

      await tester.enterText(find.byType(TextField).first, '13');
      await settle(tester);
      await tapText(tester, g.add);
      expect(find.text(state.strings.family.save_failed(state.gender)), findsOne);
      ScaffoldMessenger.of(tester.element(find.byType(GrowthScreen))).removeCurrentSnackBar();
      await settle(tester);
      await tester.tap(find.bySemanticsLabel(g.a11y_delete));
      await settle(tester);
      await tapText(tester, state.strings.common.del);
      expect(find.text(state.strings.family.save_failed(state.gender)), findsOne);
    });
  });

  group('Family screen', () {
    testWidgets('a member row opens their screen, their card button the card, as the active profile', (tester) async {
      final c = container();
      final state = appState();
      final kid = await seed(c);
      await pumpHome(tester, c, state, (context, _) => openFamily(context));

      await tapText(tester, kid.displayName);
      expect(find.byType(MemberScreen), findsOne);
      expect(c.read(currentProfileIdProvider), kid.id);
      await back(tester);

      await tester.tap(find.bySemanticsLabel(RegExp(state.strings.family.tile_card)).first);
      await settle(tester);
      expect(find.byType(MemberCardScreen), findsOne);
    });

    testWidgets('pulling down asks the server again; "Scan" in the add sheet opens the scanner', (tester) async {
      final c = container();
      final state = appState();
      final f = state.strings.family;
      await pumpHome(tester, c, state, (context, _) => openFamily(context));
      final before = api.calls.length;
      await tester.fling(find.text(f.empty_t), const Offset(0, 600), 1000);
      await settle(tester);
      expect(api.calls.length, greaterThan(before));

      await tapText(tester, f.add_member);
      await tapText(tester, f.scan_t);
      expect(find.byType(LinkScanScreen), findsOne);
    });

    testWidgets('the accounts sheet leads to the family', (tester) async {
      final c = container();
      final state = appState();
      await pumpHome(tester, c, state, (context, _) => showFamilyAccountSheet(context));
      await tester.tap(find.bySemanticsLabel(RegExp(state.strings.family.title)).last);
      await settle(tester);
      expect(find.byType(FamilyScreen), findsOne);
    });
  });

  void seedLink(String status, String direction, {String? key}) => api.links[linkId] = FamilyLinkResponse(
        id: linkId,
        relation: 'daughter',
        status: status,
        direction: direction,
        createdAt: DateTime.utc(2026, 9),
        otherAccountId: status == 'linked' || direction == 'incoming' ? other : null,
        otherDisplayName: 'Test Linked',
        otherPublicKey: key,
      );

  group('Link requests', () {
    testWidgets('approving offline says so and keeps the request', (tester) async {
      final state = appState();
      seedLink('pending', 'incoming');
      await pumpHome(tester, container(), state, (context, _) => openFamily(context));
      api.failWith = const ApiException(code: 'network_error', isOffline: true);

      await tapText(tester, state.strings.common.fam_approve);

      expect(find.text(state.strings.family.link_offline(state.gender)), findsOne);
      expect(find.text('Test Linked'), findsOne);
    });

    testWidgets('a sent request can be cancelled', (tester) async {
      final state = appState();
      seedLink('pending', 'outgoing');
      await pumpHome(tester, container(), state, (context, _) => openFamily(context));

      await tapText(tester, state.strings.common.cancel);

      expect(api.calls.where((x) => x.contains(linkId)), isNotEmpty);
    });
  });

  group('Linked member', () {
    Future<void> open(WidgetTester tester, PatientAppState state) async {
      await pumpHome(tester, container(), state, (context, _) => openLinkedMember(context, linkId));
    }

    testWidgets('unlink asks first; Cancel keeps it, confirming unlinks and leaves', (tester) async {
      final state = appState();
      final f = state.strings.family;
      seedLink('linked', 'outgoing');
      await open(tester, state);
      await expectAccessible(tester);

      await tapText(tester, f.link_unlink);
      await expectAccessible(tester);
      await tapText(tester, state.strings.common.cancel);
      expect(find.byType(LinkedMemberScreen), findsOne);

      await tester.fling(find.byType(Scrollable).first, const Offset(0, 900), 1500);
      await settle(tester);

      await tapText(tester, f.link_unlink);
      await tapText(tester, f.link_unlink);
      expect(find.byType(LinkedMemberScreen), findsNothing);
      expect(find.text(f.link_unlinked_toast), findsOne);
    });

    testWidgets('unlink and the shared card say why they failed', (tester) async {
      final state = appState();
      final f = state.strings.family;
      seedLink('linked', 'outgoing');
      await open(tester, state);
      api.failWith = const ApiException(code: 'network_error', isOffline: true);

      await tapText(tester, f.link_unlink);
      await tapText(tester, f.link_unlink);

      expect(find.byType(LinkedMemberScreen), findsOne);
      expect(find.text(f.link_offline(state.gender)), findsWidgets);
    });

    testWidgets('a card sealed for an older key asks them to open Balsm', (tester) async {
      final state = appState();
      seedLink('linked', 'outgoing');
      api.cards[linkId] = SealedCardResponse(
        version: 1,
        ephemeralPublicKey: 'AAAA',
        nonce: 'AAAA',
        ciphertext: 'AAAA',
        updatedAt: DateTime.utc(2026),
      );
      await open(tester, state);

      expect(find.text(state.strings.family.link_card_stale(state.gender)), findsOne);
      await expectAccessible(tester);
    });
  });

  group('Linked member without a card', () {
    testWidgets('says it is not shared; a link removed meanwhile leaves a blank page', (tester) async {
      final state = appState();
      seedLink('linked', 'outgoing');
      final c = container();
      await pumpHome(tester, c, state, (context, _) => openLinkedMember(context, linkId));
      expect(find.text(state.strings.family.link_card_not_shared), findsOne);
      await expectAccessible(tester);

      api.links.remove(linkId);
      await tester.runAsync(() => c.read(familyLinksProvider.notifier).refresh());
      await settle(tester);
      expect(find.text('Test Linked'), findsNothing);
    });
  });

  group('Linked member with a date of birth', () {
    testWidgets('their age is worked out from the shared card', (tester) async {
      final state = appState();
      seedLink('linked', 'outgoing');
      final me = await SecureDeviceKeyStore(storage: storage, accountId: user.value).ensure();
      final sealed = await tester.runAsync(
        () => EciesCardSealer().seal(
          const EmergencyCardPayload(name: 'Test Linked', dateOfBirth: '2000-01-15'),
          viewerPublicKey: me.publicKey,
          linkId: linkId,
          ownerAccountId: other,
          version: 1,
        ),
      );
      api.cards[linkId] = SealedCardResponse(
        version: 1,
        ephemeralPublicKey: base64.encode(sealed!.ephemeralPublicKey),
        nonce: base64.encode(sealed.nonce),
        ciphertext: base64.encode(sealed.ciphertext),
        updatedAt: DateTime.utc(2026),
      );
      await pumpHome(tester, container(), state, (context, _) => openLinkedMember(context, linkId));
      final age = MemberAge.between(DateTime(2000, 1, 15), DateTime.now());
      expect(find.textContaining(ageLabel(state, age)), findsWidgets);
    });
  });

  group('Form', () {
    test('equal forms hash alike', () {
      final form = MemberForm(draft: MemberForm.from(null).draft);
      expect(form.hashCode, MemberForm(draft: MemberForm.from(null).draft).hashCode);
    });

    testWidgets('the date of birth row opens the picker for a screen reader too', (tester) async {
      final state = appState();
      await pumpHome(tester, container(), state, (context, _) => openAddMember(context));
      final f = state.strings.family;
      final label = state.strings.common.a11y_named(f.f_dob, state.strings.common.a11y_not_set);
      tester.semantics.tap(find.semantics.byLabel(label));
      await settle(tester);
      expect(find.text(state.strings.onboarding.dob_confirm), findsOne);
    });
  });

  group('Scan to link', () {
    ScannedProfile profile(String jti) =>
        (jti: jti, payload: ProfileQrPayload(name: 'Test Scanned', lang: 'en', createdAt: DateTime.utc(2026)));

    Future<void> scan(WidgetTester tester, PatientAppState state, String jti) async {
      await pumpHome(tester, container(), state, (context, _) => openLinkScan(context));
      tester.widget<FamilyQrScanView>(find.byType(FamilyQrScanView)).onFound(profile(jti));
      await settle(tester);
    }

    testWidgets('the person is confirmed with a relation and the request sent', (tester) async {
      final state = appState();
      final f = state.strings.family;
      final common = state.strings.common;
      api.knownJtis.add('jti-test');
      await scan(tester, state, 'jti-test');
      expect(find.text('Test Scanned'), findsOne);
      await expectAccessible(tester);

      await tapText(tester, common.fam_send_request);
      expect(api.links, isEmpty, reason: 'no relation picked yet');
      await tester.tap(find.bySemanticsLabel(common.a11y_back));
      await settle(tester);
      expect(find.byType(FamilyQrScanView), findsOne);
      tester.widget<FamilyQrScanView>(find.byType(FamilyQrScanView)).onFound(profile('jti-test'));
      await settle(tester);
      await tapText(tester, common.fam_scan_other);
      tester.widget<FamilyQrScanView>(find.byType(FamilyQrScanView)).onFound(profile('jti-test'));
      await settle(tester);

      await tapText(tester, f.pick_son);
      await tapText(tester, common.fam_send_request);

      expect(api.links.values.single.relation, 'son');
      expect(find.byType(LinkScanScreen), findsNothing);
      expect(find.text(f.link_sent(state.gender)), findsOne);
    });

    testWidgets('an unknown code says so and stays', (tester) async {
      final state = appState();
      await scan(tester, state, 'jti-unknown');
      await tapText(tester, state.strings.family.pick_son);
      await tapText(tester, state.strings.common.fam_send_request);

      expect(find.byType(LinkScanScreen), findsOne);
      expect(find.text(state.strings.family.link_not_found(state.gender)), findsOne);
    });

    testWidgets('"Add by hand instead" opens the form', (tester) async {
      final state = appState();
      await pumpHome(tester, container(), state, (context, _) => openLinkScan(context));
      await tapText(tester, state.strings.common.fam_manual_instead);
      expect(find.byType(AddMemberScreen), findsOne);
      expect(find.byType(LinkScanScreen), findsNothing);
    });
  });
}
