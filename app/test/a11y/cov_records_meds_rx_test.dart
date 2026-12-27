import 'dart:typed_data';

import 'package:app/balsm_app/app_state.dart';
import 'package:app/balsm_app/kit.dart';
import 'package:app/balsm_app/routes.dart';
import 'package:app/balsm_app/screens/add_prescription_sheet.dart';
import 'package:app/balsm_app/screens/prescription_draft.dart';
import 'package:app/balsm_app/screens/prescriptions_screen.dart';
import 'package:app/balsm_app/vault/memory_file_store.dart';
import 'package:app/balsm_app/widgets/attachment_thumb.dart';
import 'package:app/balsm_app/widgets/med_plan_form.dart';
import 'package:app/balsm_app/widgets/photo_attach.dart';
import 'package:app/balsm_app/widgets/vault_file_viewer.dart';
import 'package:core/core.dart';
import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';
import 'package:medications/medications.dart';
import 'package:plugin_platform_interface/plugin_platform_interface.dart';
import 'package:prescriptions/prescriptions.dart';
import 'package:url_launcher_platform_interface/url_launcher_platform_interface.dart';

/// The prescriptions list, its detail page and the Add prescription sheet.
/// Every prescription here is invented; nothing is patient data.
const _user = UserId.value('usr-1');

class _Launcher extends UrlLauncherPlatform with MockPlatformInterfaceMixin {
  final opened = <String>[];

  @override
  Null get linkDelegate => null;

  @override
  Future<bool> launchUrl(String url, LaunchOptions options) async {
    opened.add(url);
    return true;
  }
}

Future<void> _expectAccessible(WidgetTester tester) async {
  await expectLater(tester, meetsGuideline(textContrastGuideline));
  await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
  await expectLater(tester, meetsGuideline(iOSTapTargetGuideline));
  await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
}

