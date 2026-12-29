import 'dart:async';

import 'package:app/balsm_app/own_sync/own_sync.dart';
import 'package:app/balsm_app/own_sync/ui/own_sync_setup_sheet.dart';
import 'package:app/balsm_app/storage_target.dart';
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
    StorageTarget cloud = drive,
    void Function(RecordingSync sync)? prepare,
  }) async {
    final screen = await SyncScreen.pump(
      tester,
      sync,
      backup: backup,
      hasPassword: hasPassword,
      prepare: prepare,
      home: (s) => Opener((context) => showOwnSyncSetUp(context, s, cloud)),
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
    expect(find.text('No internet. Nothing was changed.'), findsOneWidget);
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
      await open(
        tester,
        prepare: (sync) => sync.found = (copy: null, isMine: false, hasOthers: true, isUnfinished: false),
      );
      expect(find.textContaining('Another Balsm account syncs here too.'), findsOneWidget);
    });

    testWidgets('that another phone did not finish is said', (tester) async {
      await open(
        tester,
        prepare: (sync) => sync.found = (copy: null, isMine: false, hasOthers: false, isUnfinished: true),
      );
      expect(find.textContaining('Your other phone began to turn on sync here, but did not finish.'), findsOneWidget);
    });

    testWidgets('after a stop it says that changes made since are sent', (tester) async {
      await open(
        tester,
        sync: OwnSync(isAllowed: true, isReady: true, profileIds: notSetUp.profileIds, hasStopped: true),
      );
      expect(find.textContaining('Sync was on here before.'), findsOneWidget);
    });
  });

  group('iCloud', () {
    Future<SyncScreen> openICloud(WidgetTester tester, [void Function(RecordingSync sync)? prepare]) =>
        open(tester, cloud: icloud, backup: null, hasPassword: false, prepare: prepare);

    FoundCopy withoutPassword(SyncSetHeader header) =>
        FoundCopy(setId: 'set', account: 'account', madeAt: DateTime(2026, 3), header: header);

    testWidgets('says that Apple cannot read it', variant: onIPhone, (tester) async {
      await openICloud(tester);
      expect(find.textContaining('Apple and Balsm can’t read it.'), findsOneWidget);
    });

    testWidgets('never says that Keychain is on', variant: onIPhone, (tester) async {
      await openICloud(tester);
      expect(find.textContaining('which Balsm can’t check, or a code from this one.'), findsOneWidget);
    });

    testWidgets('can go without a password', variant: onIPhone, (tester) async {
      final screen = await openICloud(tester);
      await tapId(tester, 'ownSync.agree');
      await tapId(tester, 'ownSync.noPassword');
      expect(screen.sync.asked, ['connect', 'turn on without password']);
    });

    testWidgets('but not without the consent', variant: onIPhone, (tester) async {
      await openICloud(tester);
      expect(tester.getSemantics(byId('ownSync.noPassword')).hint, 'Tick that you agree first');
    });

    testWidgets("uses the backup's password when there is one", variant: onIPhone, (tester) async {
      await open(tester, cloud: icloud);
      expect(byId('ownSync.noPassword'), findsNothing);
    });

    testWidgets('Google Drive always needs a password', (tester) async {
      await open(tester, backup: null, hasPassword: false);
      expect(byId('ownSync.noPassword'), findsNothing);
    });

    group('beside Google Drive', () {
      Future<SyncScreen> second(WidgetTester tester) =>
          open(tester, sync: syncing(careForAll), cloud: icloud, backup: null, hasPassword: false);

      testWidgets('says that the password will open both', variant: onIPhone, (tester) async {
        await second(tester);
        expect(find.textContaining('will also open what you already sync'), findsOneWidget);
      });

      testWidgets('and makes it so', variant: onIPhone, (tester) async {
        final screen = await second(tester);
        await tapId(tester, 'ownSync.agree');
        await tapId(tester, 'ownSync.turnOn');
        await tester.enterText(find.byType(EditableText).first, 'invented-password');
        await tester.enterText(find.byType(EditableText).last, 'invented-password');
        await tapId(tester, 'backup.passwordSaved');
        await tapId(tester, 'backup.passwordSave');
        expect(screen.sync.asked, ['connect', 'turn on', 'new password']);
      });

      testWidgets('without a password the other one stays', variant: onIPhone, (tester) async {
        final screen = await second(tester);
        await tapId(tester, 'ownSync.agree');
        await tapId(tester, 'ownSync.noPassword');
        expect(screen.sync.asked, ['connect', 'turn on without password']);
      });
    });

    testWidgets('signed out, it says where to look', variant: onIPhone, (tester) async {
      await openICloud(tester, (sync) => sync.fails = const SyncSignedOutException());
      expect(find.textContaining('This iPhone is signed out of iCloud'), findsOneWidget);
    });

    group('with a copy that has no password and whose key is not here', () {
      late SyncSetHeader locked;
      setUpAll(() async => locked = await SyncSetHeader.create(SyncKeys.generate(), ownerTag: 'me'));
      void found(RecordingSync sync) =>
          sync.found = (copy: withoutPassword(locked), isMine: true, hasOthers: false, isUnfinished: false);

      testWidgets('asks for none', variant: onIPhone, (tester) async {
        await openICloud(tester, found);
        expect(byId('ownSync.password'), findsNothing);
      });

      testWidgets('says what brings the key', variant: onIPhone, (tester) async {
        await openICloud(tester, found);
        expect(find.textContaining('It opens by itself when iCloud Keychain is on, on both iPhones.'), findsOneWidget);
      });

      testWidgets('can be tried again', variant: onIPhone, (tester) async {
        final screen = await openICloud(tester, found);
        await tapId(tester, 'ownSync.retry');
        expect(screen.sync.asked, ['connect', 'connect']);
      });

      testWidgets('can be left for a new one', variant: onIPhone, (tester) async {
        await openICloud(tester, found);
        await tapId(tester, 'ownSync.notMine');
        expect(byId('ownSync.turnOn'), findsOneWidget);
      });

      group("that may be somebody else's", () {
        void maybe(RecordingSync sync) =>
            sync.found = (copy: withoutPassword(locked), isMine: false, hasOthers: true, isUnfinished: false);

        testWidgets('says that only a code opens it', variant: onIPhone, (tester) async {
          await openICloud(tester, maybe);
          expect(find.text('This data has no password. To open it, scan a code from the iPhone that syncs.'), findsOne);
        });

        testWidgets('offers no second try, which would bring nothing', variant: onIPhone, (tester) async {
          await openICloud(tester, maybe);
          expect(byId('ownSync.retry'), findsNothing);
        });
      });
    });
  });

  group('joining', () {
    void Function(RecordingSync) copy({bool isMine = true, bool isReadable = true}) => (sync) => sync
      ..found = (
        copy:
            FoundCopy(setId: 'set', account: 'account', madeAt: DateTime(2026, 3), header: isReadable ? header : null),
        isMine: isMine,
        hasOthers: false,
        isUnfinished: false,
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
