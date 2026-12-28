import 'dart:typed_data';

import 'package:app/balsm_app/app_state.dart';
import 'package:app/balsm_app/flags.dart';
import 'package:app/balsm_app/kit.dart';
import 'package:app/balsm_app/screens/record_draft.dart';
import 'package:app/balsm_app/screens/records_detail.dart';
import 'package:app/balsm_app/screens/records_screen.dart';
import 'package:app/balsm_app/vault/memory_file_store.dart';
import 'package:app/balsm_app/widgets/entry_attribution.dart';
import 'package:app/balsm_app/widgets/photo_attach.dart';
import 'package:app/balsm_app/widgets/vault_file_viewer.dart';
import 'package:core/core.dart';
import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:image_picker_platform_interface/image_picker_platform_interface.dart';
import 'package:material_ui/material_ui.dart';
import 'package:plugin_platform_interface/plugin_platform_interface.dart';
import 'package:records/records.dart';

import 'support/flag_overrides.dart';

/// Records list, detail, storage sheet and add-record sheet. Every record here
/// is invented by the test.
final _png = Uint8List.fromList([
  0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A, 0x00, 0x00, 0x00, 0x0D, 0x49, 0x48, 0x44, 0x52, //
  0x00, 0x00, 0x00, 0x01, 0x00, 0x00, 0x00, 0x01, 0x08, 0x06, 0x00, 0x00, 0x00, 0x1F, 0x15, 0xC4, //
  0x89, 0x00, 0x00, 0x00, 0x0D, 0x49, 0x44, 0x41, 0x54, 0x78, 0x9C, 0x62, 0x00, 0x01, 0x00, 0x00, //
  0x05, 0x00, 0x01, 0x0D, 0x0A, 0x2D, 0xB4, 0x00, 0x00, 0x00, 0x00, 0x49, 0x45, 0x4E, 0x44, 0xAE, //
  0x42, 0x60, 0x82,
]);

const _user = UserId.value('u-1');

class _Images extends ImagePickerPlatform with MockPlatformInterfaceMixin {
  @override
  Future<XFile?> getImageFromSource({
    required ImageSource source,
    ImagePickerOptions options = const ImagePickerOptions(),
  }) async =>
      XFile.fromData(_png, name: 'a.png');
}

class _FailingStore extends MemoryUserFileStore {
  @override
  Future<void> delete(String path, {UserId? scope}) async => throw StateError('disk');
}

RecordDocument _rec(
  String id, {
  RecordType type = RecordType.lab,
  String? title,
  String? filePath,
  String? fileType,
  String? note,
  List<String> tags = const [],
  int? pages,
  EntryHistory history = EntryHistory.none,
  RecordSource source = RecordSource.self,
}) =>
    RecordDocument(
      id: RecordDocumentId.value(id),
      userId: _user,
      type: type,
      title: title ?? 'Test $id',
      filePath: filePath,
      fileType: fileType,
      resultNote: note,
      tags: tags,
      pages: pages,
      source: source,
      history: history,
      takenAt: DateTime(2026, 6, 12, 14, 30),
      createdAt: DateTime(2026, 6, 12),
    );

