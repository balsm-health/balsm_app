import 'package:app/balsm_app/own_sync/own_sync.dart';
import 'package:app/balsm_app/own_sync/ui/own_sync_data_sheet.dart';
import 'package:core/core.dart';
import 'package:core/own_sync.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/sync_screen.dart';

/// "Select" in "Profiles and data": several kinds, changed together.
void main() {
  Future<SyncScreen> open(
    WidgetTester tester,
    OwnSync sync, {
    List<String> taps = const [],
    LanguageCode lang = LanguageCode.en,
  }) async {
    final screen = await SyncScreen.pump(
      tester,
      sync,
      lang: lang,
      home: (s) => Opener((context) => showOwnSyncData(context, s)),
    );
    await Future.forEach(['open', ...taps], (id) => tapId(tester, id));
    return screen;
  }

  const select = 'ownSync.select';
  const care = 'storage.category.care';
  const labs = 'storage.category.labs';
  const change = 'ownSync.changePicked';
  const inDrive = 'storage.in.gdrive';
  const save = 'ownSync.save';
  final labsAndCare = careForAll.all(SyncKind.labs);
  String labelOf(WidgetTester tester, String id) => tester.getSemantics(byId(id)).label;

  group('the list', () {
    testWidgets('has no "Sync all"', (tester) async {
      await open(tester, syncing(careForAll));
      expect(byId('ownSync.all'), findsNothing);
    });

    testWidgets('has "Select" beside the title of the records', (tester) async {
      await open(tester, syncing(careForAll));
      expect(
        tester.getCenter(byId(select)).dy,
        closeTo(tester.getCenter(find.text('Records and history')).dy, 2),
      );
    });

    testWidgets('counts what is picked', (tester) async {
      await open(tester, syncing(careForAll), taps: [select, care]);
      expect(find.text('1 of 8 selected'), findsOneWidget);
    });

    testWidgets('a picked kind is spoken as checked', (tester) async {
      await open(tester, syncing(careForAll), taps: [select, care]);
      expect(tester.getSemantics(byId(care)), isSemantics(hasCheckedState: true, isChecked: true));
    });

    testWidgets('a second tap takes it off', (tester) async {
      await open(tester, syncing(careForAll), taps: [select, care, care]);
      expect(find.text('0 of 8 selected'), findsOneWidget);
    });

    testWidgets('"Select all" picks every kind that can sync', (tester) async {
      await open(tester, syncing(careForAll), taps: [select, 'ownSync.selectAll']);
      expect(find.text('Change location · 8 kinds'), findsOneWidget);
    });

    testWidgets('"Clear all" takes them all off', (tester) async {
      await open(tester, syncing(careForAll), taps: [select, 'ownSync.selectAll', 'ownSync.selectAll']);
      expect(find.text('0 of 8 selected'), findsOneWidget);
    });

    testWidgets('"Cancel" ends it', (tester) async {
      await open(tester, syncing(careForAll), taps: [select, care, 'ownSync.selectCancel']);
      expect(byId(select), findsOneWidget);
    });

    testWidgets('with nothing picked there is nothing to change', (tester) async {
      await open(tester, syncing(careForAll), taps: [select]);
      expect(tester.getSemantics(byId(change)), isSemantics(isEnabled: false));
    });

    testWidgets('the home cloud cannot be picked', (tester) async {
      await open(tester, syncing(careForAll), taps: [select]);
      expect(tester.getSemantics(byId('storage.category.home')), isSemantics(isEnabled: false));
    });

    testWidgets('appointments, which do not sync, cannot be picked', (tester) async {
      await open(tester, syncing(careForAll), taps: [select]);
      expect(tester.getSemantics(byId('storage.category.appts')), isSemantics(isEnabled: false));
    });

    testWidgets('the switch for new profiles makes room', (tester) async {
      await open(tester, syncing(careForAll), taps: [select]);
      expect(byId('ownSync.newProfiles'), findsNothing);
    });
  });

  group('the editor', () {
    testWidgets('says how many kinds it is about', (tester) async {
      await open(tester, syncing(labsAndCare), taps: [select, labs, care, change]);
      expect(find.text('2 kinds'), findsOneWidget);
    });

    testWidgets('and which', (tester) async {
      await open(tester, syncing(labsAndCare), taps: [select, care, labs, change]);
      expect(find.text('Lab tests, Care team'), findsOneWidget);
    });

    testWidgets('one kind goes by its name', (tester) async {
      await open(tester, syncing(labsAndCare), taps: [select, care, change]);
      expect(find.text('1 kind'), findsNothing);
    });

    testWidgets('all of them are "All records"', (tester) async {
      await open(tester, syncing(careForAll), taps: [select, 'ownSync.selectAll', change]);
      expect(find.text('All records'), findsOneWidget);
    });

    testWidgets('a cloud that has some of them says so', (tester) async {
      await open(tester, syncing(careForAll), taps: [select, labs, care, change]);
      expect(labelOf(tester, inDrive), 'Google Drive, Some of these are here');
    });

    testWidgets('Back keeps what was picked', (tester) async {
      await open(tester, syncing(careForAll), taps: [select, care, change, 'ownSync.back']);
      expect(find.text('1 of 8 selected'), findsOneWidget);
    });
  });

  group('what saving will do', () {
    testWidgets('nothing is said before a change', (tester) async {
      await open(tester, syncing(labsAndCare), taps: [select, labs, care, change]);
      expect(byId('ownSync.summary'), findsNothing);
    });

    testWidgets('sync them', (tester) async {
      await open(tester, syncing(emptyPolicy), taps: [select, labs, care, change, inDrive]);
      expect(labelOf(tester, 'ownSync.summary'), 'Sync 2 kinds to Google Drive.');
    });

    testWidgets('stop them', (tester) async {
      await open(tester, syncing(labsAndCare), taps: [select, labs, care, change, inDrive]);
      expect(labelOf(tester, 'ownSync.summary'), 'Stop syncing 2 kinds. They stay on this device.');
    });

    testWidgets('bring them together', (tester) async {
      await open(tester, syncing(careForAll), taps: [select, labs, care, change, inDrive]);
      expect(labelOf(tester, 'ownSync.summary'), 'All 2 kinds will sync to Google Drive only.');
    });

    group('with two clouds', () {
      final twoClouds = syncing(labsAndCare, inICloud: emptyPolicy);
      const move = [select, labs, care, change, inDrive, 'storage.in.icloud'];

      testWidgets('move them', variant: onIPhone, (tester) async {
        await open(tester, twoClouds, taps: move);
        expect(labelOf(tester, 'ownSync.summary'), 'Move 2 kinds from Google Drive to iCloud.');
      });

      testWidgets('the button says so too', variant: onIPhone, (tester) async {
        await open(tester, twoClouds, taps: move);
        expect(find.text('Move 2 kinds'), findsOneWidget);
      });

      testWidgets('saved, they move', variant: onIPhone, (tester) async {
        final screen = await open(tester, twoClouds, taps: [...move, save]);
        expect(screen.sync.asked, ['choose off, icloud on labs+care for all']);
      });
    });

    group('with one kind in each of two clouds', () {
      final apart = syncing(careForAll, inICloud: emptyPolicy.all(SyncKind.labs));
      const together = [select, labs, care, change, inDrive];

      testWidgets('the other cloud warns that its copy goes', variant: onIPhone, (tester) async {
        await open(tester, apart, taps: together);
        expect(labelOf(tester, 'storage.in.icloud'), contains('Deleted once all is in Google Drive'));
      });

      testWidgets('and saving takes them out of it', variant: onIPhone, (tester) async {
        final screen = await open(tester, apart, taps: [...together, save]);
        expect(screen.sync.asked, ['choose icloud off, on labs+care for all']);
      });

      testWidgets('a cloud can be ticked as well', variant: onIPhone, (tester) async {
        final screen = await open(tester, apart, taps: [...together, 'storage.in.icloud', save]);
        expect(screen.sync.asked, ['choose icloud on, on labs+care for all']);
      });
    });
  });

  group('once saved', () {
    const sync = [select, labs, care, change, inDrive, save];

    testWidgets('the list is back and says what was done', (tester) async {
      await open(tester, syncing(emptyPolicy), taps: sync);
      expect(labelOf(tester, 'ownSync.note'), '2 kinds syncing to Google Drive');
    });

    testWidgets('nothing is picked any more', (tester) async {
      await open(tester, syncing(emptyPolicy), taps: sync);
      expect(byId(select), findsOneWidget);
    });

    testWidgets('stopped, it says so', (tester) async {
      await open(tester, syncing(labsAndCare), taps: sync);
      expect(labelOf(tester, 'ownSync.note'), '2 kinds no longer syncing');
    });

    testWidgets('the next selection takes the note away', (tester) async {
      await open(tester, syncing(emptyPolicy), taps: [...sync, select]);
      expect(byId('ownSync.note'), findsNothing);
    });

    testWidgets('what could not be saved stays open', (tester) async {
      final screen = await open(tester, syncing(emptyPolicy), taps: [select, labs, care, change, inDrive]);
      screen.sync.fails = const SyncOfflineException();
      await tapId(tester, save);
      expect(labelOf(tester, inDrive), contains('No internet. Nothing was changed.'));
    });

    testWidgets('what does not sync now is not said to', (tester) async {
      final screen = await open(tester, syncing(emptyPolicy), taps: [select, labs, care, change, inDrive]);
      screen.sync.becomes = syncing(labsAndCare, state: OwnSyncState.signedOut);
      await tapId(tester, save);
      expect(byId('ownSync.note'), findsNothing);
    });
  });

  testWidgets('for the people picked only', (tester) async {
    final screen = await open(
      tester,
      syncing(emptyPolicy),
      taps: ['ownSync.for.test-child', select, labs, care, change, inDrive, save],
    );
    expect(screen.sync.asked, ['choose on labs+care for test-child']);
  });

  testWidgets('in Arabic the count is a word of its own for two', (tester) async {
    await open(tester, syncing(careForAll), taps: [select, labs, care], lang: LanguageCode.ar);
    expect(find.text('تغيير مكان نوعين'), findsOneWidget);
  });
}
