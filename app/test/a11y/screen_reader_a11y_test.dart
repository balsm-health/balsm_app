import 'package:app/balsm_app/app_state.dart';
import 'package:app/balsm_app/screens/add_prescription_sheet.dart';
import 'package:app/balsm_app/screens/profile_subscreens.dart';
import 'package:app/balsm_app/vault/memory_file_store.dart';
import 'package:app/balsm_app/widgets/attachment_thumb.dart';
import 'package:app/balsm_app/widgets/family_qr_scan.dart';
import 'package:app/balsm_app/widgets/vault_file_viewer.dart';
import 'package:core/core.dart';
import 'package:flutter/foundation.dart' show TargetPlatform, debugDefaultTargetPlatformOverride;
import 'package:flutter/semantics.dart';
import 'package:flutter/services.dart' show SystemChannels;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../support/named_field.dart';

/// What a blind patient gets beyond labels (MASTER §7.3): focus that lands on
/// the title when a screen, sheet or tab opens; reading order that follows
/// what is seen; errors and blocked Saves that are spoken; a QR scanner that
/// talks; attachments that say which record they belong to.
///
/// Fixtures are synthetic ("Blood test", "Sample") — never patient data.
void main() {
  setUp(ScreenReader.reset);

  Future<void> expectAccessible(WidgetTester tester) async {
    await expectLater(tester, meetsGuideline(textContrastGuideline));
    await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
    await expectLater(tester, meetsGuideline(iOSTapTargetGuideline));
    await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
  }

  /// Everything sent to the platform's accessibility channel: announcements
  /// and focus moves.
  List<Map<Object?, Object?>> capture(WidgetTester tester) {
    final sent = <Map<Object?, Object?>>[];
    tester.binding.defaultBinaryMessenger.setMockDecodedMessageHandler<Object?>(SystemChannels.accessibility,
        (m) async {
      if (m is Map<Object?, Object?>) sent.add(m);
      return null;
    });
    addTearDown(
      () => tester.binding.defaultBinaryMessenger
          .setMockDecodedMessageHandler<Object?>(SystemChannels.accessibility, null),
    );
    return sent;
  }

  List<String> spoken(List<Map<Object?, Object?>> sent) => sent
      .where((m) => m['type'] == 'announce')
      .map((m) => (m['data']! as Map<Object?, Object?>)['message']! as String)
      .toList();

  List<int?> focused(List<Map<Object?, Object?>> sent) =>
      sent.where((m) => m['type'] == 'focus').map((m) => m['nodeId'] as int?).toList();

  int nodeId(WidgetTester tester, String label) => tester.getSemantics(find.bySemanticsLabel(label)).id;

  /// A phone with the app's scopes; [RouteHeadingFocus] watches the navigator
  /// as it does in the app.
  Future<PatientAppState> pump(
    WidgetTester tester,
    Widget home, {
    bool ar = false,
    List<Override> overrides = const [],
  }) async {
    tester.view.physicalSize = const Size(402, 874);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    final state = PatientAppState();
    if (ar) state.lang = LanguageCode.ar;
    await tester.pumpWidget(
      ProviderScope(
        retry: noProviderRetry,
        overrides: [userFileStoreProvider.overrideWithValue(MemoryUserFileStore()), ...overrides],
        child: AppScope(
          state: state,
          child: MaterialApp(
            locale: ar ? const Locale('ar', 'EG') : const Locale('en'),
            localizationsDelegates: GlobalMaterialLocalizations.delegates,
            supportedLocales: const [Locale('en'), Locale('ar', 'EG')],
            navigatorObservers: [RouteHeadingFocus()],
            home: Directionality(textDirection: state.dir, child: Scaffold(body: home)),
          ),
        ),
      ),
    );
    await tester.pump();
    return state;
  }

  /// A button that runs [open] with a context under the navigator.
  Widget opener(void Function(BuildContext context) open) =>
      Builder(builder: (c) => Center(child: TextButton(onPressed: () => open(c), child: const Text('open'))));

  /// Opens, lets the entrance finish, then waits out Android's settle delay.
  Future<void> openAndSettle(WidgetTester tester) async {
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    await tester.pump(RouteHeadingFocus.androidSettle + const Duration(milliseconds: 50));
  }

  // ── 1. Focus on navigation + reading order ────────────────────────────────

  group('focus on navigation', () {
    testWidgets('a pushed screen: its title is a heading that names the route, and focus moves to it', (tester) async {
      final handle = tester.ensureSemantics();
      final sent = capture(tester);
      await pump(
        tester,
        opener(
          (c) => pushSubScreen(
            c,
            name: 'test/sub',
            (s) => SubScreen(s: s, title: 'Medical profile', children: const [Text('Sample row')]),
          ),
        ),
      );
      await openAndSettle(tester);

      expect(
        tester.getSemantics(find.bySemanticsLabel('Medical profile')),
        isSemantics(isHeader: true, namesRoute: true),
      );
      expect(focused(sent), [nodeId(tester, 'Medical profile')]);
      await expectAccessible(tester);
      handle.dispose();
    });

    testWidgets('a sheet with no marked heading: focus moves to its first line, the title', (tester) async {
      final handle = tester.ensureSemantics();
      final sent = capture(tester);
      await pump(
        tester,
        opener(
          (c) => showAppSheet<void>(
            c,
            name: 'test/sheet',
            builder: (_) => const Material(
              color: AppColors.white,
              child: Padding(
                padding: EdgeInsets.all(20),
                child: Column(mainAxisSize: MainAxisSize.min, children: [Text('Storage'), Text('Sample body')]),
              ),
            ),
          ),
        ),
      );
      await openAndSettle(tester);
      expect(focused(sent), [nodeId(tester, 'Storage')]);
      handle.dispose();
    });

    testWidgets('a sheet: a heading wins over earlier text', (tester) async {
      final handle = tester.ensureSemantics();
      final sent = capture(tester);
      await pump(
        tester,
        opener(
          (c) => showAppSheet<void>(
            c,
            name: 'test/sheet',
            builder: (_) => const Material(
              color: AppColors.white,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [Text('Step 1 of 2'), RouteTitle(child: Text('Add a prescription'))],
              ),
            ),
          ),
        ),
      );
      await openAndSettle(tester);
      expect(focused(sent), [nodeId(tester, 'Add a prescription')]);
      handle.dispose();
    });

    testWidgets('a tab swapped in place moves focus to its title', (tester) async {
      final handle = tester.ensureSemantics();
      final sent = capture(tester);
      await pump(
        tester,
        const FocusHeadingOnShow(
          child: Column(children: [Text('Sample banner'), RouteTitle(child: Text('Medications'))]),
        ),
      );
      await tester.pump();
      expect(focused(sent), [nodeId(tester, 'Medications')]);
      handle.dispose();
    });

    testWidgets('the first screen at launch leaves focus alone', (tester) async {
      final handle = tester.ensureSemantics();
      final sent = capture(tester);
      await pump(tester, const FocusHeadingOnShow(enabled: false, child: RouteTitle(child: Text('Home'))));
      await tester.pump();
      expect(focused(sent), isEmpty);
      handle.dispose();
    });
  });

  group('reading order', () {
    final day = DateTime(2026, 12, 3);

    for (final ar in [false, true]) {
      testWidgets('the file viewer reads its title and Close before the file (${ar ? 'RTL' : 'LTR'})', (tester) async {
        final handle = tester.ensureSemantics();
        final s = await pump(
          tester,
          VaultFileViewer(paths: const ['a.jpg', 'b.pdf'], title: 'Blood test', date: day),
          ar: ar,
        );
        await tester.pump(const Duration(milliseconds: 100));
        final r = s.strings.records;
        expect(tester.getSemantics(find.bySemanticsLabel('Blood test')), isSemantics(isHeader: true, namesRoute: true));
        expect(
          tester.semantics.simulatedAccessibilityTraversal(),
          containsAllInOrder([
            isSemantics(label: 'Blood test'),
            isSemantics(label: s.strings.common.a11y_close),
            isSemantics(label: r.rec_preview_failed),
            isSemantics(label: r.att_a11y_prev),
            isSemantics(label: r.att_a11y_next),
            isSemantics(label: attachmentSpokenLabel(s, 'a.jpg', total: 2, title: 'Blood test', date: day)),
            isSemantics(label: attachmentSpokenLabel(s, 'b.pdf', index: 1, total: 2, title: 'Blood test', date: day)),
          ]),
        );
        await expectAccessible(tester);
        handle.dispose();
      });
    }
  });

  // ── 2. Form errors ────────────────────────────────────────────────────────

  group('spoken errors', () {
    testWidgets('an inline error is a live region on Android, read once', (tester) async {
      final handle = tester.ensureSemantics();
      final sent = capture(tester);
      await pump(tester, const LiveMessage(message: 'Enter a name.', child: Text('Enter a name.')));
      expect(tester.getSemantics(find.bySemanticsLabel('Enter a name.')), isSemantics(isLiveRegion: true));
      // Android reads the region itself; an announcement would say it twice.
      expect(spoken(sent), isEmpty);
      handle.dispose();
    });

    testWidgets('on iOS, where live regions are not read, it is announced once', (tester) async {
      debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
      final handle = tester.ensureSemantics();
      final sent = capture(tester);
      var other = false;
      await pump(
        tester,
        StatefulBuilder(
          builder: (context, setState) => Column(
            children: [
              const LiveMessage(message: 'Enter a name.', child: Text('Enter a name.')),
              // Rebuilds the error with the same words: not said again.
              TextButton(onPressed: () => setState(() => other = !other), child: Text(other ? 'b' : 'a')),
            ],
          ),
        ),
      );
      await tester.tap(find.text('a'));
      await tester.pump();
      expect(spoken(sent), ['Enter a name.']);
      debugDefaultTargetPlatformOverride = null;
      handle.dispose();
    });

    testWidgets('a critical error interrupts on both platforms and is not also a live region', (tester) async {
      final handle = tester.ensureSemantics();
      final sent = capture(tester);
      await pump(
        tester,
        const LiveMessage(
          message: "Email or password isn't right. Check them and try again.",
          assertive: true,
          child: Text("Email or password isn't right. Check them and try again."),
        ),
      );
      expect(spoken(sent), ["Email or password isn't right. Check them and try again."]);
      expect(
        sent.firstWhere((m) => m['type'] == 'announce')['data'],
        containsPair('assertiveness', Assertiveness.assertive.index),
      );
      expect(
        tester.getSemantics(find.bySemanticsLabel("Email or password isn't right. Check them and try again.")),
        isSemantics(isLiveRegion: false),
      );
      handle.dispose();
    });

    testWidgets('a blocked Save says why when focused and when activated', (tester) async {
      final handle = tester.ensureSemantics();
      final sent = capture(tester);
      await pump(tester, const PButton('Save', blockedReason: 'Enter the medication name to save.'));
      final save = find.semantics.byLabel('Save');
      expect(
        save.evaluate().single,
        isSemantics(
          isButton: true,
          hasEnabledState: true,
          isEnabled: false,
          hint: 'Enter the medication name to save.',
        ),
      );
      tester.semantics.tap(save);
      await tester.pump();
      expect(spoken(sent), ['Enter the medication name to save.']);
      await expectAccessible(tester);
      handle.dispose();
    });

    testWidgets('the error line that follows a blocked Save does not repeat it', (tester) async {
      final handle = tester.ensureSemantics();
      final sent = capture(tester);
      var show = false;
      await pump(
        tester,
        StatefulBuilder(
          builder: (context, setState) => Column(
            children: [
              const PButton('Save', blockedReason: 'Enter a name.'),
              TextButton(onPressed: () => setState(() => show = true), child: const Text('show')),
              if (show) const LiveMessage(message: 'Enter a name.', child: Text('Enter a name.')),
            ],
          ),
        ),
      );
      tester.semantics.tap(find.semantics.byLabel('Save'));
      await tester.tap(find.text('show'));
      await tester.pump();
      expect(spoken(sent), ['Enter a name.']);
      expect(tester.getSemantics(find.text('Enter a name.')), isSemantics(isLiveRegion: false));
      handle.dispose();
    });

    testWidgets('an enabled button has no reason to give', (tester) async {
      final handle = tester.ensureSemantics();
      await pump(tester, PButton('Save', blockedReason: 'Enter a name.', onTap: () {}));
      final data = find.semantics.byLabel('Save').evaluate().single.getSemanticsData();
      expect(data.hint, isEmpty);
      handle.dispose();
    });

    testWidgets('a prescription with nothing in it says what Add waits for', (tester) async {
      final handle = tester.ensureSemantics();
      final s = await pump(tester, const SingleChildScrollView(child: AddPrescriptionSheet()));
      await tester.pumpAndSettle();
      final add = find.semantics.byPredicate(
        (n) => n.label == s.strings.meds.rx_add && n.getSemanticsData().flagsCollection.isButton,
      );
      expect(add.evaluate().single, isSemantics(isEnabled: false, hint: s.strings.meds.rx_a11y_need_content));
      handle.dispose();
    });
  });

  group('form fields carry their visible label', () {
    testWidgets('a prescription draft: name, doctor and medication, empty and typed', (tester) async {
      final handle = tester.ensureSemantics();
      final s = await pump(tester, const SingleChildScrollView(child: AddPrescriptionSheet()));
      await tester.pumpAndSettle();
      final m = s.strings.meds;
      // The medication name has no label above: its hint is its name, kept
      // once typed in and not read twice while empty.
      for (final label in [m.rx_name, m.rx_doctor_name, m.rx_med_name_ph]) {
        final field = find.descendant(
          of: find.byWidgetPredicate((w) => w is Semantics && w.properties.label == label),
          matching: find.byType(TextField),
        );
        expectNamedField(tester, field, label);
        await tester.enterText(field, 'Sample');
        await tester.pump();
        expectNamedField(tester, field, label);
      }
      await expectAccessible(tester);
      handle.dispose();
    });
  });

  // ── 3. QR scanning ────────────────────────────────────────────────────────

  group('QR scanning', () {
    testWidgets('says how to scan on opening, suggests how to hold the phone, and the manual way is a button',
        (tester) async {
      final handle = tester.ensureSemantics();
      final sent = capture(tester);
      final s = await pump(tester, FamilyQrScanView(onFound: (_) {}, onManual: () {}));
      await tester.pump();
      expect(spoken(sent), [s.strings.common.fam_scan_a11y_start(s.gender)]);

      await tester.pump(scanHintEvery + const Duration(milliseconds: 100));
      expect(spoken(sent).last, s.strings.common.fam_scan_a11y_hint(s.gender));

      expect(
        tester.getSemantics(find.bySemanticsLabel(s.strings.common.fam_manual_instead)),
        isSemantics(isButton: true, hasTapAction: true),
      );
      // Leaving the scanner stops the hints.
      await tester.pumpWidget(const SizedBox());
      handle.dispose();
    });
  });

  // ── 5. Attachments ────────────────────────────────────────────────────────

  group('attachments say whose they are', () {
    final day = DateTime(2026, 12, 3);

    testWidgets('a gallery tile reads its kind, place in the set, record and date', (tester) async {
      final handle = tester.ensureSemantics();
      await pump(
        tester,
        SingleChildScrollView(
          child: VaultAttachmentGallery(paths: const ['a.jpg', 'b.jpg', 'c.pdf'], title: 'Blood test', date: day),
        ),
      );
      await tester.pump(const Duration(milliseconds: 100));
      expect(
        tester.getSemantics(find.bySemanticsLabel('Photo attachment, 2 of 3, from Blood test, 3 December 2026')),
        isSemantics(isButton: true, hasTapAction: true),
      );
      expect(find.bySemanticsLabel('PDF attachment, 3 of 3, from Blood test, 3 December 2026'), findsOne);
      handle.dispose();
    });

    testWidgets('the label without a date, without a title, and in Arabic', (tester) async {
      final s = await pump(tester, const SizedBox());
      expect(attachmentSpokenLabel(s, 'a.jpg', title: 'Blood test'), 'Photo attachment, from Blood test');
      expect(attachmentSpokenLabel(s, 'a.pdf', date: day), 'PDF attachment, dated 3 December 2026');
      expect(attachmentSpokenLabel(s, 'a.jpg', index: 1, total: 2), 'Photo attachment, 2 of 2');
      s.lang = LanguageCode.ar;
      final r = s.strings.records;
      expect(
        attachmentSpokenLabel(s, 'a.jpg', title: 'تحليل دم', date: day),
        '${r.att_a11y_photo}, ${r.att_a11y_from_on('تحليل دم', '3 ${s.strings.settings.cal_months.split('|')[11]} 2026')}',
      );
    });
  });
}
