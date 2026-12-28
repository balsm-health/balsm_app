import 'package:app/balsm_app/own_sync/own_sync.dart';
import 'package:app/balsm_app/own_sync/ui/own_sync_data_sheet.dart';
import 'package:core/core.dart';
import 'package:core/own_sync.dart';
import 'package:family/family.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/sync_screen.dart';

/// "Profiles and data" with own-cloud sync: chips, badges, switch, Sync all.
void main() {
  Future<SyncScreen> open(
    WidgetTester tester,
    OwnSync sync, {
    BackupTarget? backup = BackupTarget.drive,
    LanguageCode lang = LanguageCode.en,
  }) async {
    final screen = await SyncScreen.pump(
      tester,
      sync,
      backup: backup,
      lang: lang,
      home: (s) => Opener((context) => showOwnSyncData(context, s)),
    );
    await tapId(tester, 'open');
    return screen;
  }

  String labelOf(WidgetTester tester, String id) => tester.getSemantics(byId(id)).label;

  testWidgets('a kind that syncs says where and since when', (tester) async {
    await open(tester, syncing(careForAll));
    expect(
      labelOf(tester, 'storage.category.care'),
      'Care team, Device · backup and sync in Google Drive · Synced 5 min ago',
    );
  });

  testWidgets('what is seen is short: the icons show the places', (tester) async {
    await open(tester, syncing(careForAll));
    expect(find.text('Backup · Synced 5 min ago'), findsOneWidget);
  });

  testWidgets('without a backup only the sync is told', (tester) async {
    await open(tester, syncing(careForAll), backup: null);
    expect(find.text('Synced 5 min ago'), findsOneWidget);
  });

  testWidgets('a kind that is nowhere else says so', (tester) async {
    await open(tester, syncing(careForAll), backup: null);
    expect(find.text('Not backed up or synced'), findsWidgets);
  });

  testWidgets('with the backup in iCloud, both clouds are named', (tester) async {
    await open(tester, syncing(careForAll), backup: BackupTarget.icloud);
    expect(
      labelOf(tester, 'storage.category.care'),
      'Care team, Device · backup in iCloud · syncs to Google Drive · Synced 5 min ago',
    );
  });

  testWidgets('without a backup, the cloud it syncs to is named', (tester) async {
    await open(tester, syncing(careForAll), backup: null);
    expect(labelOf(tester, 'storage.category.care'), 'Care team, Device + Google Drive · Synced 5 min ago');
  });

  testWidgets('medicines and doses can sync', (tester) async {
    await open(tester, syncing(emptyPolicy.all(SyncKind.meds)));
    expect(labelOf(tester, 'storage.category.meds'), endsWith('Synced 5 min ago'));
  });

  testWidgets('appointments have nothing to sync yet', (tester) async {
    await open(tester, syncing(careForAll));
    expect(labelOf(tester, 'storage.category.appts'), endsWith('Nothing to sync yet'));
  });

  for (final (state, line) in [
    (OwnSyncState.needsPassword, 'Enter your password to sync'),
    (OwnSyncState.appTooOld, 'Update Balsm to keep syncing'),
    (OwnSyncState.copyGone, 'The synced copy is gone'),
    (OwnSyncState.pausedDeletions, 'Paused. Check deleted items'),
    (OwnSyncState.pausedAccount, 'Paused. Check your choices'),
    (OwnSyncState.signedOut, 'Signed out of Google Drive. Not syncing'),
    (OwnSyncState.phoneFull, 'This phone is full. Free some space to finish syncing'),
    (OwnSyncState.cloudFull, 'Google Drive is full. Not syncing'),
    (OwnSyncState.failed, 'Couldn’t sync. Trying again · last synced 5 min ago'),
    (OwnSyncState.offline, 'Waiting for the internet · last synced 5 min ago'),
    (OwnSyncState.waitingForWifi, 'Waiting for Wi-Fi · last synced 5 min ago'),
    (OwnSyncState.someNotStored, 'Synced. Some of it couldn’t be saved here'),
    (OwnSyncState.notSyncedYet, 'Not synced yet'),
    (OwnSyncState.filesUploading, 'Synced. Files still uploading'),
  ]) {
    testWidgets('${state.name} is said in words on the row', (tester) async {
      await open(tester, syncing(careForAll, state: state));
      expect(labelOf(tester, 'storage.category.care'), endsWith(line));
    });
  }

  group('chips', () {
    testWidgets('one for everyone, and one for each person', (tester) async {
      await open(tester, syncing(careForAll));
      expect(find.bySemanticsIdentifier(RegExp(r'^ownSync\.for\.')), findsNWidgets(4));
    });

    testWidgets('"All profiles" is picked at first', (tester) async {
      await open(tester, syncing(careForAll));
      expect(tester.getSemantics(byId('ownSync.for.all')), isSemantics(isSelected: true));
    });

    testWidgets('picking someone says whom the change is for', (tester) async {
      await open(tester, syncing(careForAll));
      await tapId(tester, 'ownSync.for.test-child');
      expect(find.textContaining('Changes here are only for Testkid.'), findsOneWidget);
    });

    testWidgets('several can be picked', (tester) async {
      await open(tester, syncing(careForAll));
      await tapId(tester, 'ownSync.for.test-self');
      await tapId(tester, 'ownSync.for.test-child');
      expect(find.textContaining('Changes here are only for You and Testkid.'), findsOneWidget);
    });

    testWidgets('picking "All profiles" clears the others', (tester) async {
      await open(tester, syncing(careForAll));
      await tapId(tester, 'ownSync.for.test-child');
      await tapId(tester, 'ownSync.for.all');
      expect(tester.getSemantics(byId('ownSync.for.test-child')), isSemantics(isSelected: false));
    });

    testWidgets('a chip says that the person has an own choice', (tester) async {
      await open(tester, syncing(careForAll.ownFor('test-child', SyncKind.care, isOn: false)));
      expect(labelOf(tester, 'ownSync.for.test-child'), 'Testkid, own choice');
    });
  });

  group('badges', () {
    testWidgets('"Own choice" for a person who differs', (tester) async {
      await open(tester, syncing(careForAll.ownFor('test-child', SyncKind.care, isOn: false)));
      await tapId(tester, 'ownSync.for.test-child');
      expect(labelOf(tester, 'storage.category.care'), startsWith('Care team, Own choice, '));
    });

    testWidgets('"Mixed" for several who do not agree', (tester) async {
      await open(tester, syncing(careForAll.ownFor('test-child', SyncKind.care, isOn: false)));
      await tapId(tester, 'ownSync.for.test-self');
      await tapId(tester, 'ownSync.for.test-child');
      expect(
        labelOf(tester, 'storage.category.care'),
        startsWith('Care team, Mixed, Not the same for You and Testkid'),
      );
    });
  });

  group('adding new profiles', () {
    testWidgets('the switch turns it off', (tester) async {
      final screen = await open(tester, syncing(careForAll));
      await tapId(tester, 'ownSync.newProfiles');
      expect(screen.sync.asked, ['new profiles false']);
    });

    testWidgets('the switch is there before anything syncs', (tester) async {
      await open(tester, notSetUp);
      expect(byId('ownSync.newProfiles'), findsOneWidget);
    });

    testWidgets('and keeps the choice', (tester) async {
      final screen = await open(tester, notSetUp);
      await tapId(tester, 'ownSync.newProfiles');
      expect(screen.sync.asked, ['new profiles false']);
    });

    testWidgets('it says that adults have to agree', (tester) async {
      await open(tester, syncing(careForAll));
      expect(find.text('Profiles you add later follow All profiles. Adults have to agree first'), findsOneWidget);
    });
  });

  group('an adult', () {
    testWidgets('who was not asked is not said to have chosen', (tester) async {
      await open(tester, syncing(careForAll));
      await tapId(tester, 'ownSync.for.test-adult');
      expect(
        labelOf(tester, 'storage.category.care'),
        'Care team, Device · backup in Google Drive · will sync once Testelder agrees',
      );
    });

    // An adult who agreed on another phone takes part before this one asks.
    testWidgets('who is waited for is not said to sync', (tester) async {
      final policy = careForAll.withMember('test-adult', isOn: true, at: DateTime.utc(2026), phone: 'a');
      await open(tester, syncing(policy, waiting: 'test-adult'));
      await tapId(tester, 'ownSync.for.test-adult');
      expect(
        labelOf(tester, 'storage.category.care'),
        'Care team, Device · backup in Google Drive · will sync once Testelder agrees',
      );
    });

    testWidgets('nor in the editor', (tester) async {
      final policy = careForAll.withMember('test-adult', isOn: true, at: DateTime.utc(2026), phone: 'a');
      await open(tester, syncing(policy, waiting: 'test-adult'));
      await tapId(tester, 'ownSync.for.test-adult');
      await tapId(tester, 'storage.category.care');
      expect(
        find.textContaining('Backup · will sync once Testelder agrees'),
        findsOneWidget,
      );
    });

    testWidgets('is not waited for where nothing syncs', (tester) async {
      await open(tester, syncing(careForAll));
      await tapId(tester, 'ownSync.for.test-adult');
      expect(labelOf(tester, 'storage.category.medical'), isNot(contains('agree')));
    });

    group('picked together with someone', () {
      Future<void> pick(WidgetTester tester, SyncPolicy policy, List<String> people) async {
        await open(tester, syncing(policy));
        await Future.forEach(people, (p) => tapId(tester, 'ownSync.for.$p'));
      }

      testWidgets('does not hide how the other stands', (tester) async {
        await pick(tester, careForAll, ['test-self', 'test-adult']);
        expect(
          labelOf(tester, 'storage.category.care'),
          'Care team, Device · backup and sync in Google Drive · Synced 5 min ago · Waiting for Testelder to agree',
        );
      });

      testWidgets('does not replace "Own choice"', (tester) async {
        await pick(
          tester,
          careForAll.ownFor('test-child', SyncKind.care, isOn: false),
          ['test-child', 'test-adult'],
        );
        expect(labelOf(tester, 'storage.category.care'), startsWith('Care team, Own choice, '));
      });

      testWidgets('nor "Mixed"', (tester) async {
        await pick(
          tester,
          careForAll.ownFor('test-child', SyncKind.care, isOn: false),
          ['test-self', 'test-child', 'test-adult'],
        );
        expect(labelOf(tester, 'storage.category.care'), startsWith('Care team, Mixed, '));
      });
    });

    group('one of many', () {
      final elders = List.generate(
        9,
        (i) => FamilyMember(
          id: HealthProfileId.value('elder-$i'),
          kind: ProfileKind.dependent,
          displayName: 'Testelder$i Sample',
          dateOfBirth: DateTime(1950),
        ),
      );
      Future<SyncScreen> openMany(WidgetTester tester) async {
        final screen = await SyncScreen.pump(
          tester,
          syncing(careForAll),
          others: elders,
          home: (s) => Opener((context) => showOwnSyncData(context, s)),
        );
        await tapId(tester, 'open');
        return screen;
      }

      testWidgets('takes one row together with the others', (tester) async {
        await openMany(tester);
        expect(tester.getSemantics(byId('ownSync.leftOut')).label, '10 adults are not synced until they agree');
      });

      testWidgets('is named in the list it opens', (tester) async {
        await openMany(tester);
        await tapId(tester, 'ownSync.leftOut');
        expect(byId('ownSync.agree.elder-8'), findsOneWidget);
      });

      testWidgets('can agree there', (tester) async {
        final screen = await openMany(tester);
        await tapId(tester, 'ownSync.leftOut');
        await tapId(tester, 'ownSync.agree.elder-8');
        await tapId(tester, 'ownSync.answer.agree');
        expect(screen.sync.asked, ['agree elder-8 true']);
      });
    });

    testWidgets('can agree above the list of kinds', (tester) async {
      await open(tester, syncing(careForAll));
      expect(
        tester.getTopLeft(byId('ownSync.leftOut')).dy,
        lessThan(tester.getTopLeft(byId('storage.category.care')).dy),
      );
    });

    testWidgets('is said to be left out', (tester) async {
      await open(tester, syncing(careForAll));
      expect(find.text('Testelder is not synced until they agree'), findsOneWidget);
    });

    testWidgets('comes in once the patient says they agree', (tester) async {
      final screen = await open(tester, syncing(careForAll));
      await tapId(tester, 'ownSync.leftOut');
      await tapId(tester, 'ownSync.answer.agree');
      expect(screen.sync.asked, ['agree test-adult true']);
    });

    testWidgets('stays out when the patient does not say so', (tester) async {
      final screen = await open(tester, syncing(careForAll));
      await tapId(tester, 'ownSync.leftOut');
      await tapId(tester, 'ownSync.cancel');
      expect(screen.sync.asked, isEmpty);
    });
  });

  group('when only one child syncs', () {
    final sync = syncing(emptyPolicy.ownFor('test-child', SyncKind.care, isOn: true));

    testWidgets('"All profiles" says who', (tester) async {
      await open(tester, sync);
      expect(labelOf(tester, 'storage.category.care'), endsWith(' · Only Testkid: Synced 5 min ago'));
    });

    testWidgets('and so does the editor', (tester) async {
      await open(tester, sync);
      await tapId(tester, 'storage.category.care');
      expect(find.textContaining('Only Testkid: Synced 5 min ago'), findsOneWidget);
    });
  });

  testWidgets('one person waiting to agree does not hide how the others stand', (tester) async {
    await open(tester, syncing(careForAll, waiting: 'test-child'));
    expect(labelOf(tester, 'storage.category.care'), endsWith('Synced 5 min ago'));
  });

  group('"Sync all"', () {
    Future<void> openAll(WidgetTester tester, OwnSync sync, [List<String> people = const []]) async {
      await open(tester, sync);
      await Future.forEach(people, (p) => tapId(tester, 'ownSync.for.$p'));
      await tapId(tester, 'ownSync.all');
    }

    testWidgets('says which kinds it is about', (tester) async {
      await openAll(tester, syncing(careForAll));
      expect(
        find.textContaining(
          'Applies to Lab tests, Scans and X-rays, Reports and visit notes, Prescriptions, Medicines and doses, Vitals and readings, Check-ins and symptoms, Conditions, allergies and emergency card, Care team',
        ),
        findsOneWidget,
      );
    });

    testWidgets('and not that it is about every category', (tester) async {
      await openAll(tester, syncing(careForAll));
      expect(find.textContaining('Applies to every category'), findsNothing);
    });

    testWidgets('says that some kinds sync, not some people', (tester) async {
      await openAll(tester, syncing(careForAll));
      expect(labelOf(tester, 'storage.in.gdrive'), 'Google Drive, Some kinds sync here');
    });

    testWidgets('says which kind is synced', (tester) async {
      await openAll(tester, syncing(careForAll));
      expect(find.textContaining('Only Care team: Synced 5 min ago'), findsOneWidget);
    });

    testWidgets('a chosen profile can go back to All profiles', (tester) async {
      await openAll(tester, syncing(careForAll.ownFor('test-child', SyncKind.care, isOn: false)), ['test-child']);
      expect(byId('ownSync.same'), findsOneWidget);
    });
  });

  group('a change that is not saved', () {
    Future<SyncScreen> changed(WidgetTester tester) async {
      final screen = await open(tester, syncing(careForAll));
      await tapId(tester, 'storage.category.care');
      await tapId(tester, 'storage.in.gdrive');
      await tapId(tester, 'ownSync.back');
      return screen;
    }

    testWidgets('Back asks about it', (tester) async {
      await changed(tester);
      expect(find.text('Save your change?'), findsOneWidget);
    });

    testWidgets('it can be saved', (tester) async {
      final screen = await changed(tester);
      await tapId(tester, 'ownSync.answer.save');
      expect(screen.sync.asked, ['choose off care for all']);
    });

    testWidgets('or dropped', (tester) async {
      await changed(tester);
      await tapId(tester, 'ownSync.answer.drop');
      expect(byId('ownSync.for.all'), findsOneWidget);
    });

    testWidgets('or gone back to', (tester) async {
      await changed(tester);
      await tapId(tester, 'ownSync.cancel');
      expect(labelOf(tester, 'storage.in.gdrive'), 'Google Drive, Sync copy will be deleted');
    });

    testWidgets("the phone's own Back asks too", (tester) async {
      await open(tester, syncing(careForAll));
      await tapId(tester, 'storage.category.care');
      await tapId(tester, 'storage.in.gdrive');
      await tester.binding.handlePopRoute();
      await SyncScreen.settle(tester);
      expect(find.text('Save your change?'), findsOneWidget);
    });
  });

  testWidgets('a kind opens its editor in the same sheet, and Back returns', (tester) async {
    await open(tester, syncing(careForAll));
    await tapId(tester, 'storage.category.care');
    await tapId(tester, 'ownSync.back');
    expect(byId('storage.category.care'), findsOneWidget);
  });

  testWidgets('the people stay picked after Back', (tester) async {
    await open(tester, syncing(careForAll));
    await tapId(tester, 'ownSync.for.test-child');
    await tapId(tester, 'storage.category.care');
    await tapId(tester, 'ownSync.back');
    expect(tester.getSemantics(byId('ownSync.for.test-child')), isSemantics(isSelected: true));
  });

  testWidgets('Arabic says the same', (tester) async {
    await open(tester, syncing(careForAll), lang: LanguageCode.ar);
    expect(
      labelOf(tester, 'storage.category.care'),
      endsWith('الجهاز · نسخة ومزامنة في جوجل درايف · تمت المزامنة قبل 5 د'),
    );
  });
}
