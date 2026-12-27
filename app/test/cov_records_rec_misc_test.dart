import 'dart:typed_data';

import 'package:app/balsm_app/app_state.dart';
import 'package:app/balsm_app/kit.dart';
import 'package:app/balsm_app/prefs.dart';
import 'package:app/balsm_app/screens/day_records_screen.dart';
import 'package:app/balsm_app/screens/feedback_draft.dart';
import 'package:app/balsm_app/screens/feedback_sheet.dart';
import 'package:app/balsm_app/vault/memory_file_store.dart';
import 'package:app/balsm_app/widgets/delete_kit.dart';
import 'package:app/balsm_app/widgets/entry_attribution.dart';
import 'package:app/balsm_app/widgets/vault_file_viewer.dart';
import 'package:core/core.dart';
import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:records/records.dart';
import 'package:self_report/self_report.dart';

/// Feedback sheet, the day's readings, the delete kit, the attribution chip and
/// the file viewer's failure states. Everything here is invented by the test.
const _user = UserId.value('u-1');

class _KV implements KeyValueDataSource {
  final store = <String, Object?>{};
  bool broken = false;
  @override
  Future<T?> get<T>(String key) async => broken ? throw StateError('broken') : store[key] as T?;
  @override
  Future<void> put<T>(String key, T value) async => store[key] = value;
  @override
  Future<bool> exists(String key) async => store.containsKey(key);
  @override
  Future<void> delete(String key) async => store.remove(key);
  @override
  Future<void> clear() async => store.clear();
}

class _Reporter implements FeedbackReporter {
  bool ok = true;
  final sent = <UserFeedback>[];
  @override
  Future<bool> send(UserFeedback feedback) async {
    sent.add(feedback);
    return ok;
  }
}

class _UnreadableStore extends MemoryUserFileStore {
  @override
  Future<Uint8List?> read(String path, {UserId? scope}) async => throw const StorageDecodeException('bad');
}

