import 'package:account/account.dart';
import 'package:core/core.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mocktail/mocktail.dart';

class _Backup extends Mock implements BackupService {}

class _Engine extends Mock implements RestoreEngine {}

/// Backup on, to Google Drive, with a password: the hub with every section.
class _Prefs extends BackupPrefs {
  @override
  bool get featureOn => true;
  @override
  bool get enabled => true;
  @override
  BackupTarget get target => BackupTarget.drive;
  @override
  bool get passwordSet => true;
  @override
  bool get cellular => false;
  @override
  bool get passwordBannerDismissed => false;
  @override
  bool get hasKeptBackup => false;
  @override
  Future<void> setEnabled(bool value) async {}
  @override
  Future<void> setTarget(BackupTarget value) async {}
  @override
  Future<void> setCellular(bool value) async {}
  @override
  Future<void> setPasswordSet(bool value) async {}
  @override
  Future<void> dismissPasswordBanner() async {}
}

/// Screen-reader checks for the account settings screens: Flutter's four
/// guidelines, and that each row reads as one button with its value.
/// The account here is invented ("jane_doe").
void main() {
  setUpAll(() => registerFallbackValue(BackupTarget.drive));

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
    expect(country.evaluate().single, isSemantics(isButton: true, hasTapAction: true));
    expect(find.semantics.byFlag(SemanticsFlag.isHeader), findsAtLeast(4));
    handle.dispose();
  });

  testWidgets('backup settings', (tester) async {
    final handle = tester.ensureSemantics();
    final backup = _Backup();
    when(() => backup.passwordRequiredFor(any())).thenReturn(true);
    when(backup.isPaused).thenAnswer((_) async => false);
    when(backup.lastBackupBytes).thenAnswer((_) async => null);
    when(backup.quota).thenAnswer((_) async => null);
    when(backup.keySyncs).thenAnswer((_) async => true);
    when(backup.recoveryKeyStatus).thenAnswer((_) async => (set: true, savedAt: null));
    when(backup.lastHealthCheck).thenAnswer((_) async => null);
    final engine = _Engine();
    when(engine.incompleteRestore).thenAnswer((_) async => null);
    await pump(
      tester,
      const BackupSettingsScreen(),
      overrides: [
        backupPrefsProvider.overrideWith((_) => _Prefs()),
        backupServiceProvider.overrideWithValue(backup),
        restoreEngineProvider.overrideWithValue(engine),
      ],
    );
    await expectAccessible(tester);
    handle.dispose();
  });

  testWidgets('claiming a handle', (tester) async {
    final handle = tester.ensureSemantics();
    await pump(tester, const HandleClaimScreen());
    await expectAccessible(tester);
    handle.dispose();
  });
}
