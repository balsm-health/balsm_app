import 'package:app/balsm_app/own_sync/own_sync_files.dart';
import 'package:app/balsm_app/widgets/record_places.dart';
import 'package:core/core.dart';
import 'package:core/own_sync.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:records/records.dart';

import '../own_sync/support/sync_screen.dart';
import '../support/app_fonts.dart';

/// The box on a record's page that says where it is kept. Invented data.
void main() {
  setUpAll(loadSolidFonts);

  final day = DateTime(2026, 5, 3);
  final record = RecordDocument(
    id: const RecordDocumentId.value('x'),
    userId: const UserId.value('test-user'),
    type: RecordType.lab,
    title: 'Invented Test',
    takenAt: day,
    createdAt: day,
  );

  Future<void> pump(WidgetTester tester, LanguageCode lang, Set<String> reached, {double textScale = 1}) =>
      SyncScreen.pump(
        tester,
        syncing(emptyPolicy.all(SyncKind.labs)),
        lang: lang,
        backup: null,
        textScale: textScale,
        size: const Size(320, 640),
        overrides: [
          recordCloudsProvider.overrideWith((_) => {'x': reached}),
        ],
        home: (_) => Scaffold(body: ListView(children: [RecordPlaceCard(record: record, onTap: () {})])),
      );

  for (final lang in [LanguageCode.en, LanguageCode.ar]) {
    for (final (name, reached) in [
      ('in a cloud', const {'gdrive'}),
      ('here only', const <String>{}),
    ]) {
      for (final guideline in [
        textContrastGuideline,
        androidTapTargetGuideline,
        iOSTapTargetGuideline,
        labeledTapTargetGuideline,
      ]) {
        testWidgets('${lang.value}, $name: ${guideline.description}', (tester) async {
          await pump(tester, lang, reached);
          await expectLater(tester, meetsGuideline(guideline));
        });
      }

      testWidgets('${lang.value}, $name: fits at the largest text', (tester) async {
        await pump(tester, lang, reached, textScale: 2);
        expect(tester.takeException(), isNull);
      });
    }
  }
}
