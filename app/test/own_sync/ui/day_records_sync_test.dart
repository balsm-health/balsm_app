import 'package:app/balsm_app/kit.dart';
import 'package:app/balsm_app/own_sync/own_sync.dart';
import 'package:app/balsm_app/own_sync/own_sync_files.dart';
import 'package:app/balsm_app/own_sync/ui/own_sync_file_note.dart';
import 'package:app/balsm_app/screens/day_records_screen.dart';
import 'package:app/balsm_app/screens/family/growth_screen.dart';
import 'package:app/balsm_app/widgets/attachment_thumb.dart';
import 'package:app/balsm_app/widgets/photo_attach.dart';
import 'package:core/core.dart';
import 'package:core/own_sync.dart';
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:self_report/self_report.dart';

import '../support/sync_screen.dart';

/// The day's list while check-ins and readings sync: where a photo is, and
/// what a deletion reaches. Everything here is invented.
void main() {
  late AppDatabase db;
  setUp(() async {
    db = AppDatabase(NativeDatabase.memory());
    await db.customStatement(
      "INSERT INTO health_profile (id, user_id, is_self, updated_at) VALUES ('test-self', 'test-user', 1, '1')",
    );
  });
  tearDown(() => db.close());

  final both = syncing(emptyPolicy.all(SyncKind.vitals).all(SyncKind.checkins));
  final readingsOnly = syncing(emptyPolicy.all(SyncKind.vitals));

  CheckIn checkIn({bool hasPhoto = false}) => CheckIn(
        id: const CheckInId.value('x'),
        healthProfileId: selfId,
        recordedAt: DateTime(2026, 5, 3, 9),
        mood: Mood.good,
        painLevel: PainLevel.none,
        painSites: const {},
        symptoms: const {},
        vitals: const Vitals(spo2: 97),
        photoRecordId: hasPhoto ? 'photo' : null,
      );

  /// The photo's row, with its [file] on this phone or without one.
  Future<void> addPhoto({required String? file}) => db.customStatement(
        'INSERT INTO health_record (id, user_id, health_profile_id, type, title, tags, source, file_path, taken_at, created_at) '
        "VALUES ('photo', 'test-user', 'test-self', 'report', 'Invented', '[]', 'check-in', ?, '2026-05-03', '2026-05-03')",
        [file],
      );

  Future<void> open(
    WidgetTester tester,
    OwnSync sync,
    CheckIn entry, {
    LanguageCode lang = LanguageCode.en,
    FileStanding? photoIs,
  }) async {
    await DriftCheckInsDataSource(db, () => selfId).put(entry.id, entry);
    await SyncScreen.pump(
      tester,
      sync,
      db: db,
      lang: lang,
      home: (_) => DayRecordsScreen(checkIns: [entry]),
      overrides: [fileStandingProvider.overrideWith((ref, path) => photoIs)],
    );
  }

  group('a photo that is on another phone', () {
    setUp(() => addPhoto(file: null));

    testWidgets('is said to be there', (tester) async {
      await open(tester, both, checkIn(hasPhoto: true));
      expect(find.text('This check-in has a photo. It is not on this phone yet.'), findsWidgets);
    });

    testWidgets('is not shown as a picture', (tester) async {
      await open(tester, both, checkIn(hasPhoto: true));
      expect(find.byType(VaultAttachmentThumb), findsNothing);
    });

    testWidgets('is said even after sync was turned off', (tester) async {
      await open(tester, notSetUp, checkIn(hasPhoto: true));
      expect(find.textContaining('This check-in has a photo.'), findsWidgets);
    });

    testWidgets('is said in Arabic', (tester) async {
      await open(tester, both, checkIn(hasPhoto: true), lang: LanguageCode.ar);
      expect(find.text('لهذه المتابعة صورة لم تصل إلى هذا الهاتف بعد.'), findsWidgets);
    });

    testWidgets('the edit form says a new one replaces it', (tester) async {
      await open(tester, both, checkIn(hasPhoto: true));
      await tester.tap(find.text('Oxygen'));
      await SyncScreen.settle(tester);
      expect(find.textContaining('A photo you add here replaces it.'), findsOneWidget);
    });

    testWidgets('saving the edit form keeps it', (tester) async {
      await open(tester, both, checkIn(hasPhoto: true));
      await tester.tap(find.text('Oxygen'));
      await SyncScreen.settle(tester);
      await tester.tap(find.byWidgetPredicate((w) => w is RoundBtn && w.semanticLabel == 'Save'));
      await SyncScreen.settle(tester);
      final stored = await DriftCheckInsDataSource(db, () => selfId).findAll();
      expect(stored.single.photoRecordId, 'photo');
    });
  });

  // A photo of an early version is filed as a scan, and scans may not sync.
  group('a photo whose record has not come', () {
    testWidgets('is said to be elsewhere', (tester) async {
      await open(tester, both, checkIn(hasPhoto: true));
      expect(find.text('This check-in has a photo. It is not on this phone yet.'), findsWidgets);
    });

    testWidgets('and so says the edit form', (tester) async {
      await open(tester, both, checkIn(hasPhoto: true));
      await tester.tap(find.text('Oxygen'));
      await SyncScreen.settle(tester);
      expect(find.textContaining('A photo you add here replaces it.'), findsOneWidget);
    });

    testWidgets('but not where check-ins do not sync: it was deleted here', (tester) async {
      await open(tester, notSetUp, checkIn(hasPhoto: true));
      expect(find.textContaining('has a photo'), findsNothing);
    });
  });

  group('a photo on this phone', () {
    setUp(() => addPhoto(file: 'invented.enc'));

    testWidgets('is said to be uploading until it is in the cloud', (tester) async {
      await open(tester, both, checkIn(hasPhoto: true), photoIs: FileStanding.uploading);
      expect(find.textContaining('Still uploading.'), findsOneWidget);
    });

    testWidgets('needs no word once it is there', (tester) async {
      await open(tester, both, checkIn(hasPhoto: true));
      expect(find.byType(OwnSyncNote), findsNothing);
    });

    testWidgets('that came damaged is not shown as a picture', (tester) async {
      await open(tester, both, checkIn(hasPhoto: true), photoIs: FileStanding.damaged);
      expect(find.byType(VaultImage), findsNothing);
    });
  });

  testWidgets('a check-in without a photo says nothing about one', (tester) async {
    await open(tester, both, checkIn());
    expect(find.textContaining('photo'), findsNothing);
  });

  group('deleting', () {
    Future<void> askFor(WidgetTester tester, String label) async {
      final menu = find.byWidgetPredicate((w) => w is RoundBtn && w.semanticLabel == '$label options');
      await tester.tap(menu);
      await SyncScreen.settle(tester);
      await tester.tap(find.text('Delete record'));
      await SyncScreen.settle(tester);
    }

    const reach = 'It also goes from your other phones and from Google Drive.';

    testWidgets('a reading that syncs names the other phones and the cloud', (tester) async {
      await open(tester, readingsOnly, checkIn());
      await askFor(tester, 'Oxygen');
      expect(find.textContaining(reach), findsOneWidget);
    });

    testWidgets('a mood that does not sync names nothing', (tester) async {
      await open(tester, readingsOnly, checkIn());
      await askFor(tester, 'Mood');
      expect(find.textContaining('your other phones'), findsNothing);
    });

    testWidgets('a mood that syncs names them', (tester) async {
      await open(tester, both, checkIn());
      await askFor(tester, 'Mood');
      expect(find.textContaining(reach), findsOneWidget);
    });

    testWidgets('a growth measurement names them', (tester) async {
      final today = DateTime.now().toIso8601String().substring(0, 10);
      await db.customStatement(
        'INSERT INTO health_profile (id, user_id, is_self, kind, display_name, date_of_birth, updated_at) '
        "VALUES ('test-child', 'test-user', 0, 'dependent', 'Testkid Sample', '2020-01-01', '1')",
      );
      await db.customStatement(
        'INSERT INTO growth_entry (id, health_profile_id, measured_on, weight_kg, created_at) '
        "VALUES ('g', 'test-child', '$today', 12, 1)",
      );
      await SyncScreen.pump(tester, readingsOnly, db: db, home: (_) => Scaffold(body: GrowthScreen(id: testChild.id)));
      await tester.tap(find.bySemanticsLabel('Delete entry'));
      await SyncScreen.settle(tester);
      expect(find.textContaining(reach), findsOneWidget);
    });
  });
}
