import 'package:app/balsm_app/app_state.dart';
import 'package:app/balsm_app/vault/memory_file_store.dart';
import 'package:app/balsm_app/widgets/attachment_thumb.dart';
import 'package:app/balsm_app/widgets/photo_attach.dart';
import 'package:app/balsm_app/widgets/vault_file_viewer.dart';
import 'package:core/core.dart';
import 'package:drift/native.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image_picker_platform_interface/image_picker_platform_interface.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pdfrx/pdfrx.dart';
import 'package:plugin_platform_interface/plugin_platform_interface.dart';
import 'package:records/records.dart';

/// The attachment pickers, sheets, dropzone and thumbnails. Every file, link
/// and record here is invented by the test.
final _png = Uint8List.fromList([
  0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A, 0x00, 0x00, 0x00, 0x0D, 0x49, 0x48, 0x44, 0x52, //
  0x00, 0x00, 0x00, 0x01, 0x00, 0x00, 0x00, 0x01, 0x08, 0x06, 0x00, 0x00, 0x00, 0x1F, 0x15, 0xC4, //
  0x89, 0x00, 0x00, 0x00, 0x0D, 0x49, 0x44, 0x41, 0x54, 0x78, 0x9C, 0x62, 0x00, 0x01, 0x00, 0x00, //
  0x05, 0x00, 0x01, 0x0D, 0x0A, 0x2D, 0xB4, 0x00, 0x00, 0x00, 0x00, 0x49, 0x45, 0x4E, 0x44, 0xAE, //
  0x42, 0x60, 0x82,
]);

class _Images extends ImagePickerPlatform with MockPlatformInterfaceMixin {
  XFile? next;
  final sources = <ImageSource>[];

  @override
  Future<XFile?> getImageFromSource({
    required ImageSource source,
    ImagePickerOptions options = const ImagePickerOptions(),
  }) async {
    sources.add(source);
    return next;
  }
}

