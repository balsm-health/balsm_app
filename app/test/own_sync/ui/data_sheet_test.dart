import 'package:app/balsm_app/own_sync/own_sync.dart';
import 'package:app/balsm_app/own_sync/ui/own_sync_data_sheet.dart';
import 'package:core/core.dart';
import 'package:core/own_sync.dart';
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

  testWidgets('a kind that cannot sync yet says so', (tester) async {
    await open(tester, syncing(careForAll));
    expect(labelOf(tester, 'storage.category.meds'), endsWith('Can’t sync yet'));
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
    (OwnSyncState.cloudFull, 'Google Drive is full. Not syncing'),
    (OwnSyncState.failed, 'Couldn’t sync. Trying again · last synced 5 min ago'),
    (OwnSyncState.offline, 'Waiting for the internet · last synced 5 min ago'),
    (OwnSyncState.waitingForWifi, 'Waiting for Wi-Fi · last synced 5 min ago'),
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

    testWidgets('the switch is not there before anything can sync', (tester) async {
      await open(tester, notSetUp);
      expect(byId('ownSync.newProfiles'), findsNothing);
    });
  });

  group('an adult', () {
    testWidgets('is said to be left out', (tester) async {
      await open(tester, syncing(careForAll));
      expect(find.textContaining('Testelder is an adult'), findsOneWidget);
    });

    testWidgets('comes in once the patient says they agree', (tester) async {
      final screen = await open(tester, syncing(careForAll));
      await tapId(tester, 'ownSync.agree.test-adult');
      await tapId(tester, 'ownSync.answer.agree');
      expect(screen.sync.asked, ['agree test-adult true']);
    });

    testWidgets('stays out when the patient does not say so', (tester) async {
      final screen = await open(tester, syncing(careForAll));
      await tapId(tester, 'ownSync.agree.test-adult');
      await tapId(tester, 'ownSync.cancel');
      expect(screen.sync.asked, isEmpty);
    });
  });

  testWidgets('"Sync all" opens all kinds, and says which can sync', (tester) async {
    await open(tester, syncing(careForAll));
    await tapId(tester, 'ownSync.all');
    expect(
      find.textContaining('Only these can sync for now: Conditions, allergies and emergency card, Care team.'),
      findsOneWidget,
    );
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