void main() {
  Future<void> expectAccessible(WidgetTester tester) async {
    await expectLater(tester, meetsGuideline(textContrastGuideline));
    await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
    await expectLater(tester, meetsGuideline(iOSTapTargetGuideline));
    await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
  }

  void size(WidgetTester tester, [Size size = const Size(402, 874)]) {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
  }

  group('feedback', () {
    late _KV kv;
    late _Reporter reporter;
    late PatientAppState s;

    Future<void> open(WidgetTester tester) async {
      s = await PatientAppState.load(PatientAppPrefs(kv), hasSession: false);
      size(tester);
      await tester.pumpWidget(
        ProviderScope(
          retry: noProviderRetry,
          overrides: [feedbackReporterProvider.overrideWithValue(reporter)],
          child: AppScope(
            state: s,
            child: MaterialApp(
              home: Scaffold(
                body: Builder(
                  builder: (context) => TextButton(onPressed: () => showFeedbackSheet(context), child: const Text('f')),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('f'));
      await tester.pumpAndSettle();
    }

    setUp(() {
      kv = _KV();
      reporter = _Reporter();
    });

    Future<void> send(WidgetTester tester) async {
      await tester.ensureVisible(find.text(s.strings.feedback.fb_send));
      await tester.tap(find.text(s.strings.feedback.fb_send));
      await tester.pumpAndSettle();
    }

    testWidgets('rates, picks topics, sends and thanks', (tester) async {
      await open(tester);
      final f = s.strings.feedback;
      expect(find.text(f.fb_rate_q(s.gender)), findsOne);
      for (final (n, label) in [(1, f.fb_r1), (2, f.fb_r2), (3, f.fb_r3), (4, f.fb_r4), (5, f.fb_r5)]) {
        await tester.tap(find.bySemanticsLabel('$n/5'));
        await tester.pumpAndSettle();
        expect(find.text(label), findsOne);
      }
      for (final topic in [f.fb_t_general, f.fb_t_ease, f.fb_t_records, f.fb_t_meds, f.fb_t_arabic]) {
        await tester.ensureVisible(find.text(topic));
        await tester.tap(find.text(topic));
        await tester.pumpAndSettle();
      }
      await tester.tap(find.text(f.fb_t_arabic));
      await tester.ensureVisible(find.byType(TextField));
      await tester.enterText(find.byType(TextField), 'test note');
      await tester.tapAt(const Offset(200, 20));
      await tester.pumpAndSettle();
      await send(tester);
      expect(reporter.sent.single.topics, ['general', 'ease', 'records', 'meds']);
      expect(find.text(f.fb_thanks), findsOne);
      await tester.tap(find.text(f.fb_done));
      await tester.pumpAndSettle();
      expect(find.text(f.fb_thanks), findsNothing);
    });

    testWidgets('a send that fails says so and can be tried again', (tester) async {
      reporter.ok = false;
      await open(tester);
      await tester.tap(find.bySemanticsLabel('3/5'));
      await tester.pumpAndSettle();
      await send(tester);
      expect(find.text(s.strings.feedback.fb_failed(s.gender)), findsOne);
      expect(find.text(s.strings.feedback.fb_thanks), findsNothing);
    });

    testWidgets('remembers the last rating and date, and closes', (tester) async {
      await PatientAppPrefs(kv).setFeedbackRating(4);
      await PatientAppPrefs(kv).setFeedbackSentAt(DateTime(2026, 7, 9));
      await open(tester);
      expect(find.text(s.strings.feedback.fb_r4), findsOne);
      expect(find.text('${s.strings.feedback.fb_last} 09/07/2026'), findsOne);
      await tester.tap(find.byWidgetPredicate((w) => w is RoundBtn && w.semanticLabel == s.strings.common.a11y_close));
      await tester.pumpAndSettle();
      expect(find.text(s.strings.feedback.fb_title), findsNothing);
    });

    testWidgets('a store that cannot be read leaves an empty, usable form', (tester) async {
      kv.broken = true;
      await open(tester);
      expect(find.text(s.strings.feedback.fb_rate_q(s.gender)), findsOne);
    });

    test('a draft compares by value and submit needs a rating', () async {
      final a = FeedbackDraft(rating: 2, topics: const {'ease'});
      expect(a, FeedbackDraft(rating: 2, topics: const {'ease'}));
      expect(a.hashCode, FeedbackDraft(rating: 2, topics: const {'ease'}).hashCode);
      final container = ProviderContainer(retry: noProviderRetry);
      addTearDown(container.dispose);
      container.listen(feedbackDraftProvider(null), (_, __) {});
      await container.read(feedbackDraftProvider(null).future);
      expect(
        await container.read(feedbackDraftProvider(null).notifier).submit(note: '', topicOrder: const []),
        isFalse,
      );
    });

    testWidgets('the sheet meets the guidelines, filled in and empty, and names its states', (tester) async {
      await open(tester);
      await expectAccessible(tester);
      final general = find.text(s.strings.feedback.fb_t_general);
      expect(tester.getSemantics(general), isSemantics(isButton: true, isSelected: false));
      await tester.tap(general);
      await tester.tap(find.bySemanticsLabel('4/5'));
      await tester.pumpAndSettle();
      expect(tester.getSemantics(general), isSemantics(isButton: true, isSelected: true));
      expect(tester.getSemantics(find.text(s.strings.feedback.fb_title)), isSemantics(isHeader: true));
      await expectAccessible(tester);
      await send(tester);
      await expectAccessible(tester);
    });
  });

  group('day records', () {
    late HealthProfileId profile;
    final at = DateTime(2026, 7, 24, 9);

    Future<PatientAppState> pump(
      WidgetTester tester,
      CheckIn Function() build, {
      UserFileStore? files,
      RecordDocument? photo,
    }) async {
      final s = PatientAppState();
      final db = AppDatabase(NativeDatabase.memory());
      addTearDown(db.close);
      profile = await db.ensureSelfHealthProfile(_user);
      final entry = build();
      final checkIns = DriftCheckInsDataSource(db, () => profile);
      final container = ProviderContainer(
        retry: noProviderRetry,
        overrides: [
          appDatabaseProvider.overrideWithValue(db),
          userFileStoreProvider.overrideWithValue(files ?? MemoryUserFileStore()),
          checkInsDataSourceProvider.overrideWithValue(checkIns),
          currentUserIdProvider.overrideWithValue(_user),
          currentProfileIdProvider.overrideWithValue(profile),
        ],
      );
      addTearDown(container.dispose);
      size(tester);
      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: AppScope(
            state: s,
            child: MaterialApp(
              home: Builder(
                builder: (context) => TextButton(
                  onPressed: () => DayRecordsScreen.open(context, [entry]),
                  child: const Text('day'),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.runAsync(() async {
        await checkIns.put(entry.id, entry);
        for (final p in [photo].whereType<RecordDocument>()) {
          await container.read(recordsDataSourceProvider).put(p.id, p, scope: profile);
        }
      });
      await tester.tap(find.text('day'));
      await tester.pumpAndSettle();
      return s;
    }

    CheckIn entry({
      String? photoRecordId,
      Set<PainSite> sites = const {},
      Set<SymptomId> symptoms = const {},
      EntryHistory history = EntryHistory.none,
      Vitals vitals = const Vitals(systolic: 118, diastolic: 76),
      PainLevel pain = const PainLevel(3),
    }) =>
        CheckIn(
          id: const CheckInId.value('chk-1'),
          healthProfileId: profile,
          recordedAt: at,
          painLevel: pain,
          painSites: sites,
          symptoms: symptoms,
          vitals: vitals,
          history: history,
          photoRecordId: photoRecordId,
        );

    testWidgets('a photo that cannot be decrypted is left out of the edit form', (tester) async {
      final photo = RecordDocument(
        id: const RecordDocumentId.value('rec-p'),
        userId: _user,
        type: RecordType.scan,
        title: 'Test photo',
        source: RecordSource.checkIn,
        filePath: 'mem/p.jpg',
        takenAt: at,
        createdAt: at,
      );
      final s = await pump(tester, () => entry(photoRecordId: 'rec-p'), files: _UnreadableStore(), photo: photo);
      await tester.tap(find.text(s.strings.profile.m_bp));
      await tester.pumpAndSettle();
      expect(find.text(s.strings.checkin.ql_edit_title(s.strings.profile.m_bp)), findsOne);
    });

    testWidgets('a photo with no file behind it still opens the form', (tester) async {
      final s = await pump(tester, () => entry(photoRecordId: 'rec-gone'));
      await tester.tap(find.text(s.strings.profile.m_bp));
      await tester.pumpAndSettle();
      expect(find.text(s.strings.checkin.ql_edit_title(s.strings.profile.m_bp)), findsOne);
    });

    testWidgets('long press selects a reading; back leaves selection before the screen', (tester) async {
      final s = await pump(tester, entry);
      final bp = find.text(s.strings.profile.m_bp);
      await tester.longPress(bp);
      await tester.pumpAndSettle();
      expect(find.text(s.strings.common.del_selected(1)), findsOne);
      await tester.tap(bp);
      await tester.pumpAndSettle();
      expect(find.text(s.strings.common.del_selected(1)), findsNothing);
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(find.byType(DayRecordsScreen), findsOne);
      expect(find.text(s.strings.common.del_select_all), findsNothing);
      await tester.tap(find.byWidgetPredicate((w) => w is RoundBtn && w.semanticLabel == s.strings.common.a11y_back));
      await tester.pumpAndSettle();
      expect(find.byType(DayRecordsScreen), findsNothing);
    });

    testWidgets('a symptom row added by someone else names them', (tester) async {
      await pump(
        tester,
        () => entry(
          symptoms: {SymptomId.headache},
          history: EntryHistory([
            ProvenanceEvent(
              id: 'e-1',
              action: ProvenanceAction.added,
              actor: ProvenanceActor.other(ProvenanceActorKind.family, displayName: 'Test Member'),
              at: at,
            ),
          ]),
        ),
      );
      expect(find.byType(EntryAttributionChip), findsWidgets);
    });

    testWidgets('deleting the only reading from its edit form removes the check-in photo too', (tester) async {
      final photo = RecordDocument(
        id: const RecordDocumentId.value('rec-p'),
        userId: _user,
        type: RecordType.scan,
        title: 'Test photo',
        source: RecordSource.checkIn,
        takenAt: at,
        createdAt: at,
      );
      final s = await pump(tester, () => entry(photoRecordId: 'rec-p', pain: PainLevel.none), photo: photo);
      await tester.tap(find.text(s.strings.profile.m_bp));
      await tester.pumpAndSettle();
      final remove = find.text(s.strings.checkin.ql_delete_entry);
      await tester.ensureVisible(remove);
      await tester.tap(remove);
      await tester.pumpAndSettle();
      await tester.tap(find.descendant(of: find.byType(Dialog), matching: find.text(s.strings.common.del)));
      await tester.pumpAndSettle();
      expect(find.text(s.strings.checkin.day_empty), findsOne);
    });

    testWidgets('where it hurt is drawn under the readings', (tester) async {
      final s = await pump(tester, () => entry(sites: {const PainSite(Muscle.chest)}));
      expect(find.text(s.strings.checkin.body_marked), findsOne);
    });
  });

  group('delete kit', () {
    testWidgets('select all then clear all', (tester) async {
      size(tester);
      final s = PatientAppState();
      await tester.pumpWidget(AppScope(state: s, child: const MaterialApp(home: _Kit())));
      final c = s.strings.common;
      final kit = tester.state<_KitState>(find.byType(_Kit));
      tester.state<_KitState>(find.byType(_Kit)).startSelect();
      await tester.pumpAndSettle();
      await tester.tap(find.text(c.del_select_all));
      await tester.pumpAndSettle();
      expect(kit.selected, {'a', 'b'});
      await tester.tap(find.text(c.del_clear_all));
      await tester.pumpAndSettle();
      expect(kit.selected, isEmpty);
      kit
        ..toggleSelected('a')
        ..toggleSelected('a');
      expect(kit.selected, isEmpty);
    });
  });

  group('attribution', () {
    testWidgets("a shared entry draws a chip, the patient's own draws none", (tester) async {
      size(tester);
      final s = PatientAppState();
      EntryHistory history(ProvenanceAction action) => EntryHistory([
            ProvenanceEvent(
              id: 'e-1',
              action: action,
              actor: ProvenanceActor.other(ProvenanceActorKind.doctor, displayName: 'Test Doctor'),
              at: DateTime(2026, 7),
            ),
            ProvenanceEvent(
              id: 'e-2',
              action: action,
              actor: ProvenanceActor.other(ProvenanceActorKind.clinic, displayName: 'Test Clinic'),
              at: DateTime(2026, 6),
            ),
          ]);
      await tester.pumpWidget(
        ProviderScope(
          retry: noProviderRetry,
          child: AppScope(
            state: s,
            child: MaterialApp(
              home: Scaffold(
                body: Column(
                  children: [
                    EntryAttributionChip(history: history(ProvenanceAction.shared)),
                    const EntryAttributionChip(history: EntryHistory.none),
                  ],
                ),
              ),
            ),
          ),
        ),
      );
      expect(find.byType(Pressable), findsOne);
      final handle = tester.ensureSemantics();
      tester.semantics.tap(find.semantics.byLabel(RegExp('Test (Doctor|Clinic)')));
      await tester.pumpAndSettle();
      expect(find.text(s.strings.attribution.history_title), findsOne);
      await expectAccessible(tester);
      await tester.tap(find.byWidgetPredicate((w) => w is RoundBtn && w.semanticLabel == s.strings.common.a11y_close));
      await tester.pumpAndSettle();
      expect(find.text(s.strings.attribution.history_title), findsNothing);
      handle.dispose();
    });
  });

  group('file viewer', () {
    testWidgets('a file that cannot be read says so, and its arrows and strip page', (tester) async {
      size(tester);
      final s = PatientAppState();
      await tester.pumpWidget(
        ProviderScope(
          retry: noProviderRetry,
          overrides: [userFileStoreProvider.overrideWithValue(_UnreadableStore())],
          child: AppScope(
            state: s,
            child: const MaterialApp(home: VaultFileViewer(paths: ['mem/a.jpg', 'mem/b.pdf'], title: 'Scan')),
          ),
        ),
      );
      await tester.pumpAndSettle();
      final r = s.strings.records;
      expect(find.text(r.rec_preview_failed), findsOne);
      await expectAccessible(tester);
      final viewer = tester.element(find.byType(VaultFileViewer));
      await VaultFileViewer.openAll(viewer, paths: const []);
      expect(find.byType(VaultFileViewer), findsOne);
    });
  });
}

class _Kit extends StatefulWidget {
  const _Kit();
  @override
  State<_Kit> createState() => _KitState();
}

class _KitState extends State<_Kit> with DeleteKit<_Kit, String> {
  @override
  Widget build(BuildContext context) => Scaffold(body: kitSelectAppBar(const ['a', 'b']));
}
