import 'dart:async';

import 'package:app/balsm_app/app_state.dart';
import 'package:app/balsm_app/family/profile_family_members.dart';
import 'package:app/balsm_app/flags.dart';
import 'package:app/balsm_app/pregnancy/api_pregnancy_guidance.dart';
import 'package:app/balsm_app/pregnancy/profile_pregnancy_babies.dart';
import 'package:app/balsm_app/screens/family/member_screen.dart';
import 'package:app/balsm_app/screens/pregnancy/baby_screen.dart';
import 'package:app/balsm_app/screens/pregnancy/birth_screen.dart';
import 'package:app/balsm_app/screens/pregnancy/pregnancy_add_screen.dart';
import 'package:app/balsm_app/screens/pregnancy/pregnancy_card_screen.dart';
import 'package:app/balsm_app/screens/pregnancy/pregnancy_drafts.dart';
import 'package:app/balsm_app/screens/pregnancy/pregnancy_guidance.dart';
import 'package:app/balsm_app/screens/pregnancy/pregnancy_home_card.dart';
import 'package:app/balsm_app/screens/pregnancy/pregnancy_kit.dart';
import 'package:app/balsm_app/screens/pregnancy/pregnancy_screen.dart';
import 'package:app/balsm_app/screens/pregnancy/pregnancy_start_screen.dart';
import 'package:app/balsm_app/vault/memory_file_store.dart';
import 'package:app/balsm_app/widgets/photo_attach.dart';
import 'package:core/core.dart';
import 'package:drift/native.dart';
import 'package:family/family.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:image_picker_platform_interface/image_picker_platform_interface.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mocktail/mocktail.dart';
import 'package:plugin_platform_interface/plugin_platform_interface.dart';
import 'package:pregnancy/pregnancy.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:url_launcher_platform_interface/link.dart';
import 'package:url_launcher_platform_interface/url_launcher_platform_interface.dart';

import 'support/flag_overrides.dart';

/// Pregnancy screens: records and their files, the next visit, each baby,
/// birth with several babies or a relative's pregnancy, the pregnancy card and
/// the parts of the weekly guide the other suites do not open. All invented.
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

class _Images extends ImagePickerPlatform with MockPlatformInterfaceMixin {
  @override
  Future<XFile?> getImageFromSource({
    required ImageSource source,
    ImagePickerOptions options = const ImagePickerOptions(),
  }) async =>
      XFile.fromData(Uint8List.fromList(const [1, 2, 3]), path: 'test.png');
}

class _Babies extends Mock implements PregnancyBabiesUseCase {}

class _Start extends Mock implements StartPregnancyUseCase {}

class _Records extends Mock implements PregnancyRecordsUseCase {}

class _Birth extends Mock implements RecordBirthUseCase {}

class _BrokenFiles extends MemoryUserFileStore {
  @override
  Future<String> save(String fileName, Uint8List bytes, {UserId? scope}) => throw StateError('disk');
}

