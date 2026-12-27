import 'dart:async';

import 'package:app/balsm_app/app_state.dart';
import 'package:app/balsm_app/flags.dart';
import 'package:app/balsm_app/kit.dart';
import 'package:app/balsm_app/routes.dart';
import 'package:app/balsm_app/screens/care_import_draft.dart';
import 'package:app/balsm_app/screens/care_import_sheet.dart';
import 'package:app/balsm_app/screens/care_provider_draft.dart';
import 'package:app/balsm_app/screens/care_team_screen.dart';
import 'package:app/balsm_app/storage_target.dart';
import 'package:app/balsm_app/vault/memory_file_store.dart';
import 'package:app/balsm_app/widgets/attachment_thumb.dart';
import 'package:app/balsm_app/widgets/vault_file_viewer.dart';
import 'package:core/core.dart';
import 'package:drift/native.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:image_picker_platform_interface/image_picker_platform_interface.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mocktail/mocktail.dart';
import 'package:plugin_platform_interface/plugin_platform_interface.dart';
import 'package:profile/profile.dart';
import 'package:url_launcher_platform_interface/link.dart';
import 'package:url_launcher_platform_interface/url_launcher_platform_interface.dart';

import 'support/flag_overrides.dart';

/// Care team, contact import and their drafts against a real in-memory store.
/// Every name and number here is invented by the test.
class _Picker implements ContactPicker {
  _Picker(this.batch);
  final List<ImportedContact> batch;

  @override
  bool get isAvailable => true;

  @override
  Future<List<ImportedContact>?> pick() async => batch;
}

class _Launcher extends UrlLauncherPlatform with MockPlatformInterfaceMixin {
  bool answer = true;
  final launched = <String>[];

  @override
  LinkDelegate? get linkDelegate => null;

  @override
  Future<bool> launchUrl(String url, LaunchOptions options) async {
    launched.add(url);
    return answer;
  }
}

class _Images extends ImagePickerPlatform with MockPlatformInterfaceMixin {
  @override
  Future<XFile?> getImageFromSource({
    required ImageSource source,
    ImagePickerOptions options = const ImagePickerOptions(),
  }) async =>
      XFile.fromData(Uint8List.fromList(const [1, 2, 3]), path: 'card.png');
}

class _BrokenFiles extends MemoryUserFileStore {
  @override
  Future<String> save(String fileName, Uint8List bytes, {UserId? scope}) => throw StateError('disk');
}

class _SlowFiles extends MemoryUserFileStore {
  final saved = Completer<String>();

  @override
  Future<String> save(String fileName, Uint8List bytes, {UserId? scope}) => saved.future;
}

class _Sync extends Mock implements CareTeamSyncService {}

class _BrokenProviders extends Mock implements CareProvidersDataSource {}

const _user = UserId.value('u-cov-care');

