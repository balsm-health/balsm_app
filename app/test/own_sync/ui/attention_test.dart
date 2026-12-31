import 'package:app/balsm_app/own_sync/own_sync.dart';
import 'package:app/balsm_app/own_sync/own_sync_controller.dart';
import 'package:app/balsm_app/own_sync/ui/own_sync_attention.dart';
import 'package:app/balsm_app/own_sync/ui/own_sync_cloud_section.dart';
import 'package:app/balsm_app/own_sync/ui/own_sync_now.dart';
import 'package:app/balsm_app/own_sync/ui/own_sync_review_card.dart';
import 'package:core/core.dart';
import 'package:core/own_sync.dart';
import 'package:family/family.dart';
import 'package:flutter/rendering.dart' show RenderParagraph;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../support/sync_reviews.dart';
import '../support/sync_screen.dart';

/// What waits for an answer, and the cloud's own part.
void main() {
  Future<SyncScreen> attention(WidgetTester tester, OwnSync sync, {bool isOnMobileData = false}) => SyncScreen.pump(
        tester,
        sync,
        isOnMobileData: isOnMobileData,
        home: (s) => Scaffold(body: SingleChildScrollView(child: OwnSyncAttention(s: s))),
      );

  Future<SyncScreen> cloud(WidgetTester tester, OwnSync sync) => SyncScreen.pump(
        tester,
        sync,
        home: (s) => Scaffold(body: SingleChildScrollView(child: OwnSyncCloudSection(s: s, cloud: drive))),
      );

  testWidgets('nothing is shown while all is well', (tester) async {
    await attention(tester, syncing(careForAll));
    expect(find.byType(Text), findsNothing);
  });

  group('"Sync now" on mobile data that is not allowed', () {
    Future<SyncScreen> ask(WidgetTester tester) async {
      final screen = await SyncScreen.pump(
        tester,
        syncing(careForAll),
        isOnMobileData: true,
        home: (s) => Scaffold(
          body: Consumer(
            builder: (context, ref, _) => Semantics(
              identifier: 'now',
              container: true,
              child: TextButton(onPressed: () => syncNowAsking(context, ref, s), child: const Text('now')),
            ),
          ),
        ),
      );
      await tapId(tester, 'now');
      return screen;
    }

    testWidgets('asks first', (tester) async {
      final screen = await ask(tester);
      expect(screen.sync.asked, isEmpty);
    });

    testWidgets('says that syncing uses it', (tester) async {
      await ask(tester);
      expect(find.textContaining('Syncing now uses mobile data'), findsOneWidget);
    });

    for (final (answer, asked) in [
      ('backup.mobileOnce', 'sync now'),
      ('backup.mobileAlways', 'sync now'),
      ('backup.mobileWait', 'sync on Wi-Fi'),
    ]) {
      testWidgets('then does what was answered: $answer', (tester) async {
        final screen = await ask(tester);
        await tapId(tester, answer);
        expect(screen.sync.asked, [asked]);
      });
    }

    testWidgets('"Always" turns the switch on', (tester) async {
      final screen = await ask(tester);
      await tapId(tester, 'backup.mobileAlways');
      expect(screen.s.backup.cellular, isTrue);
    });

    testWidgets('asks from a card, too', (tester) async {
      final screen = await attention(
        tester,
        syncing(careForAll, state: OwnSyncState.notAnswering),
        isOnMobileData: true,
      );
      await tapId(tester, 'ownSync.card.notAnswering.retry');
      expect(screen.sync.asked, isEmpty);
    });
  });

  group('a full phone', () {
    final full = syncing(careForAll, state: OwnSyncState.phoneFull);

    testWidgets('is told what to do', (tester) async {
      await attention(tester, full);
      expect(find.textContaining('Free some space on this phone'), findsOneWidget);
    });

    testWidgets('can try again', (tester) async {
      final screen = await attention(tester, full);
      await tapId(tester, 'ownSync.card.phoneFull.retry');
      expect(screen.sync.asked, ['sync now']);
    });
  });

  group('what could not be stored', () {
    testWidgets('is named, with its kind', (tester) async {
      await attention(
        tester,
        syncing(
          careForAll,
          setAside: [
            setAside('a', values: const {'name': 'Invented Pollen'}),
          ],
        ),
      );
      expect(find.textContaining('Medical profile: Invented Pollen'), findsOneWidget);
    });

    testWidgets('is counted after the first five', (tester) async {
      await attention(
        tester,
        syncing(careForAll, setAside: List.generate(8, (i) => setAside('$i', values: {'name': 'Invented $i'}))),
      );
      expect(find.textContaining('and 3 more'), findsOneWidget);
    });

    testWidgets('is said to need an update when only a newer Balsm knows it', (tester) async {
      await attention(tester, syncing(careForAll, setAside: [setAside('a', needsNewerApp: true)]));
      expect(find.text('Needs a newer Balsm'), findsOneWidget);
    });

    testWidgets('is not said to need one when that is not why', (tester) async {
      await attention(tester, syncing(careForAll, setAside: [setAside('a')]));
      expect(find.text('Needs a newer Balsm'), findsNothing);
    });
  });

  testWidgets('a missing password can be entered', (tester) async {
    await attention(tester, syncing(careForAll, state: OwnSyncState.needsPassword));
    await tapId(tester, 'ownSync.card.password.open');
    expect(byId('ownSync.password'), findsOneWidget);
  });

  testWidgets('signed out, access is asked for and sync goes on', (tester) async {
    final screen = await attention(tester, syncing(careForAll, state: OwnSyncState.signedOut));
    await tapId(tester, 'ownSync.card.signedOut.connect');
    expect(screen.sync.asked, ['connect', 'sync now']);
  });

  group('in another account of the cloud', () {
    testWidgets('it says that nothing is sent or deleted', (tester) async {
      await attention(tester, syncing(careForAll, state: OwnSyncState.otherAccount));
      expect(find.textContaining('Nothing is sent or deleted until you switch back.'), findsOneWidget);
    });

    testWidgets('the account can be chosen again', (tester) async {
      final screen = await attention(tester, syncing(careForAll, state: OwnSyncState.otherAccount));
      await tapId(tester, 'ownSync.card.otherAccount.choose');
      expect(screen.sync.asked, ['choose account', 'sync now']);
    });
  });

  testWidgets('a copy without a password does not call the one typed wrong', (tester) async {
    final header = await tester.runAsync(() => SyncSetHeader.create(SyncKeys.generate(), ownerTag: 'me'));
    final screen = await attention(tester, syncing(careForAll, state: OwnSyncState.needsPassword));
    screen.sync.inUse = FoundCopy(setId: 'set', account: 'account', madeAt: DateTime(2026, 3), header: header);
    await tapId(tester, 'ownSync.card.password.open');
    await tester.enterText(find.byType(EditableText), 'invented-password');
    await tester.pump();
    await tapId(tester, 'ownSync.open');
    expect(find.textContaining('This data has no password.'), findsOneWidget);
  });

  group('iCloud, whose account is chosen in Settings', () {
    OwnSync icloudOnly(OwnSyncState state) => OwnSync(
          isAllowed: true,
          isReady: true,
          clouds: {
            icloud: OwnSyncCloud(setId: 'set', policy: careForAll, result: SyncRunResult(state: state)),
          },
        );

    testWidgets('signed out, it says where to look', variant: onIPhone, (tester) async {
      await attention(tester, icloudOnly(OwnSyncState.signedOut));
      expect(find.textContaining('Check it in Settings, then try again.'), findsOneWidget);
    });

    testWidgets('not answering, it says that iOS may want a password', variant: onIPhone, (tester) async {
      await attention(tester, icloudOnly(OwnSyncState.notAnswering));
      expect(find.textContaining('may want the password of your Apple Account.'), findsOneWidget);
    });

    testWidgets('and does not say that the copy is gone', variant: onIPhone, (tester) async {
      await attention(tester, icloudOnly(OwnSyncState.notAnswering));
      expect(find.textContaining('gone'), findsNothing);
    });

    testWidgets('and can be tried again', variant: onIPhone, (tester) async {
      final screen = await attention(tester, icloudOnly(OwnSyncState.notAnswering));
      await tapId(tester, 'ownSync.card.notAnswering.retry');
      expect(screen.sync.asked, ['sync now']);
    });

    testWidgets('in another account, too', variant: onIPhone, (tester) async {
      await attention(tester, icloudOnly(OwnSyncState.otherAccount));
      expect(find.textContaining('until you switch back in the iPhone’s Settings.'), findsOneWidget);
    });

    testWidgets('what goes wrong names iCloud', variant: onIPhone, (tester) async {
      final screen = await attention(tester, icloudOnly(OwnSyncState.otherAccount));
      screen.sync.fails = const SyncOtherAccountException();
      await tapId(tester, 'ownSync.card.otherAccount.choose');
      expect(find.text('This phone is signed in to another iCloud account. Nothing was changed.'), findsOneWidget);
    });
  });

  group('a copy that is not in this account, from before the account was kept,', () {
    final lost = syncing(careForAll, state: OwnSyncState.notFoundHere);

    testWidgets('may be in another account or deleted', (tester) async {
      await attention(tester, lost);
      expect(find.textContaining('It may be in another account, or it was deleted.'), findsOneWidget);
    });

    for (final (answer, asked) in [
      ('choose', ['choose account', 'sync now']),
      ('stop', ['stop here']),
    ]) {
      testWidgets('answer: $answer', (tester) async {
        final screen = await attention(tester, lost);
        await tapId(tester, 'ownSync.card.notFound.$answer');
        expect(screen.sync.asked, asked);
      });
    }

    testWidgets('starting again does not say that it is deleted', (tester) async {
      await attention(tester, lost);
      await tapId(tester, 'ownSync.card.notFound.again');
      expect(find.textContaining('If the old one is in another account, it stays there.'), findsOneWidget);
    });
  });

  group('a copy that an earlier installation was to delete', () {
    const OwnSyncCopy old = (cloud: drive, setId: 'old', account: 'account');
    final left = syncing(careForAll, leftBehind: [old], mayDelete: {'old'});
    const only = OwnSync(isAllowed: true, isReady: true, leftBehind: [old]);

    testWidgets('may be the only one: it is not offered for deletion', (tester) async {
      await attention(tester, only);
      expect(byId('ownSync.card.left.old.delete'), findsNothing);
    });

    testWidgets('nor when a new, empty one was started', (tester) async {
      await attention(tester, syncing(careForAll, leftBehind: [old]));
      expect(byId('ownSync.card.left.old.delete'), findsNothing);
    });

    testWidgets('it says what comes first', (tester) async {
      await attention(tester, only);
      expect(find.textContaining('it may be the only good copy.'), findsOneWidget);
    });

    testWidgets('and can be looked into', (tester) async {
      await attention(tester, only);
      await tapId(tester, 'ownSync.card.left.old.look');
      expect(find.text('Sync with Google Drive'), findsOneWidget);
    });

    testWidgets('is asked about', (tester) async {
      await attention(tester, left);
      expect(find.textContaining('An old synced copy may still be in Google Drive'), findsOneWidget);
    });

    for (final (answer, deletes) in [('keep', false), ('delete', true)]) {
      testWidgets('answer: $answer', (tester) async {
        final screen = await attention(tester, left);
        await tapId(tester, 'ownSync.card.left.old.$answer');
        expect(screen.sync.asked, ['left behind, deletes $deletes']);
      });
    }
  });

  testWidgets('a copy that is gone is not made again unasked', (tester) async {
    await attention(tester, syncing(careForAll, state: OwnSyncState.copyGone));
    await tapId(tester, 'ownSync.card.gone.again');
    expect(byId('ownSync.answer.again'), findsOneWidget);
  });

  group('starting again', () {
    Future<void> confirm(WidgetTester tester) async {
      await tapId(tester, 'ownSync.answer.again');
      await tester.enterText(find.byType(EditableText).first, 'invented-password');
      await tester.enterText(find.byType(EditableText).last, 'invented-password');
      await tapId(tester, 'backup.passwordSaved');
      await tapId(tester, 'backup.passwordSave');
    }

    testWidgets('with a new key keeps that key on this device', (tester) async {
      final screen = await cloud(tester, syncing(careForAll));
      await tapId(tester, 'ownSync.newKey');
      await confirm(tester);
      expect(screen.sync.keyStaysHere, isTrue);
    });

    testWidgets('with a new key says that it is for this cloud', (tester) async {
      await cloud(tester, syncing(careForAll));
      await tapId(tester, 'ownSync.newKey');
      expect(find.textContaining('new synced copy in this cloud'), findsOneWidget);
    });

    testWidgets('because the copy is gone leaves the key to the other devices', (tester) async {
      final screen = await attention(tester, syncing(careForAll, state: OwnSyncState.copyGone));
      await tapId(tester, 'ownSync.card.gone.again');
      await confirm(tester);
      expect(screen.sync.keyStaysHere, isFalse);
    });

    testWidgets('because the copy is gone promises nothing of a lost device', (tester) async {
      await attention(tester, syncing(careForAll, state: OwnSyncState.copyGone));
      await tapId(tester, 'ownSync.card.gone.again');
      expect(find.textContaining('A lost'), findsNothing);
    });
  });

  testWidgets('sync can be turned off when the copy is gone', (tester) async {
    final screen = await attention(tester, syncing(careForAll, state: OwnSyncState.copyGone));
    await tapId(tester, 'ownSync.card.gone.stop');
    expect(screen.sync.asked, ['stop here']);
  });

  testWidgets('after two accounts became one, sync carries on when asked', (tester) async {
    final screen = await attention(tester, syncing(careForAll, state: OwnSyncState.pausedAccount));
    await tapId(tester, 'ownSync.card.account.carryOn');
    expect(screen.sync.asked, ['carry on']);
  });

  group('"Were these deleted on purpose?"', () {
    final paused = syncing(careForAll, paused: [(kind: 'care', profile: 'test-child', missing: 12)]);

    testWidgets('says how many, of what and whose', (tester) async {
      await attention(tester, paused);
      expect(find.textContaining('12 items are gone from Care team (Testkid)'), findsOneWidget);
    });

    for (final (answer, asked) in [('bringBack', 'on purpose false'), ('delete', 'on purpose true')]) {
      testWidgets('answer: $answer', (tester) async {
        final screen = await attention(tester, paused);
        await tapId(tester, 'ownSync.card.paused.care.test-child.$answer');
        expect(screen.sync.asked, [asked]);
      });
    }
  });

  group('"Same person?"', () {
    final unknown = syncing(
      careForAll,
      unknownProfiles: const [
        UnknownProfile(id: 'cloud-x', card: {'display_name': 'Invented Person'}),
      ],
    );

    testWidgets('can be someone on this phone', (tester) async {
      final screen = await attention(tester, unknown);
      await tapId(tester, 'ownSync.card.same.cloud-x.test-child');
      expect(screen.sync.asked, ['same person cloud-x test-child']);
    });

    testWidgets('or someone new', (tester) async {
      final screen = await attention(tester, unknown);
      await tapId(tester, 'ownSync.card.same.cloud-x.new');
      expect(screen.sync.asked, ['same person cloud-x null']);
    });

    group('with twenty profiles', () {
      final many = List.generate(
        20,
        (i) => FamilyMember(
          id: HealthProfileId.value('many-$i'),
          kind: ProfileKind.dependent,
          displayName: 'Testnamewithaverylongfirstpartindeedsoitwraps$i Sample',
          dateOfBirth: DateTime(DateTime.now().year - 5),
        ),
      );
      Future<void> show(WidgetTester tester) => SyncScreen.pump(
            tester,
            unknown,
            others: many,
            home: (s) => Scaffold(body: SingleChildScrollView(child: OwnSyncAttention(s: s))),
          );

      testWidgets('none is hidden in a list that scrolls on its own', (tester) async {
        await show(tester);
        expect(
          find.descendant(of: byId('ownSync.card.same.cloud-x.people'), matching: find.byType(Scrollable)),
          findsNothing,
        );
      });

      testWidgets('it says how many there are', (tester) async {
        await show(tester);
        // The twenty, a child and an adult.
        expect(find.text('Family profiles on this phone: 22'), findsOneWidget);
      });

      testWidgets('a long name wraps', (tester) async {
        await show(tester);
        expect(
          tester.renderObject<RenderParagraph>(find.textContaining('soitwraps0', findRichText: true)).didExceedMaxLines,
          isFalse,
        );
      });

      testWidgets('and takes more than one line', (tester) async {
        await show(tester);
        expect(tester.getSize(byId('ownSync.card.same.cloud-x.many-0')).height, greaterThan(48));
      });
    });

    testWidgets('a profile that already syncs as another person is refused in words', (tester) async {
      final screen = await attention(tester, unknown);
      screen.sync.fails = const OwnSyncProfileInUseException();
      await tapId(tester, 'ownSync.card.same.cloud-x.test-child');
      expect(find.textContaining('already syncs as another person'), findsOneWidget);
    });
  });

  group('"Changed on two phones"', () {
    testWidgets('something deleted on one and changed on the other can be kept', (tester) async {
      final screen = await attention(tester, syncing(careForAll, reviews: [deletedReview]));
      await tapId(tester, 'ownSync.card.review.x.keep');
      expect(screen.sync.asked, ['keep true']);
    });

    testWidgets('or deleted', (tester) async {
      final screen = await attention(tester, syncing(careForAll, reviews: [deletedReview]));
      await tapId(tester, 'ownSync.card.review.x.delete');
      expect(screen.sync.asked, ['keep false']);
    });

    testWidgets('of two versions the patient picks one', (tester) async {
      final screen = await attention(tester, syncing(careForAll, reviews: [differingReview]));
      await tapId(tester, 'ownSync.card.review.x.1');
      expect(screen.sync.asked, ['use severe']);
    });

    testWidgets('one item can be asked about under two kinds', (tester) async {
      await attention(tester, syncing(careForAll, reviews: [differingReview, inAnotherKind]));
      expect(find.byType(OwnSyncReviewCard), findsNWidgets(2));
    });

    group('an answer to what changed meanwhile', () {
      Future<SyncScreen> answer(WidgetTester tester, SyncReview asked, String id, {SyncReview? now}) async {
        final screen = await attention(tester, syncing(careForAll, reviews: [asked]));
        screen.sync
          ..fails = const OwnSyncChangedMeanwhileException()
          ..becomes = syncing(careForAll, reviews: [now ?? asked]);
        await tapId(tester, 'ownSync.card.review.x.$id');
        return screen;
      }

      testWidgets('is said not to count', (tester) async {
        await answer(tester, differingReview, '1');
        expect(find.textContaining('your answer wasn’t saved'), findsOneWidget);
      });

      testWidgets('for something deleted, too', (tester) async {
        await answer(tester, deletedReview, 'delete');
        expect(find.textContaining('your answer wasn’t saved'), findsOneWidget);
      });

      testWidgets('is said aloud', (tester) async {
        await answer(tester, differingReview, '1');
        expect(
          tester.widget<LiveMessage>(find.byType(LiveMessage)).message,
          contains('your answer wasn’t saved'),
        );
      });

      testWidgets('and the question shows what there is now', (tester) async {
        await answer(tester, differingReview, '1', now: laterReview);
        expect(find.text('Moderate'), findsOneWidget);
      });

      testWidgets('which can be answered', (tester) async {
        final screen = await answer(tester, differingReview, '1', now: laterReview);
        screen.sync.fails = null;
        await tapId(tester, 'ownSync.card.review.x.1');
        expect(screen.sync.asked.last, 'use moderate');
      });
    });

    testWidgets('a stored value is shown in words', (tester) async {
      await attention(tester, syncing(careForAll, reviews: [differingReview]));
      expect(find.text('Severe'), findsOneWidget);
    });

    testWidgets('and what it is about is named', (tester) async {
      await attention(tester, syncing(careForAll, reviews: [differingReview]));
      expect(find.textContaining('Severity:'), findsOneWidget);
    });

    testWidgets('whose it is is said', (tester) async {
      await attention(tester, syncing(careForAll, reviews: [birthReview]));
      expect(find.textContaining('Testkid’s details'), findsOneWidget);
    });

    testWidgets("the patient's own item says so", (tester) async {
      await attention(tester, syncing(careForAll, reviews: [differingReview]));
      expect(find.textContaining('(You)'), findsOneWidget);
    });

    testWidgets('an item without a name says of what kind it is', (tester) async {
      await attention(tester, syncing(careForAll, reviews: [differingReview]));
      expect(find.textContaining('An item in Medical profile'), findsOneWidget);
    });

    testWidgets('a date of birth is a day, without a time', (tester) async {
      await attention(tester, syncing(careForAll, reviews: [birthReview]));
      expect(find.text('Feb 3, 2020'), findsOneWidget);
    });

    group("the account's gender", () {
      testWidgets('is asked about as one of your details', (tester) async {
        await attention(tester, syncing(careForAll, reviews: [genderReview]));
        expect(find.textContaining('Your details'), findsOneWidget);
      });

      testWidgets('is named', (tester) async {
        await attention(tester, syncing(careForAll, reviews: [genderReview]));
        expect(find.textContaining('Gender:'), findsOneWidget);
      });

      testWidgets('is answered in words', (tester) async {
        await attention(tester, syncing(careForAll, reviews: [genderReview]));
        expect(find.text('Female'), findsOneWidget);
      });
    });

    testWidgets('the version in use is marked', (tester) async {
      await attention(tester, syncing(careForAll, reviews: [differingReview]));
      expect(find.textContaining('in use now'), findsOneWidget);
    });
  });

  group("the cloud's part", () {
    testWidgets('says how many kinds sync there', (tester) async {
      await cloud(tester, syncing(careForAll));
      expect(find.text('Connected · 1 category · Synced 5 min ago'), findsOneWidget);
    });

    testWidgets('says when nothing does yet', (tester) async {
      await cloud(tester, syncing(emptyPolicy));
      expect(find.text('Connected · nothing synced yet'), findsOneWidget);
    });

    for (final (answer, asked) in [('here', 'stop here'), ('everywhere', 'delete copy')]) {
      testWidgets('Disconnect asks which is meant: $answer', (tester) async {
        final screen = await cloud(tester, syncing(careForAll));
        await tapId(tester, 'ownSync.disconnect');
        await tapId(tester, 'ownSync.answer.$answer');
        expect(screen.sync.asked, [asked]);
      });
    }

    for (final (answer, asked, said) in [
      ('here', 'stop here', '3 files are only in Google Drive. If you go on, this phone can’t get them any more. '),
      ('everywhere', 'delete copy', '3 files are only in Google Drive. If you go on, that copy is deleted. '),
    ]) {
      Future<SyncScreen> disconnect(WidgetTester tester) async {
        final screen = await cloud(tester, syncing(careForAll));
        screen.sync.onlyThere = const OwnSyncOnlyThereException(files: 3);
        await tapId(tester, 'ownSync.disconnect');
        await tapId(tester, 'ownSync.answer.$answer');
        return screen;
      }

      group('files that only the cloud has: $answer', () {
        testWidgets('are counted before anything is done', (tester) async {
          await disconnect(tester);
          expect(find.textContaining(said), findsOneWidget);
        });

        testWidgets('are lost only when that is accepted', (tester) async {
          final screen = await disconnect(tester);
          await tapId(tester, 'ownSync.answer.lose');
          expect(screen.sync.asked, ['$asked and lose files']);
        });

        testWidgets('stay when it is cancelled', (tester) async {
          final screen = await disconnect(tester);
          await tapId(tester, 'ownSync.cancel');
          expect(screen.sync.asked, isEmpty);
        });

        testWidgets('and then it is not said to be done', (tester) async {
          await disconnect(tester);
          await tapId(tester, 'ownSync.cancel');
          expect(find.textContaining(RegExp('Sync is off|was deleted')), findsNothing);
        });
      });
    }

    for (final (state, advised) in [
      (OwnSyncState.filesNotHere, findsOneWidget),
      (OwnSyncState.needsPassword, findsNothing),
      (OwnSyncState.appTooOld, findsNothing),
    ]) {
      testWidgets('"Sync now" is advised where it can help: ${state.name}', (tester) async {
        final screen = await cloud(tester, syncing(careForAll, state: state));
        screen.sync.onlyThere = const OwnSyncOnlyThereException(files: 1);
        await tapId(tester, 'ownSync.disconnect');
        await tapId(tester, 'ownSync.answer.everywhere');
        expect(find.textContaining('use “Sync now”'), advised);
      });
    }

    testWidgets('what could not be read is said, too', (tester) async {
      final screen = await cloud(tester, syncing(careForAll));
      screen.sync.onlyThere = const OwnSyncOnlyThereException(isAllRead: false);
      await tapId(tester, 'ownSync.disconnect');
      await tapId(tester, 'ownSync.answer.everywhere');
      expect(
        find.textContaining('Balsm could not read everything in Google Drive, so there may be more.'),
        findsOneWidget,
      );
    });

    testWidgets('Disconnect can be cancelled', (tester) async {
      final screen = await cloud(tester, syncing(careForAll));
      await tapId(tester, 'ownSync.disconnect');
      await tapId(tester, 'ownSync.cancel');
      expect(screen.sync.asked, isEmpty);
    });

    testWidgets('with the flag off only the copy can be deleted', (tester) async {
      await cloud(tester, syncing(careForAll, isAllowed: false));
      expect(byId('ownSync.disconnect'), findsNothing);
    });

    testWidgets('and it can', (tester) async {
      final screen = await cloud(tester, syncing(careForAll, isAllowed: false));
      await tapId(tester, 'ownSync.delete');
      await tapId(tester, 'ownSync.answer.everywhere');
      expect(screen.sync.asked, ['delete copy']);
    });

    testWidgets('with the flag off and no copy there is nothing', (tester) async {
      await cloud(tester, const OwnSync(isReady: true));
      expect(find.byType(Text), findsNothing);
    });

    for (final (answer, message) in [
      ('here', 'Sync is off on this phone'),
      ('everywhere', 'The synced copy was deleted'),
    ]) {
      testWidgets('and says that it is done: $answer', (tester) async {
        await cloud(tester, syncing(careForAll));
        await tapId(tester, 'ownSync.disconnect');
        await tapId(tester, 'ownSync.answer.$answer');
        expect(find.text(message), findsOneWidget);
      });
    }

    testWidgets('has no "Sync now": Balsm syncs by itself, and the choices have it', (tester) async {
      await cloud(tester, syncing(careForAll));
      expect(find.text('Sync now'), findsNothing);
    });

    testWidgets('says when it last synced', (tester) async {
      await cloud(tester, syncing(careForAll));
      expect(find.textContaining('Synced 5 min ago'), findsOneWidget);
    });

    testWidgets('no message is put on the page below', (tester) async {
      final screen = await cloud(tester, syncing(careForAll));
      screen.sync.fails = const SyncOfflineException();
      await tapId(tester, 'ownSync.disconnect');
      await tapId(tester, 'ownSync.answer.here');
      expect(find.byType(SnackBar), findsNothing);
    });

    testWidgets('what went wrong is said', (tester) async {
      final screen = await cloud(tester, syncing(careForAll));
      screen.sync.fails = const SyncOfflineException();
      await tapId(tester, 'ownSync.disconnect');
      await tapId(tester, 'ownSync.answer.here');
      expect(find.text('No internet. Nothing was changed.'), findsOneWidget);
    });
  });
}
