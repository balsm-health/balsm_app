import 'package:app/balsm_app/app_state.dart';
import 'package:app/balsm_app/kit.dart';
import 'package:app/balsm_app/pregnancy/profile_pregnancy_babies.dart';
import 'package:app/balsm_app/screens/day_records_screen.dart';
import 'package:app/balsm_app/screens/family/growth_screen.dart';
import 'package:app/balsm_app/screens/pregnancy/pregnancy_screen.dart';
import 'package:app/balsm_app/screens/profile_subscreens.dart';
import 'package:app/balsm_app/screens/records_detail.dart';
import 'package:core/core.dart';
import 'package:core/own_sync.dart';
import 'package:drift/native.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pregnancy/pregnancy.dart';
import 'package:records/records.dart';
import 'package:self_report/self_report.dart';

import '../support/sync_screen.dart';

/// Every form of a kind that syncs, open while another phone changes what it
/// shows: only what the patient touched here is stored. Everything invented.
void main() {
  late AppDatabase db;
  setUp(() async {
    db = AppDatabase(NativeDatabase.memory());
    await db.customStatement(
      "INSERT INTO health_profile (id, user_id, is_self, updated_at) VALUES ('test-self', 'test-user', 1, '1')",
    );
  });
  tearDown(() => db.close());

  Future<void> open(WidgetTester tester, Widget screen, {List<Override> overrides = const []}) => SyncScreen.pump(
        tester,
        syncing(SyncKind.values.where((k) => k.isChoice).fold(emptyPolicy, (all, kind) => all.all(kind))),
        db: db,
        size: const Size(402, 3000),
        overrides: overrides,
        home: (_) => screen,
      );

  /// Another phone's change, as a sync stores it: nothing here is told of it.
  Future<void> meanwhile(String change) => db.customStatement(change);

  Future<void> tap(WidgetTester tester, Finder what) async {
    await tester.ensureVisible(what.first);
    await tester.pump();
    await tester.tap(what.first);
    await SyncScreen.settle(tester);
  }

  Future<Map<String, Object?>> stored(String columns, String table) async =>
      (await db.customSelect('SELECT $columns FROM $table').getSingle()).data;

  Finder fieldWith(String text) => find.byWidgetPredicate((w) => w is EditableText && w.controller.text == text);

  testWidgets('growth: typing the height leaves the weight of the other phone', (tester) async {
    final today = DateTime.now().toIso8601String().substring(0, 10);
    await db.customStatement(
      'INSERT INTO health_profile (id, user_id, is_self, kind, display_name, date_of_birth, updated_at) '
      "VALUES ('test-child', 'test-user', 0, 'dependent', 'Testkid Sample', '2020-01-01', '1')",
    );
    // Finer than the form shows.
    await db.customStatement(
      'INSERT INTO growth_entry (id, health_profile_id, measured_on, weight_kg, height_cm, created_at) '
      "VALUES ('g', 'test-child', '$today', 12.345, 90, 1)",
    );
    await open(tester, Scaffold(body: GrowthScreen(id: testChild.id)));
    await tap(tester, find.textContaining('12.35'));
    await meanwhile('UPDATE growth_entry SET weight_kg = 14');
    await tester.enterText(fieldWith('90'), '91');
    await tester.pump();
    await tap(tester, find.text('Save changes'));
    expect(await stored('weight_kg, height_cm', 'growth_entry'), {'weight_kg': 14.0, 'height_cm': 91.0});
  });

  testWidgets('pregnancy: typing the clinic leaves the visit day of the other phone', (tester) async {
    final now = DateTime.now().toUtc();
    String day(int days) => now.add(Duration(days: days)).toIso8601String().substring(0, 10);
    await db.customStatement(
      'INSERT INTO pregnancy (id, health_profile_id, due_date, next_visit_on, next_visit_time, next_visit_clinic, '
      "created_at) VALUES ('p', 'test-self', '${day(110)}', '${day(10)}', '10:00', 'Test Clinic', 1)",
    );
    await open(
      tester,
      const PregnancyScreen(),
      overrides: [
        pregnancyBabiesPortProvider.overrideWith(profilePregnancyBabiesPort),
        pregnancyGuidanceProvider.overrideWith((_) => const Stream.empty()),
      ],
    );
    await tap(tester, find.text('Next pregnancy visit'));
    await meanwhile("UPDATE pregnancy SET next_visit_on = '${day(20)}'");
    await tester.enterText(fieldWith('Test Clinic'), 'Other Clinic');
    await tester.pump();
    await tap(tester, find.text('Save'));
    expect(
      await stored('next_visit_on, next_visit_clinic', 'pregnancy'),
      {'next_visit_on': day(20), 'next_visit_clinic': 'Other Clinic'},
    );
  });

  testWidgets('check-in: typing a note leaves the weight of the other phone', (tester) async {
    final entry = CheckIn(
      id: const CheckInId.value('x'),
      healthProfileId: selfId,
      recordedAt: DateTime(2026, 5, 3, 9),
      mood: Mood.good,
      painLevel: PainLevel.none,
      painSites: const {},
      symptoms: const {},
      // Finer than the form shows.
      vitals: const Vitals(weightKg: 71.25),
    );
    final checkIns = DriftCheckInsDataSource(db, () => selfId);
    await checkIns.put(entry.id, entry);
    await open(tester, DayRecordsScreen(checkIns: [entry]));
    await tap(tester, find.text('Weight'));
    await checkIns.put(
      entry.id,
      entry.withReading(CheckInMetric.weight, _with(entry, const Vitals(weightKg: 75))),
    );
    await tester.enterText(find.byType(EditableText).last, 'Invented note');
    await tester.pump();
    await tap(tester, find.byWidgetPredicate((w) => w is RoundBtn && w.semanticLabel == 'Save'));
    final kept = (await checkIns.findAll()).single;
    expect((kept.vitals.weightKg, kept.note), (75.0, 'Invented note'));
  });

  testWidgets('a record with a file: typing the title leaves the file and the type of the other phone', (tester) async {
    final record = RecordDocument(
      id: const RecordDocumentId.value('r'),
      userId: const UserId.value('test-user'),
      type: RecordType.report,
      title: 'Invented report',
      takenAt: DateTime(2026, 5, 3),
      createdAt: DateTime(2026, 5, 3),
    );
    await DriftRecordsDataSource(db, () => selfId).put(record.id, record);
    await open(tester, RecordDetailScreen(record: record));
    await tap(tester, find.bySemanticsLabel(RegExp('^Edit')));
    await meanwhile("UPDATE health_record SET file_path = 'invented.enc', file_type = 'PDF', type = 'lab'");
    await tester.enterText(fieldWith('Invented report'), 'Another title');
    await tester.pump();
    await tap(tester, find.text('Save changes'));
    await tester.pump(const Duration(seconds: 2));
    expect(
      await stored('title, type, file_path, file_type', 'health_record'),
      {'title': 'Another title', 'type': 'lab', 'file_path': 'invented.enc', 'file_type': 'PDF'},
    );
  });

  testWidgets('profile: typing the first weight leaves the height and blood type of the other phone', (tester) async {
    await db.customStatement('DELETE FROM health_profile');
    await open(tester, Builder(builder: (context) => MedicalProfileScreen(s: AppScope.of(context))));
    await meanwhile(
      'INSERT INTO health_profile (id, user_id, is_self, height_cm, blood_type, updated_at) '
      "VALUES ('test-self', 'test-user', 1, 170, 'A+', '1')",
    );
    await tester.enterText(
      find.descendant(of: find.bySemanticsLabel(RegExp('^Weight')), matching: find.byType(EditableText)).first,
      '72',
    );
    await tester.pump();
    await tap(tester, find.text('Save changes'));
    await tester.pump(const Duration(seconds: 3));
    expect(
      await stored('weight_kg, height_cm, blood_type', 'health_profile'),
      {'weight_kg': 72.0, 'height_cm': 170.0, 'blood_type': 'A+'},
    );
  });
}

CheckIn _with(CheckIn entry, Vitals vitals) => CheckIn(
      id: entry.id,
      healthProfileId: entry.healthProfileId,
      recordedAt: entry.recordedAt,
      painLevel: entry.painLevel,
      painSites: entry.painSites,
      symptoms: entry.symptoms,
      vitals: vitals,
    );
