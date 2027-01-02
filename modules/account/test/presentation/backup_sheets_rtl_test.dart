import 'package:account/account.dart';
import 'package:core/core.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mocktail/mocktail.dart';

class _Prefs extends BackupPrefs {
  @override
  bool featureOn = true;
  @override
  bool enabled = true;
  @override
  BackupTarget target = BackupTarget.drive;
  @override
  bool cellular = false;
  @override
  bool passwordSet = true;
  @override
  bool passwordBannerDismissed = false;
  @override
  bool hasKeptBackup = false;

  @override
  Future<void> setEnabled(bool value) async => enabled = value;
  @override
  Future<void> setTarget(BackupTarget value) async => target = value;
  @override
  Future<void> setCellular(bool value) async => cellular = value;
  @override
  Future<void> setPasswordSet(bool value) async => passwordSet = value;
  @override
  Future<void> dismissPasswordBanner() async => passwordBannerDismissed = true;
}

class _Service extends Mock implements BackupService {
  @override
  Future<bool> keysOwed() async => false;
}

/// The backup sheets in Arabic: the copy is the Arabic bundle's and the
/// layout reads right to left.
void main() {
  late Messages ar;

  setUpAll(() async {
    await initializeDateFormatting('ar');
    await accountStrings.loadFor(const Locale('ar'));
    ar = accountMessagesOf('ar');
  });

  /// A right-to-left screen whose button runs [open] with the Arabic copy.
  Future<void> pump(WidgetTester tester, Future<void> Function(BackupActions a) open) async {
    final service = _Service();
    when(service.deleteBackup).thenAnswer((_) async {});
    final container = ProviderContainer(
      retry: noProviderRetry,
      overrides: [
        backupPrefsProvider.overrideWith((_) => _Prefs()),
        backupServiceProvider.overrideWithValue(service),
      ],
    );
    addTearDown(container.dispose);
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: MaterialApp(
          builder: (context, child) => Directionality(textDirection: TextDirection.rtl, child: child!),
          home: Scaffold(
            body: Consumer(
              builder: (context, ref, _) => TextButton(
                onPressed: () => open(BackupActions(context, ref, ar)),
                child: const Text('open'),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
  }

  testWidgets('Turn off backup: Arabic copy, the radio dot at the start edge (left)', (tester) async {
    await pump(tester, (a) => a.turnOff());
    expect(find.text(ar.stopTitle), findsOneWidget);
    expect(find.text(ar.turnOffKeep(ar.targetDrive)), findsOneWidget);
    expect(find.text(ar.turnOffKeepConfirm), findsOneWidget);

    final card = find.ancestor(of: find.text(ar.turnOffDelete), matching: find.byType(BackupChoiceCard));
    final dot = find.descendant(of: card, matching: find.byType(AnimatedContainer));
    final title = find.text(ar.turnOffDelete);
    // Right to left: the title starts at the right, the dot sits after it, on the left.
    expect(tester.getCenter(dot).dx, lessThan(tester.getTopRight(title).dx));
    expect(tester.getCenter(dot).dx, lessThan(tester.getCenter(card).dx));

    await tester.tap(title);
    await tester.pumpAndSettle();
    expect(find.text(ar.turnOffDeleteConfirm), findsOneWidget);
    expect(find.text(ar.turnOffKeepConfirm), findsNothing);
  });

  testWidgets("What's in your backup in Arabic", (tester) async {
    await pump(tester, (a) => a.showWhatsIn());
    expect(find.text(ar.whatsInTitle), findsOneWidget);
    expect(find.text(ar.whatsInProfiles), findsOneWidget);
    expect(find.text(ar.whatsInMaps), findsOneWidget);
    expect(find.text(ar.gotIt), findsOneWidget);
  });

  testWidgets('Back up from this phone? in Arabic', (tester) async {
    await pump(tester, (a) => a.backUpSeparately());
    expect(find.text(ar.takeTitle), findsOneWidget);
    expect(find.text(ar.takeBody(ar.targetDrive)), findsOneWidget);
    expect(find.text(ar.takeRestoreFirst), findsOneWidget);
  });

  /// The lock step in Arabic on a small phone, both variants.
  Future<void> pumpProtect(WidgetTester tester, {required bool required}) async {
    tester.view.physicalSize = const Size(360, 740);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        builder: (context, child) => Directionality(textDirection: TextDirection.rtl, child: child!),
        home: BackupProtectScreen(m: ar, required: required, recheck: () async => required),
      ),
    );
    await tester.pumpAndSettle();
  }

  testWidgets("Locked with your phone's key in Arabic", (tester) async {
    await pumpProtect(tester, required: false);
    expect(tester.takeException(), isNull);
    expect(find.text(ar.protectTitle), findsOneWidget);
    expect(find.text(ar.protectStepAccount), findsOneWidget);
    expect(find.text(ar.protectTurnOn), findsOneWidget);
    // Right to left: each step's glyph sits at the right of its text.
    final text = find.text(ar.protectStepAccount);
    final glyph = find.byIcon(LucideIcons.userRound);
    expect(tester.getCenter(glyph).dx, greaterThan(tester.getCenter(text).dx));
  });

  testWidgets('Turn on iCloud Keychain to skip the password, in Arabic', (tester) async {
    await pumpProtect(tester, required: true);
    expect(tester.takeException(), isNull);
    expect(find.text(ar.noSyncTitle), findsOneWidget);
    expect(find.text(ar.noSyncUsePassword), findsOneWidget);
  });

  testWidgets('Remove the backup password in Arabic', (tester) async {
    await pump(tester, (a) => a.setPassword(remove: true));
    expect(find.text(ar.rmPwTitle), findsOneWidget);
    expect(find.text(ar.rmPwBody), findsOneWidget);
    expect(find.text(ar.rmPwKeep), findsOneWidget);
  });
}
