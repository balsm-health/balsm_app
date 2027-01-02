import 'package:app/balsm_app/kit.dart' show RoundBtn;
import 'package:app/balsm_app/own_sync/own_sync.dart';
import 'package:app/balsm_app/own_sync/own_sync_files.dart';
import 'package:app/balsm_app/own_sync/ui/own_sync_data_sheet.dart';
import 'package:app/balsm_app/own_sync/ui/own_sync_file_note.dart';
import 'package:app/balsm_app/screens/prescriptions_screen.dart';
import 'package:app/balsm_app/screens/records_detail.dart';
import 'package:app/balsm_app/screens/records_screen.dart';
import 'package:app/balsm_app/widgets/attachment_thumb.dart';
import 'package:app/balsm_app/widgets/storage_locations.dart';
import 'package:app/balsm_app/widgets/vault_file_viewer.dart';
import 'package:core/core.dart';
import 'package:core/own_sync.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:prescriptions/prescriptions.dart';
import 'package:records/records.dart';

import '../support/sync_screen.dart';

/// What is said of a record's file while it is on its way. Invented data.
void main() {
  const user = UserId.value('test-user');
  final day = DateTime(2026, 5, 3);
  RecordDocument record({String? path = 'owner/page.pdf.enc'}) => RecordDocument(
        id: const RecordDocumentId.value('x'),
        userId: user,
        type: RecordType.lab,
        title: 'Invented Test',
        takenAt: day,
        createdAt: day,
        fileType: 'PDF',
        filePath: path,
      );
  Prescription prescription({String? path}) => Prescription(
        id: const PrescriptionId.value('x'),
        userId: user,
        clinician: 'Invented Doctor',
        title: 'Invented Prescription',
        attachmentPath: path,
        attachmentKind: 'pdf',
        source: 'self',
        issuedAt: day,
        createdAt: day,
      );

  final labs = syncing(emptyPolicy.all(SyncKind.labs).all(SyncKind.rx));
  Future<SyncScreen> show(
    WidgetTester tester,
    Widget screen,
    FileStanding? standing, {
    List<RecordDocument> records = const [],
    OwnSync? sync,
    Set<String> reached = const {'gdrive'},
    BackupTarget? backup,
    SyncStatus? status,
  }) async {
    final shown = await SyncScreen.pump(
      tester,
      sync ?? labs,
      backup: backup,
      status: status,
      home: (_) => Material(child: screen),
      overrides: [
        fileStandingProvider.overrideWith((ref, path) => standing),
        recordCloudsProvider.overrideWith((_) => {'x': reached}),
        recordListProvider.overrideWith((ref) => Stream.value(records)),
        recordDocumentProvider.overrideWith((ref, id) => const Stream.empty()),
      ],
    );
    // A file is read from the disk.
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 20)));
    await SyncScreen.settle(tester);
    return shown;
  }

  Finder viewButton(SyncScreen screen) =>
      find.byWidgetPredicate((w) => w is PButton && w.label == screen.s.strings.records.rec_view);

  Finder deleteButton(SyncScreen screen) =>
      find.byWidgetPredicate((w) => w is RoundBtn && w.semanticLabel == screen.s.strings.common.a11y_delete);

  group('where a record is kept', () {
    const places = 'Synced';
    for (final (name, screen, taps) in <(String, Widget, List<String>)>[
      ('its own page', RecordDetailScreen(record: record()), const []),
      ('its storage sheet', Opener((c) => showManageRecordStorage(c, record: record())), const ['open']),
    ]) {
      Future<void> open(WidgetTester tester, OwnSync sync) async {
        await show(tester, screen, null, sync: sync);
        await Future.forEach(taps, (id) => tapId(tester, id));
      }

      testWidgets('names the cloud it syncs to: $name', (tester) async {
        await open(tester, labs);
        expect(find.text(places), findsOneWidget);
      });

      testWidgets('is not only this phone then: $name', (tester) async {
        await open(tester, labs);
        expect(find.text('Only on this device'), findsNothing);
      });

      testWidgets('is said as before when its kind does not sync: $name', (tester) async {
        await open(tester, syncing(careForAll));
        expect(find.text('Only on this device'), findsOneWidget);
      });

      testWidgets('is said as before while sync is switched off: $name', (tester) async {
        await open(tester, syncing(emptyPolicy.all(SyncKind.labs), isAllowed: false));
        expect(find.text('Only on this device'), findsOneWidget);
      });
    }

    testWidgets('its sheet does not say that clouds come later', (tester) async {
      await show(tester, Opener((c) => showManageRecordStorage(c, record: record())), null);
      await tapId(tester, 'open');
      expect(find.textContaining('coming later'), findsNothing);
    });

    testWidgets('the list has the mark of the cloud', (tester) async {
      await show(tester, const RecordsScreen(), null, records: [record()]);
      expect(tester.widget<LocIcons>(find.byType(LocIcons)).targets, [drive]);
    });

    testWidgets('and of the phone beside it', (tester) async {
      await show(tester, const RecordsScreen(), null, records: [record()]);
      expect(tester.widget<LocIcons>(find.byType(LocIcons)).hasDevice, isTrue);
    });

    testWidgets('a record that is not there yet has the mark of the phone only', (tester) async {
      await show(tester, const RecordsScreen(), null, records: [record()], reached: const {});
      expect(tester.widget<LocIcons>(find.byType(LocIcons)).targets, isEmpty);
    });

    testWidgets('and its page does not name the cloud', (tester) async {
      await show(tester, RecordDetailScreen(record: record()), null, reached: const {});
      expect(find.text(places), findsNothing);
    });

    for (final (what, reached, made, words) in [
      ('a backup and sync', const {'gdrive'}, DateTime(2026, 6), 'Backed up and synced'),
      ('a backup', const <String>{}, DateTime(2026, 6), 'Backed up'),
      ('a backup from before it', const <String>{}, DateTime(2026, 4), 'Only on this device'),
    ]) {
      testWidgets('$what is said as: $words', (tester) async {
        await show(
          tester,
          RecordDetailScreen(record: record()),
          null,
          reached: reached,
          backup: BackupTarget.drive,
          status: SyncStatus(state: SyncState.synced, lastSyncedAt: made),
        );
        expect(find.text(words), findsOneWidget);
      });
    }

    testWidgets('the box is one button that says it all', (tester) async {
      await show(tester, RecordDetailScreen(record: record()), null);
      expect(
        tester.getSemantics(byId('record.place')),
        isSemantics(isButton: true, label: 'Synced\nManage storage\nOn this device, Google Drive'),
      );
    });

    testWidgets('the place is spoken', (tester) async {
      await show(tester, const RecordsScreen(), null, records: [record()], reached: const {});
      expect(find.bySemanticsLabel(RegExp('On this device')), findsOneWidget);
    });

    testWidgets('and of the phone when its kind does not sync', (tester) async {
      await show(tester, const RecordsScreen(), null, records: [record()], sync: syncing(careForAll));
      expect(tester.widget<LocIcons>(find.byType(LocIcons)).targets, isEmpty);
    });
  });

  group('a record', () {
    for (final standing in FileStanding.values) {
      testWidgets('says where its file is: ${standing.name}', (tester) async {
        final screen = await show(tester, RecordDetailScreen(record: record()), standing);
        expect(find.textContaining(standing.words(screen.s)), findsOneWidget);
      });
    }

    for (final standing in FileStanding.values.where((f) => !f.isHere)) {
      testWidgets('cannot be opened without it: ${standing.name}', (tester) async {
        final screen = await show(tester, RecordDetailScreen(record: record()), standing);
        expect(tester.widget<PButton>(viewButton(screen)).onTap, isNull);
      });
    }

    for (final standing in FileStanding.values.where((f) => f.isHere)) {
      testWidgets('opens as always: ${standing.name}', (tester) async {
        final screen = await show(tester, RecordDetailScreen(record: record()), standing);
        expect(tester.widget<PButton>(viewButton(screen)).onTap, isNotNull);
      });
    }

    testWidgets('that came without its file says so', (tester) async {
      final screen = await show(tester, RecordDetailScreen(record: record(path: null)), null);
      expect(find.text(screen.s.strings.own_sync.file_away), findsOneWidget);
    });

    testWidgets('whose file is here and in the cloud says nothing', (tester) async {
      await show(tester, RecordDetailScreen(record: record()), null);
      expect(find.byType(OwnSyncNote), findsNothing);
    });

    testWidgets('that is deleted warns about the other phones', (tester) async {
      final screen = await show(tester, Opener((c) => showManageRecordStorage(c, record: record())), null);
      await tapId(tester, 'open');
      await tester.tap(find.text(screen.s.strings.storage.store_delete_rec));
      await SyncScreen.settle(tester);
      expect(find.textContaining('It also goes from your other phones'), findsOneWidget);
    });

    testWidgets('deleted with others from the list warns too', (tester) async {
      final screen = await show(tester, const RecordsScreen(), null, records: [record()]);
      await tester.longPress(find.text('Invented Test'));
      await SyncScreen.settle(tester);
      await tester.tap(deleteButton(screen));
      await SyncScreen.settle(tester);
      expect(find.textContaining('other phones'), findsOneWidget);
    });
  });

  group('a prescription', () {
    testWidgets('that came without its file says so', (tester) async {
      final screen = await show(tester, PrescriptionDetailScreen(rx: prescription()), null);
      expect(find.text(screen.s.strings.own_sync.file_away), findsOneWidget);
    });

    testWidgets('that is deleted warns about the other phones', (tester) async {
      final screen = await show(tester, PrescriptionDetailScreen(rx: prescription()), null);
      await tester.tap(deleteButton(screen));
      await SyncScreen.settle(tester);
      expect(find.textContaining('It also goes from your other phones'), findsOneWidget);
    });

    testWidgets('whose file is away has nothing to open', (tester) async {
      await show(
        tester,
        PrescriptionDetailScreen(rx: prescription(path: 'owner/page.pdf.enc')),
        FileStanding.notHereYet,
      );
      expect(find.bySemanticsLabel(RegExp('not on this phone yet')), findsOneWidget);
    });
  });

  testWidgets('the viewer says why it has nothing to show', (tester) async {
    final screen = await show(
      tester,
      const VaultFileViewer(paths: ['owner/page.pdf.enc']),
      FileStanding.damaged,
    );
    expect(find.text(screen.s.strings.own_sync.file_damaged), findsOneWidget);
  });

  group('with sync off, a file that is not here', () {
    const off = OwnSync(isAllowed: true, isReady: true);
    for (final (name, screen) in [
      ('a record', RecordDetailScreen(record: record(path: null))),
      ('a prescription', PrescriptionDetailScreen(rx: prescription())),
    ]) {
      testWidgets('is said not to be on this phone: $name', (tester) async {
        final shown = await show(tester, screen, null, sync: off);
        expect(find.text(shown.s.strings.own_sync.file_not_here), findsOneWidget);
      });

      testWidgets('is not said to come: $name', (tester) async {
        await show(tester, screen, null, sync: off);
        expect(find.textContaining('when it syncs'), findsNothing);
      });
    }
  });

  group('one of several files', () {
    const paths = ['owner/a.jpg.enc', 'owner/b.pdf.enc', 'owner/c.jpg.enc'];
    Future<void> strip(WidgetTester tester, Map<String, FileStanding> standings) => SyncScreen.pump(
          tester,
          labs,
          home: (_) => const Material(child: VaultAttachmentGallery(paths: paths)),
          overrides: [fileStandingProvider.overrideWith((ref, path) => standings[path])],
        );

    testWidgets('that is not here is named by its number', (tester) async {
      await strip(tester, {paths[1]: FileStanding.notHereYet});
      expect(find.textContaining('File 2 of 3 is not on this phone yet'), findsOneWidget);
    });

    testWidgets('and two are', (tester) async {
      await strip(tester, {paths[1]: FileStanding.notHereYet, paths[2]: FileStanding.notHereYet});
      expect(find.textContaining('Files 2, 3 of 3 are not on this phone yet'), findsOneWidget);
    });

    testWidgets('has the sign on its tile, a PDF too', (tester) async {
      await strip(tester, {paths[1]: FileStanding.damaged});
      expect(
        find.descendant(
          of: find.byWidgetPredicate((w) => w is VaultAttachmentThumb && w.path == paths[1]),
          matching: find.byIcon(FileStanding.damaged.icon),
        ),
        findsOneWidget,
      );
    });

    testWidgets('is spoken on its tile', (tester) async {
      await strip(tester, {paths[1]: FileStanding.notHereYet});
      expect(find.bySemanticsLabel(RegExp('2 of 3.*This file is not on this phone yet')), findsOneWidget);
    });

    testWidgets('that is too large is named by its number', (tester) async {
      await strip(tester, {paths[2]: FileStanding.tooLarge});
      expect(find.textContaining('File 3 of 3: Too large to sync (over 25 MB)'), findsOneWidget);
    });
  });

  group('turning a kind on', () {
    Future<void> open(WidgetTester tester, {required int fileBytes}) async {
      await SyncScreen.pump(
        tester,
        syncing(careForAll),
        fileBytes: fileBytes,
        home: (s) => Opener((context) => showOwnSyncData(context, s)),
      );
      await tapId(tester, 'open');
      await tapId(tester, 'storage.category.labs');
    }

    testWidgets('says first how much its files are', (tester) async {
      await open(tester, fileBytes: 3 * 1024 * 1024);
      expect(find.text('Files that sync from this phone: 3.0 MB'), findsOneWidget);
    });

    testWidgets('and turning it off, that other phones get no more of them', (tester) async {
      await SyncScreen.pump(
        tester,
        syncing(emptyPolicy.all(SyncKind.labs)),
        fileBytes: 1024,
        home: (s) => Opener((context) => showOwnSyncData(context, s)),
      );
      await tapId(tester, 'open');
      await tapId(tester, 'storage.category.labs');
      await tapId(tester, 'storage.in.gdrive');
      expect(find.textContaining('Sync all phones first'), findsOneWidget);
    });

    testWidgets('says nothing of files when there are none', (tester) async {
      await open(tester, fileBytes: 0);
      expect(find.textContaining('Files that sync'), findsNothing);
    });
  });
}
