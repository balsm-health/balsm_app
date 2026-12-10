import 'package:core/core.dart';
import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:profile/profile.dart';
import 'package:profile/src/i18n/strings.dart';
import 'package:profile/src/presentation/providers/profile_edit.dart';
import 'package:profile/src/presentation/screens/health_profile_editor_screen.dart';

/// Screen-reader checks for the health-profile editor: Flutter's four
/// guidelines on an empty and a filled profile, and that each remove button
/// names what it removes. Every entry is invented by the test.
void main() {
  const user = UserId.value('u-a11y');
  late AppDatabase db;

  setUp(() => db = AppDatabase(NativeDatabase.memory()));
  tearDown(() => db.close());

  Future<void> pump(WidgetTester tester, {bool filled = false}) async {
    tester.view.physicalSize = const Size(402, 1400);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    await db.ensureSelfHealthProfile(user);
    final c = ProviderContainer(
      retry: noProviderRetry,
      overrides: [
        appDatabaseProvider.overrideWithValue(db),
        currentUserIdProvider.overrideWithValue(user),
      ],
    );
    addTearDown(c.dispose);
    if (filled) {
      await c.read(profileEditProvider.notifier).addAllergy(name: 'Penicillin', severity: 'mild', isControlled: false);
      await c.read(profileEditProvider.notifier).addCondition('Asthma');
    }
    await tester.pumpWidget(
      UncontrolledProviderScope(container: c, child: const MaterialApp(home: HealthProfileEditorScreen())),
    );
    await tester.pumpAndSettle();
  }

  Future<void> expectAccessible(WidgetTester tester) async {
    await expectLater(tester, meetsGuideline(textContrastGuideline));
    await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
    await expectLater(tester, meetsGuideline(iOSTapTargetGuideline));
    await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
  }

  testWidgets('an empty profile', (tester) async {
    final handle = tester.ensureSemantics();
    await pump(tester);
    await expectAccessible(tester);
    const m = Messages();
    expect(find.bySemanticsLabel(m.allergies.add), findsOne, reason: 'the bare "Add" names what it adds');
    handle.dispose();
  });

  testWidgets('a filled profile: each remove button names its entry', (tester) async {
    final handle = tester.ensureSemantics();
    await pump(tester, filled: true);
    await expectAccessible(tester);
    const m = Messages();
    expect(find.byTooltip(m.removeNamed('Penicillin')), findsOne);
    expect(find.byTooltip(m.removeNamed('Asthma')), findsOne);
    handle.dispose();
  });
}
