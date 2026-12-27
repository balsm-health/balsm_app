import 'package:app/balsm_app/app_state.dart';
import 'package:app/balsm_app/flags.dart';
import 'package:app/balsm_app/i18n/strings.i69n.dart';
import 'package:app/balsm_app/storage_target.dart';
import 'package:app/balsm_app/widgets/data_loc_pill.dart';
import 'package:app/balsm_app/widgets/profiles_data.dart';
import 'package:app/balsm_app/widgets/storage_locations.dart';
import 'package:app/balsm_app/widgets/storage_overview.dart';
import 'package:core/core.dart';
import 'package:family/family.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import 'support/flag_overrides.dart';
import 'support/profiles_data_harness.dart';

StorageStrings _st(PatientAppState s) => s.strings.storage;

void main() {
  group('the kinds of data', () {
    test('are the ten the design lists, in its order', () {
      expect(
        DataCategory.values.map((c) => c.id),
        ['labs', 'scans', 'reports', 'rx', 'meds', 'vitals', 'checkins', 'medical', 'care', 'appts'],
      );
    });

    test('are named as in the design, in English', () {
      expect(DataCategory.values.map((c) => c.label(_st(PatientAppState()))), [
        'Lab tests',
        'Scans and X-rays',
        'Reports and visit notes',
        'Prescriptions',
        'Medicines and doses',
        'Vitals and readings',
        'Check-ins and symptoms',
        'Conditions, allergies and emergency card',
        'Care team',
        'Appointments',
      ]);
    });

    test('are named as in the design, in Arabic', () {
      final ar = PatientAppState()..lang = LanguageCode.ar;
      expect(DataCategory.values.map((c) => c.label(_st(ar))), [
        'التحاليل',
        'الأشعة',
        'التقارير وملاحظات الزيارات',
        'الروشتات',
        'الأدوية وسجل الجرعات',
        'المؤشرات والقياسات',
        'المتابعة اليومية والأعراض',
        'الحالات والحساسية وكارت الطوارئ',
        'فريق الرعاية',
        'المواعيد',
      ]);
    });

    test('have their own icons', () {
      expect(DataCategory.values.map(categoryIcon), [
        LucideIcons.flaskConical,
        LucideIcons.scanLine,
        LucideIcons.fileText,
        LucideIcons.receiptText,
        LucideIcons.pill,
        LucideIcons.heartPulse,
        LucideIcons.clipboardCheck,
        LucideIcons.clipboardList,
        LucideIcons.users,
        LucideIcons.calendar,
      ]);
    });
  });

  group('groups', () {
    test('the old key "records" is labs, scans and reports', () {
      expect(
        DataScope.tryFromId('records')?.kinds,
        [DataCategory.labs, DataCategory.scans, DataCategory.reports],
      );
    });

    test('the old key "symptoms" is the check-ins', () {
      expect(DataScope.tryFromId('symptoms')?.kinds, [DataCategory.checkins]);
    });

    test('every kind is found by its key', () {
      expect(DataCategory.values.map((c) => DataScope.tryFromId(c.id)), DataCategory.values);
    });

    test('an unknown key is null', () => expect(DataScope.tryFromId('nope'), isNull));

    for (final (group, title, icon) in [
      (DataGroup.records, 'Medical records', LucideIcons.folder),
      (DataGroup.symptoms, 'Check-ins and symptoms', LucideIcons.clipboardCheck),
    ]) {
      Future<void> openPill(WidgetTester tester) async {
        await pumpProfilesData(
          tester,
          await backupState(),
          Scaffold(body: Center(child: DataLocPill(category: group))),
        );
        await tester.tap(find.byType(DataLocPill));
        await tester.pumpAndSettle();
      }

      testWidgets('a ${group.id} pill opens one sheet, titled $title', (tester) async {
        await openPill(tester);
        expect(find.text(title), findsOneWidget);
      });

      testWidgets("a ${group.id} pill's sheet has its icon", (tester) async {
        await openPill(tester);
        expect(find.byIcon(icon), findsOneWidget);
      });
    }
  });

  group('sync flags', () {
    test('labs, scans and reports keep the key sync_records', () {
      expect(DataGroup.records.kinds.map((c) => AppFlags.syncFor(c).key).toSet(), {'sync_records'});
    });

    test('a flag shared by several kinds is declared once', () {
      expect(AppFlags.all.map((f) => f.key).toSet().length, AppFlags.all.length);
    });
  });

  group('the summary line', () {
    for (final (name, status, line) in [
      ('backed up', backedUp, 'Device · backup in Google Drive'),
      ('a later run in flight', backedUp.copyWith(state: SyncState.syncing), 'Device · backup in Google Drive'),
      ('the first run, not finished', const SyncStatus(state: SyncState.syncing), 'Device + Google Drive'),
      ('never backed up', const SyncStatus(), 'Device + Google Drive'),
      ('offline, backed up before', backedUp.copyWith(state: SyncState.offline), 'Device + Google Drive'),
      ('offline, never backed up', const SyncStatus(state: SyncState.offline), 'This device only'),
      ('paused', backedUp.copyWith(state: SyncState.paused), 'This device only'),
      ('held by another device', backedUp.copyWith(state: SyncState.ownedElsewhere), 'This device only'),
      ('signed out', backedUp.copyWith(state: SyncState.error, message: 'unavailable'), 'This device only'),
    ]) {
      test('$name: $line', () async {
        expect(locationSummary(DataCategory.labs, await backupState(), status), line);
      });
    }

    test('backup off: This device only', () async {
      expect(locationSummary(DataCategory.labs, await backupState(on: false), backedUp), 'This device only');
    });

    test('names iCloud', () async {
      final s = await backupState(target: BackupTarget.icloud);
      expect(locationSummary(DataCategory.labs, s, backedUp), 'Device · backup in iCloud');
    });

    test('in Arabic, with the Arabic name of the cloud', () async {
      final s = await backupState(target: BackupTarget.icloud, lang: LanguageCode.ar);
      expect(locationSummary(DataCategory.labs, s, backedUp), 'الجهاز · نسخة في آي كلاود');
    });

    test('is the same for a group', () async {
      expect(locationSummary(DataGroup.records, await backupState(), backedUp), 'Device · backup in Google Drive');
    });
  });

  group("the row's line", () {
    for (final (lang, n, backed) in [
      (LanguageCode.en, 1, 'Your profile is backed up'),
      (LanguageCode.en, 2, 'All 2 profiles backed up'),
      (LanguageCode.en, 11, 'All 11 profiles backed up'),
      (LanguageCode.ar, 1, 'ملفك في النسخة'),
      (LanguageCode.ar, 2, 'الملفان في النسخة'),
      (LanguageCode.ar, 3, 'كل الملفات (3) في النسخة'),
      (LanguageCode.ar, 11, 'كل الملفات (11) في النسخة'),
      (LanguageCode.ar, 100, 'كل الملفات (100) في النسخة'),
    ]) {
      test('${lang.value}, $n: $backed', () async {
        expect(profilesDataLine(await backupState(lang: lang), backedUp, n), backed);
      });
    }

    for (final (name, status, line) in [
      (
        'the first run, not finished',
        const SyncStatus(state: SyncState.syncing),
        'All 3 profiles go in the next backup'
      ),
      ('never backed up', const SyncStatus(), 'All 3 profiles go in the next backup'),
      ('paused', backedUp.copyWith(state: SyncState.paused), 'All 3 profiles are only on this device'),
      (
        'held by another device',
        backedUp.copyWith(state: SyncState.ownedElsewhere),
        'All 3 profiles are only on this device'
      ),
    ]) {
      test('$name: $line', () async {
        expect(profilesDataLine(await backupState(), status, 3), line);
      });
    }

    test('backup off: only on this device', () async {
      expect(profilesDataLine(await backupState(on: false), backedUp, 1), 'Your profile is only on this device');
    });

    test('says no number until the profiles are known', () async {
      expect(profilesDataLine(await backupState(), backedUp, null), 'Backed up');
    });
  });

  group('the number of profiles', () {
    Future<int?> count(List<FamilyMember> members) async {
      final c = ProviderContainer(
        retry: noProviderRetry,
        overrides: [familyMembersProvider.overrideWith((_) => Stream.value(members))],
      );
      addTearDown(c.dispose);
      c.listen(profileCountProvider, (_, __) {});
      await c.read(familyMembersProvider.future);
      return c.read(profileCountProvider);
    }

    test('alone: 1', () async => expect(await count(const []), 1));

    test('with two family members: 3', () async => expect(await count(familyOf(2)), 3));

    test('a baby not born yet is not a profile of its own', () async {
      expect(await count([...familyOf(1), unborn]), 2);
    });
  });

  group('Storage & sync', () {
    Future<PatientAppState> pumpSection(WidgetTester tester, {bool on = true, SyncStatus? status}) async {
      final s = await backupState(on: on);
      await pumpProfilesData(
        tester,
        s,
        const Scaffold(body: SingleChildScrollView(child: StorageSyncSection())),
        status: status ?? backedUp,
      );
      return s;
    }

    testWidgets('the row says how many profiles are backed up', (tester) async {
      await pumpSection(tester);
      expect(find.text('All 3 profiles backed up'), findsOneWidget);
    });

    testWidgets('with backup off the row does not say they are', (tester) async {
      await pumpSection(tester, on: false);
      expect(find.text('All 3 profiles are only on this device'), findsOneWidget);
    });

    testWidgets('the row comes before the space on this device', (tester) async {
      final s = await pumpSection(tester);
      expect(
        tester.getTopLeft(find.text(_st(s).sync_what)).dy,
        lessThan(tester.getTopLeft(find.text(_st(s).ov_phone)).dy),
      );
    });

    testWidgets('the row opens the sheet with every kind of data', (tester) async {
      await pumpSection(tester);
      await openProfilesData(tester);
      expect(
        DataCategory.values.map((c) => find.bySemanticsIdentifier('storage.category.${c.id}').evaluate().length),
        everyElement(1),
      );
    });
  });

  group("a cloud's own page", () {
    Future<void> pumpCloud(WidgetTester tester, BackupTarget? cloud, {bool on = true}) async => pumpProfilesData(
          tester,
          await backupState(on: on),
          Scaffold(body: ProfilesDataSection.onCloud(cloud)),
        );

    testWidgets('that holds the backup: the same row', (tester) async {
      await pumpCloud(tester, BackupTarget.drive);
      expect(find.text('All 3 profiles backed up'), findsOneWidget);
    });

    testWidgets('that does not: the row names the cloud the backup is in', (tester) async {
      await pumpCloud(tester, BackupTarget.icloud);
      expect(find.text('All 3 profiles backed up · Google Drive'), findsOneWidget);
    });

    testWidgets('Balsm Cloud: the row names the cloud the backup is in', (tester) async {
      await pumpCloud(tester, null);
      expect(find.text('All 3 profiles backed up · Google Drive'), findsOneWidget);
    });

    testWidgets('backup off: no cloud is named', (tester) async {
      await pumpCloud(tester, BackupTarget.icloud, on: false);
      expect(find.text('All 3 profiles are only on this device'), findsOneWidget);
    });

    testWidgets('opens the same sheet', (tester) async {
      await pumpCloud(tester, BackupTarget.icloud);
      await openProfilesData(tester);
      expect(find.bySemanticsIdentifier('storage.category.labs'), findsOneWidget);
    });
  });

  group('the sheet', () {
    Future<PatientAppState> open(
      WidgetTester tester, {
      bool on = true,
      SyncStatus? status,
      LanguageCode lang = LanguageCode.en,
    }) async {
      final s = await backupState(on: on, lang: lang);
      await pumpProfilesData(
        tester,
        s,
        const Scaffold(body: ProfilesDataSection()),
        status: status ?? backedUp,
      );
      await openProfilesData(tester);
      return s;
    }

    testWidgets('says the backup has every profile while there is one', (tester) async {
      await open(tester);
      expect(find.text('Your backup has every profile and all its data.'), findsOneWidget);
    });

    testWidgets('says it in Arabic', (tester) async {
      await open(tester, lang: LanguageCode.ar);
      expect(find.text('نسختك الاحتياطية تضم دائماً كل الملفات وكل بياناتها.'), findsOneWidget);
    });

    for (final (name, on, status, line) in <(String, bool, SyncStatus, String Function(StorageStrings))>[
      ('backup off', false, backedUp, (st) => st.loc_off_sub),
      ('paused', true, backedUp.copyWith(state: SyncState.paused), (st) => st.loc_paused_sub),
      ('held by another device', true, backedUp.copyWith(state: SyncState.ownedElsewhere), (st) => st.loc_other_sub),
      ('never backed up', true, const SyncStatus(), (st) => st.pd_intro_next),
      ('the first run', true, const SyncStatus(state: SyncState.syncing), (st) => st.pd_intro_next),
    ]) {
      testWidgets('$name: says so', (tester) async {
        final s = await open(tester, on: on, status: status);
        expect(find.text(line(_st(s))), findsOneWidget);
      });

      testWidgets('$name: does not say there is a backup', (tester) async {
        final s = await open(tester, on: on, status: status);
        expect(find.text(_st(s).pd_intro), findsNothing);
      });
    }

    testWidgets("a kind opens its own Where it's stored sheet", (tester) async {
      final s = await open(tester);
      await tester.tap(find.bySemanticsIdentifier('storage.category.labs'));
      await tester.pumpAndSettle();
      expect(find.text(_st(s).store_where), findsOneWidget);
    });

    testWidgets('Done closes it', (tester) async {
      await open(tester);
      await tester.tap(find.bySemanticsIdentifier('storage.profilesData.done'));
      await tester.pumpAndSettle();
      expect(find.byType(DataKindList), findsNothing);
    });

    testWidgets('Done is on screen on a small phone without scrolling', (tester) async {
      await pumpProfilesData(
        tester,
        await backupState(),
        const Scaffold(body: ProfilesDataSection()),
        size: const Size(320, 640),
      );
      await openProfilesData(tester);
      expect(find.bySemanticsIdentifier('storage.profilesData.done').hitTestable(), findsOneWidget);
    });

    testWidgets('the last kind scrolls clear of Done', (tester) async {
      await pumpProfilesData(
        tester,
        await backupState(),
        const Scaffold(body: ProfilesDataSection()),
        size: const Size(320, 640),
      );
      await openProfilesData(tester);
      await tester.ensureVisible(find.bySemanticsIdentifier('storage.category.appts'));
      await tester.pumpAndSettle();
      expect(
        tester.getBottomLeft(find.bySemanticsIdentifier('storage.category.appts')).dy,
        lessThanOrEqualTo(tester.getTopLeft(find.bySemanticsIdentifier('storage.profilesData.done')).dy),
      );
    });

    testWidgets('follows a pause while it is open', (tester) async {
      final s = await backupState();
      final c = await pumpProfilesData(tester, s, const Scaffold(body: ProfilesDataSection()));
      await openProfilesData(tester);
      c.read(syncStatusProvider.notifier).set(SyncState.paused);
      await tester.pumpAndSettle();
      expect(find.text(_st(s).loc_paused_sub), findsOneWidget);
    });
  });

  test('no kind syncs to Balsm Cloud, whatever the flags say', () {
    final on = flagsWith({AppFlags.sync: true, AppFlags.syncFor(DataCategory.labs): true});
    expect(DataCategory.values.where((c) => cloudSyncOn(c, on)), isEmpty);
  });
}