void main() {
  late AppDatabase db;
  late HealthProfileId profile;
  late _Launcher launcher;
  late PatientAppState state;
  late ProviderContainer container;
  final originalImages = ImagePickerPlatform.instance;

  setUpAll(() {
    registerFallbackValue(const HealthProfileId.value('fallback'));
    registerFallbackValue(const CareProviderId.value('fallback'));
  });

  setUp(() {
    launcher = _Launcher();
    UrlLauncherPlatform.instance = launcher;
    ImagePickerPlatform.instance = _Images();
  });
  tearDown(() => ImagePickerPlatform.instance = originalImages);

  Future<void> start(
    WidgetTester tester, {
    Widget home = const CareTeamScreen(),
    List<ImportedContact> picks = const [],
    List<Override> extra = const [],
    bool ar = false,
    bool sync = false,
    bool signedIn = true,
    UserFileStore? store,
    List<CareProvider Function(HealthProfileId)> seed = const [],
    List<(CareProviderId, CareProviderFile)> files = const [],
  }) async {
    state = PatientAppState()..attachFlags(flagsWith({AppFlags.sync: sync, AppFlags.syncFor(DataCategory.care): sync}));
    if (ar) state.setLang(LanguageCode.ar);
    db = AppDatabase(NativeDatabase.memory());
    addTearDown(db.close);
    profile = await db.ensureSelfHealthProfile(_user);
    container = ProviderContainer(
      retry: noProviderRetry,
      overrides: [
        appDatabaseProvider.overrideWithValue(db),
        currentUserIdProvider.overrideWithValue(signedIn ? _user : null),
        currentProfileIdProvider.overrideWithValue(signedIn ? profile : null),
        userFileStoreProvider.overrideWithValue(store ?? MemoryUserFileStore()),
        contactPickerProvider.overrideWithValue(_Picker(picks)),
        ...extra,
      ],
    );
    addTearDown(container.dispose);
    final dao = container.read(careProvidersDataSourceProvider);
    for (final build in seed) {
      final p = build(profile);
      await dao.put(p.id, p, scope: profile);
    }
    for (final (id, file) in files) {
      await (file.isLink ? dao.putLink(id, file.locator) : dao.putFile(id, file.locator));
    }
    tester.view.physicalSize = const Size(402, 1800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: AppScope(
          state: state,
          child: MaterialApp(
            builder: (_, child) => Directionality(textDirection: state.dir, child: child!),
            home: home,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  /// Unmounts so drift's stream-close timers run inside the test.
  Future<void> finish(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 10));
  }

  CareProvider Function(HealthProfileId) row(
    String name, {
    CareProviderType type = CareProviderType.doctor,
    String? phone,
    String? mapUrl,
    String? notes,
    String? email,
    String? specialty,
  }) =>
      (hp) => CareProvider(
            id: CareProviderId.value('cp-$name'),
            healthProfileId: hp,
            type: type,
            name: name,
            phone: phone,
            mapUrl: mapUrl,
            notes: notes,
            email: email,
            specialty: specialty,
            createdAt: DateTime.utc(2026),
          );

  Future<void> tapSeen(WidgetTester tester, Finder f) async {
    await tester.ensureVisible(f);
    await tester.pumpAndSettle();
    await tester.tap(f);
    await tester.pumpAndSettle();
  }

  Finder field(String label) => find.descendant(
        of: find.byWidgetPredicate((w) => w is Semantics && w.properties.label == label),
        matching: find.byType(TextField),
      );

  Future<List<CareProvider>> stored() => container.read(careProvidersDataSourceProvider).findAll(scope: profile);

  Future<void> openEdit(WidgetTester tester) => tapSeen(tester, find.byIcon(LucideIcons.pencil).first);

  group('the list', () {
    testWidgets('every provider type has its own chip and card', (tester) async {
      await start(
        tester,
        seed: [
          for (final t in CareProviderType.values) row('Test ${t.name}', type: t, email: 'a@example.test', notes: 'n'),
        ],
      );
      final c = state.strings.care;
      for (final t in CareProviderType.values) {
        expect(find.text(careTypeLabel(c, t)), findsExactly(2), reason: t.name);
        expect(find.byIcon(careTypeIcon(t)), findsWidgets);
      }
      await tapSeen(tester, find.text(c.care_t_nurse).first);
      expect(find.text('Test nurse'), findsOne);
      expect(find.text('Test doctor'), findsNothing);
      await tapSeen(tester, find.text(c.care_all));
      expect(find.text('Test doctor'), findsOne);
      await finish(tester);
    });

    testWidgets('the search clear button empties the search', (tester) async {
      await start(tester, seed: [row('Test One'), row('Test Two')]);
      await tester.enterText(find.byType(TextField), 'one');
      await tester.pumpAndSettle();
      expect(find.text('Test Two'), findsNothing);
      await tapSeen(tester, find.bySemanticsLabel(state.strings.care.map_clear));
      expect(find.text('Test Two'), findsOne);
      await finish(tester);
    });

    testWidgets('signed out, the team is empty', (tester) async {
      await start(tester, signedIn: false);
      expect(find.text(state.strings.care.care_empty), findsOne);
      await finish(tester);
    });

    testWidgets('Find care opens the map tab', (tester) async {
      await start(tester, home: const _Opener());
      await tapSeen(tester, find.text('open'));
      expect(find.byType(CareTeamScreen), findsOne);
      await tapSeen(tester, find.text(state.strings.care.care_find));
      expect(find.byType(CareTeamScreen), findsNothing);
      expect(state.tab, AppTab.map);
      await finish(tester);
    });

    testWidgets('a pull syncs the signed-in profile when cloud sync is on', (tester) async {
      final sync = _Sync();
      when(() => sync.sync(any())).thenAnswer((_) async {});
      await start(tester, sync: true, extra: [careTeamSyncServiceProvider.overrideWithValue(sync)]);
      await tester.widget<RefreshIndicator>(find.byType(RefreshIndicator)).onRefresh();
      verify(() => sync.sync(profile)).called(1);
      await finish(tester);
    });

    testWidgets('a pull does nothing without a profile', (tester) async {
      final sync = _Sync();
      await start(tester, sync: true, signedIn: false, extra: [careTeamSyncServiceProvider.overrideWithValue(sync)]);
      await tester.widget<RefreshIndicator>(find.byType(RefreshIndicator)).onRefresh();
      verifyNever(() => sync.sync(any()));
      await finish(tester);
    });

    testWidgets('call and directions hand off to the phone, and say when they cannot', (tester) async {
      await start(tester, seed: [row('Test One', phone: '000 1', mapUrl: 'https://maps.example.test/x')]);
      final c = state.strings.care;
      await tapSeen(tester, find.text(c.care_call));
      await tapSeen(tester, find.text(c.care_directions));
      expect(launcher.launched, ['tel:0001', 'https://maps.example.test/x']);
      expect(find.text(c.care_save_failed(state.gender)), findsNothing);
      launcher.answer = false;
      await tapSeen(tester, find.text(c.care_call));
      expect(find.text(c.care_save_failed(state.gender)), findsOne);
      await tester.pumpAndSettle(const Duration(seconds: 10));
      await tapSeen(tester, find.text(c.care_directions));
      expect(find.text(c.care_save_failed(state.gender)), findsOne);
      await finish(tester);
    });

    testWidgets('a card thumbnail opens the viewer', (tester) async {
      await start(
        tester,
        seed: [row('Test One')],
        files: [(const CareProviderId.value('cp-Test One'), const CareProviderFile.file('mem/a.png'))],
      );
      await tester.tap(find.bySemanticsLabel(RegExp('Test One')).last);
      await tester.pumpAndSettle();
      expect(find.byType(VaultFileViewer), findsOne);
      await finish(tester);
    });
  });

  group('adding', () {
    Future<void> openForm(WidgetTester tester) async {
      await tapSeen(tester, find.byIcon(LucideIcons.userPlus));
      await tapSeen(tester, find.text(state.strings.care.care_import_manual(state.gender)));
    }

    testWidgets('by hand: every field is stored, digits westernised, staged files linked', (tester) async {
      await start(tester);
      final c = state.strings.care;
      await openForm(tester);
      await tapSeen(tester, find.text(c.care_t_pharmacy));
      await tester.enterText(field(c.care_f_name), 'Test Pharmacy');
      await tester.enterText(field(c.care_f_services), 'Delivery');
      await tester.enterText(field(c.care_f_phone), '٠٠٠١');
      await tester.enterText(field(c.care_f_email), 'a@example.test');
      await tester.enterText(field(c.care_f_branch), 'Test Branch');
      await tester.enterText(field(c.care_f_address), 'Test Street');
      await tester.enterText(field(c.care_f_map), 'not a link');
      await tester.pumpAndSettle();
      expect(find.text(c.care_map_bad), findsOne);
      await tester.enterText(field(c.care_f_map), 'https://maps.example.test/y');
      await tester.enterText(field(c.care_f_notes), 'Test note');
      await tester.pumpAndSettle();
      expect(find.text(c.care_map_bad), findsNothing);

      // Staged: a photo, and a link that is then removed.
      final r = state.strings.records;
      await tapSeen(tester, find.text(c.care_attach));
      await tapSeen(tester, find.text(r.att_src_gallery));
      await tapSeen(tester, find.text(c.care_attach));
      await tapSeen(tester, find.text(r.att_src_url));
      await tester.enterText(find.byType(TextField).last, 'https://files.example.test/doc');
      await tester.pumpAndSettle();
      await tapSeen(tester, find.text(state.strings.common.continue_));
      expect(find.text('files.example.test'), findsOne);
      await tapSeen(tester, find.bySemanticsLabel('${c.care_link_remove} files.example.test'));
      expect(find.text('files.example.test'), findsNothing);
      await tapSeen(tester, find.text(c.care_attach));
      await tapSeen(tester, find.text(r.att_src_url));
      await tester.enterText(find.byType(TextField).last, 'https://files.example.test/doc');
      await tester.pumpAndSettle();
      await tapSeen(tester, find.text(state.strings.common.continue_));

      await tapSeen(tester, find.text(c.care_save));
      expect(find.text(c.care_saved), findsOne);
      final p = (await stored()).single;
      expect((p.type, p.name, p.phone), (CareProviderType.pharmacy, 'Test Pharmacy', '+20 0001'));
      expect((p.specialty, p.email, p.clinic), ('Delivery', 'a@example.test', 'Test Branch'));
      expect((p.address, p.mapUrl, p.notes), ('Test Street', 'https://maps.example.test/y', 'Test note'));
      final files = await container.read(careProvidersDataSourceProvider).findFiles(p.id);
      expect(files.map((f) => f.locator), containsAll(['mem/card.png', 'https://files.example.test/doc']));
      await finish(tester);
    });

    testWidgets('Paste fills the map link from the clipboard, and ignores an empty one', (tester) async {
      await start(tester);
      String? clip = 'https://maps.example.test/z';
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
        return call.method == 'Clipboard.getData' ? {'text': clip} : null;
      });
      addTearDown(
        () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform, null),
      );
      final c = state.strings.care;
      await openForm(tester);
      await tapSeen(tester, find.text(c.care_paste));
      expect(find.text('https://maps.example.test/z'), findsOne);
      clip = '  ';
      await tapSeen(tester, find.text(c.care_paste));
      expect(find.text('https://maps.example.test/z'), findsOne);
      await finish(tester);
    });

    testWidgets('cancel and close leave without saving', (tester) async {
      await start(tester);
      final c = state.strings.care;
      await openForm(tester);
      await tapSeen(tester, find.text(state.strings.common.cancel));
      expect(find.text(c.care_add_title), findsNothing);
      await openForm(tester);
      await tapSeen(tester, find.byIcon(LucideIcons.x).first);
      expect(find.text(c.care_add_title), findsNothing);
      expect(await stored(), isEmpty);
      await finish(tester);
    });

    testWidgets('signed out, saving says it failed', (tester) async {
      await start(tester, signedIn: false, home: const Scaffold(body: AddCareProviderSheet()));
      final c = state.strings.care;
      await tester.enterText(field(c.care_f_name), 'Test');
      await tester.pumpAndSettle();
      await tapSeen(tester, find.text(c.care_save));
      expect(find.text(c.care_save_failed(state.gender)), findsOne);
      await finish(tester);
    });

    testWidgets('a store that fails to write says so and keeps the form', (tester) async {
      final broken = _BrokenProviders();
      when(() => broken.findAll(scope: any(named: 'scope'))).thenThrow(StateError('db'));
      await start(
        tester,
        home: const Scaffold(body: AddCareProviderSheet()),
        extra: [careProvidersDataSourceProvider.overrideWithValue(broken)],
      );
      final c = state.strings.care;
      await tester.enterText(field(c.care_f_name), 'Test');
      await tester.pumpAndSettle();
      await tapSeen(tester, find.text(c.care_save));
      expect(find.text(c.care_save_failed(state.gender)), findsOne);
      expect(find.text(c.care_add_title), findsOne);
      await finish(tester);
    });

    testWidgets('a file that cannot be saved says so', (tester) async {
      await start(
        tester,
        home: const Scaffold(body: AddCareProviderSheet()),
        store: _BrokenFiles(),
      );
      final c = state.strings.care;
      await tapSeen(tester, find.text(c.care_attach));
      await tapSeen(tester, find.text(state.strings.records.att_src_gallery));
      expect(find.text(c.care_save_failed(state.gender)), findsOne);
      expect(find.text(c.care_attach_empty), findsOne);
      await finish(tester);
    });
  });

  testWidgets('while a file is saving, a spinner stands in for Attach', (tester) async {
    final slow = _SlowFiles();
    await start(tester, home: const Scaffold(body: AddCareProviderSheet()), store: slow);
    final c = state.strings.care;
    await tapSeen(tester, find.text(c.care_attach));
    await tester.tap(find.text(state.strings.records.att_src_gallery));
    for (var i = 0; i < 10; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    expect(find.byType(Spinner), findsOne);
    expect(find.text(c.care_attach), findsNothing);
    slow.saved.complete('mem/card.png');
    await tester.pumpAndSettle();
    expect(find.byType(Spinner), findsNothing);
    expect(find.byType(VaultAttachmentGallery), findsOne);
    await finish(tester);
  });

  group('editing', () {
    const id = CareProviderId.value('cp-Test One');

    testWidgets('saving stores the change and confirms it', (tester) async {
      await start(tester, seed: [row('Test One', specialty: 'x', phone: '000')]);
      final c = state.strings.care;
      await openEdit(tester);
      await tester.enterText(field(c.care_f_name), 'Test Renamed');
      await tester.pumpAndSettle();
      await tapSeen(tester, find.text(c.care_save_changes));
      expect(find.text(c.care_saved), findsOne);
      expect((await stored()).single.name, 'Test Renamed');
      await finish(tester);
    });

    testWidgets('remove asks first, can be kept, then deletes and says so', (tester) async {
      await start(tester, seed: [row('Test One')]);
      final c = state.strings.care;
      await openEdit(tester);
      await tapSeen(tester, find.text(c.care_delete));
      await tapSeen(tester, find.text(c.care_keep));
      expect(find.text(c.care_delete_h), findsNothing);
      await tapSeen(tester, find.text(c.care_delete));
      await tapSeen(tester, find.text(c.care_remove));
      expect(find.text(c.care_removed), findsOne);
      expect(await stored(), isEmpty);
      await finish(tester);
    });

    testWidgets('a failed removal keeps the sheet and says so', (tester) async {
      final broken = _BrokenProviders();
      when(() => broken.delete(any())).thenThrow(StateError('db'));
      when(() => broken.watchFiles(any())).thenAnswer((_) => Stream.value(const []));
      final p = row('Test One')(const HealthProfileId.value('hp'));
      await start(
        tester,
        home: Scaffold(body: AddCareProviderSheet(provider: p)),
        extra: [careProvidersDataSourceProvider.overrideWithValue(broken)],
      );
      final c = state.strings.care;
      await tapSeen(tester, find.text(c.care_delete));
      await tapSeen(tester, find.text(c.care_remove));
      expect(find.text(c.care_save_failed(state.gender)), findsOne);
      expect(find.text(c.care_delete), findsNothing, reason: 'still confirming');
      await finish(tester);
    });

    testWidgets('signed out, removing says it failed', (tester) async {
      final p = row('Test One')(const HealthProfileId.value('hp'));
      await start(tester, signedIn: false, home: Scaffold(body: AddCareProviderSheet(provider: p)));
      final c = state.strings.care;
      await tapSeen(tester, find.text(c.care_delete));
      await tapSeen(tester, find.text(c.care_remove));
      expect(find.text(c.care_save_failed(state.gender)), findsOne);
      await finish(tester);
    });

    testWidgets('attached files are written, opened and removed straight away', (tester) async {
      await start(
        tester,
        seed: [row('Test One')],
        files: [(id, const CareProviderFile.link('https://files.example.test/old'))],
      );
      final c = state.strings.care;
      final r = state.strings.records;
      final dao = container.read(careProvidersDataSourceProvider);
      Future<List<String>> locators() async => [for (final f in await dao.findFiles(id)) f.locator];
      await openEdit(tester);

      await tapSeen(tester, find.bySemanticsLabel('${c.care_link_opens(state.gender)} files.example.test'));
      expect(launcher.launched, ['https://files.example.test/old']);
      launcher.answer = false;
      await tapSeen(tester, find.bySemanticsLabel('${c.care_link_opens(state.gender)} files.example.test'));
      expect(find.text(c.care_save_failed(state.gender)), findsOne);

      await tapSeen(tester, find.text(c.care_attach));
      await tapSeen(tester, find.text(r.att_src_url));
      await tester.enterText(find.byType(TextField).last, 'https://files.example.test/new');
      await tester.pumpAndSettle();
      await tapSeen(tester, find.text(state.strings.common.continue_));
      await tapSeen(tester, find.text(c.care_attach));
      await tapSeen(tester, find.text(r.att_src_gallery));
      expect(await locators(), containsAll(['mem/card.png', 'https://files.example.test/new']));

      await tapSeen(tester, find.bySemanticsLabel('${c.care_link_remove} files.example.test').first);
      expect(await locators(), isNot(contains('https://files.example.test/old')));
      final gallery = tester.widget<VaultAttachmentGallery>(find.byType(VaultAttachmentGallery));
      gallery.onRemove!(0);
      await tester.pumpAndSettle();
      expect(await locators(), isNot(contains('mem/card.png')));
      await finish(tester);
    });

    testWidgets('a link the store refuses says so', (tester) async {
      final broken = _BrokenProviders();
      when(() => broken.watchFiles(any())).thenAnswer((_) => Stream.value(const []));
      when(() => broken.putLink(any(), any())).thenThrow(StateError('db'));
      final p = row('Test One')(const HealthProfileId.value('hp'));
      await start(
        tester,
        home: Scaffold(body: AddCareProviderSheet(provider: p)),
        extra: [careProvidersDataSourceProvider.overrideWithValue(broken)],
      );
      final c = state.strings.care;
      await tapSeen(tester, find.text(c.care_attach));
      await tapSeen(tester, find.text(state.strings.records.att_src_url));
      await tester.enterText(find.byType(TextField).last, 'https://files.example.test/new');
      await tester.pumpAndSettle();
      await tapSeen(tester, find.text(state.strings.common.continue_));
      expect(find.text(c.care_save_failed(state.gender)), findsOne);
      await finish(tester);
    });
  });

  group('contact import', () {
    ImportedContact contact(String name, [String phone = '000']) =>
        ImportedContact(id: 'c-$name', name: name, phones: [phone, '111']);

    testWidgets('imports the ticked contacts and shows a banner for a while', (tester) async {
      await start(tester, picks: [contact('Test Alpha'), contact('Test Beta', '222')]);
      final c = state.strings.care;
      await tapSeen(tester, find.byIcon(LucideIcons.userPlus));
      await tapSeen(tester, find.text(c.care_import_clear));
      expect(find.text(c.care_import_none(state.gender)), findsOne);
      await tapSeen(tester, find.text(c.care_import_select_all));
      // Untick then retick one row, and change its type.
      await tapSeen(tester, find.bySemanticsLabel('Test Alpha'));
      await tapSeen(tester, find.bySemanticsLabel('Test Alpha'));
      await tapSeen(tester, find.byIcon(LucideIcons.chevronDown).first);
      await tapSeen(tester, find.widgetWithText(BChip, c.care_t_lab));
      expect(find.byType(BChip), findsNothing);
      await tapSeen(tester, find.text(c.care_import_cta('2')));
      expect(find.text(c.care_import_banner('2', state.gender)), findsOne);
      expect((await stored()).map((p) => p.type), contains(CareProviderType.lab));
      await tester.pump(CareImportBannerNotifier.shownFor);
      await tester.pumpAndSettle();
      expect(find.text(c.care_import_banner('2', state.gender)), findsNothing);
      await finish(tester);
    });

    testWidgets('search appears for a long pick and says when nothing matches', (tester) async {
      await start(
        tester,
        home: const CareImportSheet(),
        picks: [for (var i = 0; i < 8; i++) contact('Test $i', '$i')],
      );
      await tester.enterText(find.byType(TextField), 'zzz');
      await tester.pumpAndSettle();
      expect(find.text(state.strings.care.care_import_no_match), findsOne);
      await finish(tester);
    });

    testWidgets('a failed import keeps the sheet open', (tester) async {
      final broken = _BrokenProviders();
      when(() => broken.findAll(scope: any(named: 'scope'))).thenThrow(StateError('db'));
      await start(
        tester,
        home: const CareImportSheet(),
        picks: [contact('Test Alpha')],
        extra: [
          careProvidersDataSourceProvider.overrideWithValue(broken),
          careTeamProvider.overrideWith((ref) => Stream.value(const [])),
        ],
      );
      final c = state.strings.care;
      await tapSeen(tester, find.text(c.care_import_cta('1')));
      expect(find.text(c.care_import_cta('1')), findsOne);
      await finish(tester);
    });

    testWidgets('close and dismissing the sheet change nothing', (tester) async {
      await start(tester);
      await tapSeen(tester, find.byIcon(LucideIcons.userPlus));
      await tapSeen(tester, find.byIcon(LucideIcons.x));
      expect(find.byType(CareImportSheet), findsNothing);
      await finish(tester);
    });
  });

  test('drafts compare by value', () {
    final a = CareImportDraft().add([ImportedContact(id: '1', name: 'Test', phones: const [])]);
    expect(a.toggle('1').toggle('1'), a);
    expect(a.toggle('1').toggle('1').hashCode, a.hashCode);
    final b = CareProviderDraft(type: CareProviderType.lab);
    expect(b.withType(CareProviderType.lab), b);
    expect(b.withType(CareProviderType.lab).hashCode, b.hashCode);
  });

  testWidgets('openCareTeam pushes the screen', (tester) async {
    await start(tester, home: const _Opener());
    await tapSeen(tester, find.text('open'));
    expect(find.byType(CareTeamScreen), findsOne);
    await finish(tester);
  });
}

class _Opener extends StatelessWidget {
  const _Opener();

  @override
  Widget build(BuildContext context) =>
      Scaffold(body: TextButton(onPressed: () => openCareTeam(context), child: const Text('open')));
}
