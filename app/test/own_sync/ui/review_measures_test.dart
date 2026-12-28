import 'package:app/balsm_app/own_sync/ui/own_sync_attention.dart';
import 'package:app/balsm_app/own_sync/ui/own_sync_words.dart';
import 'package:core/core.dart';
import 'package:core/own_sync.dart';
import 'package:drift/native.dart';
import 'package:flutter/rendering.dart' show RenderParagraph;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../support/sync_reviews.dart';
import '../support/sync_screen.dart';

/// "Changed on two phones" for readings, check-ins and measurements: both
/// versions in the words and units of the rest of the app. Invented values.
void main() {
  const time = '2026-05-03T07:00:00.000Z';

  Future<SyncScreen> open(
    WidgetTester tester,
    SyncReview review, {
    String? row,
    LanguageCode lang = LanguageCode.en,
    double textScale = 1,
  }) async {
    final db = AppDatabase(NativeDatabase.memory());
    addTearDown(db.close);
    await db.customStatement(
      "INSERT INTO health_profile (id, user_id, is_self, updated_at) VALUES ('test-self', 'test-user', 1, '1')",
    );
    await db.customStatement(row ?? 'SELECT 1');
    return SyncScreen.pump(
      tester,
      syncing(careForAll, reviews: [review]),
      db: db,
      lang: lang,
      textScale: textScale,
      home: (s) => Scaffold(body: SingleChildScrollView(child: OwnSyncAttention(s: s))),
    );
  }

  group('a reading keeps its value and unit', () {
    for (final (what, column, value, shown) in [
      ('pulse', 'heart_rate', 61, 'Pulse 61 bpm'),
      ('temperature', 'temperature', 36.65, 'Temperature 36.65 °C'),
      ('weight', 'weight_kg', 71.25, 'Weight 71.25 kg'),
      ('a whole weight', 'weight_kg', 71.0, 'Weight 71 kg'),
      ('oxygen', 'spo2', 97, 'Oxygen 97%'),
      ('sugar, fasting', 'glucose_fasting', 91, 'Blood sugar 91 mg/dL (Fasting)'),
      ('sugar after a meal', 'glucose_post_meal', 131, 'Blood sugar 131 mg/dL (After a meal)'),
      ('sugar at any time', 'glucose_random', 111, 'Blood sugar 111 mg/dL (Random)'),
    ]) {
      testWidgets(what, (tester) async {
        await open(tester, measureReview('check_in_vitals', {column: value}, const {}));
        expect(find.text(shown), findsOneWidget);
      });
    }

    testWidgets('blood pressure, both numbers in order', (tester) async {
      await open(tester, measureReview('check_in_vitals', {'systolic': 121, 'diastolic': 79}, const {}));
      expect(find.text('Blood pressure 121/79 mmHg'), findsOneWidget);
    });

    testWidgets('half a blood pressure is not filled up', (tester) async {
      await open(tester, measureReview('check_in_vitals', {'systolic': 121}, const {}));
      expect(find.text('Blood pressure 121/– mmHg'), findsOneWidget);
    });
  });

  group('a record and a prescription are said in words', () {
    const recordRow = 'INSERT INTO health_record (id, user_id, health_profile_id, type, title, tags, source, '
        "taken_at, created_at) VALUES ('x', 'test-user', 'test-self', 'lab', 'Invented Test', '[]', 'self', "
        "'2026-05-03', '2026-05-03')";
    const files = (
      {
        'file': {'hash': 'aa', 'size': 2048, 'name': 'First.pdf'},
        'text': null,
      },
      {
        'file': {'hash': 'bb', 'size': 5120, 'name': 'Second.pdf'},
        'text': null,
      },
    );

    for (final (what, entity, value, shown) in [
      ('its type', 'health_record', {'type': 'scan'}, 'Scan'),
      ('its tags', 'health_record', {'tags': '["one","two"]'}, 'one, two'),
      ('what its file is', 'health_record', {'file_type': 'PDF', 'pages': 3}, 'PDF, 3 pages'),
      ('its file, by size', 'health_record', files.$1, 'File, 2.0 KB'),
      ('the other file', 'health_record', files.$2, 'File, 5.0 KB'),
      (
        'its medicines',
        'prescription',
        {'items': '[{"name":"Invented A"},{"name":"Invented B"}]'},
        'Invented A, Invented B'
      ),
    ]) {
      testWidgets(what, (tester) async {
        await open(tester, measureReview(entity, value, const {}));
        expect(find.text(shown), findsOneWidget);
      });
    }

    testWidgets('the question names the record', (tester) async {
      await open(tester, measureReview('health_record', files.$1, files.$2), row: recordRow);
      expect(find.textContaining('Invented Test'), findsWidgets);
    });

    testWidgets('never the name of the file, which the app may have made up', (tester) async {
      await open(tester, measureReview('health_record', files.$1, files.$2));
      expect(find.textContaining('.pdf'), findsNothing);
    });

    testWidgets('never a fingerprint of the file', (tester) async {
      await open(tester, measureReview('health_record', files.$1, files.$2));
      expect(find.textContaining('hash'), findsNothing);
    });
  });

  group('a check-in is said in words', () {
    for (final (what, value, shown) in [
      ('its mood', {'mood': 4}, 'Mood Good'),
      ('its pain', {'mood': 0, 'pain_level': 3}, 'Pain 3/10'),
      ('its note', {'mood': 0, 'note': 'Invented note'}, '«Invented note»'),
      ('that it has a photo', {'mood': 0, 'photo_record_id': 'r'}, 'Photo on the other phone'),
      (
        'its symptoms and what was seen',
        {
          'mood': 0,
          'check_in_symptom': [
            <String, Object?>{'symptom_id': 'urine', 'urine_color': 'dark', 'urine_ml': 150, 'blood': 1},
          ],
        },
        'Urine (Dark, 150 ml, Blood)'
      ),
      (
        'where it hurts',
        {
          'mood': 0,
          'check_in_pain_region': [
            <String, Object?>{'region_id': 'l-eye', 'tissue_id': 'skin'},
          ],
        },
        'Left eye'
      ),
    ]) {
      testWidgets(what, (tester) async {
        await open(tester, measureReview('check_in', value, const {'mood': 1}));
        expect(find.text(shown), findsOneWidget);
      });
    }

    testWidgets('no mood is not called one', (tester) async {
      await open(tester, measureReview('check_in', const {'mood': 0, 'pain_level': 3}, const {'mood': 1}));
      expect(find.textContaining('Mood'), findsOneWidget);
    });
  });

  group('times', () {
    final at = DateTime.parse(time).toLocal();
    const row =
        "INSERT INTO check_in (id, health_profile_id, recorded_at, mood, spo2) VALUES ('x', 'test-self', '$time', 3, 97)";

    testWidgets('a reading is called by when it was taken, on this phone’s clock', (tester) async {
      final screen =
          await open(tester, measureReview('check_in_vitals', const {'spo2': 97}, const {'spo2': 96}), row: row);
      final context = tester.element(find.byType(OwnSyncAttention));
      final clock = MaterialLocalizations.of(context).formatTimeOfDay(TimeOfDay.fromDateTime(at));
      expect(find.textContaining('The reading of ${screen.s.syncDay(at)}, $clock'), findsOneWidget);
    });

    testWidgets('a check-in too', (tester) async {
      await open(tester, measureReview('check_in', const {'mood': 3}, const {'mood': 2}), row: row);
      expect(find.textContaining('The check-in of'), findsOneWidget);
    });

    testWidgets('both versions say their time when that is what differs', (tester) async {
      await open(
        tester,
        measureReview(
          'check_in_vitals',
          const {'recorded_at': time, 'spo2': 97},
          const {'recorded_at': '2026-05-04T07:00:00.000Z', 'spo2': 97},
        ),
      );
      expect(find.textContaining(RegExp(r'2026, \d+:00 (AM|PM), Oxygen 97%')), findsNWidgets(2));
    });
  });

  group('two long versions', () {
    const same = {'mood': 4, 'pain_level': 3};
    final review = measureReview(
      'check_in',
      {
        ...same,
        'note': 'Invented words ${'and more ' * 12}first end',
      },
      {
        ...same,
        'note': 'Invented words ${'and more ' * 12}second end',
        'photo_record_id': 'photo',
      },
    );

    for (final scale in [1.0, 2.0]) {
      testWidgets('are shown to their end at text size $scale', (tester) async {
        await open(tester, review, textScale: scale);
        final shown = tester
            .renderObjectList<RenderParagraph>(find.textContaining(RegExp('(first|second) end'), findRichText: true))
            .map((p) => p.didExceedMaxLines);
        expect(shown, [false, false]);
      });

      testWidgets('take the lines they need at text size $scale', (tester) async {
        await open(tester, review, textScale: scale);
        expect(tester.getSize(byId('ownSync.card.review.x.1')).height, greaterThan(80 * scale));
      });
    }

    testWidgets('begin with what differs', (tester) async {
      await open(tester, review);
      expect(
        find.textContaining(RegExp(r'^«Invented.*second end», Photo on the other phone, Mood Good, Pain 3/10$')),
        findsOneWidget,
      );
    });

    testWidgets('say when the photo is on this phone', (tester) async {
      await open(
        tester,
        review,
        row: 'INSERT INTO health_record (id, user_id, health_profile_id, type, title, tags, source, file_path, '
            "taken_at, created_at) VALUES ('photo', 'test-user', 'test-self', 'other', 'Invented', '[]', 'check-in', "
            "'x.enc', '2020-01-01', '2020-01-01')",
      );
      expect(find.textContaining('Photo on this phone'), findsOneWidget);
    });

    testWidgets('in Arabic, an Arabic comma parts them', (tester) async {
      await open(tester, review, lang: LanguageCode.ar);
      expect(find.textContaining('، صورة على الهاتف الآخر، '), findsOneWidget);
    });
  });

  testWidgets('growth says weight and height', (tester) async {
    await open(
      tester,
      measureReview('growth_entry', const {'weight_kg': 12.4, 'height_cm': 88.0}, const {'weight_kg': 12.1}),
    );
    expect(find.text('Weight 12.4 kg, Height (cm) 88'), findsOneWidget);
  });

  testWidgets('in Arabic a reading is in Arabic words', (tester) async {
    await open(tester, measureReview('check_in_vitals', const {'spo2': 97}, const {}), lang: LanguageCode.ar);
    expect(find.textContaining('97%'), findsOneWidget);
  });
}
