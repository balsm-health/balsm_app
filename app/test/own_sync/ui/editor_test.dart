import 'dart:async';

import 'package:app/balsm_app/own_sync/own_sync.dart';
import 'package:app/balsm_app/own_sync/own_sync_move.dart';
import 'package:app/balsm_app/own_sync/ui/own_sync_data_sheet.dart';
import 'package:app/balsm_app/own_sync/ui/own_sync_place_row.dart';
import 'package:app/balsm_app/screens/storage_sheet.dart';
import 'package:app/balsm_app/widgets/storage_sheet_parts.dart';
import 'package:core/core.dart';
import 'package:core/own_sync.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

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

    group('a copy that was joined and not read yet', () {
      final joined = syncing(emptyPolicy).copyWith(clouds: {drive: const OwnSyncCloud(setId: 'set')});

      testWidgets('says so', (tester) async {
        await open(tester, joined);
        expect(labelOf(tester, 'storage.in.gdrive'), 'Google Drive, Not synced yet');
      });

      testWidgets('cannot be ticked', (tester) async {
        await open(tester, joined);
        expect(tester.getSemantics(byId('storage.in.gdrive')), isSemantics(hasTapAction: false));
      });
    });

    group('a cloud that cannot sync', () {
      for (final (state, words) in [
        (OwnSyncState.signedOut, 'Signed out of Google Drive. Not syncing'),
        (OwnSyncState.otherAccount, 'Signed in to another Google Drive account. Not syncing'),
        (OwnSyncState.cloudFull, 'Google Drive is full. Not syncing'),
      ]) {
        testWidgets('says so: ${state.name}', (tester) async {
          await open(tester, syncing(careForAll, state: state));
          expect(labelOf(tester, 'storage.in.gdrive'), 'Google Drive, $words');
        });

        testWidgets('does not look as if it did: ${state.name}', (tester) async {
          await open(tester, syncing(careForAll, state: state));
          expect(
            tester
                .widget<OwnSyncPlaceRow>(find.byWidgetPredicate((w) => w is OwnSyncPlaceRow && w.place == drive))
                .isHeldUp,
            isTrue,
          );
        });

        testWidgets('says so when the kind is not chosen there: ${state.name}', (tester) async {
          await open(tester, syncing(emptyPolicy, state: state), backup: null);
          expect(labelOf(tester, 'storage.in.gdrive'), 'Google Drive, $words');
        });
      }

      testWidgets('keeps the tick: it is still chosen', (tester) async {
        await open(tester, syncing(careForAll, state: OwnSyncState.signedOut));
        expect(tester.getSemantics(byId('storage.in.gdrive')), isSemantics(hasCheckedState: true, isChecked: true));
      });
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

    testWidgets('no cloud can be ticked for appointments, which the app does not have', (tester) async {
      await open(tester, syncing(careForAll), kind: 'appts');
      expect(labelOf(tester, 'storage.in.gdrive'), 'Google Drive, Nothing to sync yet');
    });

    testWidgets('it says that there is nothing to sync', (tester) async {
      await open(tester, syncing(careForAll), kind: 'appts');
      expect(find.text('Nothing to sync yet'), findsWidgets);
    });

    testWidgets('and has no Save', (tester) async {
      await open(tester, syncing(careForAll), kind: 'appts');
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
      expect(find.text('Sync copy will be deleted'), findsOneWidget);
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
      expect(find.text('No internet. Nothing was changed.'), findsOneWidget);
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

      testWidgets('with nothing ticked there is nothing to save', (tester) async {
        await open(tester, mixed, people: both);
        expect(find.text('Save & sync'), findsNothing);
      });

      testWidgets('and it says how to make them the same', (tester) async {
        await open(tester, mixed, people: both);
        expect(find.text('Their choices differ. Tick a cloud to make them the same there.'), findsOneWidget);
      });

      testWidgets('ticking makes them the same', (tester) async {
        final screen = await open(tester, mixed, people: both);
        await tick(tester);
        await save(tester);
        expect(screen.sync.asked, ['choose on care for self+test-child']);
      });

      testWidgets('ticking three times leaves them as they were', (tester) async {
        await open(tester, mixed, people: both);
        await tick(tester);
        await tick(tester);
        await tick(tester);
        expect(find.text('Save & sync'), findsNothing);
      });

      group('in two clouds', () {
        final twoClouds = syncing(
          careForAll.ownFor('test-child', SyncKind.care, isOn: false),
          inICloud: emptyPolicy.ownFor('test-child', SyncKind.care, isOn: true),
        );

        testWidgets('only the cloud that was ticked is changed', variant: onIPhone, (tester) async {
          final screen = await open(tester, twoClouds, people: both);
          await tick(tester);
          await save(tester);
          expect(screen.sync.asked, ['choose on care for self+test-child']);
        });

        testWidgets('it is said first what happens, for whom and where', variant: onIPhone, (tester) async {
          await open(tester, twoClouds, people: both);
          await tick(tester);
          expect(
            find.text('Will sync for You and Testkid'),
            findsOneWidget,
          );
        });
      });
    });

    testWidgets('what will happen for everyone is said', (tester) async {
      await open(tester, syncing(emptyPolicy));
      await tick(tester);
      expect(
        find.text('Will sync'),
        findsOneWidget,
      );
    });

    testWidgets('and what will stop', (tester) async {
      await open(tester, syncing(careForAll), people: ['test-child']);
      await tick(tester);
      expect(find.text('Sync copy will be deleted for Testkid'), findsOneWidget);
    });

    group('the places are all as high', () {
      final both = syncing(careForAll, inICloud: careForAll);
      Set<double> heights(WidgetTester tester) => find
          .byType(OwnSyncPlaceRow)
          .evaluate()
          .map((e) => (e.renderObject! as RenderBox).size.height.roundToDouble())
          .toSet();

      testWidgets('when both sync', variant: onIPhone, (tester) async {
        await open(tester, both);
        expect(heights(tester), hasLength(1));
      });

      testWidgets('when one is moved to the other', variant: onIPhone, (tester) async {
        await open(tester, both);
        await tick(tester);
        expect(heights(tester), hasLength(1));
      });

      testWidgets('when one says what went wrong', variant: onIPhone, (tester) async {
        final screen = await open(tester, syncing(emptyPolicy, inICloud: emptyPolicy));
        screen.sync.fails = const SyncOfflineException();
        await tick(tester);
        await save(tester);
        expect(heights(tester), hasLength(1));
      });
    });

    group('nothing jumps while clouds are ticked', () {
      final oneCloud = syncing(emptyPolicy);
      final twoClouds = syncing(emptyPolicy, inICloud: emptyPolicy);
      double topOf(WidgetTester tester, String id) => tester.getTopLeft(byId(id)).dy;

      testWidgets('the button stays where it is', (tester) async {
        await open(tester, oneCloud);
        final before = topOf(tester, 'ownSync.save');
        await tick(tester);
        expect(topOf(tester, 'ownSync.save'), before);
      });

      testWidgets('nor with a second cloud', variant: onIPhone, (tester) async {
        await open(tester, twoClouds);
        final before = topOf(tester, 'ownSync.save');
        await tick(tester);
        await tapId(tester, 'storage.in.icloud');
        expect(topOf(tester, 'ownSync.save'), before);
      });

      testWidgets('the clouds stay where they are when a copy is to be deleted', (tester) async {
        await open(tester, syncing(careForAll));
        final before = topOf(tester, 'storage.in.gdrive');
        await tick(tester);
        expect(topOf(tester, 'storage.in.gdrive'), before);
      });

      testWidgets('the button stays when a copy is to be deleted', (tester) async {
        await open(tester, syncing(careForAll));
        final before = topOf(tester, 'ownSync.save');
        await tick(tester);
        expect(topOf(tester, 'ownSync.save'), before);
      });

      testWidgets('nor do the clouds at the end of the list, on a small phone', (tester) async {
        await open(tester, syncing(careForAll));
        tester.view.physicalSize = const Size(390, 560);
        await SyncScreen.settle(tester);
        await tick(tester);
        await tester.drag(find.byType(SingleChildScrollView).last, const Offset(0, -2000));
        await SyncScreen.settle(tester);
        final before = topOf(tester, 'storage.in.gdrive');
        tester
            .widget<OwnSyncPlaceRow>(find.byWidgetPredicate((w) => w is OwnSyncPlaceRow && w.place == drive))
            .onTick!();
        await SyncScreen.settle(tester);
        expect(topOf(tester, 'storage.in.gdrive'), before);
      });

      testWidgets('the sheet keeps its height between the list and a kind', (tester) async {
        await open(tester, oneCloud);
        final before = tester.getTopLeft(find.byType(StorageSheetChrome)).dy;
        await tapId(tester, 'ownSync.back');
        expect(tester.getTopLeft(find.byType(StorageSheetChrome)).dy, before);
      });
    });

    testWidgets('what went wrong is said by the cloud it is about', (tester) async {
      final screen = await open(tester, syncing(emptyPolicy), backup: null);
      screen.sync.fails = const SyncOfflineException();
      await tick(tester);
      await save(tester);
      expect(
        tester
            .widget<OwnSyncPlaceRow>(find.byWidgetPredicate((w) => w is OwnSyncPlaceRow && w.place == drive))
            .isHeldUp,
        isTrue,
      );
    });

    testWidgets('nothing is said to change before something is ticked', (tester) async {
      await open(tester, syncing(careForAll), people: ['test-self', 'test-child']);
      expect(find.textContaining('will'), findsNothing);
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

  group('the medical profile, in one cloud at a time', () {
    final inDrive = syncing(emptyPolicy.all(SyncKind.medical), inICloud: emptyPolicy);

    testWidgets('ticking the other cloud takes it off the first', variant: onIPhone, (tester) async {
      final screen = await open(tester, inDrive, kind: 'medical');
      await tapId(tester, 'storage.in.icloud');
      await save(tester);
      expect(screen.sync.asked, ['choose icloud on, off medical for all']);
    });

    testWidgets('a second tap leaves it as it was', variant: onIPhone, (tester) async {
      final screen = await open(tester, inDrive, kind: 'medical');
      await tapId(tester, 'storage.in.icloud');
      await tapId(tester, 'storage.in.icloud');
      expect((labelOf(tester, 'storage.in.gdrive'), screen.sync.asked.length), ('Google Drive, Syncing here', 0));
    });

    testWidgets('says what goes with it', variant: onIPhone, (tester) async {
      await open(tester, inDrive, kind: 'medical');
      expect(find.textContaining('to one cloud only'), findsOneWidget);
    });

    testWidgets('a cloud is one of a group, of which one is chosen', variant: onIPhone, (tester) async {
      await open(tester, inDrive, kind: 'medical');
      expect(tester.getSemantics(byId('storage.in.icloud')), isSemantics(isInMutuallyExclusiveGroup: true));
    });

    testWidgets('another kind says nothing of it', variant: onIPhone, (tester) async {
      await open(tester, syncing(careForAll, inICloud: emptyPolicy));
      expect(find.textContaining('to one cloud only'), findsNothing);
    });

    for (final guideline in [
      textContrastGuideline,
      androidTapTargetGuideline,
      iOSTapTargetGuideline,
      labeledTapTargetGuideline,
    ]) {
      testWidgets('is clear and easy to tap: ${guideline.description}', variant: onIPhone, (tester) async {
        await open(tester, inDrive, kind: 'medical');
        await expectLater(tester, meetsGuideline(guideline));
      });
    }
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
      expect(find.text('Deleted once all is in iCloud'), findsOneWidget);
    });

    testWidgets('asks for both at once', variant: onIPhone, (tester) async {
      final screen = await open(tester, before);
      await change(tester);
      await save(tester);
      expect(screen.sync.asked, ['choose icloud on, off care for all']);
    });

    testWidgets('Drive says what it waits for', variant: onIPhone, (tester) async {
      await open(tester, syncing(careForAll, inICloud: careForAll, moves: [move]));
      expect(labelOf(tester, 'storage.in.gdrive'), 'Google Drive, Deleted once all is in iCloud');
    });

    testWidgets('and is no longer ticked', variant: onIPhone, (tester) async {
      await open(tester, syncing(careForAll, inICloud: careForAll, moves: [move]));
      expect(tester.getSemantics(byId('storage.in.gdrive')), isSemantics(hasCheckedState: true, isChecked: false));
    });

    testWidgets('until then the header says that it syncs', variant: onIPhone, (tester) async {
      await open(tester, syncing(careForAll, inICloud: careForAll, moves: [move]), backup: null);
      expect(find.textContaining('Synced'), findsWidgets);
    });

    testWidgets('and so does the list', variant: onIPhone, (tester) async {
      await open(tester, syncing(careForAll, inICloud: careForAll, moves: [move]), backup: null);
      await tapId(tester, 'ownSync.back');
      expect(labelOf(tester, 'storage.category.care'), startsWith('Care team, Device + 2 clouds'));
    });

    testWidgets('ticking it again keeps it', variant: onIPhone, (tester) async {
      final screen = await open(tester, syncing(careForAll, inICloud: careForAll, moves: [move]));
      await tick(tester);
      await save(tester);
      expect(screen.sync.asked, ['choose on care for all']);
    });
  });

  group('closed while it saves', () {
    Future<(SyncScreen, Completer<void>)> saving(WidgetTester tester) async {
      final screen = await open(tester, syncing(emptyPolicy));
      final holds = screen.sync.holds = Completer<void>();
      await tick(tester);
      await save(tester);
      return (screen, holds);
    }

    Future<void> close(WidgetTester tester) async {
      await tester.tap(find.bySemanticsLabel('Close').last);
      await SyncScreen.settle(tester);
    }

    testWidgets('the sheet goes', (tester) async {
      await saving(tester);
      await close(tester);
      expect(byId('ownSync.save'), findsNothing);
    });

    testWidgets('it does not ask about a change that is being saved', (tester) async {
      await saving(tester);
      await close(tester);
      expect(find.text('Save your change?'), findsNothing);
    });

    testWidgets('the phone\u2019s own back goes to the list', (tester) async {
      await saving(tester);
      await tester.binding.handlePopRoute();
      await SyncScreen.settle(tester);
      expect(byId('storage.category.care'), findsOneWidget);
    });

    testWidgets('nothing is stopped', (tester) async {
      final (screen, holds) = await saving(tester);
      await close(tester);
      holds.complete();
      await SyncScreen.settle(tester);
      expect(screen.sync.asked, ['choose on care for all']);
    });

    testWidgets('a failure after that is told', (tester) async {
      final (screen, holds) = await saving(tester);
      await close(tester);
      screen.sync.fails = const SyncOfflineException();
      holds.complete();
      await SyncScreen.settle(tester);
      expect(find.text('Not finished: Care team'), findsOneWidget);
    });

    testWidgets('with the reason', (tester) async {
      final (screen, holds) = await saving(tester);
      await close(tester);
      screen.sync.fails = const SyncOfflineException();
      holds.complete();
      await SyncScreen.settle(tester);
      expect(find.text('No internet. Nothing was changed.'), findsOneWidget);
    });
  });

  group('while it runs', () {
    final running = syncing(
      careForAll,
      runningIn: drive,
      progress: const SyncProgress(step: SyncStep.sending, done: 200, total: 1000),
    );
    Future<void> openOnCloudPage(WidgetTester tester, OwnSync sync, {void Function(RecordingSync)? prepare}) async {
      await SyncScreen.pump(tester, sync, prepare: prepare, home: (_) => const Opener(showStorageSync));
      await tapId(tester, 'open');
    }

    testWidgets('the button says so', (tester) async {
      await open(tester, running);
      expect(find.text('Syncing…'), findsOneWidget);
    });

    testWidgets('a kind shows no progress bar, as in the design', (tester) async {
      await open(tester, running);
      expect(find.byType(LinearProgressIndicator), findsNothing);
    });

    testWidgets('nor does the list of kinds', (tester) async {
      await open(tester, running);
      await tapId(tester, 'ownSync.back');
      expect(find.byType(LinearProgressIndicator), findsNothing);
    });

    testWidgets('nor does Storage & cloud', (tester) async {
      await openOnCloudPage(tester, running);
      expect(find.byType(LinearProgressIndicator), findsNothing);
    });

    testWidgets('after a stop the button of a kind carries on too', (tester) async {
      final screen = await open(tester, syncing(careForAll, isStopped: true));
      await save(tester);
      expect(screen.sync.asked, ['sync now']);
    });
  });
}
