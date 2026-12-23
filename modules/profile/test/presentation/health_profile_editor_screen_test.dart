import 'package:core/core.dart';
import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mocktail/mocktail.dart';
import 'package:profile/profile.dart';
import 'package:profile/src/i18n/strings.dart';

/// The editor driven through its sheets, over a real in-memory database. Every
/// entry is invented.
class MockProfiles extends Mock implements HealthProfilesDataSource {}

void main() {
  const user = UserId.value('u-editor');
  const m = Messages();
  late AppDatabase db;
  late ProviderContainer c;

  setUp(() => db = AppDatabase(NativeDatabase.memory()));
  tearDown(() => db.close());

  Future<void> pump(WidgetTester tester, {UserId? as = user, List<Override> overrides = const []}) async {
    tester.view
      ..physicalSize = const Size(402, 1400)
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await db.ensureSelfHealthProfile(user);
    c = ProviderContainer(
      retry: noProviderRetry,
      overrides: [
        appDatabaseProvider.overrideWithValue(db),
        currentUserIdProvider.overrideWithValue(as),
        ...overrides,
      ],
    );
    addTearDown(c.dispose);
    final router = GoRouter(initialLocation: '/profile/editor', routes: profileRoutes);
    addTearDown(router.dispose);
    await tester.pumpWidget(
      UncontrolledProviderScope(container: c, child: MaterialApp.router(routerConfig: router)),
    );
    await tester.pumpAndSettle();
  }

  Future<void> tap(WidgetTester tester, Finder finder) async {
    await tester.tap(finder);
    await tester.pumpAndSettle();
  }

  Future<HealthProfile> stored() async => (await c.read(profileDataSourceProvider).getProfile(user))!;

  /// Child rows do not ping the profile stream; a head write does, as the app's
  /// next screen visit would.
  Future<void> reload(WidgetTester tester) async {
    final profile = await stored();
    await c.read(profileDataSourceProvider).upsertProfile(profile);
    await tester.pumpAndSettle();
  }

  final save = find.widgetWithText(BalsmButton, 'Save');

  Future<void> expectAccessible(WidgetTester tester) async {
    await expectLater(tester, meetsGuideline(textContrastGuideline));
    await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
    await expectLater(tester, meetsGuideline(iOSTapTargetGuideline));
    await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
  }

  testWidgets('an allergy is added with its severity and flag, then removed', (tester) async {
    await pump(tester);
    await tap(tester, find.bySemanticsLabel(m.allergies.add));
    await tap(tester, save);
    expect(save, findsOne, reason: 'an empty name keeps the sheet open');

    await tester.enterText(find.byType(TextField), 'Testant');
    await tap(tester, find.widgetWithText(ChoiceChip, AllergySeverity.severe.label(m)));
    await tap(tester, find.byType(SwitchListTile));
    await tap(tester, save);
    await reload(tester);

    final a = (await stored()).allergies.single;
    expect((a.name, a.severity, a.isControlledSubstance), ('Testant', 'severe', true));
    expect(find.text(m.controlled), findsOne);
    expect(find.text(AllergySeverity.severe.label(m)), findsOne);

    await tap(tester, find.byTooltip(m.removeNamed('Testant')));
    expect((await stored()).allergies, isEmpty);
  });

  testWidgets('a dismissed sheet adds nothing', (tester) async {
    await pump(tester);
    for (final add in [m.allergies.add, m.addCondition, m.addContact]) {
      await tap(tester, find.bySemanticsLabel(add));
      await tester.tapAt(const Offset(10, 10));
      await tester.pumpAndSettle();
    }
    final p = await stored();
    expect([p.allergies, p.conditions, p.emergencyContacts], everyElement(isEmpty));
  });

  testWidgets('each severity has its own pill; an unknown stored one keeps its text', (tester) async {
    await pump(tester);
    final source = c.read(allergiesDataSourceProvider);
    final profile = await stored();
    for (final severity in ['mild', 'moderate', 'legacy']) {
      final id = AllergyId.value(severity);
      await source.put(
        id,
        Allergy(
          id: id,
          healthProfileId: profile.id,
          name: 'name-$severity',
          severity: severity,
          isControlledSubstance: false,
          createdAt: DateTime.utc(2026),
        ),
        scope: profile.id,
      );
    }
    await reload(tester);

    BalsmPillVariant variant(String label) => tester.widget<BalsmPill>(find.widgetWithText(BalsmPill, label)).variant;
    expect(variant(AllergySeverity.mild.label(m)), BalsmPillVariant.neutral);
    expect(variant(AllergySeverity.moderate.label(m)), BalsmPillVariant.warn);
    expect(variant('legacy'), BalsmPillVariant.neutral);
  });

  testWidgets('a condition is added and removed', (tester) async {
    await pump(tester);
    await tap(tester, find.bySemanticsLabel(m.addCondition));
    await tap(tester, save);
    expect(save, findsOne);
    await tester.enterText(find.byType(TextField), 'Testosis');
    await tap(tester, save);
    await reload(tester);
    expect((await stored()).conditions.single.name, 'Testosis');

    await tap(tester, find.byTooltip(m.removeNamed('Testosis')));
    expect((await stored()).conditions, isEmpty);
  });

  testWidgets('a contact needs name and phone; Arabic digits are stored western; three is the most', (tester) async {
    await pump(tester);
    Future<void> add(String name, String phone, String relation) async {
      await tap(tester, find.bySemanticsLabel(m.addContact));
      await tester.enterText(find.byType(TextField).at(0), name);
      await tester.enterText(find.byType(TextField).at(1), phone);
      await tester.enterText(find.byType(TextField).at(2), relation);
      await tap(tester, save);
    }

    await add('Test A', '', '');
    expect(save, findsOne);
    await tester.enterText(find.byType(TextField).at(1), '\u0660\u0661\u0662');
    await tap(tester, save);
    await add('Test B', '456', 'friend');
    await add('Test C', '789', '');
    await reload(tester);

    expect((await stored()).emergencyContacts.map((e) => (e.phone, e.relation)), [
      ('012', null),
      ('456', 'friend'),
      ('789', null),
    ]);
    expect(find.text('friend · 456'), findsOne);
    expect(find.bySemanticsLabel(m.addContact), findsNothing);
    await expectAccessible(tester);
  });

  testWidgets('the primary contact is marked in words', (tester) async {
    await pump(tester);
    await c.read(addEmergencyContactUseCaseProvider).execute(
          userId: user,
          name: 'Test',
          phone: '1',
          isPrimary: true,
        );
    await reload(tester);
    expect(find.text(m.primary), findsOne);
    await expectAccessible(tester);
  });

  testWidgets('blood type is chosen and set back to unknown', (tester) async {
    await pump(tester);
    await tap(tester, find.text(m.unknown));
    await tap(tester, find.text(BloodType.aNegative.label).last);
    expect((await stored()).bloodType, BloodType.aNegative);

    await tap(tester, find.text(BloodType.aNegative.label));
    await tap(tester, find.text(m.unknown).last);
    expect((await stored()).bloodType, isNull);
  });

  testWidgets('a refused change shows why', (tester) async {
    await pump(tester);
    await tap(tester, find.bySemanticsLabel(m.addCondition));
    await tester.enterText(find.byType(TextField), 'x' * 101);
    await tap(tester, save);
    expect(find.byType(BalsmErrorBanner), findsOne);
  });

  testWidgets('a profile that cannot be read says so', (tester) async {
    final profiles = MockProfiles();
    registerFallbackValue(user);
    when(() => profiles.watchProfile(any())).thenAnswer((_) => Stream.error(StateError('x')));
    await pump(tester, overrides: [profileDataSourceProvider.overrideWithValue(profiles)]);
    expect(find.text(m.loadError), findsOne);
  });

  testWidgets('back leaves the editor', (tester) async {
    await pump(tester);
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: c,
        child: MaterialApp(
          home: Builder(
            builder: (context) => TextButton(
              onPressed: () => Navigator.push(
                context,
                MaterialPageRoute<void>(builder: (_) => const HealthProfileEditorScreen()),
              ),
              child: const Text('open'),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tap(tester, find.text('open'));
    await tap(tester, find.bySemanticsLabel('Back'));
    expect(find.byType(HealthProfileEditorScreen), findsNothing);
  });

  testWidgets('signed out, the editor is empty', (tester) async {
    await pump(tester, as: null);
    expect(find.text(m.noAllergies), findsOne);
    expect(find.text(m.noConditions), findsOne);
    expect(find.text(m.noContacts), findsOne);
  });

  for (final (name, open) in [
    ('allergy', m.allergies.add),
    ('condition', m.addCondition),
    ('contact', m.addContact),
  ]) {
    testWidgets('the add-$name sheet meets the guidelines', (tester) async {
      await pump(tester);
      await tap(tester, find.bySemanticsLabel(open));
      await expectAccessible(tester);
    });
  }
}
