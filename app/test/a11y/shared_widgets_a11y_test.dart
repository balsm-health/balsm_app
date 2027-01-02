import 'package:app/balsm_app/app_state.dart';
import 'package:app/balsm_app/kit.dart';
import 'package:app/balsm_app/maintenance/maintenance_controller.dart';
import 'package:app/balsm_app/screens/home_widgets.dart';
import 'package:app/balsm_app/shell.dart' show ShellTabBar;
import 'package:app/balsm_app/storage_target.dart' show DataCategory;
import 'package:app/balsm_app/strings.dart' show stringsFor;
import 'package:app/balsm_app/vault/memory_file_store.dart';
import 'package:app/balsm_app/widgets/attachment_thumb.dart';
import 'package:app/balsm_app/widgets/data_loc_pill.dart';
import 'package:app/balsm_app/widgets/delete_kit.dart';
import 'package:app/balsm_app/widgets/legal_sheet.dart';
import 'package:app/balsm_app/widgets/num_pad.dart';
import 'package:app/balsm_app/widgets/phone_field.dart';
import 'package:app/balsm_app/widgets/photo_attach.dart';
import 'package:app/balsm_app/widgets/select_field.dart';
import 'package:core/core.dart';
import 'package:flutter/foundation.dart' show TargetPlatform, debugDefaultTargetPlatformOverride;
import 'package:flutter/semantics.dart';
import 'package:flutter/services.dart' show SystemChannels;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../support/named_field.dart';

