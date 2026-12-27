import 'package:app/balsm_app/app_state.dart';
import 'package:app/balsm_app/storage_target.dart';
import 'package:app/balsm_app/widgets/profiles_data.dart';
import 'package:app/balsm_app/widgets/storage_locations.dart';
import 'package:app/balsm_app/widgets/storage_overview.dart';
import 'package:core/core.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../support/app_fonts.dart';
import '../support/profiles_data_harness.dart';

/// "Profiles and data" as a screen reader and a low-vision user meet it: the
/// row on Storage & sync and its sheet, backed up and with backup off, in
/// English and Arabic. Test data is synthetic.
void main() {
  // Contrast is measured on the ink itself, the same on macOS and Linux, and
  // Arabic does not fall back to a font of the machine (contrast_sweep_test).
  setUpAll(loadSolidFonts);

  Future<void> expectAccessible(WidgetTester tester) async {
    await expectLater(tester, meetsGuideline(textContrastGuideline));
    await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
    await expectLater(tester, meetsGuideline(iOSTapTargetGuideline));
    await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
  }

  const section = Scaffold(
    backgroundColor: AppColors.cream50,
    body: SingleChildScrollView(padding: EdgeInsetsDirectional.all(20), child: StorageSyncSection()),
  );

  for (final (lang, on, members, name) in [
    (LanguageCode.en, true, 2, 'en, backed up, a family'),
    (LanguageCode.en, false, 0, 'en, backup off, alone'),
    (LanguageCode.ar, true, 2, 'ar, backed up, a family'),
    (LanguageCode.ar, false, 0, 'ar, backup off, alone'),
  ]) {
    group(name, () {
      Future<(PatientAppState, SemanticsHandle)> pump(WidgetTester tester, {double textScale = 1}) async {
        final handle = tester.ensureSemantics();
        final s = await backupState(on: on, lang: lang);
        await pumpProfilesData(tester, s, section, members: members, textScale: textScale);
        return (s, handle);
      }

      testWidgets('the row meets the guidelines', (tester) async {
        final (_, handle) = await pump(tester);
        await expectAccessible(tester);
        handle.dispose();
      });

      testWidgets('the row is one button that says its name and state', (tester) async {
        final (s, handle) = await pump(tester);
        final line = profilesDataLine(s, backedUp, members + 1);
        expect(
          tester.getSemantics(find.bySemanticsIdentifier('storage.profilesData')),
          isSemantics(label: '${s.strings.storage.pd_title}, $line', isButton: true, hasTapAction: true),
        );
        handle.dispose();
      });

      testWidgets('the section title is a heading', (tester) async {
        final (s, handle) = await pump(tester);
        expect(tester.getSemantics(find.text(s.strings.storage.sync_what)), isSemantics(isHeader: true));
        handle.dispose();
      });

      testWidgets('the sheet meets the guidelines', (tester) async {
        final (_, handle) = await pump(tester);
        await openProfilesData(tester);
        await expectAccessible(tester);
        handle.dispose();
      });

      testWidgets("the sheet's title is a heading", (tester) async {
        final (s, handle) = await pump(tester);
        await openProfilesData(tester);
        final title = find.descendant(of: find.byType(RouteTitle), matching: find.text(s.strings.storage.pd_title));
        expect(tester.getSemantics(title), isSemantics(isHeader: true));
        handle.dispose();
      });

      testWidgets('each kind is one button that says its name and where it is', (tester) async {
        final (s, handle) = await pump(tester);
        await openProfilesData(tester);
        final heard = tester.semantics.simulatedAccessibilityTraversal().map((n) => n.label);
        expect(
          heard,
          containsAllInOrder(
            DataCategory.values.map((c) => '${c.label(s.strings.storage)}, ${locationSummary(c, s, backedUp)}'),
          ),
        );
        handle.dispose();
      });

      testWidgets('the sheet lays out at the largest text on a small phone', (tester) async {
        final handle = tester.ensureSemantics();
        await pumpProfilesData(
          tester,
          await backupState(on: on, lang: lang),
          section,
          members: members,
          textScale: 2,
          size: const Size(320, 640),
        );
        await openProfilesData(tester);
        expect(tester.takeException(), isNull);
        handle.dispose();
      });
    });
  }

  for (final (lang, icon) in [
    (LanguageCode.en, LucideIcons.chevronRight),
    (LanguageCode.ar, LucideIcons.chevronLeft),
  ]) {
    testWidgets('${lang.value}: the chevrons point forward', (tester) async {
      await pumpProfilesData(tester, await backupState(lang: lang), section);
      await openProfilesData(tester);
      expect(
        find.descendant(of: find.byType(DataKindList), matching: find.byIcon(icon)),
        findsNWidgets(DataCategory.values.length),
      );
    });
  }
}
