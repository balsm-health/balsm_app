import 'package:app/balsm_app/own_sync/ui/own_sync_attention.dart';
import 'package:app/balsm_app/own_sync/ui/own_sync_words.dart';
import 'package:core/core.dart';
import 'package:core/own_sync.dart';
import 'package:drift/native.dart';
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

  group('a check-in is said in words', () {
    for (final (what, value, shown) in [
      ('its mood', {'mood': 4}, 'Mood Good'),
      ('its pain', {'mood': 0, 'pain_level': 3}, 'Pain 3/10'),
      ('its note', {'mood': 0, 'note': 'Invented note'}, '«Invented note»'),
      ('that it has a photo', {'mood': 0, 'photo_record_id': 'r'}, 'With a photo'),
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