void main() {
  const user = UserId.value('u-cov-pregnancy');
  late AppDatabase db;
  late GlobalKVDataSource kv;
  late _Launcher launcher;
  final originalImages = ImagePickerPlatform.instance;

  setUpAll(() {
    registerFallbackValue(const HealthProfileId.value('fallback'));
    registerFallbackValue(const PregnancyId.value('fallback'));
    registerFallbackValue(DateTime(2026));
    registerFallbackValue(ItemAbout.me);
    registerFallbackValue(ItemKind.doc);
    registerFallbackValue(<HealthProfileId>[]);
    registerFallbackValue(
      BirthDetails(
        babyId: const HealthProfileId.value('fallback'),
        name: 'x',
        sex: Sex.male,
        dateOfBirth: DateTime(2026),
      ),
    );
  });

  setUp(() async {
    db = AppDatabase(NativeDatabase.memory());
    SharedPreferences.setMockInitialValues({});
    kv = await SharedPrefsKVDataSource.create();
    launcher = _Launcher();
    UrlLauncherPlatform.instance = launcher;
    ImagePickerPlatform.instance = _Images();
  });
  tearDown(() {
    ImagePickerPlatform.instance = originalImages;
    return db.close();
  });

  PatientAppState appState() => PatientAppState()..attachFlags(flagsWith({AppFlags.motherChild: true}));

  ProviderContainer container([List<Override> overrides = const [], UserFileStore? files]) {
    final c = ProviderContainer(
      retry: noProviderRetry,
      overrides: [
        appDatabaseProvider.overrideWithValue(db),
        currentUserIdProvider.overrideWithValue(user),
        globalKVDataSourceProvider.overrideWithValue(kv),
        familyMembersPortProvider.overrideWith(profileFamilyMembersPort),
        pregnancyBabiesPortProvider.overrideWith(profilePregnancyBabiesPort),
        contentApiProvider.overrideWithValue(FakeContentApi()),
        pregnancyGuidanceSourceProvider.overrideWith(apiPregnancyGuidanceSource),
        userFileStoreProvider.overrideWithValue(files ?? MemoryUserFileStore()),
        accountSummaryProvider.overrideWith(
          (ref) async => const AccountSummary(
            id: user,
            displayName: 'Test Mother',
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

  Future<void> settle(WidgetTester tester) async {
    for (var round = 0; round < 2; round++) {
      for (var i = 0; i < 12; i++) {
        await tester.pump(const Duration(milliseconds: 100));
      }
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 30)));
    }
    await tester.pump();
  }

  Future<void> pumpHome(
    WidgetTester tester,
    ProviderContainer c,
    PatientAppState state,
    void Function(BuildContext context, WidgetRef ref) open,
  ) async {
    tester.view.physicalSize = const Size(402, 2200);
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

  Future<void> tap(WidgetTester tester, Finder finder) async {
    await tester.ensureVisible(finder);
    await tester.pump();
    await tester.tap(finder);
    await settle(tester);
  }

  Future<void> tapText(WidgetTester tester, String text) => tap(tester, find.text(text).last);
  Future<void> tapLabel(WidgetTester tester, Pattern label) => tap(tester, find.bySemanticsLabel(label).first);

  Future<void> pickDate(WidgetTester tester, PatientAppState state, DateTime day) async {
    Navigator.of(tester.element(find.text(state.strings.onboarding.dob_confirm))).pop(day);
    await settle(tester);
  }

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

  Future<Pregnancy> start(
    ProviderContainer c, {
    int babies = 1,
    HealthProfileId? mother,
    String? phone = '000 111',
  }) async {
    final id = mother ?? (await c.read(selfProfileIdProvider.future))!;
    final now = DateTime.now();
    return (await c.read(startPregnancyUseCaseProvider)(
      motherId: id,
      dueDate: now.add(const Duration(days: 110)),
      babyCount: babies,
      now: now,
      obName: 'Test Doctor',
      obPhone: phone,
    ))
        .value;
  }

  Future<List<PregnancyBaby>> babiesOf(ProviderContainer c, Pregnancy p) =>
      c.read(pregnancyBabiesPortProvider).listBabies(p.id);

  /// Ends the pregnancy behind the screen's back, so its next write fails.
  Future<void> endBehind(WidgetTester tester, ProviderContainer c, Pregnancy p) => tester.runAsync(
        () => c.read(endPregnancyUseCaseProvider)(p.id, motherId: p.motherId, now: DateTime.now()),
      );

  group('Tracker', () {
    testWidgets('the next visit is added, shown, opened again and removed', (tester) async {
      final c = container();
      final state = appState();
      final p = state.strings.pregnancy;
      await start(c);
      await pumpHome(tester, c, state, openPregnancy);
      await expectAccessible(tester);

      await tapText(tester, p.add_visit);
      await expectAccessible(tester);
      await tapText(tester, p.pick_date);
      await pickDate(tester, state, DateTime.now().add(const Duration(days: 10)));
      await tester.enterText(find.byType(TextField).first, '10:30');
      await tester.enterText(find.byType(TextField).last, 'Test Clinic');
      await tapText(tester, state.strings.family.save);

      expect(find.textContaining('10:30'), findsOne);
      expect(find.text('Test Doctor · Test Clinic'), findsOne);
      await tapText(tester, p.next_visit_t);
      await tapText(tester, p.visit_remove);
      expect(find.text(p.add_visit), findsOne);
    });

    testWidgets('a visit that cannot be saved says so', (tester) async {
      final c = container();
      final state = appState();
      final p = state.strings.pregnancy;
      final preg = await start(c);
      await pumpHome(tester, c, state, openPregnancy);
      await tapText(tester, p.add_visit);
      await tapText(tester, p.pick_date);
      await pickDate(tester, state, DateTime.now().add(const Duration(days: 10)));
      await endBehind(tester, c, preg);

      await tapText(tester, state.strings.family.save);

      expect(find.text(state.strings.family.save_failed(state.gender)), findsOne);
    });

    testWidgets('a baby is renamed from its menu; a rename that fails says so', (tester) async {
      final c = container();
      final state = appState();
      final p = state.strings.pregnancy;
      final preg = await start(c, babies: 2);
      await pumpHome(tester, c, state, openPregnancy);

      await tapLabel(tester, p.options);
      await expectAccessible(tester);
      await tapText(tester, p.rename);
      await expectAccessible(tester);
      await tester.enterText(find.byType(TextField).last, 'Test Bean');
      await tapText(tester, state.strings.family.save);
      expect((await babiesOf(c, preg)).first.givenName, 'Test Bean');

      await tapLabel(tester, p.rename);
      final first = (await babiesOf(c, preg)).first;
      await tester.runAsync(() => c.read(pregnancyBabiesPortProvider).closeBaby(first.id, now: DateTime.now()));
      await tapText(tester, state.strings.family.save);
      expect(find.text(state.strings.family.save_failed(state.gender)), findsOne);
    });

    testWidgets('stopping that fails says so', (tester) async {
      final babies = _Babies();
      when(
        () => babies.stopFollowing(any(), any(), motherId: any(named: 'motherId'), now: any(named: 'now')),
      ).thenAnswer((_) async => AppResult.failure(const StorageFailure('test')));
      final c = container([pregnancyBabiesUseCaseProvider.overrideWithValue(babies)]);
      final state = appState();
      final p = state.strings.pregnancy;
      await start(c);
      await pumpHome(tester, c, state, openPregnancy);

      await tapLabel(tester, p.options);
      await tapText(tester, p.stop_t);
      await tapText(tester, p.stop_cta);

      expect(find.text(state.strings.family.save_failed(state.gender)), findsOne);
    });

    testWidgets('following stops after asking; "Go back" keeps the baby; the last one closes it all', (tester) async {
      final c = container();
      final state = appState();
      final p = state.strings.pregnancy;
      final preg = await start(c);
      await pumpHome(tester, c, state, openPregnancy);

      await tapLabel(tester, p.options);
      await tapText(tester, p.stop_t);
      await tapText(tester, p.go_back);
      expect((await babiesOf(c, preg)).single.status, BabyStatus.active);

      await tapLabel(tester, p.options);
      await tapText(tester, p.stop_t);
      await tapText(tester, p.stop_cta);
      expect((await babiesOf(c, preg)).single.status, BabyStatus.closed);
      expect(find.byType(PregnancyScreen), findsNothing);
    });

    testWidgets('the attach link, the card row and the arrival row open their screens', (tester) async {
      final c = container();
      final state = appState();
      final p = state.strings.pregnancy;
      await start(c);
      await pumpHome(tester, c, state, openPregnancy);

      for (final (label, screen) in [
        (p.attach, PregnancyAddScreen),
        (p.card_row, PregnancyCardScreen),
        (p.arrived_one, BirthScreen),
      ]) {
        await tapText(tester, label);
        expect(find.byType(screen), findsOne);
        await back(tester);
      }
    });

    testWidgets('adding a baby that cannot be added says so', (tester) async {
      final records = _Babies();
      when(() => records.add(any(), motherId: any(named: 'motherId'), now: any(named: 'now')))
          .thenAnswer((_) async => AppResult.failure(const StorageFailure('test')));
      final c = container([pregnancyBabiesUseCaseProvider.overrideWithValue(records)]);
      final state = appState();
      await start(c);
      await pumpHome(tester, c, state, openPregnancy);

      await tapText(tester, state.strings.pregnancy.add_baby);

      expect(find.text(state.strings.family.save_failed(state.gender)), findsOne);
    });
  });

  group('Baby', () {
    testWidgets('records about it are listed with their values and badges, and a file opens', (tester) async {
      final c = container();
      final state = appState();
      final p = state.strings.pregnancy;
      final preg = await start(c, babies: 3);
      final babies = await babiesOf(c, preg);
      final file = await c.read(userFileStoreProvider).save('scan.png', Uint8List.fromList(const [1, 2, 3]));
      final records = c.read(pregnancyRecordsUseCaseProvider);
      Future<void> add(ItemAbout about, List<HealthProfileId> ids, ItemKind kind, {int? hr, String? ref}) async {
        final r = await records.addItem(
          pregnancyId: preg.id,
          motherId: preg.motherId,
          about: about,
          babyIds: ids,
          kind: kind,
          recordedOn: DateTime.now(),
          now: DateTime.now(),
          fetalHeartRateBpm: hr,
          estimatedFetalWeightG: hr == null ? null : 900,
          otherLabel: hr == null ? null : 'BPD',
          otherValue: hr == null ? null : '50',
          attachmentRef: ref,
          title: kind == ItemKind.doc ? 'Test doc' : (ref == null ? null : 'Test scan'),
        );
        expect(r.isSuccess, isTrue, reason: '${r.fold((_) => null, (e) => e)}');
      }

      await add(ItemAbout.baby, [babies.first.id], ItemKind.measure, hr: 146);
      await add(ItemAbout.baby, babies.map((b) => b.id).toList(), ItemKind.scan, ref: file);
      await add(ItemAbout.baby, [babies[0].id, babies[1].id], ItemKind.doc);
      await add(ItemAbout.me, const [], ItemKind.doc);

      await pumpHome(tester, c, state, (context, _) => openBaby(context, babies.first.id));
      await expectAccessible(tester);

      expect(find.textContaining('146'), findsOne);
      expect(find.text(p.shared_all), findsOne);
      expect(find.text(p.name_hint), findsOne);
      await tapText(tester, p.file_attached);
      expect(find.text('Test scan'), findsWidgets);
      await back(tester);

      await tapText(tester, p.add_record);
      expect(find.byType(PregnancyAddScreen), findsOne);
      await back(tester);

      await tapLabel(tester, p.rename);
      expect(find.byType(TextField), findsOne);
    });

    testWidgets('a baby with no records says so for each kind', (tester) async {
      final c = container();
      final state = appState();
      final preg = await start(c);
      final baby = (await babiesOf(c, preg)).single;
      await pumpHome(tester, c, state, openPregnancy);
      await tapText(tester, state.strings.pregnancy.baby);

      expect(find.byType(BabyScreen), findsOne);
      expect(tester.widget<BabyScreen>(find.byType(BabyScreen)).id, baby.id);
      expect(find.text(state.strings.pregnancy.nothing_yet), findsNWidgets(3));
      await expectAccessible(tester);
    });
  });

  group('Attach', () {
    Future<(ProviderContainer, Pregnancy)> open(
      WidgetTester tester,
      PatientAppState state, {
      List<Override> overrides = const [],
      UserFileStore? files,
    }) async {
      final c = container(overrides, files);
      final preg = await start(c, babies: 2);
      await pumpHome(tester, c, state, (context, _) => openPregnancyAdd(context));
      return (c, preg);
    }

    Future<void> pickPhoto(WidgetTester tester, PatientAppState state) async {
      await tapText(tester, state.strings.pregnancy.file_pick);
      Navigator.of(tester.element(find.byType(AttachSourceSheet))).pop(AttachSource.gallery);
      await settle(tester);
    }

    Future<List<PregnancyItem>> items(ProviderContainer c, Pregnancy p) =>
        c.read(pregnanciesDataSourceProvider).findItems(p.id, scope: p.motherId);

    testWidgets('a shared scan for both babies, dated and with a file', (tester) async {
      final state = appState();
      final p = state.strings.pregnancy;
      final (c, preg) = await open(tester, state);
      await expectAccessible(tester);

      await tapText(tester, p.all_babies);
      await tapText(tester, p.clear_babies);
      expect(find.text(p.type), findsNothing);
      await tapText(tester, p.all_babies);
      expect(find.text(p.one_at_a_time), findsOne);
      await tapText(tester, p.kind_doc);
      await tester.enterText(find.byType(TextField).first, 'Test report');
      await tap(tester, find.byType(DayField));
      final day = DateTime.now().subtract(const Duration(days: 3));
      await pickDate(tester, state, day);
      await pickPhoto(tester, state);
      expect(find.text('test.png'), findsOne);
      await expectAccessible(tester);
      await tapText(tester, state.strings.family.save);

      final item = (await items(c, preg)).single;
      expect(
        (item.kind, item.title, item.babyIds.length, item.recordedOn.day),
        (ItemKind.doc, 'Test report', 2, day.day),
      );
      expect(item.attachmentRef, isNotNull);
    });

    testWidgets('one baby, with measurements typed as written', (tester) async {
      final state = appState();
      final p = state.strings.pregnancy;
      final (c, preg) = await open(tester, state);

      final babies = await babiesOf(c, preg);
      await tapText(tester, babyLabel(state, babies.first, babies));
      await tapText(tester, p.kind_measure);
      await expectAccessible(tester);
      final fields = find.byType(TextField);
      await tester.enterText(fields.at(1), '140');
      await tester.enterText(fields.at(2), '800');
      await tester.enterText(fields.at(3), 'BPD');
      await tester.enterText(fields.at(4), '48');
      await settle(tester);
      await tapText(tester, state.strings.family.save);

      final item = (await items(c, preg)).single;
      expect(
        (item.about, item.fetalHeartRateBpm, item.estimatedFetalWeightG, item.otherLabel, item.otherValue),
        (ItemAbout.baby, 140, 800, 'BPD', '48'),
      );
    });

    testWidgets('a file that cannot be stored keeps the form and says so', (tester) async {
      final state = appState();
      final p = state.strings.pregnancy;
      final (c, preg) = await open(tester, state, files: _BrokenFiles());
      await tapText(tester, p.me);
      await pickPhoto(tester, state);

      await tapText(tester, state.strings.family.save);

      expect(find.byType(PregnancyAddScreen), findsOne);
      expect(find.text(state.strings.family.save_failed(state.gender)), findsOne);
      expect(await items(c, preg), isEmpty);
    });

    testWidgets('a record that cannot be saved says so', (tester) async {
      final records = _Records();
      when(
        () => records.addItem(
          pregnancyId: any(named: 'pregnancyId'),
          motherId: any(named: 'motherId'),
          about: any(named: 'about'),
          babyIds: any(named: 'babyIds'),
          kind: any(named: 'kind'),
          recordedOn: any(named: 'recordedOn'),
          now: any(named: 'now'),
          title: any(named: 'title'),
          fetalHeartRateBpm: any(named: 'fetalHeartRateBpm'),
          estimatedFetalWeightG: any(named: 'estimatedFetalWeightG'),
          otherLabel: any(named: 'otherLabel'),
          otherValue: any(named: 'otherValue'),
          attachmentRef: any(named: 'attachmentRef'),
        ),
      ).thenAnswer((_) async => AppResult.failure(const StorageFailure('test')));
      final state = appState();
      await open(tester, state, overrides: [pregnancyRecordsUseCaseProvider.overrideWithValue(records)]);
      await tapText(tester, state.strings.pregnancy.me);
      await tester.enterText(find.byType(TextField).first, 'Test report');
      await pickPhoto(tester, state);

      await tapText(tester, state.strings.family.save);

      expect(find.byType(PregnancyAddScreen), findsOne);
      expect(find.text(state.strings.family.save_failed(state.gender)), findsOne);
    });
  });

  group('Birth', () {
    testWidgets('twins: pick one, fill in, keep or move records; the other stays followed', (tester) async {
      final c = container();
      final state = appState();
      final p = state.strings.pregnancy;
      final f = state.strings.family;
      final preg = await start(c, babies: 2);
      final babies = await babiesOf(c, preg);
      await c.read(pregnancyBabiesPortProvider).renameBaby(babies.first.id, 'Test Bean', now: DateTime.now());
      await c.read(pregnancyRecordsUseCaseProvider).addItem(
            pregnancyId: preg.id,
            motherId: preg.motherId,
            about: ItemAbout.baby,
            babyIds: babies.map((b) => b.id).toList(),
            kind: ItemKind.scan,
            recordedOn: DateTime.now(),
            now: DateTime.now(),
            title: 'Test scan',
          );
      await pumpHome(tester, c, state, openPregnancy);
      await tapText(tester, p.arrived_multi);

      await tapText(tester, 'Test Bean');
      expect(tester.widget<TextField>(find.byType(TextField).first).controller!.text, 'Test Bean');
      await tapText(tester, f.sex_female);
      await tap(tester, find.byType(DayField));
      await pickDate(tester, state, DateTime.now().subtract(const Duration(days: 1)));
      await tapText(tester, 'A+');
      await tapLabel(tester, RegExp('Test scan'));
      await expectAccessible(tester);
      await tapText(tester, p.create_cta);

      expect(find.byType(MemberScreen), findsOne);
      expect(c.read(currentProfileIdProvider), babies.first.id);
      await back(tester);
      expect(find.byType(PregnancyScreen), findsOne);
      expect(find.text('Test Bean'), findsWidgets);
      await expectAccessible(tester);
      await tapText(tester, 'Test Bean');
      expect(find.byType(MemberScreen), findsOne);
    });

    testWidgets("a relative's baby joins as a relative; a birth that cannot be saved says so", (tester) async {
      final c = container();
      final state = appState();
      final f = state.strings.family;
      final sister = (await c.read(saveFamilyMemberUseCaseProvider).add(
                MemberDraft(
                  displayName: 'Test Sister',
                  relationship: Relationship.sibling,
                  dateOfBirth: DateTime(DateTime.now().year - 30),
                  sex: Sex.female,
                ),
                userId: user,
                now: DateTime.now(),
              ))
          .value;
      final preg = await start(c, mother: sister.id);
      await pumpHome(tester, c, state, (context, _) => openBirth(context, mother: sister.id));
      await tester.enterText(find.byType(TextField).first, 'Test Newborn');
      await tapText(tester, f.sex_male);
      await tapText(tester, state.strings.pregnancy.create_cta);

      final born = (await c.read(familyMembersPortProvider).listMembers()).where((m) => m.id != sister.id).single;
      expect(born.relationship, Relationship.relative);
      expect(preg.motherId, sister.id);
    });

    testWidgets('a birth the use case refuses says so', (tester) async {
      final birth = _Birth();
      when(() => birth(any(), any(), motherId: any(named: 'motherId'), now: any(named: 'now')))
          .thenAnswer((_) async => AppResult.failure(const StorageFailure('test')));
      final c = container([recordBirthUseCaseProvider.overrideWithValue(birth)]);
      final state = appState();
      await start(c);
      await pumpHome(tester, c, state, (context, _) => openBirth(context));
      await tester.enterText(find.byType(TextField).first, 'Test Newborn');
      await tapText(tester, state.strings.family.sex_male);

      await tapText(tester, state.strings.pregnancy.create_cta);

      expect(find.byType(BirthScreen), findsOne);
      expect(find.text(state.strings.family.save_failed(state.gender)), findsOne);
    });
  });

  group('Pregnancy card', () {
    for (final (blood, rh) in [(BloodType.aNegative, false), (BloodType.oPositive, true)]) {
      testWidgets('shows the Rh factor of ${blood.code} and calls the doctor', (tester) async {
        final c = container();
        final state = appState();
        final p = state.strings.pregnancy;
        final wife = (await c.read(saveFamilyMemberUseCaseProvider).add(
                  MemberDraft(
                    displayName: 'Test Wife',
                    relationship: Relationship.spouse,
                    dateOfBirth: DateTime(DateTime.now().year - 30),
                    sex: Sex.female,
                    bloodType: blood,
                  ),
                  userId: user,
                  now: DateTime.now(),
                ))
            .value;
        await start(c, mother: wife.id);
        await pumpHome(tester, c, state, (context, _) => openPregnancyCard(context, mother: wife.id));

        expect(find.text(rh ? p.rh_pos : p.rh_neg), findsOne);
        await expectAccessible(tester);
        await tapLabel(tester, state.strings.family.a11y_call('Test Doctor'));
        expect(launcher.urls, ['tel:000111']);
      });
    }

    testWidgets("the account holder's own card, with no phone for the doctor", (tester) async {
      final c = container();
      final state = appState();
      await start(c, phone: null);
      await pumpHome(tester, c, state, (context, _) => openPregnancyCard(context));

      expect(find.text('Test Doctor'), findsOne);
      expect(find.bySemanticsLabel(state.strings.family.a11y_call('Test Doctor')), findsNothing);
      await expectAccessible(tester);
    });
  });

  group('Home card', () {
    testWidgets("a relative's card is named for them, shows the next visit and opens the tracker", (tester) async {
      final c = container();
      final state = appState();
      final p = state.strings.pregnancy;
      final wife = (await c.read(saveFamilyMemberUseCaseProvider).add(
                MemberDraft(
                  displayName: 'Test Wife',
                  relationship: Relationship.spouse,
                  dateOfBirth: DateTime(DateTime.now().year - 30),
                  sex: Sex.female,
                ),
                userId: user,
                now: DateTime.now(),
              ))
          .value;
      final preg = await start(c, mother: wife.id);
      await c.read(pregnancyRecordsUseCaseProvider).setNextVisit(
            preg.id,
            NextVisit(date: DateTime.now().add(const Duration(days: 5))),
            motherId: wife.id,
            now: DateTime.now(),
          );
      await pumpHome(
        tester,
        c,
        state,
        (context, _) => Navigator.push(
          context,
          MaterialPageRoute<void>(builder: (_) => Scaffold(body: PregnancyHomeCards(mother: wife.id))),
        ),
      );
      expect(find.text(p.title_of('Test')), findsOne);
      expect(find.text('${p.next_visit} '), findsOne);
      await expectAccessible(tester);

      await tapText(tester, p.title_of('Test'));
      expect(find.byType(PregnancyScreen), findsOne);
    });

    testWidgets('the prompt opens the start screen', (tester) async {
      final c = container();
      final state = appState();
      await pumpHome(
        tester,
        c,
        state,
        (context, _) => Navigator.push(
          context,
          MaterialPageRoute<void>(builder: (_) => const Scaffold(body: PregnancyHomeCards())),
        ),
      );
      await tapText(tester, state.strings.pregnancy.prompt_b);
      expect(find.byType(PregnancyStartScreen), findsOne);
    });
  });

  group('Weekly guide', () {
    const source =
        GuidanceSource(id: 's1', title: 'Test guideline', publisher: 'Test body', url: 'https://example.test');
    // No rendition, so nothing is fetched: the picture's credit line is taken from the view and shown on its own.
    const art =
        GuidanceIllustration(media: Media(renditions: [], credit: 'art', sourceUrl: 'https://example.test/art'));
    const entry = GuidanceWeek(
      week: 24,
      title: 'Test title',
      summary: 'Test summary',
      topics: ['bonding', 'birth_prep', 'not-a-topic'],
      fetalSize: GuidanceFetalSize(lengthMm: 5),
      illustration: art,
      sources: ['s1'],
    );
    const guidance = WeeklyGuidance(
      language: 'en',
      version: 'v-test',
      source: 'Test org',
      disclaimer: 'Test disclaimer',
      multiplesNote: '',
      weeks: [entry],
      sources: [source],
      topicLabels: {'bonding': 'Test bonding', 'birth_prep': 'Test bag'},
      illustrationCredits: {'art': GuidanceCredit(author: 'a', license: 'l', text: 'Test credit')},
      labels: {'topics_title': 'Test topics', 'sources_title': 'Test sources', 'sources_more': 'More ({n})'},
    );

    testWidgets('topics, a source and the artwork credit; a page that will not open is copied', (tester) async {
      final state = appState();
      launcher.answer = false;
      String? copied;
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
        copied = (call.arguments is Map ? (call.arguments as Map)['text'] as String? : null) ?? copied;
        return null;
      });
      addTearDown(() => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform, null));
      await pumpHome(
        tester,
        container(),
        state,
        (context, _) => Navigator.push(
          context,
          MaterialPageRoute<void>(
            builder: (_) => const Scaffold(
              body: SingleChildScrollView(
                child: PregnancyWeekGuide(entry: entry, guidance: guidance, multiples: false),
              ),
            ),
          ),
        ),
      );

      expect(find.text('Test bonding'), findsOne);
      expect(find.text('Test bag'), findsOne);
      await tap(tester, find.textContaining('Test sources'));
      await tap(tester, find.textContaining('Test guideline', findRichText: true));
      expect((launcher.urls.last, copied), ('https://example.test', 'https://example.test'));
      final credit = tester.widget<MediaView>(find.byType(MediaView)).footer!;
      Navigator.of(tester.element(find.byType(PregnancyWeekGuide))).push(
        MaterialPageRoute<void>(builder: (_) => Scaffold(body: Center(child: credit))),
      );
      await settle(tester);
      await tapText(tester, 'Test credit');
      expect(launcher.urls.last, 'https://example.test/art');
    });
  });

  group('Paths left', () {
    testWidgets("her own records are listed, and leaving a relative's pregnancy returns to her", (tester) async {
      final c = container();
      final state = appState();
      final sister = (await c.read(saveFamilyMemberUseCaseProvider).add(
                MemberDraft(
                  displayName: 'Test Sister',
                  relationship: Relationship.sibling,
                  dateOfBirth: DateTime(DateTime.now().year - 30),
                  sex: Sex.female,
                ),
                userId: user,
                now: DateTime.now(),
              ))
          .value;
      final preg = await start(c, mother: sister.id);
      await c.read(pregnancyRecordsUseCaseProvider).addItem(
            pregnancyId: preg.id,
            motherId: preg.motherId,
            about: ItemAbout.me,
            babyIds: const [],
            kind: ItemKind.doc,
            recordedOn: DateTime.now(),
            now: DateTime.now(),
            title: 'Test own report',
          );
      await pumpHome(tester, c, state, (context, ref) => openPregnancy(context, ref, mother: sister.id));
      expect(find.text('Test own report'), findsOne);
      await expectAccessible(tester);

      leavePregnancy(tester.element(find.byType(PregnancyScreen)), mother: sister.id);
      await settle(tester);
      expect(find.byType(PregnancyScreen), findsNothing);
      expect(find.byType(MemberScreen), findsOne);
    });

    testWidgets('a pregnancy that cannot be started says so', (tester) async {
      final starting = _Start();
      when(
        () => starting(
          motherId: any(named: 'motherId'),
          dueDate: any(named: 'dueDate'),
          babyCount: any(named: 'babyCount'),
          now: any(named: 'now'),
          obName: any(named: 'obName'),
          obPhone: any(named: 'obPhone'),
          nextVisitOn: any(named: 'nextVisitOn'),
        ),
      ).thenAnswer((_) async => AppResult.failure(const StorageFailure('test')));
      final c = container([startPregnancyUseCaseProvider.overrideWithValue(starting)]);
      final state = appState();
      await pumpHome(tester, c, state, openPregnancy);
      await tap(tester, find.text(state.strings.pregnancy.pick_date).first);
      await pickDate(tester, state, DateTime.now().add(const Duration(days: 100)));
      await tapText(tester, state.strings.pregnancy.start_cta);

      expect(find.byType(PregnancyStartScreen), findsOne);
      expect(find.text(state.strings.family.save_failed(state.gender)), findsOne);
    });

    testWidgets('the guidance card opens all the weeks', (tester) async {
      const entry = GuidanceWeek(week: 24, title: 'Test title', summary: 'Test summary');
      const guidance = WeeklyGuidance(
        language: 'en',
        version: 'v-test',
        source: 'Test org',
        disclaimer: 'Test disclaimer',
        multiplesNote: '',
        weeks: [entry],
      );
      final c = container([pregnancyGuidanceProvider.overrideWith((ref) => Stream.value(guidance))]);
      final state = appState();
      await pumpHome(
        tester,
        c,
        state,
        (context, _) => Navigator.push(
          context,
          MaterialPageRoute<void>(
            builder: (_) => const Scaffold(
              body: SingleChildScrollView(child: PregnancyGuidanceCard(week: 24, multiples: false)),
            ),
          ),
        ),
      );

      tester.widget<PregnancyWeekGuide>(find.byType(PregnancyWeekGuide)).onMore!();
      await settle(tester);
      expect(find.byType(PregnancyWeeksScreen), findsOne);
    });

    test('a visit draft keeps the day picked', () {
      final c = ProviderContainer();
      addTearDown(c.dispose);
      final provider = nextVisitDayProvider((form: Object(), initial: null));
      final sub = c.listen(provider, (_, __) {});
      addTearDown(sub.close);
      final notifier = c.read(provider.notifier)..day = DateTime(2026);
      expect(notifier.day, DateTime(2026));
    });
  });

  group('Drafts', () {
    test('equal drafts hash alike', () {
      final day = DateTime(2026);
      final start = PregnancyStartDraft(date: day);
      expect(start.hashCode, PregnancyStartDraft(date: day).hashCode);
      expect(BirthDraft().hashCode, BirthDraft().hashCode);
      expect(
        PregnancyItemDraft(date: day).hashCode,
        PregnancyItemDraft(date: day).hashCode,
      );
    });
  });
}