void main() {
  final issued = DateTime(2026, 7);
  Prescription rx(
    String id, {
    String source = 'self',
    String? title,
    String clinician = 'Me',
    String? specialty,
    String? reference,
    String? path,
    String? kind,
    DateTime? validUntil,
    List<PrescribedItem> items = const [],
  }) =>
      Prescription(
        id: PrescriptionId.value(id),
        userId: _user,
        clinician: clinician,
        title: title,
        specialty: specialty,
        reference: reference,
        attachmentPath: path,
        attachmentKind: kind,
        source: source,
        items: items,
        issuedAt: issued,
        validUntil: validUntil,
        createdAt: issued,
      );

  void size(WidgetTester tester, {double height = 1400}) {
    tester.view.physicalSize = Size(402, height);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
  }

  Future<PatientAppState> pump(
    WidgetTester tester,
    Widget home, {
    List<Override> overrides = const [],
    double textScale = 1,
    double height = 1400,
  }) async {
    size(tester, height: height);
    final s = PatientAppState();
    await tester.pumpWidget(
      ProviderScope(
        retry: noProviderRetry,
        overrides: overrides,
        child: AppScope(
          state: s,
          child: MaterialApp(
            builder: (context, child) => MediaQuery(
              data: MediaQuery.of(context).copyWith(textScaler: TextScaler.linear(textScale)),
              child: Directionality(textDirection: s.dir, child: child!),
            ),
            home: Scaffold(body: home),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    return s;
  }

  Override listOf(List<Prescription> list) => prescriptionListProvider.overrideWith((ref) => Stream.value(list));

  Finder roundBtn(String label) => find.byWidgetPredicate((w) => w is RoundBtn && w.semanticLabel == label);

  group('list', () {
    final mine = rx('rx-1', title: 'Script one', path: 'x', items: const [PrescribedItem(name: 'Testamol')]);
    final noTitle = rx('rx-2', clinician: 'Solo');
    final clinic = rx('rx-3', source: 'clinic', clinician: 'Dr Example Person');
    final blank = rx('rx-4', source: 'clinic', clinician: '  ');
    final old = rx('rx-5', source: 'clinic', clinician: 'Old', validUntil: DateTime(2020));

    testWidgets('large text moves the actions and status under the title; initials follow the name', (tester) async {
      final s = await pump(
        tester,
        const PrescriptionsScreen(),
        overrides: [
          listOf([mine, noTitle, clinic, blank, old]),
        ],
        textScale: 2,
        height: 2400,
      );
      expect(find.text(s.strings.meds.rx_expired), findsWidgets);
      expect(find.text(s.strings.meds.rx_self_added), findsNWidgets(2));
      expect(find.text('DP'), findsOne, reason: 'first and last word');
      expect(find.text('O'), findsOne);
      await _expectAccessible(tester);
    });

    testWidgets('back returns to the medications tab', (tester) async {
      final s = await pump(
        tester,
        const PrescriptionsScreen(),
        overrides: [
          listOf([mine]),
        ],
      );
      await tester.tap(roundBtn(s.strings.common.a11y_back));
      expect(s.tab, AppTab.meds);
    });

    testWidgets('add opens the sheet', (tester) async {
      final s = await pump(tester, const PrescriptionsScreen(), overrides: [listOf(const [])]);
      await tester.tap(roundBtn(s.strings.common.a11y_add));
      await tester.pumpAndSettle();
      expect(find.byType(AddPrescriptionSheet), findsOne);
    });

    testWidgets('the system back leaves Select mode first', (tester) async {
      final s = await pump(
        tester,
        const PrescriptionsScreen(),
        overrides: [
          listOf([mine]),
        ],
      );
      final c = s.strings.common;
      await tester.tap(roundBtn(c.del_select));
      await tester.pumpAndSettle();
      expect(find.text(c.del_select_all), findsOne);
      await tester.state<NavigatorState>(find.byType(Navigator)).maybePop();
      await tester.pumpAndSettle();
      expect(find.text(c.del_select_all), findsNothing);
      expect(find.byType(PrescriptionsScreen), findsOne);
    });

    testWidgets('a swipe asks before deleting; several selected are counted', (tester) async {
      final s = await pump(
        tester,
        const PrescriptionsScreen(),
        overrides: [
          listOf([mine, noTitle]),
        ],
      );
      final c = s.strings.common;
      await tester.drag(find.text('Script one'), const Offset(-300, 0));
      await tester.pumpAndSettle();
      expect(find.text(c.del_title('Script one')), findsOne);
      await tester.tap(find.text(c.cancel));
      await tester.pumpAndSettle();

      await tester.tap(roundBtn(c.del_select));
      await tester.pumpAndSettle();
      await tester.tap(find.text(c.del_select_all));
      await tester.pumpAndSettle();
      await tester.tap(find.text(c.del_n(s.strings.meds.rx_count(2))));
      await tester.pumpAndSettle();
      expect(find.text(s.strings.meds.rx_del_body_n), findsOne);
    });
  });

  group('detail', () {
    testWidgets('a clinic prescription shows its specialty and can fill the screen with its code', (tester) async {
      final s = await pump(
        tester,
        PrescriptionDetailScreen(
          rx: rx('rx-c', source: 'clinic', clinician: 'Dr Example', specialty: 'Cardiology', reference: 'REF-9'),
        ),
        height: 1600,
      );
      expect(find.text('Cardiology'), findsOne);
      await tester.tap(find.text(s.strings.meds.rx_show));
      await tester.pumpAndSettle();
      expect(find.text('REF-9'), findsNWidgets(2));
      await _expectAccessible(tester);
      await tester.tapAt(const Offset(10, 10));
      await tester.pumpAndSettle();
      expect(find.text('REF-9'), findsOne);
    });

    testWidgets('back pops; cancel keeps the prescription', (tester) async {
      final s = await pump(
        tester,
        Builder(
          builder: (context) => TextButton(
            onPressed: () => Navigator.of(context).push(
              MaterialPageRoute<void>(
                builder: (_) => PrescriptionDetailScreen(rx: rx('rx-s', title: 'Mine', clinician: 'Dr Example')),
              ),
            ),
            child: const Text('open'),
          ),
        ),
      );
      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();
      expect(find.text('${s.strings.meds.rx_prescribed_by} Dr Example'), findsOne);
      await tester.tap(roundBtn(s.strings.common.a11y_delete));
      await tester.pumpAndSettle();
      await tester.tap(find.text(s.strings.common.cancel));
      await tester.pumpAndSettle();
      expect(find.byType(PrescriptionDetailScreen), findsOne);
      await tester.tap(roundBtn(s.strings.common.a11y_back));
      await tester.pumpAndSettle();
      expect(find.byType(PrescriptionDetailScreen), findsNothing);
    });

    testWidgets('an image attachment is a vault thumbnail', (tester) async {
      await pump(
        tester,
        PrescriptionDetailScreen(rx: rx('rx-i', path: 'a.jpg', kind: 'image')),
        overrides: [userFileStoreProvider.overrideWithValue(MemoryUserFileStore())],
      );
      expect(find.byType(VaultAttachmentThumb), findsOne);
    });

    testWidgets('a PDF opens in the vault viewer', (tester) async {
      await pump(
        tester,
        PrescriptionDetailScreen(rx: rx('rx-p', path: 'a.pdf', kind: 'pdf')),
        overrides: [userFileStoreProvider.overrideWithValue(MemoryUserFileStore())],
      );
      await _expectAccessible(tester);
      await tester.tap(find.text('a.pdf'));
      await tester.pumpAndSettle();
      expect(find.byType(VaultFileViewer), findsOne);
    });

    testWidgets('a link opens in the browser', (tester) async {
      final original = UrlLauncherPlatform.instance;
      final launcher = UrlLauncherPlatform.instance = _Launcher();
      addTearDown(() => UrlLauncherPlatform.instance = original);
      await pump(tester, PrescriptionDetailScreen(rx: rx('rx-u', path: 'https://example.com/rx')));
      await _expectAccessible(tester);
      await tester.tap(find.text('https://example.com/rx'));
      await tester.pumpAndSettle();
      expect(launcher.opened, ['https://example.com/rx']);
    });
  });

  group('add sheet', () {
    late AppDatabase db;
    late MemoryUserFileStore files;
    late HealthProfileId profile;
    setUp(() async {
      db = AppDatabase(NativeDatabase.memory());
      files = MemoryUserFileStore();
      profile = await db.ensureSelfHealthProfile(_user);
    });
    tearDown(() => db.close());

    List<Override> overrides({UserId? user = _user}) => [
          appDatabaseProvider.overrideWithValue(db),
          currentUserIdProvider.overrideWithValue(user),
          currentProfileIdProvider.overrideWithValue(profile),
          userFileStoreProvider.overrideWithValue(files),
        ];

    Future<PatientAppState> open(WidgetTester tester, {UserId? user = _user}) async {
      final s = await pump(
        tester,
        Builder(
          builder: (context) => TextButton(onPressed: () => showAddPrescription(context), child: const Text('open')),
        ),
        overrides: overrides(user: user),
        height: 2000,
      );
      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();
      return s;
    }

    Finder add(PatientAppState s) => find.widgetWithText(PButton, s.strings.meds.rx_add);

    testWidgets('empty meets the guidelines; Add waits for content and the X closes', (tester) async {
      final s = await open(tester);
      expect(tester.widget<PButton>(add(s)).blockedReason, s.strings.meds.rx_a11y_need_content);
      await _expectAccessible(tester);
      await tester.tap(roundBtn(s.strings.common.a11y_close));
      await tester.pumpAndSettle();
      expect(find.byType(AddPrescriptionSheet), findsNothing);
    });

    testWidgets('filled meets the guidelines, saves it with its medicines and closes itself', (tester) async {
      final s = await open(tester);
      final m = s.strings.meds;
      await tester.enterText(find.byType(TextField).at(0), ' Spring script ');
      await tester.enterText(find.byType(TextField).at(1), 'Dr Example');
      await tester.enterText(
        find.descendant(of: find.byType(MedPlanCard), matching: find.byType(TextField)).first,
        'Testamol',
      );
      await tester.tap(find.text(m.rx_add_med));
      await tester.pumpAndSettle();
      expect(find.byType(MedPlanCard), findsNWidgets(2));
      await tester.tap(find.bySemanticsLabel(s.strings.common.a11y_remove('').trim()));
      await tester.pumpAndSettle();
      expect(find.byType(MedPlanCard), findsOne);
      await _expectAccessible(tester);
      await tester.tap(add(s));
      await tester.pump();
      await tester.pumpAndSettle();
      expect(find.text(m.rx_added), findsOne);
      expect(tester.takeAnnouncements(), contains(isAccessibilityAnnouncement(m.rx_added)));
      await tester.pump(const Duration(milliseconds: 1500));
      await tester.pumpAndSettle();
      expect(find.byType(AddPrescriptionSheet), findsNothing);
    });

    testWidgets('a failed save says so and Add works again', (tester) async {
      final s = await pump(
        tester,
        Builder(
          builder: (context) => TextButton(onPressed: () => showAddPrescription(context), child: const Text('open')),
        ),
        overrides: [
          ...overrides(),
          // Stands in for a store that cannot be written.
          prescriptionsDataSourceProvider.overrideWith((ref) => throw const FormatException('store unavailable')),
        ],
        height: 2000,
      );
      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.descendant(of: find.byType(MedPlanCard), matching: find.byType(TextField)).first,
        'Testamol',
      );
      await tester.pump();
      await tester.tap(add(s));
      await tester.pumpAndSettle();
      expect(find.text(s.strings.records.rec_save_failed(s.gender)), findsOne);
      expect(find.text(s.strings.meds.rx_added), findsNothing);
      expect(tester.widget<PButton>(add(s)).onTap, isNotNull);
    });

    testWidgets('signed out, Add saves nothing and the form stays', (tester) async {
      final s = await open(tester, user: null);
      await tester.enterText(
        find.descendant(of: find.byType(MedPlanCard), matching: find.byType(TextField)).first,
        'Testamol',
      );
      await tester.pump();
      await tester.tap(add(s));
      await tester.pumpAndSettle();
      expect(find.text(s.strings.meds.rx_added), findsNothing);
      expect(find.byType(AddPrescriptionSheet), findsOne);
    });

    test('a saved file or link is kept with the prescription, and each named med joins the list', () async {
      final c = ProviderContainer(retry: noProviderRetry, overrides: overrides());
      addTearDown(c.dispose);
      final strings = PatientAppState().strings.meds;
      Future<bool> save(PrescriptionDraftNotifier n, String title, String doctor) =>
          n.save(title: title, doctor: doctor, strings: strings);

      for (final (kind, ext) in [('pdf', '.pdf'), ('image', '.jpg')]) {
        final key = Object();
        c.listen(prescriptionDraftProvider(key), (_, __) {});
        final n = c.read(prescriptionDraftProvider(key).notifier)
          ..setExpiry(DateTime(2027))
          ..setIssued(issued)
          ..attach(PickedAttach(kind: kind, bytes: Uint8List.fromList([1, 2])))
          ..addMed()
          ..updateMed(0, MedPlanDraft(name: ' $kind med ', notes: ' with food '));
        expect(await save(n, 'T $kind', ''), isTrue);
        final stored =
            (await c.read(prescriptionsDataSourceProvider).findAll()).singleWhere((r) => r.title == 'T $kind');
        expect(stored.attachmentPath, endsWith(ext));
        expect(stored.attachmentKind, kind);
        expect(stored.clinician, 'T $kind', reason: 'no doctor typed');
        expect(stored.validUntil!.toLocal(), DateTime(2027));
        expect(stored.items.single.name, '$kind med');
        expect(stored.items.single.notes, 'with food');
      }

      final key = Object();
      c.listen(prescriptionDraftProvider(key), (_, __) {});
      final n = c.read(prescriptionDraftProvider(key).notifier);
      expect(await save(n, 'nothing', ''), isFalse);
      n
        ..setUrl(' https://example.com/rx ')
        ..removeMed(0);
      expect(await save(n, 'linked', 'Dr Example'), isTrue);
      final linked = (await c.read(prescriptionsDataSourceProvider).findAll()).singleWhere((r) => r.title == 'linked');
      expect((linked.attachmentPath, linked.attachmentKind), ('https://example.com/rx', 'url'));
      expect(linked.clinician, 'Dr Example');
      expect(
        (await c.read(medicationsDataSourceProvider).findAll()).map((m) => m.name),
        unorderedEquals(['pdf med', 'image med']),
      );
    });

    test('a sheet closed mid-save still reports the save', () async {
      final c = ProviderContainer(retry: noProviderRetry, overrides: overrides());
      addTearDown(c.dispose);
      final key = Object();
      final sub = c.listen(prescriptionDraftProvider(key), (_, __) {});
      final n = c.read(prescriptionDraftProvider(key).notifier)..setUrl('https://example.com/a');
      final saving = n.save(title: 't', doctor: '', strings: PatientAppState().strings.meds);
      sub.close();
      await c.pump();
      expect(await saving, isTrue);
    });

    test('drafts are compared by value', () {
      final a = PrescriptionDraft(issued: issued, url: 'u');
      expect(a, PrescriptionDraft(issued: issued, url: 'u', meds: a.meds));
      expect(a.hashCode, PrescriptionDraft(issued: issued, url: 'u', meds: a.meds).hashCode);
      expect(a, isNot(a.withUrl('v')));
      expect(a.removeMed(0), same(a), reason: 'the last row stays');
      expect(a.withAttach(null).withExpiry(issued).expiry, issued);
    });
  });

  testWidgets('a sheet with its photo dismissed while the picker was up ignores the answer', (tester) async {
    await pump(tester, const AddPrescriptionSheet(), height: 2000);
    final zone = tester.widget<UploadDropzone>(find.byType(UploadDropzone));
    await tester.pumpWidget(const SizedBox());
    zone.onAttach(const PickedAttach(kind: 'pdf'));
    expect(tester.takeException(), isNull);
    expect(find.byIcon(LucideIcons.check), findsNothing);
  });

  testWidgets('every live picker answer reaches the draft', (tester) async {
    await pump(tester, const AddPrescriptionSheet(), height: 2000);
    tester.widget<UploadDropzone>(find.byType(UploadDropzone))
      ..onAttach(const PickedAttach(kind: 'pdf', name: 'script.pdf'))
      ..onUrl('https://example.com');
    await tester.pumpAndSettle();
    expect(find.text('script.pdf'), findsOne);
  });
}
