import 'package:app/balsm_app/kit.dart' show RoundBtn;
import 'package:app/balsm_app/own_sync/own_sync.dart';
import 'package:app/balsm_app/own_sync/own_sync_files.dart';
import 'package:app/balsm_app/own_sync/ui/own_sync_data_sheet.dart';
import 'package:app/balsm_app/own_sync/ui/own_sync_file_note.dart';
import 'package:app/balsm_app/screens/prescriptions_screen.dart';
import 'package:app/balsm_app/screens/records_detail.dart';
import 'package:app/balsm_app/screens/records_screen.dart';
import 'package:app/balsm_app/storage_target.dart';
import 'package:app/balsm_app/widgets/badges.dart';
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
  }) async {
    final shown = await SyncScreen.pump(
      tester,
      sync ?? labs,
      home: (_) => Material(child: screen),
      overrides: [
        fileStandingProvider.overrideWith((ref, path) => standing),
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
    const places = 'Device · backup and sync in Google Drive';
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
        expect(find.textContaining('Local only', findRichText: true), findsNothing);
      });

      testWidgets('is said as before when its kind does not sync: $name', (tester) async {
        await open(tester, syncing(careForAll));
        expect(find.textContaining('Local only', findRichText: true), findsOneWidget);
      });

      testWidgets('is said as before while sync is switched off: $name', (tester) async {
        await open(tester, syncing(emptyPolicy.all(SyncKind.labs), isAllowed: false));
        expect(find.textContaining('Local only', findRichText: true), findsOneWidget);
      });
    }

    testWidgets('its sheet does not say that clouds come later', (tester) async {
      await show(tester, Opener((c) => showManageRecordStorage(c, record: record())), null);
      await tapId(tester, 'open');
      expect(find.textContaining('coming later'), findsNothing);
    });

    testWidgets('the list has the mark of the cloud', (tester) async {
      await show(tester, const RecordsScreen(), null, records: [record()]);
      expect(tester.widget<StorageBadge>(find.byType(StorageBadge)).storage, drive);
    });

    testWidgets('and of the phone when its kind does not sync', (tester) async {
      await show(tester, const RecordsScreen(), null, records: [record()], sync: syncing(careForAll));
      expect(tester.widget<StorageBadge>(find.byType(StorageBadge)).storage, StorageTarget.local);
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

  group('turning a kind on', () {
    Future<void> open(WidgetTester tester, StorageUsage usage) async {
      await SyncScreen.pump(
        tester,
        syncing(careForAll),
        usage: usage,
        home: (s) => Opener((context) => showOwnSyncData(context, s)),
      );
      await tapId(tester, 'open');
      await tapId(tester, 'storage.category.labs');
    }

    testWidgets('says first how much its files are', (tester) async {
      await open(tester, const StorageUsage({UsageCategory.labTests: 3 * 1024 * 1024}));
      expect(find.text('Files on this phone: 3.0 MB. They sync too.'), findsOneWidget);
    });

    testWidgets('says nothing of files when there are none', (tester) async {
      await open(tester, const StorageUsage({UsageCategory.scans: 3 * 1024 * 1024}));
      expect(find.textContaining('Files on this phone'), findsNothing);
    });
  });
}
