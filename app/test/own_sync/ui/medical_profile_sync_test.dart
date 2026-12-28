import 'package:app/balsm_app/own_sync/own_sync.dart';
import 'package:app/balsm_app/screens/profile_subscreens.dart';
import 'package:core/core.dart';
import 'package:core/own_sync.dart';
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../support/sync_screen.dart';

/// The medical profile of someone whose conditions, allergies and
/// measurements sync. Invented data only.
void main() {
  late AppDatabase db;
  final medical = syncing(emptyPolicy.all(SyncKind.medical));

  setUp(() async {
    db = AppDatabase(NativeDatabase.memory());
    await Future.forEach(
      const {
        'health_profile (id, user_id, is_self, weight_kg, height_cm, updated_at)':
            "('test-self', 'test-user', 1, 71, 170, '1')",
        'allergy (id, health_profile_id, name, severity, created_at)':
            "('x', 'test-self', 'Test Pollen', 'mild', '1577836800000')",
        'chronic_condition (id, health_profile_id, name, created_at)':
            "('y', 'test-self', 'Test Condition', '1577836800000')",
      }.entries,
      (row) => db.customStatement('INSERT INTO ${row.key} VALUES ${row.value}'),
    );
  });
  tearDown(() => db.close());

  Future<void> open(WidgetTester tester, OwnSync sync) => SyncScreen.pump(
        tester,
        sync,
        db: db,
        size: const Size(402, 3000),
        home: (s) => MedicalProfileScreen(s: s),
      );

  Future<void> remove(WidgetTester tester, String name) async {
    await tester.tap(find.bySemanticsLabel(RegExp('^Remove.*$name')));
    await SyncScreen.settle(tester);
  }

  for (final (table, name) in [('allergy', 'Test Pollen'), ('chronic_condition', 'Test Condition')]) {
    Future<int> left() async => (await db.customSelect('SELECT id FROM $table').get()).length;

    group('removing from $table', () {
      testWidgets('asks first, and says where else it goes', (tester) async {
        await open(tester, medical);
        await remove(tester, name);
        expect(find.text('It also goes from your other phones and from Google Drive.'), findsOneWidget);
      });

      testWidgets('takes nothing before the answer', (tester) async {
        await open(tester, medical);
        await remove(tester, name);
        expect(await left(), 1);
      });

      testWidgets('takes nothing after "Cancel"', (tester) async {
        await open(tester, medical);
        await remove(tester, name);
        await tester.tap(find.text('Cancel'));
        await SyncScreen.settle(tester);
        expect(await left(), 1);
      });

      testWidgets('takes it after "Delete"', (tester) async {
        await open(tester, medical);
        await remove(tester, name);
        await tester.tap(find.text('Delete'));
        await SyncScreen.settle(tester);
        expect(await left(), 0);
      });

      testWidgets('is one tap, as before, while it does not sync', (tester) async {
        await open(tester, syncing(careForAll));
        await remove(tester, name);
        expect(await left(), 0);
      });
    });
  }

  testWidgets('a height that came from another phone is not undone by saving a weight', (tester) async {
    await open(tester, medical);
    await db.customStatement('UPDATE health_profile SET height_cm = 175');
    await tester.enterText(find.byWidgetPredicate((w) => w is EditableText && w.controller.text == '71'), '72');
    await tester.tap(find.text('Save changes'));
    await SyncScreen.settle(tester);
    await tester.pump(const Duration(seconds: 3));
    final row = await db.customSelect('SELECT weight_kg, height_cm FROM health_profile').getSingle();
    expect(row.data, {'weight_kg': 72.0, 'height_cm': 175.0});
  });
}
