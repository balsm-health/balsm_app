import 'package:app/balsm_app/app_state.dart';
import 'package:app/balsm_app/backup/app_backup_erasure_port.dart';
import 'package:app/balsm_app/flags.dart';
import 'package:app/balsm_app/own_sync/own_sync.dart';
import 'package:app/balsm_app/own_sync/ui/own_sync_cloud_section.dart';
import 'package:app/balsm_app/own_sync/ui/own_sync_deletion.dart';
import 'package:app/balsm_app/own_sync/ui/own_sync_texts.dart';
import 'package:app/balsm_app/screens/profile_screen.dart';
import 'package:app/balsm_app/screens/remove_device_account.dart';
import 'package:app/balsm_app/screens/restore_flow.dart';
import 'package:core/core.dart';
import 'package:core/own_sync.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mocktail/mocktail.dart';

import '../../support/flag_overrides.dart';
import '../support/sync_screen.dart';

class _MockBackupService extends Mock implements BackupService {}

/// What the rest of the app says and does once something syncs.
void main() {
  group('deleting something that syncs', () {
    Future<void> pump(WidgetTester tester, OwnSync sync, SyncKind kind, HealthProfileId? profile) => SyncScreen.pump(
          tester,
          sync,
          home: (s) => Consumer(builder: (_, ref, __) => Text(ref.alsoDeletedBySync(s, kind, profile) ?? 'nothing')),
        );
    const also = 'It also goes from your other phones and from Google Drive.';

    testWidgets('names the other phones and the cloud', (tester) async {
      await pump(tester, syncing(careForAll), SyncKind.care, selfId);
      expect(find.text(also), findsOneWidget);
    });

    testWidgets('also before a profile is picked', (tester) async {
      await pump(tester, syncing(careForAll), SyncKind.care, null);
      expect(find.text(also), findsOneWidget);
    });

    testWidgets('not while sync is switched off for everyone', (tester) async {
      await pump(tester, syncing(careForAll, isAllowed: false), SyncKind.care, selfId);
      expect(find.textContaining('your other phones'), findsNothing);
    });

    testWidgets('not for a kind that does not sync', (tester) async {
      await pump(tester, syncing(careForAll), SyncKind.medical, selfId);
      expect(find.text('nothing'), findsOneWidget);
    });

    testWidgets('not for someone who does not sync', (tester) async {
      await pump(tester, syncing(careForAll), SyncKind.care, testAdult.id);
      expect(find.text('nothing'), findsOneWidget);
    });
  });

  group('the row of Storage & cloud on Profile says', () {
    setUpAll(
      () => FlavorConfig.init(
        brand: AppBrand.balsm,
        flavor: Flavor.dev,
        servers: const [ServerPreset(label: 'Local', apiBaseUrl: 'http://localhost:5050')],
      ),
    );

    Future<void> pump(WidgetTester tester, OwnSync sync, {BackupTarget? backup}) => SyncScreen.pump(
          tester,
          sync,
          backup: backup,
          size: const Size(390, 3000),
          home: (_) => const Scaffold(body: ProfileScreen()),
        );

    testWidgets('the cloud that syncs', (tester) async {
      await pump(tester, syncing(careForAll));
      expect(tester.getSemantics(byId('profile.storage')).label, 'Storage & cloud, Not backed up, Google Drive');
    });

    testWidgets('both clouds, with the backup in another', (tester) async {
      await pump(tester, syncing(careForAll), backup: BackupTarget.icloud);
      expect(tester.getSemantics(byId('profile.storage')).label, endsWith('iCloud and Google Drive'));
    });

    testWidgets('this device when there is neither', (tester) async {
      await pump(tester, notSetUp);
      expect(find.text('Only on this device'), findsOneWidget);
    });
  });

  group('deleting several things at once', () {
    Future<void> pump(WidgetTester tester, OwnSync sync, List<SyncKind> kinds) => SyncScreen.pump(
          tester,
          sync,
          home: (s) => Consumer(
            builder: (_, ref, __) => Text(ref.alsoDeletedAll(s, kinds, selfId, count: kinds.length) ?? 'nothing'),
          ),
        );
    const both = [SyncKind.vitals, SyncKind.checkins];

    testWidgets('of kinds that sync alike says it once', (tester) async {
      await pump(tester, syncing(emptyPolicy.all(SyncKind.vitals).all(SyncKind.checkins)), both);
      expect(find.text('They also go from your other phones and from Google Drive.'), findsOneWidget);
    });

    testWidgets('names the kind when only one of them syncs', (tester) async {
      await pump(tester, syncing(emptyPolicy.all(SyncKind.vitals)), both);
      expect(
        find.text('Vitals and readings: also deleted from your other phones and from Google Drive.'),
        findsOneWidget,
      );
    });

    testWidgets('names every cloud a kind is in', (tester) async {
      final readings = emptyPolicy.all(SyncKind.vitals);
      await pump(tester, syncing(readings, inICloud: readings), const [SyncKind.vitals]);
      expect(find.text('It also goes from your other phones and from Google Drive and iCloud.'), findsOneWidget);
    });

    testWidgets('says nothing when none of them syncs', (tester) async {
      await pump(tester, syncing(careForAll), both);
      expect(find.text('nothing'), findsOneWidget);
    });
  });

  group('removing the account from this phone', () {
    Future<List<bool?>> ask(WidgetTester tester, OwnSync sync, [List<String> taps = const []]) async {
      final answers = <bool?>[];
      await SyncScreen.pump(
        tester,
        sync,
        home: (s) => Consumer(
          builder: (_, ref, __) => Opener((context) async => answers.add(await askAboutSyncedCopy(context, ref, s))),
        ),
      );
      await tapId(tester, 'open');
      await Future.forEach(taps, (id) => tapId(tester, id));
      return answers;
    }

    testWidgets('asks nothing without sync', (tester) async {
      expect(await ask(tester, notSetUp), [false]);
    });

    testWidgets('the synced copy can stay for the other phones', (tester) async {
      expect(await ask(tester, syncing(careForAll), ['ownSync.answer.keep']), [false]);
    });

    testWidgets('or go too', (tester) async {
      expect(await ask(tester, syncing(careForAll), ['ownSync.answer.delete']), [true]);
    });

    testWidgets('leaving the question removes nothing', (tester) async {
      expect(await ask(tester, syncing(careForAll), ['ownSync.cancel']), [null]);
    });
  });

  test('deleting an account ends sync for it', () async {
    final service = _MockBackupService();
    when(() => service.onAccountDeleted(any())).thenAnswer((_) async {});
    final ended = <String>[];
    await AppBackupErasurePort(service: () => service, endSync: (id) async => ended.add(id)).eraseAccount('user');
    expect(ended, ['user']);
  });

  testWidgets('a copy that could not be deleted yet is said, even with the flag off', (tester) async {
    await SyncScreen.pump(
      tester,
      const OwnSync(isReady: true, owed: {drive}),
      home: (s) => Scaffold(body: OwnSyncCloudSection(s: s, cloud: drive)),
    );
    expect(find.textContaining('could not be deleted yet'), findsOneWidget);
  });

  group('"Replace" with an older backup', () {
    Future<List<String>> pump(WidgetTester tester, {required String kinds}) async {
      final opened = <String>[];
      await SyncScreen.pump(
        tester,
        syncing(careForAll),
        home: (s) => RestoreOntoPage(
          s: s,
          at: DateTime(2026, 3),
          canAdd: false,
          syncedKinds: kinds,
          onOpenSync: () => opened.add('sync'),
          onContinue: (_) {},
          onBack: () {},
        ),
      );
      return opened;
    }

    testWidgets("says that the cloud's newer state wins for what syncs", (tester) async {
      await pump(tester, kinds: 'Care team');
      expect(find.textContaining('For what you sync (Care team), your cloud’s newer state wins'), findsOneWidget);
    });

    testWidgets('offers the sync choices', (tester) async {
      final opened = await pump(tester, kinds: 'Care team');
      await tapId(tester, 'restore.syncChoices');
      expect(opened, ['sync']);
    });

    testWidgets('says nothing of it without sync', (tester) async {
      await pump(tester, kinds: '');
      expect(byId('restore.syncChoices'), findsNothing);
    });
  });

  group('privacy texts', () {
    PatientAppState state({required bool isOn, bool hasBackup = true, LanguageCode lang = LanguageCode.en}) =>
        PatientAppState()
          ..attachFlags(flagsWith({AppFlags.cloudBackup: hasBackup, AppFlags.ownCloudSync: isOn}))
          ..lang = lang;
    List<String> texts(PatientAppState s) => [
          s.introPrivacyText,
          s.collectPrivacyText,
          s.deletionPrivacyText,
          s.detailsStayText,
          s.goOnlineText,
          s.wentOnlineText,
          s.adultStaysText,
          s.familyStaysText,
          s.careTeamText,
          s.careAddText,
          s.careImportText,
          s.backupPlaceText,
          s.journalBackupText,
          s.savedHereText,
          s.shareText,
        ];

    test('with both flags off they are what they were', () {
      final s = state(isOn: false, hasBackup: false);
      expect(texts(s), containsAll([s.strings.privacy.pv_intro_body, s.strings.family.consent_stays]));
    });

    /// Those that say where health data is.
    List<String> places(PatientAppState s) => [
          s.introPrivacyText,
          s.collectPrivacyText,
          s.detailsStayText,
          s.goOnlineText,
          s.wentOnlineText,
          s.adultStaysText,
          s.familyStaysText,
          s.careTeamText,
          s.careAddText,
          s.careImportText,
          s.shareText,
          s.deviceAccountText,
          s.dataCollectedText('today'),
        ];

    for (final (lang, cloud) in [(LanguageCode.en, 'cloud|backup'), (LanguageCode.ar, 'سحاب|نسخت|آي كلاود')]) {
      test('with backup alone each says the data may be in the cloud (${lang.value})', () {
        final s = state(isOn: false, lang: lang);
        expect(places(s), everyElement(matches(RegExp(cloud))));
      });
    }

    for (final (lang, sync) in [(LanguageCode.en, 'sync'), (LanguageCode.ar, 'مزامن')]) {
      test('with backup alone none speaks of sync (${lang.value})', () {
        final s = state(isOn: false, lang: lang);
        expect([...places(s), s.savedHereText], everyElement(isNot(contains(sync))));
      });
    }

    test('with both flags off the notice, feedback and file texts are what they were', () {
      final s = state(isOn: false, hasBackup: false);
      expect(
        [s.dataCollectedText('today'), s.feedbackPrivacyText, s.pregnancyFileText, s.deviceAccountText],
        ['today', s.strings.feedback.fb_privacy, s.strings.pregnancy.file_local, s.strings.auth.device_help],
      );
    });

    for (final lang in [LanguageCode.en, LanguageCode.ar]) {
      test('with it on every one of them changes (${lang.value})', () {
        final before = texts(state(isOn: false, lang: lang)).toSet();
        expect(texts(state(isOn: true, lang: lang)).where(before.contains), isEmpty);
      });
    }
  });
}
