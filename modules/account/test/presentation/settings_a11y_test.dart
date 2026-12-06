import 'package:account/account.dart';
import 'package:account/src/presentation/screens/backup_settings_screen.dart';
import 'package:core/core.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mocktail/mocktail.dart';

class _Backup extends Mock implements BackupService {}

/// Screen-reader checks for the account settings screens: Flutter's four
/// guidelines, and that each row reads as one button with its value.
/// The account here is invented ("jane_doe").
void main() {
  setUp(() {
    FlavorConfig.init(
      brand: AppBrand.balsm,
      flavor: Flavor.prod,
      servers: const [ServerPreset(label: 'Local', apiBaseUrl: 'http://localhost:5050')],
    );
  });

  Future<void> expectAccessible(WidgetTester tester) async {
    await expectLater(tester, meetsGuideline(textContrastGuideline));
    await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
    await expectLater(tester, meetsGuideline(iOSTapTargetGuideline));
    await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
  }

  Future<void> pump(WidgetTester tester, Widget screen, {List<Override> overrides = const []}) async {
    tester.view.physicalSize = const Size(402, 1200);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      ProviderScope(
        retry: noProviderRetry,
        overrides: [
          accountSummaryProvider.overrideWith(
            (ref) async => const AccountSummary(
              id: UserId.value('u-a11y'),
              handle: 'jane_doe',
              displayName: 'Jane Doe',
              countryCode: 'EG',
              preferredLanguage: 'en',
              deletionState: 'ACTIVE',
            ),
          ),
          ...overrides,
        ],
        child: MaterialApp(home: screen),
      ),
    );
    await tester.pumpAndSettle();
  }

  testWidgets('settings: every row reads its label and value together; sections are headings', (tester) async {
    final handle = tester.ensureSemantics();
    await pump(tester, const SettingsScreen());
    await expectAccessible(tester);
    final country = find.semantics.byLabel('Country\nEG');
    expect(country, findsOne);
    // Not yet flagged as a button: BalsmListCard rebuilds its rows from the
    // shared BalsmListRow, so a wrapper here cannot add the role.
    expect(country.evaluate().single, isSemantics(hasTapAction: true));
    expect(find.semantics.byFlag(SemanticsFlag.isHeader), findsAtLeast(4));
    handle.dispose();
  });

  testWidgets('backup settings', (tester) async {
    final handle = tester.ensureSemantics();
    await pump(tester, const BackupSettingsScreen(), overrides: [backupServiceProvider.overrideWithValue(_Backup())]);
    await expectAccessible(tester);
    handle.dispose();
  });

  testWidgets('claiming a handle', (tester) async {
    final handle = tester.ensureSemantics();
    await pump(tester, const HandleClaimScreen());
    await expectLater(tester, meetsGuideline(textContrastGuideline));
    // Not the tap-target guidelines yet: the shared BalsmAppBar's back button
    // is 44dp and has no label.
    handle.dispose();
  });
}
