import 'dart:async';

import 'package:app/balsm_app/own_sync/own_sync.dart';
import 'package:app/balsm_app/own_sync/ui/own_sync_setup_sheet.dart';
import 'package:core/core.dart';
import 'package:core/own_sync.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/sync_screen.dart';

/// Turning sync on, and joining the copy of the other phone.
void main() {
  late SyncSetHeader header;

  setUpAll(() async {
    header = await SyncSetHeader.create(SyncKeys.generate(), ownerTag: 'me', password: 'invented-password');
  });

  Future<SyncScreen> open(
    WidgetTester tester, {
    OwnSync sync = notSetUp,
    BackupTarget? backup = BackupTarget.drive,
    bool hasPassword = true,
    void Function(RecordingSync sync)? prepare,
  }) async {
    final screen = await SyncScreen.pump(
      tester,
      sync,
      backup: backup,
      hasPassword: hasPassword,
      prepare: prepare,
      home: (s) => Opener((context) => showOwnSyncSetUp(context, s, drive)),
    );
    await tapId(tester, 'open');
    return screen;
  }

  Finder field() => find.descendant(of: byId('ownSync.password'), matching: find.byType(EditableText));

  testWidgets('access is asked for before anything else', (tester) async {
    final screen = await open(tester);
    expect(screen.sync.asked, ['connect']);
  });

  testWidgets('a patient who says no to access is told that nothing changed', (tester) async {
    await open(tester, prepare: (sync) => sync.allowsAccess = false);
    expect(find.textContaining('Nothing was changed.'), findsOneWidget);
  });

  testWidgets('being offline is said', (tester) async {
    await open(tester, prepare: (sync) => sync.fails = const SyncOfflineException());
    expect(find.text('No internet connection. Nothing was changed.'), findsOneWidget);
  });

  group('turning on', () {
    testWidgets('says that nothing syncs until something is chosen', (tester) async {
      await open(tester);
      expect(find.text('Nothing syncs until you choose'), findsOneWidget);
    });

    testWidgets('waits for the consent', (tester) async {
      await open(tester);
      expect(tester.getSemantics(byId('ownSync.turnOn')).hint, 'Tick that you agree first');
    });

    testWidgets("asks for the backup's password when there is one", (tester) async {
      await open(tester);
      expect(byId('ownSync.password'), findsOneWidget);
    });

    testWidgets('and waits for it', (tester) async {
      await open(tester);
      await tapId(tester, 'ownSync.agree');
      expect(tester.getSemantics(byId('ownSync.turnOn')).hint, 'Enter your password first');
    });

    testWidgets('without a backup, a password is chosen next', (tester) async {
      await open(tester, backup: null, hasPassword: false);
      await tapId(tester, 'ownSync.agree');
      await tapId(tester, 'ownSync.turnOn');
      expect(byId('backup.passwordConfirm'), findsOneWidget);
    });

    testWidgets('leaving the password turns nothing on', (tester) async {
      final screen = await open(tester, backup: null, hasPassword: false);
      await tapId(tester, 'ownSync.agree');
      await tapId(tester, 'ownSync.turnOn');
      await tapId(tester, 'backup.passwordCancel');
      expect(screen.sync.asked, ['connect']);
    });

    testWidgets('with a password it is turned on', (tester) async {
      final screen = await open(tester, backup: null, hasPassword: false);
      await tapId(tester, 'ownSync.agree');
      await tapId(tester, 'ownSync.turnOn');
      await tester.enterText(find.byType(EditableText).first, 'invented-password');
      await tester.enterText(find.byType(EditableText).last, 'invented-password');
      await tapId(tester, 'backup.passwordSaved');
      await tapId(tester, 'backup.passwordSave');
      expect(screen.sync.asked, ['connect', 'turn on']);
    });

    testWidgets('mobile data can be allowed', (tester) async {
      final screen = await open(tester);
      await tapId(tester, 'ownSync.mobileData');
      expect(screen.s.backup.cellular, isTrue);
    });

    testWidgets('another account in the same cloud is mentioned', (tester) async {
      await open(tester, prepare: (sync) => sync.found = (copy: null, isMine: false, hasOthers: true));
      expect(find.textContaining('Another Balsm account syncs here too.'), findsOneWidget);
    });

    testWidgets('after a stop it says that changes made since are sent', (tester) async {
      await open(
        tester,
        sync: OwnSync(isAllowed: true, isReady: true, profileIds: notSetUp.profileIds, hasStopped: true),
      );
      expect(find.textContaining('Sync was on here before.'), findsOneWidget);
    });
  });

  group('joining', () {
    void Function(RecordingSync) copy({bool isMine = true, bool isReadable = true}) => (sync) => sync
      ..found = (
        copy:
            FoundCopy(setId: 'set', account: 'account', madeAt: DateTime(2026, 3), header: isReadable ? header : null),
        isMine: isMine,
        hasOthers: false,
      )
      ..whatHappens = const JoinPreview(
        kinds: {SyncKind.care},
        arriving: {SyncKind.care: 3},
        leaving: {SyncKind.medical: 1},
      );

    Future<void> unlock(WidgetTester tester, String password) async {
      await tester.enterText(field(), password);
      await tester.pump();
      // The key is stretched on another isolate, in real time.
      await tester.runAsync(() async {
        await tester.tap(byId('ownSync.open'));
        await Future<void>.delayed(const Duration(seconds: 3));
      });
      await SyncScreen.settle(tester);
    }

    testWidgets("the patient's own copy is recognised", (tester) async {
      await open(tester, prepare: copy());
      expect(find.textContaining('has Balsm data that you sync'), findsOneWidget);
    });

    testWidgets('one that may not be theirs is not called theirs', (tester) async {
      await open(tester, prepare: copy(isMine: false));
      expect(find.text('Synced data was found'), findsOneWidget);
    });

    testWidgets('the day it was started has no time', (tester) async {
      await open(tester, prepare: copy());
      expect(find.textContaining('started Mar 1, 2026.'), findsOneWidget);
    });

    group('when what is there cannot be read', () {
      void unread(RecordingSync sync) {
        copy()(sync);
        sync.whatHappens = null;
      }

      testWidgets('it says so', (tester) async {
        await open(tester, prepare: unread);
        await unlock(tester, 'invented-password');
        expect(find.textContaining('Balsm could not read what your other phone chose.'), findsOneWidget);
      });

      testWidgets('it cannot be joined', (tester) async {
        await open(tester, prepare: unread);
        await unlock(tester, 'invented-password');
        expect(byId('ownSync.join'), findsNothing);
      });

      testWidgets('it can be tried again', (tester) async {
        final screen = await open(tester, prepare: unread);
        await unlock(tester, 'invented-password');
        copy()(screen.sync);
        await tapId(tester, 'ownSync.retry');
        expect(find.text('Care team: 3 items come to this phone'), findsOneWidget);
      });
    });

    testWidgets('while it joins the sheet stays open', (tester) async {
      final screen = await open(tester, prepare: copy());
      await unlock(tester, 'invented-password');
      await tapId(tester, 'ownSync.agree');
      screen.sync.holds = Completer();
      await tapId(tester, 'ownSync.join');
      await tester.binding.handlePopRoute();
      await SyncScreen.settle(tester);
      expect(find.text('Keep this open until it is done.'), findsOneWidget);
    });

    testWidgets('one that may be theirs is asked about', (tester) async {
      await open(tester, prepare: copy(isMine: false));
      expect(find.textContaining('Is it yours?'), findsOneWidget);
    });

    testWidgets('if it is not, they start their own', (tester) async {
      await open(tester, prepare: copy(isMine: false));
      await tapId(tester, 'ownSync.notMine');
      expect(byId('ownSync.turnOn'), findsOneWidget);
    });

    testWidgets('a copy of a newer Balsm cannot be joined', (tester) async {
      await open(tester, prepare: copy(isReadable: false));
      expect(find.textContaining('Update Balsm here first.'), findsOneWidget);
    });

    testWidgets('a wrong password is said', (tester) async {
      await open(tester, prepare: copy());
      await unlock(tester, 'another-password');
      expect(find.text('That password isn’t right. Try again.'), findsOneWidget);
    });

    testWidgets('the right one shows what arrives', (tester) async {
      await open(tester, prepare: copy());
      await unlock(tester, 'invented-password');
      expect(find.text('Care team: 3 items come to this phone'), findsOneWidget);
    });

    testWidgets('and what is sent', (tester) async {
      await open(tester, prepare: copy());
      await unlock(tester, 'invented-password');
      expect(
        find.text('Conditions, allergies and emergency card: 1 item goes to your other phones'),
        findsOneWidget,
      );
    });

    testWidgets('then it can be joined', (tester) async {
      final screen = await open(tester, prepare: copy());
      await unlock(tester, 'invented-password');
      await tapId(tester, 'ownSync.agree');
      await tapId(tester, 'ownSync.join');
      expect(screen.sync.asked, ['connect', 'join']);
    });
  });
}
