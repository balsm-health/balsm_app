import 'package:app/balsm_app/own_sync/own_sync.dart';
import 'package:app/balsm_app/screens/storage_sheet.dart';
import 'package:app/balsm_app/storage_target.dart';
import 'package:app/balsm_app/widgets/data_loc_pill.dart';
import 'package:app/balsm_app/widgets/profiles_data.dart';
import 'package:core/core.dart';
import 'package:core/own_sync.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../support/app_fonts.dart';
import '../support/sync_screen.dart';

/// The ways into sync: the row in Storage & sync, a cloud's page, the storage
/// sheet and the pill on a screen.
void main() {
  setUpAll(loadSolidFonts);

  final own = syncing(careForAll.ownFor('test-child', SyncKind.care, isOn: false));

  Widget page(Widget child) => Scaffold(
        backgroundColor: AppColors.cream50,
        body: SingleChildScrollView(padding: const EdgeInsetsDirectional.all(20), child: child),
      );

  group('the row in Storage & sync', () {
    testWidgets('names what it is for, and how many have their own sync', (tester) async {
      await SyncScreen.pump(tester, own, home: (_) => page(const ProfilesDataSection()));
      expect(
        tester.getSemantics(byId('storage.profilesData')).label,
        allOf(startsWith('Profiles and data to back up and sync, '), contains('1 with its own sync')),
      );
    });

    testWidgets('opens the choices', (tester) async {
      await SyncScreen.pump(tester, own, home: (_) => page(const ProfilesDataSection()));
      await tapId(tester, 'storage.profilesData');
      expect(byId('ownSync.for.all'), findsOneWidget);
    });
  });

  group("a cloud's page", () {
    Future<SyncScreen> open(WidgetTester tester, OwnSync sync) async {
      final screen = await SyncScreen.pump(
        tester,
        sync,
        home: (_) => Opener(
          (context) => Navigator.of(context).push(
            MaterialPageRoute<void>(builder: (_) => page(const ProfilesDataSection.onCloud(BackupTarget.drive))),
          ),
        ),
      );
      await tapId(tester, 'open');
      return screen;
    }

    testWidgets('the row says where it is changed', (tester) async {
      await open(tester, own);
      expect(tester.getSemantics(byId('storage.profilesData')).label, endsWith('change it in Storage & cloud'));
    });

    testWidgets('it goes back and opens the choices', (tester) async {
      await open(tester, own);
      await tapId(tester, 'storage.profilesData');
      expect(byId('ownSync.for.all'), findsOneWidget);
    });

    testWidgets("has sync's own part", (tester) async {
      await open(tester, own);
      expect(byId('ownSync.disconnect'), findsOneWidget);
    });
  });

  group('the storage sheet', () {
    Future<SyncScreen> open(WidgetTester tester, OwnSync sync, {BackupTarget? backup = BackupTarget.drive}) async {
      final screen = await SyncScreen.pump(tester, sync, backup: backup, home: (_) => const Opener(showStorageSync));
      await tapId(tester, 'open');
      return screen;
    }

    testWidgets('on an iPhone each cloud can be connected', variant: onIPhone, (tester) async {
      await open(tester, notSetUp, backup: null);
      expect(find.text('Connect'), findsNWidgets(2));
    });

    testWidgets('on Android only Google Drive', (tester) async {
      await open(tester, notSetUp, backup: null);
      expect(find.text('Connect'), findsOneWidget);
    });

    testWidgets('Connect is for sync, as the texts around it say', (tester) async {
      await open(tester, notSetUp, backup: null);
      await tapId(tester, 'ownSync.connect.gdrive');
      expect(byId('ownSync.agree'), findsOneWidget);
    });

    testWidgets('a backup has a row that says so', (tester) async {
      await open(tester, notSetUp, backup: null);
      expect(find.text('Back up to Google Drive'), findsOneWidget);
    });

    testWidgets('with the backup there, sync has a row that says so', (tester) async {
      await open(tester, notSetUp);
      expect(find.text('Sync with Google Drive'), findsOneWidget);
    });

    testWidgets('and stopping the backup, too', (tester) async {
      await open(tester, notSetUp);
      expect(find.text('Turn off backup'), findsOneWidget);
    });

    testWidgets('a cloud that cannot sync is not called connected', (tester) async {
      await open(tester, syncing(careForAll, state: OwnSyncState.otherAccount), backup: null);
      expect(find.textContaining('Connected'), findsNothing);
    });

    testWidgets('and does not look connected', (tester) async {
      await open(tester, syncing(careForAll, state: OwnSyncState.otherAccount), backup: null);
      expect(
        find.byWidgetPredicate(
          (w) => w is Text && w.style?.color == AppColors.danger && (w.data ?? '').startsWith('Signed in to another'),
        ),
        findsOneWidget,
      );
    });

    testWidgets('at large text Connect starts where the name does', (tester) async {
      await SyncScreen.pump(tester, notSetUp, backup: null, textScale: 2, home: (_) => const Opener(showStorageSync));
      await tapId(tester, 'open');
      expect(
        tester.getTopLeft(find.descendant(of: byId('ownSync.connect.gdrive'), matching: find.byType(Pressable))).dx,
        tester.getTopLeft(find.text('Google Drive').last).dx,
      );
    });

    testWidgets('has it with the accounts', (tester) async {
      await open(tester, own);
      expect(byId('ownSync.disconnect'), findsOneWidget);
    });

    testWidgets('one card is true for backup and sync', (tester) async {
      await open(tester, own);
      expect(find.textContaining('Sync: Connected · 1 category · Synced 5 min ago'), findsOneWidget);
    });

    testWidgets('a cloud that only syncs is not called unconnected', (tester) async {
      await open(tester, own, backup: null);
      expect(find.text('Connected · 1 category · Synced 5 min ago'), findsOneWidget);
    });

    testWidgets('backing up there is still offered', (tester) async {
      await open(tester, own, backup: null);
      expect(find.text('Back up to Google Drive'), findsOneWidget);
    });

    testWidgets('has "Sync all" beside "Your data"', (tester) async {
      await open(tester, own);
      await tapId(tester, 'ownSync.all');
      expect(find.textContaining('Applies to Vitals and readings'), findsOneWidget);
    });

    testWidgets('says inside the sheet what went wrong', (tester) async {
      final screen = await open(tester, own);
      screen.sync.fails = const SyncOfflineException();
      await tapId(tester, 'ownSync.now');
      expect(find.text('No internet connection. Nothing was changed.').hitTestable(), findsOneWidget);
    });
  });

  group('the pill on a screen', () {
    Future<void> pump(WidgetTester tester, OwnSync sync, [DataCategory kind = DataCategory.care]) => SyncScreen.pump(
          tester,
          sync,
          home: (_) => page(Center(child: DataLocPill(category: kind))),
        );

    testWidgets('names the cloud once all is there', (tester) async {
      await pump(tester, syncing(careForAll));
      expect(find.text('Google Drive'), findsOneWidget);
    });

    testWidgets('says what it waits for otherwise', (tester) async {
      await pump(tester, syncing(careForAll, state: OwnSyncState.needsPassword));
      expect(find.text('Enter your password to sync'), findsOneWidget);
    });

    testWidgets('is about the backup for a kind that does not sync', (tester) async {
      await pump(tester, syncing(careForAll), DataCategory.meds);
      expect(find.text('Google Drive'), findsNothing);
    });

    testWidgets("opens the kind's editor", (tester) async {
      await pump(tester, syncing(careForAll));
      await tester.tap(find.byType(DataLocPill));
      await SyncScreen.settle(tester);
      expect(byId('storage.in.gdrive'), findsOneWidget);
    });

    for (final (name, guideline) in [
      ('contrast', textContrastGuideline),
      ('Android tap targets', androidTapTargetGuideline),
      ('iOS tap targets', iOSTapTargetGuideline),
      ('labelled tap targets', labeledTapTargetGuideline),
    ]) {
      testWidgets(name, (tester) async {
        final handle = tester.ensureSemantics();
        await pump(tester, syncing(careForAll));
        await expectLater(tester, meetsGuideline(guideline));
        handle.dispose();
      });
    }
  });
}
