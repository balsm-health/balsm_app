import 'package:app/balsm_app/own_sync/ui/own_sync_attention.dart';
import 'package:app/balsm_app/own_sync/ui/own_sync_told_apart.dart';
import 'package:collection/collection.dart';
import 'package:core/core.dart';
import 'package:core/own_sync.dart';
import 'package:core/src/own_sync/model/sync_table_map.dart';
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../support/sync_screen.dart';

/// Two answers to "Changed on two phones" that differ never read the same.
/// Invented values.
void main() {
  /// Two values of a column that differ a little, or in a way no words say.
  const nearly = <String, (Object?, Object?)>{
    'items': (
      '[{"name":"Inventol","dose":"5 mg","notes":"morning"}]',
      '[{"name":"Inventol","dose":"10 mg","notes":"morning"}]',
    ),
    'tags': ('["one","two"]', '["two","one"]'),
    'type': ('lab', 'scan'),
    'source': (null, ''),
    'attachment_kind': ('pdf', 'PDF'),
    'file_type': ('PDF', 'pdf'),
    'severity': ('mild', 'moderate'),
    'relation': ('parent', 'child'),
    'relationship': ('parent', 'child'),
    'is_primary': (0, null),
    'is_controlled_substance': (0, null),
    'created_at': ('2026-05-03T07:00:00.000Z', '2026-05-03T07:00:01.000Z'),
    'taken_at': ('2026-05-03T07:00:00.000Z', '2026-05-03T07:30:00.000Z'),
    'scheduled_at': ('2026-05-03T07:00:00.000Z', '2026-05-03T07:00:01.000Z'),
    'recorded_at': ('2026-05-03T07:00:00.000Z', '2026-05-03T07:00:01.000Z'),
    'schedule_config': ('{"times":["08:00"]}', '{"times":["20:00"]}'),
    'schedule_type': ('daily', 'interval'),
    'outcome': ('taken', 'skipped'),
    'dose_amount': ('1 tablet', '2 tablets'),
    'mood': (1, 2),
    'pain_level': (1, 2),
    'systolic': (121, 122),
    'diastolic': (79, 80),
    'heart_rate': (61, 62),
    'temperature': (36.65, 36.66),
    'weight_kg': (71.25, 71.26),
    'height_cm': (171.1, 171.2),
    'spo2': (97, 98),
    'glucose_fasting': (91, 92),
    'glucose_post_meal': (131, 132),
    'glucose_random': (111, 112),
    'medication_id': ('one', 'two'),
    'parent_event_id': (null, 'one'),
    'snooze_until': (null, '2026-05-03T07:00:01.000Z'),
    'start_date': ('2026-05-03', '2026-05-04'),
    'end_date': (null, '2026-05-04'),
    'is_controlled': (0, 1),
  };
  const files = (
    {'hash': 'one', 'size': 2100000, 'name': 'scan_1.pdf'},
    {'hash': 'two', 'size': 2100000, 'name': 'scan_1.pdf'},
  );

  Future<List<String>> answersTo(
    WidgetTester tester,
    String entity,
    String group,
    List<ReviewVersion> versions, {
    LanguageCode lang = LanguageCode.en,
  }) async {
    final db = AppDatabase(NativeDatabase.memory());
    addTearDown(db.close);
    await SyncScreen.pump(
      tester,
      syncing(
        careForAll,
        reviews: [
          SyncReview(
            key: (entity: entity, itemId: 'x'),
            kind: 'medical',
            profile: SyncPolicy.selfProfile,
            deletedAt: null,
            versions: {group: versions},
          ),
        ],
      ),
      db: db,
      lang: lang,
      size: const Size(390, 2600),
      home: (s) => Scaffold(body: SingleChildScrollView(child: OwnSyncAttention(s: s))),
    );
    return versions
        .mapIndexed(
          (i, _) => tester
              .widgetList<Text>(
                find.descendant(of: byId('ownSync.card.review.x.$i'), matching: find.byType(Text)),
              )
              .map((t) => t.data)
              .join(' '),
        )
        .toList();
  }

  ReviewVersion version(int i, Map<String, Object?> value, {bool? isFromHere}) => ReviewVersion(
        stamp: SyncStamp(1, i, 'p$i'),
        value: value,
        isInUse: i == 0,
        isFromHere: isFromHere,
      );

  for (final entity in kSyncEntities) {
    for (final group in entity.groups) {
      for (final column in [...group.columns, if (group.columns.isEmpty) 'file']) {
        testWidgets('${entity.name}, ${group.name}: $column', (tester) async {
          final (one, two) = column == 'file' ? files : nearly[column] ?? ('Invented', 'Invented ');
          final answers = await answersTo(tester, entity.name, group.name, [
            version(0, {column: one}, isFromHere: true),
            version(1, {column: two}, isFromHere: false),
          ]);
          expect(answers.map((a) => a.trim()).toSet(), hasLength(2));
        });
      }
    }
  }

  group('the medicines of a prescription', () {
    Future<List<String>> medicines(WidgetTester tester, String one, String two) => answersTo(
          tester,
          'prescription',
          'items',
          [
            version(0, {'items': one}),
            version(1, {'items': two}),
          ],
        );

    testWidgets('come with the dose', (tester) async {
      final answers = await medicines(
        tester,
        '[{"name":"Inventol","dose":"5 mg"}]',
        '[{"name":"Inventol","dose":"10 mg"}]',
      );
      expect(answers, ['Inventol 5 mg', 'Inventol 10 mg']);
    });

    testWidgets('and the note', (tester) async {
      final answers = await medicines(
        tester,
        '[{"name":"Inventol","dose":"5 mg","notes":"before food"}]',
        '[{"name":"Inventol","dose":"5 mg","notes":"after food"}]',
      );
      expect(answers, ['Inventol 5 mg (before food)', 'Inventol 5 mg (after food)']);
    });
  });

  testWidgets('who added a prescription is said', (tester) async {
    final answers = await answersTo(tester, 'prescription', 'source', [
      version(0, const {'source': 'self'}),
      version(1, const {'source': 'Invented Clinic'}),
    ]);
    expect(answers, ['You', 'Invented Clinic']);
  });

  testWidgets('of two files it is said on which phone they are, and how large', (tester) async {
    final answers = await answersTo(tester, 'health_record', 'attachment', [
      version(
        0,
        const {
          'file': {'hash': 'one', 'size': 2097152, 'name': 'scan_1.pdf'},
        },
        isFromHere: true,
      ),
      version(
        1,
        const {
          'file': {'hash': 'two', 'size': 3145728, 'name': 'scan_1.pdf'},
        },
        isFromHere: false,
      ),
    ]);
    expect(answers, ['File on this phone, 2.0 MB', 'File on the other phone, 3.0 MB']);
  });

  testWidgets('answers that read the same say which phone each is from', (tester) async {
    final answers = await answersTo(tester, 'care_provider', 'notes', [
      version(0, const {'notes': 'Invented'}, isFromHere: true),
      version(1, const {'notes': 'invented '}, isFromHere: false),
    ]);
    expect(answers, ['Invented · from this phone', 'invented  · from another phone']);
  });

  testWidgets('in Arabic as well', (tester) async {
    final answers = await answersTo(
      tester,
      'care_provider',
      'notes',
      [
        version(0, const {'notes': 'Invented'}, isFromHere: true),
        version(1, const {'notes': 'invented '}, isFromHere: false),
      ],
      lang: LanguageCode.ar,
    );
    expect(answers, ['Invented · من هذا الهاتف', 'invented  · من هاتف آخر']);
  });

  group('told apart', () {
    test('what differs already is left alone', () {
      expect(toldApart(['5 mg', '10 mg'], [(i) => 'phone $i']), ['5 mg', '10 mg']);
    });

    test('only those that read the same get more words', () {
      expect(toldApart(['a', 'a', 'b'], [(i) => 'phone $i']), ['a · phone 0', 'a · phone 1', 'b']);
    });

    test('and more until they differ', () {
      expect(toldApart(['a', 'a'], [(_) => 'there', (i) => '9:0$i']), ['a · there · 9:00', 'a · there · 9:01']);
    });

    test('a number when nothing else is known', () {
      expect(toldApart(['a', 'a'], [(_) => null]), ['a · 1', 'a · 2']);
    });
  });
}
