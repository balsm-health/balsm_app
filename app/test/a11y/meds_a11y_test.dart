import 'package:app/balsm_app/app_state.dart';
import 'package:app/balsm_app/family/profile_family_members.dart';
import 'package:app/balsm_app/flags.dart';
import 'package:app/balsm_app/kit.dart';
import 'package:app/balsm_app/pregnancy/api_pregnancy_guidance.dart';
import 'package:app/balsm_app/pregnancy/profile_pregnancy_babies.dart';
import 'package:app/balsm_app/screens/family/growth_screen.dart';
import 'package:app/balsm_app/screens/family/vaccinations_screen.dart';
import 'package:app/balsm_app/screens/meds_screen.dart';
import 'package:app/balsm_app/screens/pregnancy/baby_screen.dart';
import 'package:app/balsm_app/screens/pregnancy/birth_screen.dart';
import 'package:app/balsm_app/screens/pregnancy/pregnancy_add_screen.dart';
import 'package:app/balsm_app/screens/pregnancy/pregnancy_card_screen.dart';
import 'package:app/balsm_app/screens/pregnancy/pregnancy_home_card.dart';
import 'package:app/balsm_app/screens/pregnancy/pregnancy_screen.dart';
import 'package:app/balsm_app/screens/pregnancy/pregnancy_start_screen.dart';
import 'package:app/balsm_app/screens/prescriptions_screen.dart';
import 'package:app/balsm_app/widgets/data_loc_pill.dart';
import 'package:app/balsm_app/widgets/med_plan_form.dart';
import 'package:core/core.dart';
import 'package:drift/native.dart';
import 'package:family/family.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:medications/medications.dart';
import 'package:pregnancy/pregnancy.dart';
import 'package:prescriptions/prescriptions.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:vaccinations/vaccinations.dart';

import '../support/flag_overrides.dart';