/// What a screen reader hears from the shared widgets every screen is built
/// from: role, label and state. A widget fixed here is fixed on every screen
/// that uses it, so these pin the contract rather than one screen's layout.
///
/// Fixtures are synthetic ("Sample med", "Jane Doe") — never patient data.
void main() {
  /// Flutter's four automatable guidelines, as in
  /// `accessibility_guidelines_test.dart`.
  Future<void> expectAccessible(WidgetTester tester) async {
    await expectLater(tester, meetsGuideline(textContrastGuideline));
    await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
    await expectLater(tester, meetsGuideline(iOSTapTargetGuideline));
    await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
  }

  /// A 402-wide phone with the app's scopes around [child].
  Future<SemanticsHandle> pump(
    WidgetTester tester,
    Widget child, {
    bool ar = false,
    List<Override> overrides = const [],
  }) async {
    final handle = tester.ensureSemantics();
    tester.view.physicalSize = const Size(402, 1400);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    final state = PatientAppState();
    // Assigned rather than setLang(), which also writes prefs.
    if (ar) state.lang = LanguageCode.ar;

    await tester.pumpWidget(
      ProviderScope(
        retry: noProviderRetry,
        overrides: [userFileStoreProvider.overrideWithValue(MemoryUserFileStore()), ...overrides],
        child: MaterialApp(
          locale: ar ? const Locale('ar', 'EG') : const Locale('en'),
          localizationsDelegates: GlobalMaterialLocalizations.delegates,
          supportedLocales: const [Locale('en'), Locale('ar', 'EG')],
          home: AppScope(
            state: state,
            child: Directionality(
              textDirection: state.dir,
              child: Scaffold(
                backgroundColor: AppColors.cream50,
                body: SingleChildScrollView(
                  padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 24),
                  child: child,
                ),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    return handle;
  }

  void noop() {}

  // ── core: Pressable ──────────────────────────────────────────────────────

  testWidgets('pressable announces a button named by its text', (tester) async {
    final handle = await pump(tester, Pressable(onTap: noop, button: true, child: const Text('Open report')));
    expect(
      tester.getSemantics(find.bySemanticsLabel('Open report')),
      matchesSemantics(isButton: true, hasTapAction: true, label: 'Open report'),
    );
    handle.dispose();
  });

  testWidgets('pressable speaks a selected state', (tester) async {
    final handle = await pump(
      tester,
      Pressable(onTap: noop, button: true, selected: true, child: const Text('Morning')),
    );
    expect(
      tester.getSemantics(find.bySemanticsLabel('Morning')),
      matchesSemantics(isButton: true, hasTapAction: true, hasSelectedState: true, isSelected: true, label: 'Morning'),
    );
    handle.dispose();
  });

  testWidgets("pressable adds nothing unless asked, so a caller's own Semantics stays one node", (tester) async {
    final handle = await pump(
      tester,
      Semantics(
        button: true,
        label: 'Add provider',
        child: Pressable(onTap: noop, child: const SizedBox.square(dimension: 56, child: Icon(LucideIcons.plus))),
      ),
    );
    expect(
      tester.getSemantics(find.bySemanticsLabel('Add provider')),
      matchesSemantics(isButton: true, hasTapAction: true, label: 'Add provider'),
    );
    handle.dispose();
  });

  testWidgets('pressable with a semantic label replaces an icon-only child', (tester) async {
    final handle = await pump(
      tester,
      Pressable(
        onTap: noop,
        button: true,
        semanticLabel: 'Add',
        excludeSemantics: true,
        child: const SizedBox.square(dimension: 48, child: Icon(LucideIcons.plus)),
      ),
    );
    expect(
      tester.getSemantics(find.bySemanticsLabel('Add')),
      matchesSemantics(isButton: true, hasTapAction: true, label: 'Add'),
    );
    handle.dispose();
  });

  // ── core: rows ───────────────────────────────────────────────────────────

  testWidgets('list row reads its label and value as one button', (tester) async {
    final handle = await pump(
      tester,
      BalsmListRow(leading: const Icon(Icons.language), label: 'Language', sublabel: 'English', onTap: noop),
    );
    final node = tester.getSemantics(find.bySemanticsLabel(RegExp(r'^Language\s+English$')));
    expect(node, isSemantics(isButton: true, hasTapAction: true));
    await expectAccessible(tester);
    handle.dispose();
  });

  testWidgets('med row speaks its status in words, in the same node', (tester) async {
    final handle = await pump(
      tester,
      BalsmMedRow(
        name: 'Sample med',
        dose: '1 tablet · 08:00',
        tone: BalsmMedTone.info,
        onTap: noop,
        trailing: const BalsmPill(label: 'Taken', variant: BalsmPillVariant.success, showDot: true),
      ),
    );
    final node = tester.getSemantics(find.bySemanticsLabel(RegExp(r'^Sample med\s+1 tablet · 08:00\s+Taken$')));
    expect(node, isSemantics(isButton: true));
    await expectAccessible(tester);
    handle.dispose();
  });

  testWidgets('med row keeps its own action buttons separate', (tester) async {
    final handle = await pump(
      tester,
      BalsmMedRow(
        name: 'Sample med',
        dose: '1 tablet',
        tone: BalsmMedTone.info,
        trailing: PButton('Take', onTap: noop),
      ),
    );
    expect(find.bySemanticsLabel(RegExp(r'^Sample med\s+1 tablet$')), findsOneWidget);
    expect(
      tester.getSemantics(find.bySemanticsLabel('Take')),
      matchesSemantics(isButton: true, hasTapAction: true, hasEnabledState: true, isEnabled: true, label: 'Take'),
    );
    handle.dispose();
  });

  // ── core: navigation and headers ─────────────────────────────────────────

  testWidgets('bottom nav marks the current tab selected', (tester) async {
    final handle = await pump(
      tester,
      Builder(
        builder: (context) => BalsmBottomNav(
          tabs: BalsmBottomNav.defaultTabs(context),
          currentIndex: 2,
          onTap: (_) {},
        ),
      ),
    );
    expect(
      tester.getSemantics(find.bySemanticsLabel('Meds')),
      matchesSemantics(
        isButton: true,
        hasTapAction: true,
        hasSelectedState: true,
        isSelected: true,
        isInMutuallyExclusiveGroup: true,
        label: 'Meds',
      ),
    );
    expect(
      tester.getSemantics(find.bySemanticsLabel('Home')),
      matchesSemantics(
        isButton: true,
        hasTapAction: true,
        hasSelectedState: true,
        isInMutuallyExclusiveGroup: true,
        label: 'Home',
      ),
    );
    await expectAccessible(tester);
    handle.dispose();
  });

  testWidgets('bottom nav speaks Arabic tab names in RTL', (tester) async {
    final handle = await pump(
      tester,
      Builder(
        builder: (context) => BalsmBottomNav(
          tabs: BalsmBottomNav.defaultTabs(context),
          currentIndex: 0,
          onTap: (_) {},
        ),
      ),
      ar: true,
    );
    final home = tester.getSemantics(find.bySemanticsLabel('الرئيسية'));
    expect(home, isSemantics(isSelected: true));
    expect(find.bySemanticsLabel('الأدوية'), findsOneWidget);
    handle.dispose();
  });

  testWidgets('app bar title is a heading that names the route, and back is a labelled button', (tester) async {
    final handle = await pump(tester, BalsmAppBar.withBack(title: 'Settings', onBack: noop));
    expect(
      tester.getSemantics(find.bySemanticsLabel('Settings')),
      matchesSemantics(isHeader: true, namesRoute: true, label: 'Settings'),
    );
    expect(
      tester.getSemantics(find.bySemanticsLabel('Back')),
      matchesSemantics(isButton: true, hasTapAction: true, label: 'Back'),
    );
    await expectAccessible(tester);
    handle.dispose();
  });

  testWidgets('app bar back button speaks Arabic', (tester) async {
    final handle = await pump(tester, BalsmAppBar.withBack(title: 'الإعدادات', onBack: noop), ar: true);
    expect(find.bySemanticsLabel('رجوع'), findsOneWidget);
    handle.dispose();
  });

  // ── core: controls ───────────────────────────────────────────────────────

  testWidgets('segmented control marks the chosen option', (tester) async {
    final handle = await pump(
      tester,
      BalsmSegmented<String>(
        options: const ['Day', 'Week'],
        labelOf: (o) => o,
        selected: 'Week',
        onChanged: (_) {},
      ),
    );
    expect(tester.getSemantics(find.bySemanticsLabel('Week')), isSemantics(isSelected: true));
    expect(tester.getSemantics(find.bySemanticsLabel('Day')), isSemantics(isSelected: false));
    await expectAccessible(tester);
    handle.dispose();
  });

  testWidgets('hero card call to action is a button', (tester) async {
    final handle = await pump(
      tester,
      BalsmHeroCard.prompt(eyebrow: 'Today', title: 'How are you feeling?', ctaLabel: 'Start check-in', onCta: noop),
    );
    expect(
      tester.getSemantics(find.bySemanticsLabel('Start check-in')),
      matchesSemantics(
        isButton: true,
        hasTapAction: true,
        hasEnabledState: true,
        isEnabled: true,
        label: 'Start check-in',
      ),
    );
    handle.dispose();
  });

  testWidgets('round button carries its label, its state and a 48 target', (tester) async {
    final handle = await pump(
      tester,
      Row(
        children: [
          BalsmRoundButton(icon: const Icon(Icons.close), onTap: noop, semanticLabel: 'Close'),
          BalsmRoundButton.ghost(
            icon: const Icon(Icons.chevron_left),
            onTap: noop,
            semanticLabel: 'Earlier',
            enabled: false,
          ),
        ],
      ),
    );
    expect(
      tester.getSemantics(find.bySemanticsLabel('Close')),
      matchesSemantics(isButton: true, hasTapAction: true, hasEnabledState: true, isEnabled: true, label: 'Close'),
    );
    expect(
      tester.getSemantics(find.bySemanticsLabel('Earlier')),
      matchesSemantics(isButton: true, hasEnabledState: true, label: 'Earlier'),
    );
    await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
    handle.dispose();
  });

  testWidgets('step dots say which step the user is on', (tester) async {
    final handle = await pump(tester, const BalsmStepDots(totalSteps: 3, currentStep: 2));
    expect(find.bySemanticsLabel('Step 2 of 3'), findsOneWidget);
    handle.dispose();
  });

  testWidgets('loading indicator is announced', (tester) async {
    final handle = tester.ensureSemantics();
    await tester.pumpWidget(const MaterialApp(home: Scaffold(body: BalsmLoadingIndicator())));
    expect(find.bySemanticsLabel('Loading'), findsOneWidget);
    handle.dispose();
  });

  group('date picker', () {
    Future<SemanticsHandle> open(WidgetTester tester) async {
      final handle = await pump(
        tester,
        Builder(
          builder: (context) => TextButton(
            onPressed: () => showBalsmDatePicker(
              context,
              initial: DateTime(2020, 6, 10),
              firstDate: DateTime(2020, 6),
              lastDate: DateTime(2020, 6, 15),
              title: 'Date of birth',
              confirmLabel: 'Confirm',
            ),
            child: const Text('open'),
          ),
        ),
      );
      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();
      return handle;
    }

    testWidgets('days speak the whole date and the selection', (tester) async {
      final handle = await open(tester);
      expect(
        tester.getSemantics(find.bySemanticsLabel('10 June 2020')),
        matchesSemantics(
          isButton: true,
          hasTapAction: true,
          hasEnabledState: true,
          isEnabled: true,
          hasSelectedState: true,
          isSelected: true,
          label: '10 June 2020',
        ),
      );
      handle.dispose();
    });

    testWidgets('days out of range are announced as disabled', (tester) async {
      final handle = await open(tester);
      final node = tester.getSemantics(find.bySemanticsLabel('20 June 2020'));
      expect(node, isSemantics(hasEnabledState: true, isEnabled: false, hasTapAction: false));
      handle.dispose();
    });

    testWidgets('weekday headers are read in full, and the scrim is named in words', (tester) async {
      final handle = await open(tester);
      // The header shows "Sun"; a screen reader says the whole name.
      expect(find.bySemanticsLabel('Sunday'), findsOne);
      expect(find.bySemanticsLabel('Sun'), findsNothing);
      // Flutter's default barrier label is the untranslated "Scrim".
      expect(find.bySemanticsLabel('Scrim'), findsNothing);
      expect(find.bySemanticsLabel('Close sheet'), findsOne);
      handle.dispose();
    });

    testWidgets('title is a heading and the month arrows are labelled', (tester) async {
      final handle = await open(tester);
      expect(
        tester.getSemantics(find.bySemanticsLabel('Date of birth')),
        matchesSemantics(isHeader: true, label: 'Date of birth'),
      );
      expect(find.bySemanticsLabel('Previous month'), findsOneWidget);
      expect(find.bySemanticsLabel('Next month'), findsOneWidget);
      final header = tester.getSemantics(find.bySemanticsLabel('June 2020'));
      expect(header, isSemantics(isButton: true));
      expect(header.getSemanticsData().hint, 'Choose year');
      await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
      await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
      handle.dispose();
    });
  });

  // ── app kit ──────────────────────────────────────────────────────────────

  testWidgets('app bar row title is a heading that names the route', (tester) async {
    final handle = await pump(
      tester,
      AppBarRow(
        title: const Text('Medications'),
        children: [RoundBtn(icon: LucideIcons.plus, semanticLabel: 'Add', onTap: noop)],
      ),
    );
    expect(
      tester.getSemantics(find.bySemanticsLabel('Medications')),
      matchesSemantics(isHeader: true, namesRoute: true, label: 'Medications'),
    );
    await expectAccessible(tester);
    handle.dispose();
  });

  testWidgets('section head is a heading and its action a button', (tester) async {
    final handle = await pump(tester, RowHead('Recent reports', action: 'See all', onAction: noop));
    expect(find.bySemanticsLabel('Recent reports'), findsOneWidget);
    expect(tester.getSemantics(find.bySemanticsLabel('Recent reports')), isSemantics(isHeader: true));
    expect(tester.getSemantics(find.bySemanticsLabel('See all')), isSemantics(isButton: true));
    handle.dispose();
  });

  testWidgets('filter chip announces whether it is on', (tester) async {
    final handle = await pump(
      tester,
      Row(
        children: [
          BChip('All', active: true, onTap: noop, accent: AppColors.hueBlue),
          BChip('Labs', active: false, onTap: noop, accent: AppColors.hueBlue),
        ],
      ),
    );
    expect(tester.getSemantics(find.bySemanticsLabel('All')), isSemantics(isSelected: true));
    expect(tester.getSemantics(find.bySemanticsLabel('Labs')), isSemantics(isSelected: false));
    handle.dispose();
  });

  testWidgets('switch announces its name and on/off state', (tester) async {
    final handle = await pump(
      tester,
      PSwitch(on: true, accent: AppColors.hueBlue, onTap: noop, semanticLabel: 'Reminders'),
    );
    expect(
      tester.getSemantics(find.bySemanticsLabel('Reminders')),
      matchesSemantics(hasToggledState: true, isToggled: true, hasTapAction: true, label: 'Reminders'),
    );
    await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
    handle.dispose();
  });

  testWidgets('check box announces its label and checked state', (tester) async {
    final handle = await pump(
      tester,
      BCheck(label: 'Headache', checked: true, onTap: noop, accent: Accent.blue),
    );
    expect(
      tester.getSemantics(find.bySemanticsLabel('Headache')),
      matchesSemantics(hasCheckedState: true, isChecked: true, hasTapAction: true, label: 'Headache'),
    );
    handle.dispose();
  });

  testWidgets('press highlight row reads as one selected button', (tester) async {
    final handle = await pump(
      tester,
      PressHighlight(
        onTap: noop,
        button: true,
        selected: true,
        child: const Padding(
          padding: EdgeInsets.all(14),
          child: Column(children: [Text('Jane Doe'), Text('Mother')]),
        ),
      ),
    );
    final node = tester.getSemantics(find.bySemanticsLabel(RegExp(r'^Jane Doe\s+Mother$')));
    expect(node, isSemantics(isButton: true, isSelected: true));
    handle.dispose();
  });

  // ── app widgets ──────────────────────────────────────────────────────────

  testWidgets('number pad keys are labelled buttons', (tester) async {
    final handle = await pump(tester, NumPad(onKey: (_) {}, onBack: noop, decimal: true, onDot: noop));
    expect(
      tester.getSemantics(find.bySemanticsLabel('3')),
      matchesSemantics(isButton: true, hasTapAction: true, label: '3'),
    );
    expect(find.bySemanticsLabel('Delete digit'), findsOneWidget);
    expect(find.bySemanticsLabel('Decimal point'), findsOneWidget);
    await expectAccessible(tester);
    handle.dispose();
  });

  testWidgets('number pad delete key speaks Arabic', (tester) async {
    final handle = await pump(tester, NumPad(onKey: (_) {}, onBack: noop), ar: true);
    expect(find.bySemanticsLabel('حذف رقم'), findsOneWidget);
    handle.dispose();
  });

  testWidgets('attachment tiles say their kind and place in the set', (tester) async {
    final handle = await pump(
      tester,
      VaultAttachmentGallery(paths: const ['a.pdf', 'b.pdf', 'c.pdf'], onRemove: (_) {}, onAdd: noop),
    );
    expect(
      tester.getSemantics(find.bySemanticsLabel('PDF attachment, 2 of 3')),
      matchesSemantics(isButton: true, hasTapAction: true, label: 'PDF attachment, 2 of 3'),
    );
    expect(
      tester.getSemantics(find.bySemanticsLabel('Remove attachment, PDF attachment, 2 of 3')),
      matchesSemantics(isButton: true, hasTapAction: true, label: 'Remove attachment, PDF attachment, 2 of 3'),
    );
    expect(find.bySemanticsLabel('Add file'), findsOneWidget);
    await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
    await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
    handle.dispose();
  });

  testWidgets('a picked file chip has a labelled remove button', (tester) async {
    final handle = await pump(
      tester,
      UploadDropzone(
        attach: const PickedAttach(kind: 'pdf', name: 'report.pdf'),
        url: '',
        onAttach: (_) {},
        onUrl: (_) {},
      ),
    );
    expect(find.byTooltip('Remove attachment'), findsOneWidget);
    await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
    handle.dispose();
  });

  testWidgets('swipe row offers delete as a screen-reader action', (tester) async {
    var deleted = false;
    final handle = await pump(
      tester,
      SwipeRow(
        open: false,
        radius: 0,
        deleteLabel: 'Delete',
        selecting: false,
        selected: false,
        label: 'Sample med',
        onOpen: noop,
        onClose: noop,
        onDelete: () => deleted = true,
        onLongPress: noop,
        onToggle: noop,
        child: const SizedBox(height: 56, child: Text('Sample med')),
      ),
    );
    final node = tester.getSemantics(find.bySemanticsLabel('Sample med'));
    final action = node.getSemanticsData().customSemanticsActionIds!.single;
    node.owner!.performAction(node.id, SemanticsAction.customAction, action);
    expect(deleted, isTrue);
    handle.dispose();
  });

  testWidgets('swipe row reads checked while selecting', (tester) async {
    final handle = await pump(
      tester,
      SwipeRow(
        open: false,
        radius: 0,
        deleteLabel: 'Delete',
        selecting: true,
        selected: true,
        label: 'Sample med',
        onOpen: noop,
        onClose: noop,
        onDelete: noop,
        onLongPress: noop,
        onToggle: noop,
        child: const SizedBox(height: 56, child: Text('Sample med')),
      ),
    );
    final node = tester.getSemantics(find.bySemanticsLabel(RegExp('^Sample med')));
    expect(node, isSemantics(hasCheckedState: true, isChecked: true));
    handle.dispose();
  });

  // ── contrast fixes reported from the screens ─────────────────────────────

  testWidgets('primary and danger buttons keep their label readable', (tester) async {
    final handle = await pump(
      tester,
      Column(
        children: [
          BalsmButton(label: 'Save medication', onPressed: noop),
          const SizedBox(height: 12),
          BalsmButton(label: 'Delete', onPressed: noop, variant: BalsmButtonVariant.danger),
          const SizedBox(height: 12),
          BalsmButton(label: 'Cancel', onPressed: noop, variant: BalsmButtonVariant.secondary),
        ],
      ),
    );
    await expectAccessible(tester);
    handle.dispose();
  });

  testWidgets('sync badge "Local only" clears text contrast', (tester) async {
    final handle = await pump(tester, const SyncStatusBadge());
    expect(find.text('Local only'), findsOneWidget);
    await expectLater(tester, meetsGuideline(textContrastGuideline));
    handle.dispose();
  });

  testWidgets('deleted notice is announced on iOS, where a live region is not read', (tester) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
    final announced = <Object?>[];
    tester.binding.defaultBinaryMessenger.setMockDecodedMessageHandler<Object?>(SystemChannels.accessibility,
        (m) async {
      announced.add(m);
      return null;
    });
    addTearDown(
      () => tester.binding.defaultBinaryMessenger
          .setMockDecodedMessageHandler<Object?>(SystemChannels.accessibility, null),
    );
    final handle = await pump(tester, const DoneToast(text: '2 medications deleted'));
    expect(
      announced.whereType<Map<Object?, Object?>>().where((m) => m['type'] == 'announce'),
      [
        isA<Map<Object?, Object?>>()
            .having((m) => (m['data']! as Map<Object?, Object?>)['message'], 'message', '2 medications deleted'),
      ],
    );
    expect(tester.getSemantics(find.bySemanticsLabel('2 medications deleted')), isSemantics(isLiveRegion: true));
    debugDefaultTargetPlatformOverride = null;
    handle.dispose();
  });

  testWidgets('section head wrapped by its caller still reads as one heading', (tester) async {
    final handle = await pump(
      tester,
      Semantics(header: true, child: RowHead('Recent reports', action: 'See all', onAction: noop)),
    );
    final headers = find.semantics.byPredicate((n) => n.getSemanticsData().flagsCollection.isHeader);
    expect(headers, findsOne);
    expect(tester.getSemantics(find.bySemanticsLabel('Recent reports')), isSemantics(isHeader: true));
    expect(tester.getSemantics(find.bySemanticsLabel('See all')), isSemantics(isButton: true, isHeader: false));
    handle.dispose();
  });

  testWidgets('check box keeps its 18px box but a 48 target', (tester) async {
    final handle = await pump(
      tester,
      BCheck(label: 'Nausea', checked: false, onTap: noop, accent: Accent.blue),
    );
    expect(tester.getSize(find.byType(BCheck)).height, greaterThanOrEqualTo(48));
    await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
    await expectLater(tester, meetsGuideline(iOSTapTargetGuideline));
    handle.dispose();
  });

  testWidgets('ghost and link buttons default to a readable accent', (tester) async {
    final handle = await pump(
      tester,
      Column(
        children: [
          PButton('Not now', variant: BtnVariant.ghost, accent: Accent.blue, onTap: noop),
          PButton('Learn more', variant: BtnVariant.link, accent: Accent.blue, onTap: noop),
        ],
      ),
    );
    await expectLater(tester, meetsGuideline(textContrastGuideline));
    handle.dispose();
  });

  testWidgets('data location pill is a readable, actionable button', (tester) async {
    final handle = await pump(tester, const DataLocPill(category: DataCategory.vitals));
    final node = find.semantics.byPredicate((n) => n.getSemanticsData().flagsCollection.isButton);
    expect(node, findsOne);
    expect(node.evaluate().single, isSemantics(hasTapAction: true));
    await expectAccessible(tester);
    handle.dispose();
  });

  // ── form fields: the visible label is the text field's own name ─────────
  // "Forms have visible labels (never placeholder-only)": TalkBack says
  // "Email address, edit box", and still names the field once typed in.

  testWidgets('AuthInput: the text field carries its label, empty and typed', (tester) async {
    final ctrl = TextEditingController();
    addTearDown(ctrl.dispose);
    final handle = await pump(
      tester,
      Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const ExcludeSemantics(child: Text('Email address')),
          AuthInput(
            id: 'emailField',
            semanticsLabel: 'Email address',
            controller: ctrl,
            hint: 'you@example.com',
            accent: Accent.blue,
          ),
        ],
      ),
    );
    final field = find.byType(TextField);
    expectNamedField(tester, field, 'Email address');
    expect(tester.getSemantics(field).identifier, 'emailField');
    await tester.enterText(field, 'a@b.co');
    await tester.pump();
    expectNamedField(tester, field, 'Email address');
    expect(tester.getSemantics(field).value, 'a@b.co');
    await expectAccessible(tester);
    handle.dispose();
  });

  testWidgets('BalsmField and BalsmTextField: the label names the text field', (tester) async {
    final handle = await pump(
      tester,
      const Column(
        children: [
          BalsmField(label: 'Allergen', hint: 'Peanuts'),
          SizedBox(height: 16),
          BalsmTextField(label: 'Dose', hint: '500 mg'),
        ],
      ),
    );
    expectNamedField(tester, find.byType(TextField).first, 'Allergen');
    expectNamedField(tester, find.byType(TextField).last, 'Dose');
    await tester.enterText(find.byType(TextField).first, 'Pollen');
    await tester.pump();
    expectNamedField(tester, find.byType(TextField).first, 'Allergen');
    await expectAccessible(tester);
    handle.dispose();
  });

  testWidgets('PhoneField: the number field carries its label', (tester) async {
    final ctrl = TextEditingController();
    addTearDown(ctrl.dispose);
    final handle = await pump(
      tester,
      PhoneField(controller: ctrl, semanticsLabel: 'Phone number'),
    );
    final field = find.byType(TextField);
    expectNamedField(tester, field, 'Phone number');
    await tester.enterText(field, '5551234');
    await tester.pump();
    expectNamedField(tester, field, 'Phone number');
    await expectAccessible(tester);
    handle.dispose();
  });

  // ── device audit (TalkBack on a phone) ───────────────────────────────────

  group('nodes of their own', () {
    testWidgets('a round button beside a title is its own 48 node, read after the title', (tester) async {
      final handle = await pump(
        tester,
        AppBarRow(
          title: const Text('Profile'),
          children: [RoundBtn(icon: LucideIcons.qrCode, semanticLabel: 'Emergency QR', onTap: noop)],
        ),
      );
      final button = tester.getSemantics(find.bySemanticsLabel('Emergency QR'));
      expect(
        button,
        matchesSemantics(
          isButton: true,
          hasTapAction: true,
          hasEnabledState: true,
          isEnabled: true,
          label: 'Emergency QR',
        ),
      );
      // Its own bounds, not the whole row with the title inside.
      expect(button.rect.size, const Size(48, 48));
      final order = tester.semantics.simulatedAccessibilityTraversal().map((n) => n.label).toList();
      expect(order.indexOf('Profile'), lessThan(order.indexOf('Emergency QR')));
      await expectAccessible(tester);
      handle.dispose();
    });

    testWidgets("the check-in card has the card's bounds, not the list's", (tester) async {
      final handle = await pump(
        tester,
        HomeCheckInCard(
          done: false,
          streak: 0,
          week: const [false, false, false, false, false, false, false],
          onStart: noop,
          onReview: noop,
        ),
      );
      expect(tester.getSemantics(find.byType(HomeCheckInCard)).rect.size, tester.getSize(find.byType(HomeCheckInCard)));
      await expectAccessible(tester);
      handle.dispose();
    });
  });

  testWidgets('bottom tabs are buttons that say which one is current', (tester) async {
    final handle = await pump(
      tester,
      const ShellTabBar(),
      overrides: [maintenanceProvider.overrideWith(_NoMaintenance.new)],
    );
    expect(
      tester.getSemantics(find.bySemanticsLabel('Home')),
      matchesSemantics(isButton: true, hasTapAction: true, hasSelectedState: true, isSelected: true, label: 'Home'),
    );
    expect(
      tester.getSemantics(find.bySemanticsLabel('Meds')),
      matchesSemantics(isButton: true, hasTapAction: true, hasSelectedState: true, label: 'Meds'),
    );
    await expectAccessible(tester);
    handle.dispose();
  });

  testWidgets('a select reads its name with its value as one button; the open menu marks the current option',
      (tester) async {
    var value = 'once';
    final handle = await pump(
      tester,
      StatefulBuilder(
        builder: (context, set) => SelectField<String>(
          value: value,
          semanticsLabel: 'Frequency',
          items: const [('once', 'One time'), ('per_day', 'Times per day')],
          onChanged: (v) => set(() => value = v),
        ),
      ),
    );
    expect(
      tester.getSemantics(find.bySemanticsLabel('Frequency\nOne time')),
      isSemantics(isButton: true, hasTapAction: true),
    );
    await expectAccessible(tester);
    await tester.tap(find.byType(SelectField<String>));
    await tester.pumpAndSettle();
    expect(tester.getSemantics(find.bySemanticsLabel('One time').last), isSemantics(isSelected: true));
    expect(tester.getSemantics(find.bySemanticsLabel('Times per day').last), isSemantics(isSelected: false));
    handle.dispose();
  });

  testWidgets('the terms line reads as one sentence, then its two links', (tester) async {
    final state = PatientAppState();
    final a = state.strings.auth;
    final handle = await pump(tester, TermsLine(s: state));
    final sentence = '${a.ph_terms_pre} ${a.ph_terms_link} ${a.ph_terms_and} ${a.ph_priv_link}.';
    // No stray "and" or "." read on its own.
    expect(
      tester.semantics.simulatedAccessibilityTraversal().map((n) => n.label).where((l) => l.isNotEmpty),
      [sentence, a.ph_terms_link, a.ph_priv_link],
    );
    for (final link in [a.ph_terms_link, a.ph_priv_link]) {
      expect(find.semantics.byLabel(link).evaluate().single, isSemantics(isLink: true, hasTapAction: true));
    }
    await expectAccessible(tester);
    handle.dispose();
  });

  for (final link in [
    (PatientAppState s) => s.strings.auth.ph_terms_link,
    (PatientAppState s) => s.strings.auth.ph_priv_link,
  ]) {
    final state = PatientAppState();
    testWidgets('the "${link(state)}" link is at least 48 high', (tester) async {
      final handle = await pump(tester, TermsLine(s: state));
      expect(tester.getSemantics(find.bySemanticsLabel(link(state))).rect.height, greaterThanOrEqualTo(48));
      handle.dispose();
    });
  }

  test('home tile units agree with their count, in Arabic and English', () {
    final ar = stringsFor('ar').home;
    // "0 مكان قريب" read as one place.
    expect(ar.sc_places_n(0), 'أماكن قريبة');
    expect(ar.sc_places_n(1), 'مكان قريب');
    expect(ar.sc_documents_n(0), 'مستندات');
    expect(ar.sc_documents_n(5), 'مستندات');
    final en = stringsFor('en').home;
    expect(en.sc_places_n(1), 'place nearby');
    expect(en.sc_providers_n(2), 'providers');
  });
}

/// No maintenance window, and no server to ask.
class _NoMaintenance extends MaintenanceController {
  @override
  MaintenanceStatus build() => const MaintenanceStatus(mode: MaintenanceMode.off);

  @override
  Future<void> check() async {}
}
