import 'package:app/balsm_app/own_sync/own_sync_files.dart';
import 'package:app/balsm_app/own_sync/ui/own_sync_file_note.dart';
import 'package:app/balsm_app/screens/records_detail.dart';
import 'package:app/balsm_app/widgets/attachment_thumb.dart';
import 'package:core/core.dart';
import 'package:core/own_sync.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:records/records.dart';

import '../own_sync/support/sync_screen.dart';
import '../support/app_fonts.dart';

/// Records and their files on the way between phones, as a screen reader and
/// a low-vision user meet them. Invented data.
void main() {
  setUpAll(loadSolidFonts);
  final day = DateTime(2026, 5, 3);
  RecordDocument record(String? path) => RecordDocument(
        id: const RecordDocumentId.value('x'),
        userId: const UserId.value('test-user'),
        type: RecordType.scan,
        title: 'Invented Scan',
        takenAt: day,
        createdAt: day,
        fileType: 'Image',
        filePath: path,
      );
  const path = 'owner/page.jpg.enc';
  final screens = <String, Widget>{
    'a record': RecordDetailScreen(record: record(path)),
    'a set of files': const Scaffold(
      body: SafeArea(child: VaultAttachmentGallery(paths: [path, 'owner/other.pdf.enc'], title: 'Invented Clinic')),
    ),
  };

  for (final lang in [LanguageCode.en, LanguageCode.ar]) {
    for (final MapEntry(key: what, value: screen) in screens.entries) {
      for (final standing in [null, ...FileStanding.values]) {
        group('${lang.value}: $what, ${standing?.name ?? 'nothing to say'}', () {
          Future<SyncScreen> open(WidgetTester tester, {double textScale = 1, Size? size}) => SyncScreen.pump(
                tester,
                syncing(emptyPolicy.all(SyncKind.scans)),
                lang: lang,
                textScale: textScale,
                size: size ?? const Size(390, 1500),
                home: (_) => screen,
                overrides: [
                  fileStandingProvider.overrideWith((ref, path) => standing),
                  recordDocumentProvider.overrideWith((ref, id) => const Stream.empty()),
                ],
              );

          for (final (name, guideline) in [
            ('contrast', textContrastGuideline),
            ('Android tap targets', androidTapTargetGuideline),
            ('iOS tap targets', iOSTapTargetGuideline),
            ('labelled tap targets', labeledTapTargetGuideline),
          ]) {
            testWidgets(name, (tester) async {
              final handle = tester.ensureSemantics();
              await open(tester);
              await expectLater(tester, meetsGuideline(guideline));
              handle.dispose();
            });
          }

          testWidgets('lays out at the largest text', (tester) async {
            await open(tester, textScale: 2, size: const Size(390, 844));
            expect(tester.takeException(), isNull);
          });
        });
      }

      for (final standing in FileStanding.values) {
        testWidgets('${lang.value}: $what, ${standing.name} is spoken', (tester) async {
          final handle = tester.ensureSemantics();
          final shown = await SyncScreen.pump(
            tester,
            syncing(emptyPolicy.all(SyncKind.scans)),
            lang: lang,
            home: (_) => screen,
            overrides: [
              fileStandingProvider.overrideWith((ref, path) => standing),
              recordDocumentProvider.overrideWith((ref, id) => const Stream.empty()),
            ],
          );
          expect(find.bySemanticsLabel(RegExp(RegExp.escape(standing.words(shown.s)))), findsAtLeast(1));
          handle.dispose();
        });
      }
    }
  }
}
