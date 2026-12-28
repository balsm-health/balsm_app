import 'package:app/balsm_app/screens/day_records_screen.dart';
import 'package:app/balsm_app/screens/home_screen.dart';
import 'package:app/balsm_app/screens/trends_screen.dart';
import 'package:core/core.dart';
import 'package:core/own_sync.dart';
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:self_report/self_report.dart';

import '../support/sync_screen.dart';

/// While only one half of a check-in has arrived, the second phone shows what
/// it has and does not mention the rest. Rows as sync writes them; invented.
void main() {
  late AppDatabase db;
  final readings = syncing(emptyPolicy.all(SyncKind.vitals));

  Future<void> arrive(String columns, String values) => db.customStatement(
        'INSERT INTO check_in (id, health_profile_id, recorded_at, $columns) VALUES $values',
      );

  setUp(() async {
    db = AppDatabase(NativeDatabase.memory());
    await db.customStatement(
      "INSERT INTO health_profile (id, user_id, is_self, updated_at) VALUES ('test-self', 'test-user', 1, '1')",
    );
  });
  tearDown(() => db.close());

  Future<void> pump(WidgetTester tester, Widget screen) =>
      SyncScreen.pump(tester, readings, db: db, size: const Size(402, 3000), home: (_) => Scaffold(body: screen));

  /// The day as it is stored, opened from Home.
  Future<Widget> day() async => DayRecordsScreen(checkIns: await DriftCheckInsDataSource(db, () => selfId).findAll());

  Iterable<String> said(WidgetTester tester) =>
      tester.widgetList<RichText>(find.byType(RichText)).map((t) => t.text.toPlainText());

  group('a reading whose mood has not arrived', () {
    final now = DateTime.now().toUtc().toIso8601String();
    setUp(() => arrive('mood, spo2', "('x', 'test-self', '$now', 0, 97)"));

    testWidgets('the day lists the reading alone', (tester) async {
      await pump(tester, await day());
      expect(said(tester).where((t) => t == 'Mood' || t == 'Pain'), isEmpty);
    });

    testWidgets('the day shows its value', (tester) async {
      await pump(tester, await day());
      expect(find.textContaining('97', findRichText: true), findsWidgets);
    });

    testWidgets('Home shows the reading', (tester) async {
      await pump(tester, const HomeScreen());
      expect(find.textContaining('97', findRichText: true), findsWidgets);
    });

    testWidgets('Home names no mood word', (tester) async {
      await pump(tester, const HomeScreen());
      expect(said(tester).where((t) => const {'Awful', 'Low', 'Okay', 'Good', 'Great'}.contains(t)), isEmpty);
    });
  });

  group('charts of readings without moods', () {
    String daysAgo(int n) => DateTime.now().toUtc().subtract(Duration(days: n)).toIso8601String();
    setUp(
      () => arrive(
        'mood, weight_kg',
        "('x', 'test-self', '${daysAgo(3)}', 0, 71), ('y', 'test-self', '${daysAgo(1)}', 0, 70.4)",
      ),
    );

    testWidgets('show the newest reading', (tester) async {
      await pump(tester, const TrendsScreen());
      expect(find.textContaining('70.4', findRichText: true), findsWidgets);
    });

    testWidgets('have no mood chart', (tester) async {
      await pump(tester, const TrendsScreen());
      expect(find.text('Mood'), findsNothing);
    });

    testWidgets('have no pain chart', (tester) async {
      await pump(tester, const TrendsScreen());
      expect(find.text('Pain'), findsNothing);
    });
  });

  group('two readings at the same moment', () {
    setUp(
      () => arrive(
        'mood, heart_rate',
        "('x', 'test-self', '2026-05-03T07:00:00.000Z', 0, 61), "
            "('y', 'test-self', '2026-05-03T07:00:00.000Z', 0, 62)",
      ),
    );

    for (final value in ['61', '62']) {
      testWidgets('$value is shown once', (tester) async {
        await pump(tester, await day());
        expect(said(tester).where((t) => t.startsWith(value)), hasLength(1));
      });
    }
  });
}
