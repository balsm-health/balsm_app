import 'package:app/balsm_app/app_state.dart';
import 'package:app/balsm_app/kit.dart';
import 'package:app/balsm_app/screens/day_records_screen.dart';
import 'package:core/core.dart';
import 'package:core/own_sync.dart';
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:self_report/self_report.dart';

import '../own_sync/support/sync_screen.dart';
import '../support/app_fonts.dart';

/// The day's list while check-ins sync, as a screen reader and a low-vision
/// user meet it: where a photo is, and what a deletion reaches. Invented data.
void main() {
  setUpAll(loadSolidFonts);
  late AppDatabase db;
  setUp(() async {
    db = AppDatabase(NativeDatabase.memory());
    await db.customStatement(
      "INSERT INTO health_profile (id, user_id, is_self, updated_at) VALUES ('test-self', 'test-user', 1, '1')",
    );
  });
  tearDown(() => db.close());

  final sync = syncing(emptyPolicy.all(SyncKind.vitals).all(SyncKind.checkins));
  final entry = CheckIn(
    id: const CheckInId.value('x'),
    healthProfileId: selfId,
    recordedAt: DateTime(2026, 5, 3, 9),
    painLevel: PainLevel.none,
    painSites: const {},
    symptoms: const {},
    vitals: const Vitals(spo2: 97),
    photoRecordId: 'photo',
  );

  Future<void> tapOne(WidgetTester tester, Finder finder) async {
    await tester.tap(finder);
    await SyncScreen.settle(tester);
  }

  Finder menuOf(PatientAppState s) => find.byWidgetPredicate(
        (w) => w is RoundBtn && w.semanticLabel == s.strings.common.del_options(s.strings.profile.m_o2),
      );

  final steps = <String, Future<void> Function(WidgetTester tester, PatientAppState s)>{
    'the day': (_, __) async {},
    'the form of a reading': (tester, s) => tapOne(tester, find.text(s.strings.profile.m_o2)),
    'asking before a deletion': (tester, s) async {
      await tapOne(tester, menuOf(s));
      await tapOne(tester, find.text(s.strings.checkin.rec_delete));
    },
  };

  for (final lang in [LanguageCode.en, LanguageCode.ar]) {
    for (final (where, file) in [('on another phone', null), ('on this phone', 'invented.enc')]) {
      for (final MapEntry(key: what, value: go) in steps.entries) {
        group('${lang.value}: $what, a photo $where', () {
          Future<PatientAppState> open(WidgetTester tester, {double textScale = 1, Size? size}) async {
            await db.customStatement(
              'INSERT INTO health_record (id, user_id, health_profile_id, type, title, tags, source, file_path, taken_at, '
              "created_at) VALUES ('photo', 'test-user', 'test-self', 'report', 'Invented', '[]', 'check-in', ?, "
              "'2026-05-03', '2026-05-03')",
              [file],
            );
            await DriftCheckInsDataSource(db, () => selfId).put(entry.id, entry);
            final screen = await SyncScreen.pump(
              tester,
              sync,
              db: db,
              lang: lang,
              textScale: textScale,
              size: size ?? const Size(390, 1600),
              home: (_) => DayRecordsScreen(checkIns: [entry]),
            );
            await go(tester, screen.s);
            return screen.s;
          }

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
    }
  }
}