/// Screen-reader checks for medications, prescriptions, vaccinations, growth
/// and pregnancy: Flutter's four accessibility guidelines on each screen with
/// data and empty, and what the safety-relevant parts read aloud — a dose's
/// state in words, a controlled medicine named as such, adherence and the
/// pregnancy week as sentences.
///
/// Every name and value here is invented by the test; nothing is patient data.
void main() {
  const user = UserId.value('u-a11y-meds');

  Future<void> expectAccessible(WidgetTester tester) async {
    await expectLater(tester, meetsGuideline(textContrastGuideline));
    await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
    await expectLater(tester, meetsGuideline(iOSTapTargetGuideline));
    await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
  }

  /// Contrast and labels only, for a screen whose one undersized target is a
  /// shared control this change does not own: the core kit's
  /// `BalsmSegmented` (42 high) and family_kit's `BloodTypeGrid` chips (45).
  /// The full checks stay below as skipped tests until those are fixed.
  Future<void> expectLabelledAndLegible(WidgetTester tester) async {
    await expectLater(tester, meetsGuideline(textContrastGuideline));
    await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
  }

  void sizeView(WidgetTester tester, {double height = 1400}) {
    tester.view.physicalSize = Size(402, height);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
  }

  Widget host(PatientAppState s, Widget screen) => AppScope(
        state: s,
        child: MaterialApp(
          builder: (_, child) => Directionality(textDirection: s.dir, child: child!),
          home: Scaffold(body: screen),
        ),
      );

  // ── Medications ─────────────────────────────────────────────────────────

  group('Medications', () {
    Medication med(String id, String name, {bool controlled = false, String? dose}) => Medication(
          id: MedicationId.value(id),
          userId: user,
          name: name,
          doseAmount: dose,
          isControlled: controlled,
          scheduleType: ScheduleType.daily,
          scheduleConfig: const ScheduleConfig(times: ['08:00', '20:00']),
          startDate: DateTime(2026),
        );
    final alpha = med('med-a', 'Testamol', dose: '500 mg');
    final beta = med('med-b', 'Placebex', controlled: true);
    final now = DateTime.now();
    DateTime at(int h, int m) => DateTime(now.year, now.month, now.day, h, m);
    DoseEvent logged(Medication m, DateTime t, DoseOutcome o) => DoseEvent(
          id: DoseEventId.value('ev-${m.id.value}-${t.hour}'),
          medicationId: m.id,
          scheduledAt: t,
          recordedAt: t,
          outcome: o,
        );
    // 23:30 is never an hour late on the day the test runs, so it stays Due.
    final doses = [
      TodayDose(medication: alpha, scheduledAt: at(8, 0), entries: [logged(alpha, at(8, 0), DoseOutcome.taken)]),
      TodayDose(medication: alpha, scheduledAt: at(20, 0), entries: [logged(alpha, at(20, 0), DoseOutcome.skipped)]),
      TodayDose(medication: beta, scheduledAt: at(23, 30)),
    ];

    Future<(PatientAppState, _DoseRecorder)> pump(
      WidgetTester tester, {
      List<TodayDose> today = const [],
      List<Medication> meds = const [],
      WeekAdherence week = const WeekAdherence(scheduled: 0, taken: 0),
      bool signedIn = true,
    }) async {
      sizeView(tester);
      final s = PatientAppState();
      final recorder = _DoseRecorder();
      await tester.pumpWidget(
        ProviderScope(
          retry: noProviderRetry,
          overrides: [
            currentUserIdProvider.overrideWithValue(signedIn ? user : null),
            syncedDoseRulesProvider.overrideWithValue(true),
            todayDosesProvider.overrideWith((ref) async => today),
            medicationListProvider.overrideWith((ref) => Stream.value(meds)),
            prescriptionListProvider.overrideWith((ref) => Stream.value(const <Prescription>[])),
            weekAdherenceProvider.overrideWith((ref) async => week),
            recordDoseOutcomeUseCaseProvider.overrideWithValue(recorder),
          ],
          child: host(s, const MedsScreen()),
        ),
      );
      await tester.pumpAndSettle();
      return (s, recorder);
    }

    testWidgets('with doses meets the guidelines', (tester) async {
      await pump(tester, today: doses, meds: [alpha, beta], week: const WeekAdherence(scheduled: 14, taken: 12));
      await expectAccessible(tester);
    });

    testWidgets('empty meets the guidelines', (tester) async {
      await pump(tester);
      await expectAccessible(tester);
    });

    testWidgets('signed out meets the guidelines', (tester) async {
      await pump(tester, signedIn: false);
      await expectAccessible(tester);
    });

    testWidgets('each dose reads its medicine, dose, time and state in words', (tester) async {
      await pump(tester, today: doses, meds: [alpha, beta]);
      expect(find.bySemanticsLabel('Testamol, 500 mg, 08:00, Taken'), findsOne);
      expect(find.bySemanticsLabel('Testamol, 500 mg, 20:00, Skipped'), findsOne);
      expect(
        tester.getSemantics(find.bySemanticsLabel('Placebex, 23:30, Due, Controlled medicine')),
        isSemantics(isButton: true, hasTapAction: true),
        reason: 'a controlled medicine says so, not only in violet',
      );
    });

    testWidgets('a dose over an hour late reads Missed', (tester) async {
      // Before 01:00 nothing today is an hour late yet.
      if (now.hour < 1) return;
      await pump(tester, today: [TodayDose(medication: alpha, scheduledAt: at(0, 0))], meds: [alpha]);
      expect(find.bySemanticsLabel('Testamol, 500 mg, 00:00, Missed'), findsOne);
    });

    testWidgets('the adherence ring is a sentence, and the groups are headings', (tester) async {
      await pump(tester, today: doses, meds: [alpha, beta], week: const WeekAdherence(scheduled: 14, taken: 12));
      expect(
        find.bySemanticsLabel('Doses taken. Taken 12 of 14 doses in the last 7 days. Doing well'),
        findsOne,
      );
      expect(find.bySemanticsLabel('86%'), findsNothing, reason: 'the bare ring number is folded into the sentence');
      expect(
        tester.getSemantics(find.bySemanticsLabel('Morning, 1 dose')),
        isSemantics(isHeader: true),
      );
      expect(tester.getSemantics(find.bySemanticsLabel('Medications')), isSemantics(isHeader: true));
    });

    testWidgets('a week with nothing scheduled says so', (tester) async {
      await pump(tester);
      expect(find.bySemanticsLabel('Doses taken. No doses were scheduled in the last 7 days'), findsOne);
    });

    testWidgets('logging a dose announces it; the sheet actions are labelled buttons', (tester) async {
      final (s, recorder) = await pump(tester, today: doses, meds: [alpha, beta]);
      await tester.tap(find.text('Placebex'));
      await tester.pumpAndSettle();
      for (final label in [s.strings.meds.taken, s.strings.meds.med_snooze15, s.strings.meds.med_skip]) {
        expect(
          find.descendant(of: find.byType(BottomSheet), matching: find.bySemanticsLabel(label)),
          findsOne,
          reason: label,
        );
      }
      await tester.tap(find.descendant(of: find.byType(BottomSheet), matching: find.text(s.strings.meds.taken)));
      await tester.pumpAndSettle();

      expect(recorder.outcomes, [DoseOutcome.taken]);
      expect(tester.takeAnnouncements(), contains(isAccessibilityAnnouncement('Placebex, Taken')));
    });

    testWidgets('the header: title, then what it lists, then "Add medication"', (tester) async {
      final (s, _) = await pump(tester, meds: [alpha]);
      final m = s.strings.meds;
      final order = tester.semantics.simulatedAccessibilityTraversal().map((n) => n.label).toList();
      expect(order.indexOf(m.medications), isNonNegative);
      expect(order.indexOf(m.medications), lessThan(order.indexOf(m.regimen)));
      expect(
        tester.getSemantics(find.bySemanticsLabel(m.med_add_title).first),
        isSemantics(isButton: true, hasTapAction: true, label: m.med_add_title),
      );
      expect(find.bySemanticsLabel(s.strings.common.a11y_add), findsNothing);
      await expectAccessible(tester);
    });

    testWidgets('the header: the storage pill is its own pill-sized button, read after the title', (tester) async {
      final (s, _) = await pump(tester, meds: [alpha]);
      final m = s.strings.meds;
      // "Where this is kept: <state>" (the cloud-backup pill's label).
      final prefix = s.strings.storage.loc_a11y('');
      final pill = find.bySemanticsLabel(RegExp('^${RegExp.escape(prefix)}'));
      expect(pill, findsOne);
      final node = tester.getSemantics(pill);
      expect(node, isSemantics(isButton: true, hasTapAction: true));
      // The pill's own box, not the header row: on the device it spanned the
      // screen's width and covered the title.
      expect(node.rect.size, tester.getSize(find.byType(DataLocPill)));
      final order = tester.semantics.simulatedAccessibilityTraversal().map((n) => n.label).toList();
      final pillAt = order.indexWhere((l) => l.startsWith(prefix));
      expect(order.indexOf(m.medications), lessThan(pillAt));
      await expectAccessible(tester);
    });

    testWidgets('a medication plan: frequency and duration read their name with their value', (tester) async {
      sizeView(tester);
      final s = PatientAppState();
      await tester.pumpWidget(
        ProviderScope(
          retry: noProviderRetry,
          child: host(
            s,
            SingleChildScrollView(
              padding: const EdgeInsetsDirectional.all(20),
              child: MedPlanCard(draft: MedPlanDraft(), onChanged: (_) {}),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      final m = s.strings.meds;
      expect(
        tester.getSemantics(find.bySemanticsLabel('${m.rx_frequency}\n${m.freq_once}')),
        isSemantics(isButton: true, hasTapAction: true),
      );
      expect(
        tester.getSemantics(find.bySemanticsLabel(RegExp('^${RegExp.escape(m.rx_duration)}\n'))),
        isSemantics(isButton: true, hasTapAction: true),
      );
      await expectAccessible(tester);
    });

    testWidgets('adding a medication: Add says it waits for a name, until one is typed', (tester) async {
      final (s, _) = await pump(tester, meds: [alpha]);
      await tester.tap(find.bySemanticsLabel(s.strings.meds.med_add_title).first);
      await tester.pumpAndSettle();
      final m = s.strings.meds;
      final waiting = find.semantics.byPredicate((n) => n.getSemanticsData().hint == m.med_a11y_need_name);
      expect(waiting, findsOne);
      expect(waiting.evaluate().single, isSemantics(isButton: true, isEnabled: false));
      await tester.enterText(
        find.descendant(of: find.byType(BottomSheet), matching: find.byType(TextField)).first,
        'Samplex',
      );
      await tester.pump();
      expect(find.semantics.byPredicate((n) => n.getSemanticsData().hint == m.med_a11y_need_name), findsNothing);
    });
  });

  // ── Prescriptions ───────────────────────────────────────────────────────

  group('Prescriptions', () {
    final issued = DateTime(2026, 7);
    final mine = Prescription(
      id: const PrescriptionId.value('rx-self'),
      userId: user,
      clinician: 'Me',
      title: 'Test script',
      source: 'self',
      issuedAt: issued,
      createdAt: issued,
      items: const [PrescribedItem(name: 'Testamol', dose: '500 mg')],
    );
    final clinic = Prescription(
      id: const PrescriptionId.value('rx-clinic'),
      userId: user,
      clinician: 'Dr Example',
      reference: 'REF-0001',
      source: 'clinic',
      issuedAt: issued,
      createdAt: issued,
      validUntil: DateTime(2099),
      items: const [PrescribedItem(name: 'Placebex', dose: '10 mg', notes: 'Test note')],
    );

    Future<PatientAppState> pump(WidgetTester tester, Widget screen, {List<Prescription> list = const []}) async {
      sizeView(tester);
      final s = PatientAppState();
      await tester.pumpWidget(
        ProviderScope(
          retry: noProviderRetry,
          overrides: [prescriptionListProvider.overrideWith((ref) => Stream.value(list))],
          child: host(s, screen),
        ),
      );
      await tester.pumpAndSettle();
      return s;
    }

    testWidgets('the list meets the guidelines', (tester) async {
      await pump(tester, const PrescriptionsScreen(), list: [clinic, mine]);
      await expectAccessible(tester);
    });

    testWidgets('the empty list meets the guidelines', (tester) async {
      await pump(tester, const PrescriptionsScreen());
      await expectAccessible(tester);
    });

    testWidgets('a clinic prescription in full meets the guidelines', (tester) async {
      final s = await pump(tester, PrescriptionDetailScreen(rx: clinic));
      await expectAccessible(tester);

      // A date fact is one stop with its label; the QR names itself.
      expect(find.bySemanticsLabel(RegExp('^${s.strings.meds.rx_valid_until}, .*2099\$')), findsOne);
      expect(
        find.bySemanticsLabel(RegExp('${s.strings.common.a11y_qr}.*REF-0001', dotAll: true)),
        findsOne,
        reason: "the block reads its QR code by our name, not the package's 'qr code', then the reference",
      );
      expect(tester.getSemantics(find.text('Dr Example')), isSemantics(isHeader: true));
    });

    testWidgets('the list: section titles are headings and a card is a button', (tester) async {
      final s = await pump(tester, const PrescriptionsScreen(), list: [clinic, mine]);
      final head = find.widgetWithText(RowHead, s.strings.meds.rx_active);
      expect(tester.getSemantics(head), isSemantics(isHeader: true));
      expect(
        tester.getSemantics(find.text('Dr Example')),
        isSemantics(isButton: true, hasTapAction: true),
      );
    });

    testWidgets('a self-added prescription in full meets the guidelines', (tester) async {
      await pump(tester, PrescriptionDetailScreen(rx: mine));
      await expectAccessible(tester);
    });
  });

  // ── Family: vaccinations, growth, pregnancy (on-device database) ────────

  group('On-device', () {
    late AppDatabase db;
    late GlobalKVDataSource kv;

    setUp(() async {
      db = AppDatabase(NativeDatabase.memory());
      SharedPreferences.setMockInitialValues({});
      kv = await SharedPrefsKVDataSource.create();
    });
    tearDown(() => db.close());

    PatientAppState familyState() => PatientAppState()..attachFlags(flagsWith({AppFlags.motherChild: true}));

    List<Override> overrides() => [
          appDatabaseProvider.overrideWithValue(db),
          currentUserIdProvider.overrideWithValue(user),
          globalKVDataSourceProvider.overrideWithValue(kv),
          familyMembersPortProvider.overrideWith(profileFamilyMembersPort),
          pregnancyBabiesPortProvider.overrideWith(profilePregnancyBabiesPort),
          contentApiProvider.overrideWithValue(FakeContentApi()),
          pregnancyGuidanceSourceProvider.overrideWith(apiPregnancyGuidanceSource),
          accountSummaryProvider.overrideWith(
            (ref) async => const AccountSummary(
              id: user,
              displayName: 'Test Mother',
              countryCode: 'EG',
              preferredLanguage: 'en',
              deletionState: 'ACTIVE',
            ),
          ),
        ];

    Future<ProviderContainer> pump(WidgetTester tester, Widget screen, PatientAppState s) async {
      sizeView(tester, height: 1800);
      final container = ProviderContainer(retry: noProviderRetry, overrides: overrides());
      addTearDown(container.dispose);
      await tester.pumpWidget(UncontrolledProviderScope(container: container, child: host(s, screen)));
      await tester.pumpAndSettle();
      return container;
    }

    Future<ProviderContainer> seedContainer() async {
      final c = ProviderContainer(retry: noProviderRetry, overrides: overrides());
      addTearDown(c.dispose);
      return c;
    }

    Future<FamilyMember> kid(ProviderContainer c) async {
      final r = await c.read(saveFamilyMemberUseCaseProvider).add(
            MemberDraft(
              displayName: 'Test Kid',
              relationship: Relationship.child,
              dateOfBirth: DateTime(DateTime.now().year - 2, 3),
              sex: Sex.female,
            ),
            userId: user,
            now: DateTime.now(),
          );
      return r.value;
    }

    Future<Pregnancy> startPregnancy(ProviderContainer c, {int babies = 1}) async {
      final self = await c.read(selfProfileIdProvider.future);
      final now = DateTime.now();
      final r = await c.read(startPregnancyUseCaseProvider)(
        motherId: self!,
        dueDate: now.add(const Duration(days: 110)),
        babyCount: babies,
        now: now,
        obName: 'Test Doctor',
      );
      return r.value;
    }

    group('Vaccinations', () {
      testWidgets('empty meets the guidelines', (tester) async {
        final s = familyState();
        final k = await kid(await seedContainer());
        await pump(tester, VaccinationsScreen(id: k.id), s);
        await expectAccessible(tester);
      });

      testWidgets('with doses meets the guidelines', (tester) async {
        final s = familyState();
        final c = await seedContainer();
        final k = await kid(c);
        final today = DateTime.now();
        DateTime day(int n) => DateTime(today.year, today.month, today.day + n);
        for (final (name, given, next) in [
          ('Test Alpha', day(-60), day(10)),
          ('Test Beta', day(-90), day(-5)),
        ]) {
          final r = await c.read(recordVaccinationUseCaseProvider)(
            vaccine: name,
            doseNumber: 1,
            administeredOn: given,
            nextDueOn: next,
            now: DateTime.now(),
            profileId: k.id,
          );
          expect(r.isSuccess, isTrue);
        }
        await pump(tester, VaccinationsScreen(id: k.id), s);
        await expectAccessible(tester);

        final v = s.strings.vacc;
        expect(tester.getSemantics(find.text(v.past_due)), isSemantics(isHeader: true));
        expect(tester.getSemantics(find.text(v.given)), isSemantics(isHeader: true));
        // The next-dose card is one stop: its heading, vaccine, dose and when.
        final next = tester.getSemantics(find.textContaining('Test Alpha · ${v.dose(2)}'));
        expect(next.label, allOf(startsWith(v.next_dose), contains(v.in_days(10))));
      });

      testWidgets('the add form meets the guidelines', (tester) async {
        final s = familyState();
        final k = await kid(await seedContainer());
        await pump(tester, AddVaccinationScreen(id: k.id), s);
        await expectAccessible(tester);
      });
    });

    group('Growth', () {
      testWidgets('empty meets the guidelines', (tester) async {
        final s = familyState();
        final k = await kid(await seedContainer());
        await pump(tester, GrowthScreen(id: k.id), s);
        await expectAccessible(tester);
      });

      testWidgets('with entries meets the guidelines', (tester) async {
        final s = familyState();
        final c = await seedContainer();
        final k = await kid(c);
        final today = DateTime.now();
        for (final (days, kg, cm) in [(-60, 11.5, 85.0), (-30, 12.0, 88.0)]) {
          await c.read(recordGrowthEntryUseCaseProvider)(
            measuredOn: DateTime(today.year, today.month, today.day + days),
            weightKg: kg,
            heightCm: cm,
            now: DateTime.now(),
            profileId: k.id,
          );
        }
        await pump(tester, GrowthScreen(id: k.id), s);
        await expectAccessible(tester);

        // A row reads its day and both numbers as one button.
        final g = s.strings.growth;
        final row = find.bySemanticsLabel(RegExp('${RegExp.escape(g.kg('12'))}, ${RegExp.escape(g.cm('88'))}\$'));
        expect(tester.getSemantics(row), isSemantics(isButton: true, hasTapAction: true));
        expect(tester.getSemantics(find.text(g.entries)), isSemantics(isHeader: true));
      });
    });

    group('Pregnancy', () {
      testWidgets('the start screen meets the guidelines', (tester) async {
        await pump(tester, const PregnancyStartScreen(), familyState());
        await expectLabelledAndLegible(tester);
      });

      testWidgets('the start screen meets the tap-target guidelines', (tester) async {
        await pump(tester, const PregnancyStartScreen(), familyState());
        await expectAccessible(tester);
      });

      testWidgets('Home: the "start tracking" card is one button, apart from its ✕', (tester) async {
        final s = familyState();
        final p = s.strings.pregnancy;
        await pump(tester, const SingleChildScrollView(child: PregnancyHomeCards()), s);
        await expectAccessible(tester);
        expect(
          tester.getSemantics(find.text(p.prompt_b)),
          isSemantics(isButton: true, hasTapAction: true, label: '${p.title}\n${p.prompt_b}'),
        );
        expect(tester.getSemantics(find.bySemanticsLabel(p.hide_a11y)), isSemantics(isButton: true));
      });

      testWidgets('Home: a tracked pregnancy card is a button', (tester) async {
        final s = familyState();
        final p = s.strings.pregnancy;
        await startPregnancy(await seedContainer());
        await pump(tester, const SingleChildScrollView(child: PregnancyHomeCards()), s);
        await expectAccessible(tester);
        final card = tester.getSemantics(find.text(p.week_n(24)));
        expect(card, isSemantics(isButton: true, hasTapAction: true));
        // A node of its own, the card's size, not merged into what holds it.
        final pressable = find.descendant(of: find.byType(PregnancyHomeCards), matching: find.byType(Pressable)).first;
        expect(card.rect.size, tester.getSize(pressable));
      });

      testWidgets('the tracker with twins meets the guidelines', (tester) async {
        final s = familyState();
        await startPregnancy(await seedContainer(), babies: 2);
        await pump(tester, const PregnancyScreen(), s);
        await expectAccessible(tester);

        // Week, day, trimester and due date as one sentence, not a bare "24".
        final p = s.strings.pregnancy;
        expect(
          find.bySemanticsLabel(
            RegExp('^${p.week_n(24)}, Day \\d, ${p.tri_2}\\. ${p.days_to_go(110)}\\. Due date .+\\.\$'),
          ),
          findsOne,
        );
        expect(find.bySemanticsLabel('24'), findsNothing);
        expect(tester.getSemantics(find.text(p.babies)), isSemantics(isHeader: true));
        expect(tester.getSemantics(find.text(p.birth_sec)), isSemantics(isHeader: true));
      });

      testWidgets('the attach screen meets the guidelines', (tester) async {
        final s = familyState();
        await startPregnancy(await seedContainer());
        await pump(tester, const PregnancyAddScreen(), s);
        await expectAccessible(tester);
      });

      testWidgets('the birth screen meets the guidelines', (tester) async {
        final s = familyState();
        await startPregnancy(await seedContainer());
        await pump(tester, const BirthScreen(), s);
        await expectLabelledAndLegible(tester);
      });

      testWidgets('the birth screen meets the tap-target guidelines', (tester) async {
        final s = familyState();
        await startPregnancy(await seedContainer());
        await pump(tester, const BirthScreen(), s);
        await expectAccessible(tester);
      });

      testWidgets('the pregnancy card meets the guidelines', (tester) async {
        final s = familyState();
        await startPregnancy(await seedContainer());
        await pump(tester, const PregnancyCardScreen(), s);
        await expectAccessible(tester);
      });

      testWidgets('a baby meets the guidelines', (tester) async {
        final s = familyState();
        final c = await seedContainer();
        final preg = await startPregnancy(c);
        final baby = (await c.read(pregnancyBabiesPortProvider).listBabies(preg.id)).single;
        await pump(tester, BabyScreen(id: baby.id), s);
        await expectAccessible(tester);
      });
    });
  });
}

/// Records the outcome instead of writing it; nothing is stored.
class _DoseRecorder implements RecordDoseOutcomeUseCase {
  final outcomes = <DoseOutcome>[];
  final undone = <DoseEvent>[];

  @override
  Future<void> undo(Medication medication, Iterable<DoseEvent> entries) async => undone.addAll(entries);

  @override
  Future<void> wasOneDose(Medication medication, Iterable<DoseEvent> entries) async {}

  @override
  MedicationsDataSource get dao => throw UnimplementedError();

  @override
  EventBus get bus => throw UnimplementedError();

  @override
  Future<DoseEvent> call({
    required Medication medication,
    required DateTime scheduledAt,
    required DoseOutcome outcome,
    DateTime? snoozeUntil,
    DoseEventId? parentEventId,
    List<DoseEvent> seen = const [],
  }) async {
    outcomes.add(outcome);
    return DoseEvent(
      id: const DoseEventId.value('ev-recorded'),
      medicationId: medication.id,
      scheduledAt: scheduledAt,
      recordedAt: scheduledAt,
      outcome: outcome,
    );
  }
}
