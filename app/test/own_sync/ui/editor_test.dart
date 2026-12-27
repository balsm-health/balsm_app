import 'package:app/balsm_app/own_sync/own_sync.dart';
import 'package:app/balsm_app/own_sync/own_sync_move.dart';
import 'package:app/balsm_app/own_sync/ui/own_sync_data_sheet.dart';
import 'package:core/core.dart';
import 'package:core/own_sync.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/sync_screen.dart';

/// Where one kind is kept, and changing it.
void main() {
  Future<SyncScreen> open(
    WidgetTester tester,
    OwnSync sync, {
    String kind = 'care',
    List<String> people = const [],
    BackupTarget? backup = BackupTarget.drive,
  }) async {
    final screen = await SyncScreen.pump(
      tester,
      sync,
      backup: backup,
      home: (s) => Opener((context) => showOwnSyncData(context, s)),
    );
    await tapId(tester, 'open');
    await Future.forEach(people, (p) => tapId(tester, 'ownSync.for.$p'));
    await tapId(tester, 'storage.category.$kind');
    return screen;
  }

  String labelOf(WidgetTester tester, String id) => tester.getSemantics(byId(id)).label;
  Future<void> tick(WidgetTester tester) => tapId(tester, 'storage.in.gdrive');
  Future<void> save(WidgetTester tester) => tapId(tester, 'ownSync.save');

  group('the places', () {
    testWidgets('this device always keeps it', (tester) async {
      await open(tester, syncing(careForAll));
      expect(labelOf(tester, 'storage.in.local'), 'This device, Always kept here. Works offline.');
    });

    testWidgets('Google Drive says that it syncs', (tester) async {
      await open(tester, syncing(careForAll));
      expect(labelOf(tester, 'storage.in.gdrive'), 'Google Drive, Syncing here');
    });

    testWidgets('its tick is spoken', (tester) async {
      await open(tester, syncing(careForAll));
      expect(tester.getSemantics(byId('storage.in.gdrive')), isSemantics(hasCheckedState: true, isChecked: true));
    });

    testWidgets('Balsm Cloud is grey and coming soon', (tester) async {
      await open(tester, syncing(careForAll));
      expect(
        tester.getSemantics(byId('storage.in.balsm-cloud')),
        isSemantics(label: 'Balsm Cloud, Coming soon', hasEnabledState: true, isEnabled: false, hasTapAction: false),
      );
    });

    testWidgets('on Android iCloud is grey', (tester) async {
      await open(tester, syncing(careForAll));
      expect(
        tester.getSemantics(byId('storage.in.icloud')),
        isSemantics(label: 'iCloud, Only on iPhone', hasEnabledState: true, isEnabled: false, hasTapAction: false),
      );
    });

    testWidgets('on an iPhone iCloud has Connect', variant: onIPhone, (tester) async {
      await open(tester, syncing(careForAll));
      expect(byId('storage.in.icloud.connect'), findsOneWidget);
    });

    testWidgets('and says that it syncs there', variant: onIPhone, (tester) async {
      await open(tester, syncing(careForAll, inICloud: careForAll));
      expect(labelOf(tester, 'storage.in.icloud'), 'iCloud, Syncing here');
    });

    testWidgets('the backup there can be ticked to sync too', (tester) async {
      await open(tester, syncing(emptyPolicy));
      expect(labelOf(tester, 'storage.in.gdrive'), 'Google Drive, Your backup is here · tick to sync too');
    });

    testWidgets('a cloud without a backup says it is connected', (tester) async {
      await open(tester, syncing(emptyPolicy), backup: null);
      expect(labelOf(tester, 'storage.in.gdrive'), 'Google Drive, Connected');
    });

    testWidgets('before sync is set up there, it has Connect', (tester) async {
      await open(tester, notSetUp, backup: null);
      expect(byId('storage.in.gdrive.connect'), findsOneWidget);
    });

    testWidgets('no cloud can be ticked for a kind that cannot sync yet', (tester) async {
      await open(tester, syncing(careForAll), kind: 'meds');
      expect(labelOf(tester, 'storage.in.gdrive'), 'Google Drive, Can’t sync yet');
    });

    testWidgets('a kind that cannot sync yet has no Save', (tester) async {
      await open(tester, syncing(careForAll), kind: 'meds');
      expect(byId('ownSync.save'), findsNothing);
    });
  });

  group('changing it', () {
    testWidgets('ticking says "Will sync"', (tester) async {
      await open(tester, syncing(emptyPolicy));
      await tick(tester);
      expect(labelOf(tester, 'storage.in.gdrive'), 'Google Drive, Will sync');
    });

    testWidgets('Save & sync turns the kind on for everyone', (tester) async {
      final screen = await open(tester, syncing(emptyPolicy));
      await tick(tester);
      await save(tester);
      expect(screen.sync.asked, ['choose on care for all']);
    });

    testWidgets('for the people picked it is their own choice', (tester) async {
      final screen = await open(tester, syncing(emptyPolicy), people: ['test-self', 'test-child']);
      await tick(tester);
      await save(tester);
      expect(screen.sync.asked, ['choose on care for self+test-child']);
    });

    testWidgets('unticking warns that the copy is deleted', (tester) async {
      await open(tester, syncing(careForAll));
      await tick(tester);
      expect(find.textContaining('The copy in Google Drive will be deleted.'), findsOneWidget);
    });

    testWidgets('unticking the only cloud offers "Keep on this device only"', (tester) async {
      await open(tester, syncing(careForAll));
      await tick(tester);
      expect(find.text('Keep on this device only'), findsOneWidget);
    });

    testWidgets('and it turns the kind off', (tester) async {
      final screen = await open(tester, syncing(careForAll));
      await tick(tester);
      await save(tester);
      expect(screen.sync.asked, ['choose off care for all']);
    });

    testWidgets('with nothing changed it is "Sync now"', (tester) async {
      final screen = await open(tester, syncing(careForAll));
      await save(tester);
      expect(screen.sync.asked, ['sync now']);
    });

    testWidgets('with nothing chosen the button says why it rests', (tester) async {
      await open(tester, syncing(emptyPolicy));
      expect(tester.getSemantics(byId('ownSync.save')).hint, 'Tick a cloud first');
    });

    testWidgets('what went wrong is said', (tester) async {
      final screen = await open(tester, syncing(careForAll));
      screen.sync.fails = const SyncOfflineException();
      await save(tester);
      expect(find.text('No internet connection. Nothing was changed.'), findsOneWidget);
    });

    testWidgets('"Use the same as all profiles" removes the own choice', (tester) async {
      final screen = await open(
        tester,
        syncing(careForAll.ownFor('test-child', SyncKind.care, isOn: false)),
        people: ['test-child'],
      );
      await tapId(tester, 'ownSync.same');
      expect(screen.sync.asked, ['same care for test-child']);
    });

    testWidgets('it asks about an adult first', (tester) async {
      final screen = await open(tester, syncing(careForAll), people: ['test-adult']);
      await tapId(tester, 'ownSync.same');
      await tapId(tester, 'ownSync.answer.agree');
      expect(screen.sync.asked, ['agree test-adult false', 'same care for test-adult']);
    });

    testWidgets('and leaves them out without agreement', (tester) async {
      final screen = await open(tester, syncing(careForAll), people: ['test-adult']);
      await tapId(tester, 'ownSync.same');
      await tapId(tester, 'ownSync.cancel');
      expect(screen.sync.asked, isEmpty);
    });

    testWidgets('it is not offered to someone who follows', (tester) async {
      await open(tester, syncing(careForAll), people: ['test-child']);
      expect(byId('ownSync.same'), findsNothing);
    });

    group('when the people differ', () {
      final mixed = syncing(careForAll.ownFor('test-child', SyncKind.care, isOn: false));
      const both = ['test-self', 'test-child'];

      testWidgets('it is something to save', (tester) async {
        await open(tester, mixed, people: both);
        expect(find.text('Save & sync'), findsOneWidget);
      });

      testWidgets('saving makes them the same', (tester) async {
        final screen = await open(tester, mixed, people: both);
        await save(tester);
        expect(screen.sync.asked, ['choose on care for self+test-child']);
      });
    });

    testWidgets('people who differ are said to become the same', (tester) async {
      await open(
        tester,
        syncing(careForAll.ownFor('test-child', SyncKind.care, isOn: false)),
        people: ['test-self', 'test-child'],
      );
      expect(
        find.text(
          'This changes Care team for You and Testkid. Their current choices differ, and will become the same.',
        ),
        findsOneWidget,
      );
    });

    testWidgets('an adult is asked about first', (tester) async {
      final screen = await open(tester, syncing(emptyPolicy), people: ['test-adult']);
      await tick(tester);
      await save(tester);
      await tapId(tester, 'ownSync.answer.agree');
      expect(screen.sync.asked, ['agree test-adult false', 'choose on care for test-adult']);
    });

    testWidgets('and nothing changes for them without agreement', (tester) async {
      final screen = await open(tester, syncing(emptyPolicy), people: ['test-adult']);
      await tick(tester);
      await save(tester);
      await tapId(tester, 'ownSync.cancel');
      expect(screen.sync.asked, isEmpty);
    });
  });

  group('moving to iCloud', () {
    final before = syncing(careForAll, inICloud: emptyPolicy);
    const move = OwnSyncMove(
      kinds: {SyncKind.care},
      profiles: {},
      from: {drive: 'set'},
      to: {icloud: 'icloud-set'},
    );

    Future<void> change(WidgetTester tester) async {
      await tapId(tester, 'storage.in.icloud');
      await tick(tester);
    }

    testWidgets('says that Drive keeps its copy until iCloud has it', variant: onIPhone, (tester) async {
      await open(tester, before);
      await change(tester);
      expect(find.textContaining('When it is all there, the copy in Google Drive will be deleted.'), findsOneWidget);
    });

    testWidgets('asks for both at once', variant: onIPhone, (tester) async {
      final screen = await open(tester, before);
      await change(tester);
      await save(tester);
      expect(screen.sync.asked, ['choose icloud on, off care for all']);
    });

    testWidgets('Drive says what it waits for', variant: onIPhone, (tester) async {
      await open(tester, syncing(careForAll, inICloud: careForAll, moves: [move]));
      expect(labelOf(tester, 'storage.in.gdrive'), 'Google Drive, Will be removed once it is all in iCloud');
    });

    testWidgets('and is no longer ticked', variant: onIPhone, (tester) async {
      await open(tester, syncing(careForAll, inICloud: careForAll, moves: [move]));
      expect(tester.getSemantics(byId('storage.in.gdrive')), isSemantics(hasCheckedState: true, isChecked: false));
    });

    testWidgets('ticking it again keeps it', variant: onIPhone, (tester) async {
      final screen = await open(tester, syncing(careForAll, inICloud: careForAll, moves: [move]));
      await tick(tester);
      await save(tester);
      expect(screen.sync.asked, ['choose on care for all']);
    });
  });

  group('while it runs', () {
    final running = syncing(
      careForAll,
      runningIn: drive,
      progress: const SyncProgress(step: SyncStep.sending, done: 200, total: 1000),
    );

    testWidgets('it says what it does and how far it is', (tester) async {
      await open(tester, running);
      expect(find.text('200 of 1000'), findsOneWidget);
    });

    testWidgets('what Stop stops is spoken', (tester) async {
      await open(tester, running);
      expect(labelOf(tester, 'ownSync.stop'), 'Stop syncing for now');
    });

    testWidgets('it can be stopped', (tester) async {
      final screen = await open(tester, running);
      await tapId(tester, 'ownSync.stop');
      expect(screen.sync.asked, ['stop']);
    });

    testWidgets('and carries on when asked', (tester) async {
      final screen = await open(tester, syncing(careForAll, isStopped: true));
      await tapId(tester, 'ownSync.carryOn');
      expect(screen.sync.asked, ['sync now']);
    });
  });
}