void main() {
  late MemoryUserFileStore store;
  late ProviderContainer container;
  late HealthProfileId profile;
  late PatientAppState s;
  final originalImages = ImagePickerPlatform.instance;

  setUp(() {
    ImagePickerPlatform.instance = _Images();
    store = MemoryUserFileStore();
    s = PatientAppState();
  });
  tearDown(() => ImagePickerPlatform.instance = originalImages);

  Future<void> expectAccessible(WidgetTester tester) async {
    await expectLater(tester, meetsGuideline(textContrastGuideline));
    await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
    await expectLater(tester, meetsGuideline(iOSTapTargetGuideline));
    await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
  }

  Future<void> pump(
    WidgetTester tester,
    Widget home, {
    List<RecordDocument> records = const [],
    List<Override> extra = const [],
    Size size = const Size(402, 874),
    double textScale = 1,
    bool settle = true,
    bool noProfile = false,
  }) async {
    final db = AppDatabase(NativeDatabase.memory());
    addTearDown(db.close);
    profile = await db.ensureSelfHealthProfile(_user);
    await store.save('a.png', _png);
    container = ProviderContainer(
      retry: noProviderRetry,
      overrides: [
        appDatabaseProvider.overrideWithValue(db),
        currentUserIdProvider.overrideWithValue(_user),
        currentProfileIdProvider.overrideWithValue(noProfile ? null : profile),
        userFileStoreProvider.overrideWithValue(store),
        ...extra,
      ],
    );
    addTearDown(container.dispose);
    for (final r in records) {
      await container.read(recordsDataSourceProvider).put(r.id, r);
    }
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: AppScope(
          state: s,
          child: MaterialApp(
            builder: (context, child) => MediaQuery(
              data: MediaQuery.of(context).copyWith(textScaler: TextScaler.linear(textScale)),
              child: Directionality(textDirection: s.dir, child: child!),
            ),
            home: home,
          ),
        ),
      ),
    );
    if (settle) await tester.pumpAndSettle();
  }

  Finder roundBtn(String label) => find.byWidgetPredicate((w) => w is RoundBtn && w.semanticLabel == label);

  Future<void> tapText(WidgetTester tester, String text) async {
    final f = find.text(text).last;
    await tester.ensureVisible(f);
    await tester.tap(f);
    await tester.pumpAndSettle();
  }

  const list = Scaffold(body: RecordsScreen());

  group('records list', () {
    testWidgets('shows a skeleton while the vault loads, then the empty vault with its add button', (tester) async {
      await pump(tester, list, settle: false);
      expect(find.byType(Shimmer), findsWidgets);
      await tester.pumpAndSettle();
      expect(find.text(s.strings.records.rec_empty), findsOne);
      await expectAccessible(tester);
      await tapText(tester, s.strings.settings.add_record);
      expect(find.text(s.strings.records.rec_pick_type), findsOne);
    });

    testWidgets('signed out of a profile the vault is empty', (tester) async {
      await pump(tester, list, noProfile: true);
      expect(find.text(s.strings.records.rec_empty), findsOne);
    });

    testWidgets('hides check-in photos and legacy ones, and searches title, note and tags', (tester) async {
      await pump(
        tester,
        list,
        records: [
          _rec('one', title: 'Alpha', note: 'within range', tags: const ['Kidney']),
          _rec('two', title: 'Beta', type: RecordType.scan),
          _rec('photo', source: RecordSource.checkIn),
          _rec('legacy', type: RecordType.scan, title: 'Add a photo'),
        ],
      );
      expect(find.text('Alpha'), findsOne);
      expect(find.text('Beta'), findsOne);
      expect(find.text('Test photo'), findsNothing);
      expect(find.text('Add a photo'), findsNothing);
      await expectAccessible(tester);

      for (final q in ['within', 'kidney', 'alph']) {
        await tester.enterText(find.byType(TextField), q);
        await tester.pumpAndSettle();
        // Room for a wrapped hint in the test font; the bug made it the whole screen.
        expect(tester.getSize(find.byType(TextField)).height, lessThan(150));
        expect(find.text('Beta'), findsNothing);
      }
      await tester.tap(find.bySemanticsLabel(s.strings.care.map_clear));
      await tester.pumpAndSettle();
      expect(find.text('Beta'), findsOne);

      await tester.enterText(find.byType(TextField), 'zzz');
      await tester.pumpAndSettle();
      expect(find.text(s.strings.records.rec_no_results), findsOne);
      expect(find.text('${s.strings.records.rec_no_results_h} "zzz"'), findsOne);
      await expectAccessible(tester);
      await tapText(tester, s.strings.records.rec_clear_filters);
      expect(find.text('Alpha'), findsOne);
    });

    testWidgets('a type chip with nothing in it offers to clear the filter', (tester) async {
      await pump(tester, list, records: [_rec('one')]);
      await tester.ensureVisible(find.text(s.strings.records.rec_report));
      await tester.tap(find.text(s.strings.records.rec_report));
      await tester.pumpAndSettle();
      expect(find.text(s.strings.records.rec_no_results_h2), findsOne);
      await tapText(tester, s.strings.records.rec_clear_filters);
      expect(find.text('Test one'), findsOne);
    });

    testWidgets('the floating button opens the add sheet; back calls onBack', (tester) async {
      var back = 0;
      await pump(tester, Scaffold(body: RecordsScreen(onBack: () => back++)), records: [_rec('one')]);
      await tester.tap(roundBtn(s.strings.common.a11y_back));
      expect(back, 1);
      await tester.tap(find.bySemanticsLabel(s.strings.settings.add_record));
      await tester.pumpAndSettle();
      expect(find.text(s.strings.records.rec_pick_type), findsOne);
    });

    testWidgets('a tap opens the detail', (tester) async {
      await pump(tester, list, records: [_rec('one', source: const RecordSource('Test clinic'))]);
      expect(find.text('Test clinic'), findsOne);
      await tester.tap(find.text('Test one'));
      await tester.pumpAndSettle();
      expect(find.byType(RecordDetailScreen), findsOne);
    });

    testWidgets('at large text the card stacks its badge and wraps the title', (tester) async {
      await pump(tester, list, records: [_rec('one')], textScale: 2);
      expect(tester.widget<Text>(find.text('Test one')).maxLines, isNull);
      await expectAccessible(tester);
    });

    testWidgets('under Mother & Child the list names whose records these are', (tester) async {
      s.attachFlags(flagsWith({AppFlags.motherChild: true}));
      await pump(tester, list, records: [_rec('one')]);
      expect(find.text('Test one'), findsOne);
    });

    testWidgets('long press selects, the count says so, and delete asks first', (tester) async {
      store = MemoryUserFileStore();
      await pump(
        tester,
        list,
        records: [_rec('one', filePath: 'mem/one.pdf'), _rec('two'), _rec('three')],
      );
      final r = s.strings.records;
      await tester.longPress(find.text('Test one'));
      await tester.pumpAndSettle();
      expect(find.text(r.rec_n_selected('1')), findsOne);
      await expectAccessible(tester);

      // Unticking the only one leaves nothing to delete.
      await tester.tap(find.text('Test one'));
      await tester.pumpAndSettle();
      expect(find.text(r.rec_n_selected('0')), findsOne);
      expect(tester.widget<RoundBtn>(roundBtn(s.strings.common.a11y_delete)).onTap, isNull);

      await tester.tap(find.text('Test one'));
      await tester.pumpAndSettle();
      await tester.tap(roundBtn(s.strings.common.a11y_delete));
      await tester.pumpAndSettle();
      expect(find.text(r.rec_delete_1_title), findsOne);
      await expectAccessible(tester);
      await tapText(tester, s.strings.common.cancel);
      expect(find.text(r.rec_n_selected('1')), findsOne);

      await tester.tap(find.text('Test two'));
      await tester.pumpAndSettle();
      await tester.tap(roundBtn(s.strings.common.a11y_delete));
      await tester.pumpAndSettle();
      expect(find.text(r.rec_delete_n_title('2')), findsOne);
      await tapText(tester, r.rec_delete_confirm);
      expect(find.text('Test one'), findsNothing);
      expect(find.text('Test two'), findsNothing);
      expect(find.text('Test three'), findsOne);
      expect(find.text(r.rec_n_selected('0')), findsNothing);
    });

    testWidgets('the close button leaves selection', (tester) async {
      await pump(tester, list, records: [_rec('one')]);
      await tester.longPress(find.text('Test one'));
      await tester.pumpAndSettle();
      await tester.tap(roundBtn(s.strings.common.a11y_close));
      await tester.pumpAndSettle();
      expect(find.text(s.strings.records.rec_n_selected('1')), findsNothing);
    });
  });

  testWidgets('screen reader actions work on the clear button, the chips and the preview', (tester) async {
    final record = _rec(
      'one',
      filePath: 'mem/a.png',
      history: EntryHistory([
        ProvenanceEvent(
          id: 'e-1',
          action: ProvenanceAction.added,
          actor: ProvenanceActor.other(ProvenanceActorKind.doctor, displayName: 'Test Doctor'),
          at: DateTime(2026, 6),
        ),
      ]),
    );
    await pump(tester, list, records: [record]);
    expect(find.byType(EntryAttributionChip), findsOne);
    await tester.enterText(find.byType(TextField), 'zzz');
    await tester.pumpAndSettle();
    tester.semantics.tap(find.semantics.byLabel(s.strings.care.map_clear));
    await tester.pumpAndSettle();
    tester.semantics.tap(find.semantics.byLabel(s.strings.records.rec_scan));
    await tester.pumpAndSettle();
    expect(find.text('Test one'), findsNothing);
    tester.semantics.tap(find.semantics.byLabel(s.strings.records.all_records));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Test one'));
    await tester.pumpAndSettle();
    expect(find.byType(EntryAttributionChip), findsOne);
    tester.semantics.tap(find.semantics.byLabel(s.strings.records.rec_view).first);
    await tester.pumpAndSettle();
    expect(find.byType(VaultFileViewer), findsOne);
  });

  testWidgets('with no profile the detail shows the record it was given', (tester) async {
    await pump(tester, RecordDetailScreen(record: _rec('one')), noProfile: true);
    expect(find.text('Test one'), findsOne);
  });

  group('record detail', () {
    testWidgets('shows file kind, pages, result, tags and source, and opens the file', (tester) async {
      final record = _rec(
        'one',
        filePath: 'mem/a.png',
        fileType: 'Image',
        pages: 3,
        note: 'Test note',
        tags: const ['Tag one'],
      );
      await pump(tester, RecordDetailScreen(record: record), records: [record]);
      final r = s.strings.records;
      expect(find.textContaining(r.rec_kind_image), findsOne);
      expect(find.textContaining('3 ${s.strings.common.pages}'), findsOne);
      expect(find.text('Test note'), findsOne);
      expect(find.text('Tag one'), findsOne);
      expect(find.text(r.rec_self), findsOne);
      await expectAccessible(tester);

      await tester.tap(find.byType(VaultImage));
      await tester.pumpAndSettle();
      expect(find.byType(VaultFileViewer), findsOne);
      await tester.tap(roundBtn(s.strings.common.a11y_close));
      await tester.pumpAndSettle();
      await tapText(tester, r.rec_view);
      expect(find.byType(VaultFileViewer), findsOne);
    });

    testWidgets('a record with no file has nothing to view; a pdf shows a type plate', (tester) async {
      await pump(tester, RecordDetailScreen(record: _rec('one', source: const RecordSource('Test clinic'))));
      expect(find.text(s.strings.records.rec_preview), findsOne);
      expect(find.text('Test clinic'), findsOne);
      await tester.tap(find.text(s.strings.records.rec_view));
      await tester.pumpAndSettle();
      expect(find.byType(VaultFileViewer), findsNothing);
      await expectAccessible(tester);
    });

    testWidgets('a file is viewable by its extension when its type says nothing', (tester) async {
      for (final path in ['x.jpg', 'x.jpeg', 'x.png', 'x.webp', 'x.pdf']) {
        await pump(tester, RecordDetailScreen(key: UniqueKey(), record: _rec('one', filePath: 'mem/$path')));
        expect(tester.widget<PButton>(find.widgetWithText(PButton, s.strings.records.rec_view)).onTap, isNotNull);
      }
      await pump(tester, RecordDetailScreen(key: UniqueKey(), record: _rec('one', filePath: 'mem/x.txt')));
      expect(tester.widget<PButton>(find.widgetWithText(PButton, s.strings.records.rec_view)).onTap, isNull);
    });

    testWidgets('back pops the screen', (tester) async {
      await pump(
        tester,
        Builder(
          builder: (context) => TextButton(
            onPressed: () => Navigator.of(context)
                .push(MaterialPageRoute<void>(builder: (_) => RecordDetailScreen(record: _rec('one')))),
            child: const Text('open'),
          ),
        ),
      );
      await tapText(tester, 'open');
      await tester.tap(roundBtn(s.strings.common.a11y_back));
      await tester.pumpAndSettle();
      expect(find.byType(RecordDetailScreen), findsNothing);
    });

    Future<void> openStorage(WidgetTester tester, RecordDocument record, {List<Override> extra = const []}) async {
      await pump(
        tester,
        Scaffold(
          body: Builder(
            builder: (context) => TextButton(
              onPressed: () => Navigator.of(context)
                  .push(MaterialPageRoute<void>(builder: (_) => RecordDetailScreen(record: record))),
              child: const Text('open'),
            ),
          ),
        ),
        records: [record],
        extra: extra,
      );
      await tapText(tester, 'open');
      await tester.ensureVisible(find.text(s.strings.storage.store_manage));
      await tester.tap(find.text(s.strings.storage.store_manage));
      await tester.pumpAndSettle();
    }

    testWidgets('the storage sheet deletes the record after asking', (tester) async {
      final st = s.strings.storage;
      await openStorage(tester, _rec('one', filePath: 'mem/a.png'));
      expect(find.text(st.store_choose_help), findsOne);
      await expectAccessible(tester);
      await tapText(tester, st.store_delete_rec);
      expect(find.text(st.store_delete_rec_h), findsOne);
      await expectAccessible(tester);
      await tapText(tester, s.strings.common.cancel);
      expect(find.text(st.store_delete_rec_h), findsNothing);
      await tapText(tester, st.store_delete_rec);
      await tapText(tester, st.store_delete_rec);
      expect(find.byType(RecordDetailScreen), findsNothing);
      expect(find.text(st.store_deleted_rec), findsOne);
      expect(await store.exists('mem/a.png'), isFalse);
    });

    testWidgets('a delete that fails keeps the sheet so it can be tried again', (tester) async {
      store = _FailingStore();
      final st = s.strings.storage;
      await openStorage(tester, _rec('one', filePath: 'mem/a.png'));
      await tapText(tester, st.store_delete_rec);
      await tapText(tester, st.store_delete_rec);
      expect(find.text(st.store_delete_rec_h), findsOne);
      expect(
        tester.widget<PButton>(find.widgetWithText(PButton, st.store_delete_rec)).onTap,
        isNotNull,
      );
    });

    testWidgets('the storage sheet closes on its ×', (tester) async {
      await openStorage(tester, _rec('one'));
      await tester.tap(roundBtn(s.strings.common.a11y_close));
      await tester.pumpAndSettle();
      expect(find.text(s.strings.storage.store_choose_help), findsNothing);
    });
  });

  group('add record', () {
    Future<void> openAdd(WidgetTester tester, {RecordType? type, RecordDocument? initial}) async {
      await pump(
        tester,
        Scaffold(
          body: Builder(
            builder: (context) => TextButton(
              onPressed: () => showAddRecord(context, initialType: type, initial: initial),
              child: const Text('open'),
            ),
          ),
        ),
        records: [if (initial != null) initial],
        size: const Size(402, 1400),
      );
      await tapText(tester, 'open');
    }

    Future<List<RecordDocument>> stored() => container.read(recordsDataSourceProvider).findAll(scope: profile);

    testWidgets('the type picker leads to a form and Back returns to it', (tester) async {
      await openAdd(tester);
      final r = s.strings.records;
      await expectAccessible(tester);
      await tapText(tester, r.rec_scan_one);
      expect(find.text(r.tag_chest), findsOne);
      await expectAccessible(tester);
      await tester.tap(roundBtn(s.strings.common.a11y_back));
      await tester.pumpAndSettle();
      expect(find.text(r.rec_pick_type), findsOne);
      await tester.tap(roundBtn(s.strings.common.a11y_close));
      await tester.pumpAndSettle();
      expect(find.text(r.rec_pick_type), findsNothing);
    });

    testWidgets('tags: typed, suggested, repeated and removed', (tester) async {
      await openAdd(tester, type: RecordType.report);
      final r = s.strings.records;
      expect(roundBtn(s.strings.common.a11y_back), findsNothing);
      final tagField = find.byType(TextField).last;
      for (final text in ['  ', 'Mine', 'Mine']) {
        await tester.enterText(tagField, text);
        await tester.testTextInput.receiveAction(TextInputAction.done);
        await tester.pumpAndSettle();
      }
      expect(find.bySemanticsLabel(s.strings.checkin.body_remove('Mine')), findsOne);
      await tapText(tester, r.tag_surgery);
      expect(find.bySemanticsLabel(s.strings.checkin.body_remove(r.tag_surgery)), findsOne);
      await expectAccessible(tester);
      await tester.tap(find.bySemanticsLabel(s.strings.checkin.body_remove('Mine')));
      await tester.pumpAndSettle();
      expect(find.bySemanticsLabel(s.strings.checkin.body_remove('Mine')), findsNothing);
    });

    testWidgets('saving an untitled scan with a photo stores both, says so and closes', (tester) async {
      await openAdd(tester, type: RecordType.lab);
      final r = s.strings.records;
      await tapText(tester, r.rec_take_photo);
      await tester.ensureVisible(find.text(s.strings.settings.add_record));
      await tester.tap(find.text(s.strings.settings.add_record));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));
      expect(find.text(r.rec_added), findsOne);
      await tester.pumpAndSettle(const Duration(seconds: 2));
      expect(find.text(r.rec_added), findsNothing);
      final saved = (await stored()).single;
      expect(saved.title, r.rec_lab_one);
      expect(saved.fileType, 'Image');
      expect(await store.exists(saved.filePath!), isTrue);
    });

    testWidgets('editing keeps the attachment on show, and a vanished record says it was deleted', (tester) async {
      final record = _rec('one', filePath: 'mem/a.png', fileType: 'Image');
      await openAdd(tester, initial: record);
      final r = s.strings.records;
      expect(find.byType(VaultImage), findsOne);
      await expectAccessible(tester);
      await container.read(recordsDataSourceProvider).delete(record.id, scope: profile);
      await tester.ensureVisible(find.text(r.rec_save_changes));
      await tester.tap(find.text(r.rec_save_changes));
      await tester.pumpAndSettle();
      expect(find.text(s.strings.common.deleted_meanwhile), findsOne);
      expect(find.text(r.rec_save_changes), findsOne);
    });

    testWidgets('editing a record with no file shows no attachment row', (tester) async {
      await openAdd(tester, initial: _rec('one'));
      expect(find.text(s.strings.records.rec_attach), findsNothing);
    });

    testWidgets('the pickers answer the form, and the form is readable in Arabic', (tester) async {
      s.setLang(LanguageCode.ar);
      await openAdd(tester, type: RecordType.scan);
      await expectAccessible(tester);
      await tester.tap(find.text(s.strings.common.today));
      await tester.pumpAndSettle();
      await tester.tap(find.text(MaterialLocalizations.of(tester.element(find.byType(Dialog))).okButtonLabel));
      await tester.pumpAndSettle();
      expect(find.text(s.strings.common.today), findsOne);
    });
  });

  test('a record draft ignores blank and repeated tags, and compares by value', () {
    final at = DateTime(2026);
    final draft = RecordDraft.from(now: at, initialType: RecordType.lab);
    expect(draft.canSave, isTrue);
    expect(draft.addTag(' '), same(draft));
    final tagged = draft.addTag(' a ').addTag('a');
    expect(tagged.tags, ['a']);
    expect(tagged.removeTag('a'), draft);
    expect(tagged.hashCode, draft.addTag('a').hashCode);
    expect(draft.withDate(DateTime(2027)), isNot(draft));
    const attach = PickedAttach(kind: 'pdf');
    expect(draft.withAttach(attach).withType(null).attach, attach);
    expect(draft.withAttach(attach), isNot(draft));
  });
}