final class _File extends PlatformFile {
  _File(this.name);
  @override
  final String name;
  @override
  Uri get uri => Uri.parse('file:///tmp/$name');
  @override
  XFile get xFile => XFile.fromData(_png, name: name);
  @override
  Future<Uint8List> readAsBytes() async => _png;
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _Files extends FilePickerPlatform with MockPlatformInterfaceMixin {
  PlatformFile? next;

  @override
  Future<PlatformFile?> pickFile({
    String? dialogTitle,
    String? initialDirectory,
    FileType type = FileType.any,
    List<String>? allowedExtensions,
    void Function(FilePickerStatus)? onFileLoading,
    int compressionQuality = 0,
    AndroidOptions androidOptions = const AndroidOptions(),
    DarwinOptions darwinOptions = const DarwinOptions(),
    WindowsOptions windowsOptions = const WindowsOptions(),
    LinuxOptions linuxOptions = const LinuxOptions(),
    WebOptions webOptions = const WebOptions(),
  }) async =>
      next;
}

void main() {
  late _Images images;
  late _Files files;
  late PatientAppState s;
  Object? clipboardImage;
  String? clipboardText;
  final originalImages = ImagePickerPlatform.instance;

  setUp(() {
    images = _Images();
    files = _Files();
    ImagePickerPlatform.instance = images;
    FilePickerPlatform.instance = files;
    clipboardImage = null;
    clipboardText = null;
    s = PatientAppState();
  });
  tearDown(() => ImagePickerPlatform.instance = originalImages);

  void mockClipboard(WidgetTester tester) {
    final messenger = tester.binding.defaultBinaryMessenger
      ..setMockMethodCallHandler(const MethodChannel('pasteboard'), (_) async => clipboardImage)
      ..setMockMethodCallHandler(
        SystemChannels.platform,
        (call) async => call.method == 'Clipboard.getData' && clipboardText != null
            ? <String, Object?>{'text': clipboardText}
            : null,
      );
    addTearDown(() {
      messenger
        ..setMockMethodCallHandler(const MethodChannel('pasteboard'), null)
        ..setMockMethodCallHandler(SystemChannels.platform, null);
    });
  }

  Future<void> expectAccessible(WidgetTester tester) async {
    await expectLater(tester, meetsGuideline(textContrastGuideline));
    await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
    await expectLater(tester, meetsGuideline(iOSTapTargetGuideline));
    await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
  }

  Future<void> host(WidgetTester tester, Widget child) async {
    tester.view.physicalSize = const Size(402, 874);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    mockClipboard(tester);
    await tester.pumpWidget(
      ProviderScope(
        retry: noProviderRetry,
        child: AppScope(state: s, child: MaterialApp(home: Scaffold(body: child))),
      ),
    );
    await tester.pumpAndSettle();
  }

  /// Opens [pickAttachment] and returns a reader for its answer.
  Future<List<PickedAttach?>> openPicker(WidgetTester tester) async {
    final results = <PickedAttach?>[];
    await host(
      tester,
      Builder(
        builder: (context) => TextButton(
          onPressed: () async => results.add(await pickAttachment(context)),
          child: const Text('pick'),
        ),
      ),
    );
    await tester.tap(find.text('pick'));
    await tester.pumpAndSettle();
    return results;
  }

  Future<void> choose(WidgetTester tester, String label) async {
    await tester.tap(find.text(label));
    await tester.pumpAndSettle();
  }

  group('pickAttachment', () {
    testWidgets('closing the source sheet picks nothing', (tester) async {
      final results = await openPicker(tester);
      await expectAccessible(tester);
      await tester.tap(find.byIcon(LucideIcons.x));
      await tester.pumpAndSettle();
      expect(results, [null]);
    });

    testWidgets('a pdf from Files stays a pdf', (tester) async {
      files.next = _File('scan.PDF');
      final results = await openPicker(tester);
      await choose(tester, s.strings.records.att_src_files);
      expect(results.single!.kind, 'pdf');
      expect(results.single!.name, 'scan.PDF');
      expect(results.single!.bytes, _png);
    });

    testWidgets('any other file from Files is an image, and a cancel is nothing', (tester) async {
      files.next = _File('photo.jpg');
      final results = await openPicker(tester);
      await choose(tester, s.strings.records.att_src_files);
      expect(results.single!.isImage, isTrue);

      files.next = null;
      await tester.tap(find.text('pick'));
      await tester.pumpAndSettle();
      await choose(tester, s.strings.records.att_src_files);
      expect(results.last, isNull);
    });

    testWidgets('the gallery row asks the gallery; a cancel is nothing', (tester) async {
      images.next = XFile.fromData(_png, name: 'a.png');
      final results = await openPicker(tester);
      await choose(tester, s.strings.records.att_src_gallery);
      expect(images.sources, [ImageSource.gallery]);
      expect(results.single!.isImage, isTrue);

      images.next = null;
      await tester.tap(find.text('pick'));
      await tester.pumpAndSettle();
      await choose(tester, s.strings.records.att_src_gallery);
      expect(results.last, isNull);
    });

    testWidgets('paste takes a clipboard image first', (tester) async {
      clipboardImage = _png;
      clipboardText = 'https://example.test/a';
      final results = await openPicker(tester);
      await choose(tester, s.strings.records.att_src_paste);
      expect(results.single!.name, 'pasted-image');
    });

    testWidgets('paste falls back to a link, and ignores anything else', (tester) async {
      clipboardText = ' https://example.test/a ';
      final results = await openPicker(tester);
      await choose(tester, s.strings.records.att_src_paste);
      expect(results.single!.url, 'https://example.test/a');

      clipboardText = 'not a link';
      await tester.tap(find.text('pick'));
      await tester.pumpAndSettle();
      await choose(tester, s.strings.records.att_src_paste);
      expect(results.last, isNull);
    });

    testWidgets('a clipboard that cannot be read picks nothing', (tester) async {
      final results = await openPicker(tester);
      tester.binding.defaultBinaryMessenger
        ..setMockMethodCallHandler(
          const MethodChannel('pasteboard'),
          (_) async => throw PlatformException(code: 'denied'),
        )
        ..setMockMethodCallHandler(
          SystemChannels.platform,
          (_) async => throw PlatformException(code: 'denied'),
        );
      await choose(tester, s.strings.records.att_src_paste);
      expect(results, [null]);
    });

    testWidgets('the link sheet flags a bad address, pastes, and returns a good one', (tester) async {
      final results = await openPicker(tester);
      final r = s.strings.records;
      await choose(tester, r.att_src_url);
      await expectAccessible(tester);
      expect(find.text(r.att_url_note), findsOne);

      await tester.enterText(find.byType(TextField), 'nope');
      await tester.pumpAndSettle();
      expect(find.text(r.att_url_bad), findsOne);

      // An empty clipboard leaves the field alone.
      await tester.tap(find.text(s.strings.care.care_paste));
      await tester.pumpAndSettle();
      expect(find.widgetWithText(TextField, 'nope'), findsOne);

      clipboardText = 'https://example.test/b';
      await tester.tap(find.text(s.strings.care.care_paste));
      await tester.pumpAndSettle();
      await tester.tap(find.text(s.strings.common.continue_));
      await tester.pumpAndSettle();
      expect(results.single!.url, 'https://example.test/b');
    });

    testWidgets('closing the link sheet picks nothing', (tester) async {
      final results = await openPicker(tester);
      await choose(tester, s.strings.records.att_src_url);
      await tester.tap(find.byIcon(LucideIcons.x));
      await tester.pumpAndSettle();
      expect(results, [null]);
    });

    testWidgets('a second pick while one is open is ignored', (tester) async {
      images.next = XFile.fromData(_png, name: 'a.png');
      await host(tester, const SizedBox());
      final context = tester.element(find.byType(Scaffold));
      final both = [pickImageAttach(context, camera: true), pickImageAttach(context, camera: true)];
      final results = await tester.runAsync(() => Future.wait(both));
      expect(results!.last, isNull);
      expect(images.sources, hasLength(1));
    });
  });

  group('NotePhotoAttach', () {
    testWidgets('adds a photo and removes it again', (tester) async {
      images.next = XFile.fromData(_png, name: 'a.png');
      final photo = ValueNotifier<PickedAttach?>(null);
      await host(
        tester,
        ValueListenableBuilder(
          valueListenable: photo,
          builder: (_, value, __) => NotePhotoAttach(photo: value, onChanged: (p) => photo.value = p),
        ),
      );
      await expectAccessible(tester);
      await tester.tap(find.text(s.strings.settings.add_photo));
      await tester.pumpAndSettle();
      expect(photo.value!.isImage, isTrue);
      await expectAccessible(tester);
      await tester.tap(find.bySemanticsLabel(s.strings.records.att_a11y_remove));
      await tester.pumpAndSettle();
      expect(photo.value, isNull);
    });
  });

  group('UploadDropzone', () {
    Future<ValueNotifier<PickedAttach?>> zone(WidgetTester tester, {List<String>? urls}) async {
      final attach = ValueNotifier<PickedAttach?>(null);
      await host(
        tester,
        SingleChildScrollView(
          child: ValueListenableBuilder(
            valueListenable: attach,
            builder: (_, value, __) => UploadDropzone(
              attach: value,
              url: '',
              onAttach: (a) => attach.value = a,
              onUrl: (u) => urls?.add(u),
              help: 'help text',
              orPasteLabel: 'or paste',
              urlHint: 'https://',
            ),
          ),
        ),
      );
      return attach;
    }

    testWidgets('camera, gallery and files each attach, then can be removed', (tester) async {
      images.next = XFile.fromData(_png, name: 'a.png');
      files.next = _File('r.pdf');
      final attach = await zone(tester);
      await expectAccessible(tester);
      for (final label in [s.strings.meds.rx_take_photo, s.strings.meds.rx_from_gallery]) {
        await choose(tester, label);
        expect(attach.value!.isImage, isTrue);
        await tester.tap(find.bySemanticsLabel(s.strings.records.att_a11y_remove));
        await tester.pumpAndSettle();
        expect(attach.value, isNull);
      }
      expect(images.sources, [ImageSource.camera, ImageSource.gallery]);

      await choose(tester, s.strings.meds.rx_from_files);
      expect(find.text('r.pdf'), findsOne);
      await expectAccessible(tester);
      await tester.tap(find.byTooltip(s.strings.records.att_a11y_remove));
      await tester.pumpAndSettle();
      expect(attach.value, isNull);
    });

    testWidgets('a typed link reaches onUrl', (tester) async {
      final urls = <String>[];
      await zone(tester, urls: urls);
      await tester.enterText(find.byType(TextField), 'https://example.test');
      expect(urls.last, 'https://example.test');
    });
  });

  group('thumbnails', () {
    Future<void> thumbs(WidgetTester tester, Widget child) async {
      final store = MemoryUserFileStore();
      await store.save('a.png', _png);
      await store.save('b.pdf', Uint8List.fromList('%PDF-1.4'.codeUnits));
      mockClipboard(tester);
      tester.view.physicalSize = const Size(402, 874);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        ProviderScope(
          retry: noProviderRetry,
          overrides: [userFileStoreProvider.overrideWithValue(store)],
          child: AppScope(state: s, child: MaterialApp(home: Scaffold(body: SingleChildScrollView(child: child)))),
        ),
      );
      await tester.pumpAndSettle();
    }

    testWidgets('an image thumb names its record and opens the viewer', (tester) async {
      await thumbs(tester, const VaultAttachmentThumb(path: 'mem/a.png', title: 'Test record'));
      expect(find.text('Test record'), findsOne);
      await expectAccessible(tester);
      await tester.tap(find.byIcon(LucideIcons.maximize2));
      await tester.pumpAndSettle();
      expect(find.byType(VaultFileViewer), findsOne);
    });

    testWidgets('a pdf row card and compact tile open the viewer', (tester) async {
      var opened = 0;
      await thumbs(
        tester,
        Column(
          children: [
            VaultAttachmentThumb(path: 'mem/b.pdf', onOpen: () => opened++),
            SizedBox(width: 96, child: VaultAttachmentThumb(path: 'mem/b.pdf', compact: true, onOpen: () => opened++)),
            SizedBox(width: 96, child: VaultAttachmentThumb(path: 'mem/a.png', compact: true, onOpen: () => opened++)),
          ],
        ),
      );
      expect(find.text('b.pdf'), findsOne);
      await tester.tap(find.text('b.pdf'));
      await tester.tap(find.byIcon(LucideIcons.fileText).last);
      await tester.tap(find.byType(VaultImage));
      expect(opened, 3);
      await expectAccessible(tester);
    });

    testWidgets('an empty gallery with no add tile draws nothing', (tester) async {
      await thumbs(tester, const VaultAttachmentGallery(paths: []));
      expect(find.byType(VaultAttachmentThumb), findsNothing);
    });

    testWidgets('a gallery pages from the tile tapped, removes and adds', (tester) async {
      final removed = <int>[];
      var added = 0;
      await thumbs(
        tester,
        VaultAttachmentGallery(
          paths: const ['mem/a.png', 'mem/b.pdf', 'mem/c.pdf'],
          title: 'Test record',
          onRemove: removed.add,
          onAdd: () => added++,
          addLabel: 'Add more',
        ),
      );
      await expectAccessible(tester);
      await tester.tap(find.byIcon(LucideIcons.x).last);
      expect(removed, [2]);
      await tester.tap(find.text('Add more'));
      expect(added, 1);
      await tester.tap(find.byType(VaultAttachmentThumb).at(1));
      await tester.pumpAndSettle();
      expect(tester.widget<VaultFileViewer>(find.byType(VaultFileViewer)).index, 1);
    });

    testWidgets('a record back-reference renders only when it resolves to a file', (tester) async {
      const user = UserId.value('u-1');
      const id = RecordDocumentId.value('r-1');
      final db = AppDatabase(NativeDatabase.memory());
      addTearDown(db.close);
      final profile = await db.ensureSelfHealthProfile(user);
      final container = ProviderContainer(
        retry: noProviderRetry,
        overrides: [
          appDatabaseProvider.overrideWithValue(db),
          currentUserIdProvider.overrideWithValue(user),
          currentProfileIdProvider.overrideWithValue(profile),
          userFileStoreProvider.overrideWithValue(MemoryUserFileStore()),
        ],
      );
      addTearDown(container.dispose);
      await container.read(recordsDataSourceProvider).put(
            id,
            RecordDocument(
              id: id,
              userId: user,
              type: RecordType.scan,
              title: 'Test record',
              filePath: 'mem/x.pdf',
              takenAt: DateTime(2026, 6),
              createdAt: DateTime(2026, 6),
            ),
          );
      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: AppScope(
            state: s,
            child: const MaterialApp(
              home: Scaffold(
                body: Column(
                  children: [RecordAttachmentThumb(recordId: 'r-1'), RecordAttachmentThumb(recordId: 'gone')],
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byType(VaultAttachmentThumb), findsOne);
    });

    testWidgets('a back-reference renders nothing with no profile', (tester) async {
      await tester.pumpWidget(
        ProviderScope(
          retry: noProviderRetry,
          overrides: [
            currentUserIdProvider.overrideWithValue(const UserId.value('u-1')),
            currentProfileIdProvider.overrideWithValue(null),
          ],
          child: AppScope(state: s, child: const MaterialApp(home: RecordAttachmentThumb(recordId: 'r-1'))),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byType(VaultAttachmentThumb), findsNothing);
    });

    testWidgets('the viewer strip pages by screen reader and by touch, and hands a pdf to the pdf viewer',
        (tester) async {
      await thumbs(tester, const VaultAttachmentGallery(paths: ['mem/a.png', 'mem/c.png', 'mem/b.pdf']));
      await tester.tap(find.byType(VaultAttachmentThumb).first);
      await tester.pumpAndSettle();
      final second = attachmentSpokenLabel(s, 'mem/c.png', index: 1, total: 3);
      tester.semantics.tap(find.semantics.byLabel(second));
      await tester.pumpAndSettle();
      expect(find.semantics.byLabel(second), findsOne);
      // The strip is drawn last: its pdf chip is the last file glyph.
      await tester.tap(find.byIcon(LucideIcons.fileText).last);
      await tester.pump();
      await tester.pump();
      expect(find.byType(PdfViewer), findsOne);
      await tester.pumpWidget(const SizedBox());
    });

    testWidgets('a back-reference renders nothing when signed out', (tester) async {
      await tester.pumpWidget(
        ProviderScope(
          retry: noProviderRetry,
          overrides: [currentUserIdProvider.overrideWithValue(null)],
          child: AppScope(state: s, child: const MaterialApp(home: RecordAttachmentThumb(recordId: 'r-1'))),
        ),
      );
      expect(find.byType(VaultAttachmentThumb), findsNothing);
    });
  });

  testWidgets('the sheets and dropzone read in Arabic too', (tester) async {
    s.setLang(LanguageCode.ar);
    await openPicker(tester);
    await expectAccessible(tester);
  });
}
