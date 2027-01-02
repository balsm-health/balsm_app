import 'package:account/account.dart';
import 'package:core/core.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mocktail/mocktail.dart';

class _Prefs extends BackupPrefs {
  _Prefs({
    this.featureOn = true,
    this.enabled = true,
    this.target = BackupTarget.drive,
    this.passwordSet = false,
    this.hasKeptBackup = false,
    this.consentDeclined = false,
    this.second,
  });

  @override
  BackupTarget? second;

  @override
  Future<void> setSecond(BackupTarget? value) async {
    second = value;
    notifyListeners();
  }

  @override
  bool consentDeclined;

  @override
  bool featureOn;
  @override
  bool enabled;
  @override
  BackupTarget target;
  @override
  bool cellular = false;
  @override
  bool passwordSet;
  @override
  bool passwordBannerDismissed = false;
  @override
  bool hasKeptBackup;
  @override
  BackupFrequency frequency = BackupFrequency.daily;

  @override
  Future<void> setFrequency(BackupFrequency value) async {
    frequency = value;
    notifyListeners();
  }

  @override
  void setHasKeptBackup(bool value) {
    hasKeptBackup = value;
    notifyListeners();
  }

  @override
  Future<void> setEnabled(bool value) async {
    enabled = value;
    notifyListeners();
  }

  @override
  Future<void> setTarget(BackupTarget value) async {
    target = value;
    notifyListeners();
  }

  @override
  Future<void> setCellular(bool value) async {
    cellular = value;
    notifyListeners();
  }

  @override
  Future<void> setPasswordSet(bool value) async {
    passwordSet = value;
    notifyListeners();
  }

  @override
  Future<void> dismissPasswordBanner() async {
    passwordBannerDismissed = true;
    notifyListeners();
  }
}

class _Service extends Mock implements BackupService {
  @override
  Future<bool> keysOwed() async => false;
}

class _Engine extends Mock implements RestoreEngine {}

const _pw = 'long enough one';

void main() {
  late _Service service;
  Messages m() => accountStrings.current;

  setUpAll(() async {
    registerFallbackValue(BackupTarget.drive);
    registerFallbackValue(() async {});
    await initializeDateFormatting('en');
  });

  setUp(() {
    service = _Service();
    when(() => service.passwordRequired()).thenAnswer((_) async => defaultTargetPlatform == TargetPlatform.android);
    when(() => service.isPaused()).thenAnswer((_) async => false);
    when(() => service.connect(any())).thenAnswer((_) async => true);
    when(() => service.setPassword(any())).thenAnswer((_) async {});
    when(() => service.claim()).thenAnswer((_) async {});
    when(() => service.wouldUseMobileData()).thenAnswer((_) async => false);
    when(() => service.runIfOwed()).thenAnswer((_) async {});
    when(() => service.liftPause()).thenAnswer((_) async {});
    when(() => service.flush(manual: any(named: 'manual'))).thenAnswer((_) async {});
    when(() => service.lastBackupBytes()).thenAnswer((_) async => null);
    when(() => service.quota()).thenAnswer((_) async => null);
    when(() => service.accountEmail(any())).thenAnswer((_) async => null);
    when(() => service.deleteBackup()).thenAnswer((_) async {});
    when(() => service.backUpSeparately()).thenAnswer((_) async {});
    when(() => service.keySyncs()).thenAnswer((_) async => true);
    when(() => service.recoveryKeyStatus()).thenAnswer((_) async => (set: false, savedAt: null));
    when(() => service.lastHealthCheck()).thenAnswer((_) async => null);
    when(() => service.switchTarget(any(), deleteOld: any(named: 'deleteOld')))
        .thenAnswer((_) async => const TargetSwitch(switched: true));
  });

  /// Opens [cloud]'s screen from its row in "Your clouds".
  Future<void> openCloud(WidgetTester tester, BackupCloud cloud) async {
    await tester.tap(find.bySemanticsIdentifier('backup.cloud.${cloud.id}'));
    await tester.pumpAndSettle();
    expect(find.byType(BackupCloudScreen), findsOneWidget);
  }

  Future<ProviderContainer> pump(
    WidgetTester tester,
    _Prefs prefs, {
    TargetPlatform? platform,
    String? incompleteRestore,
    WidgetBuilder? storage,
    BackupCloudSlots? slots,
    BackupCloud? cloud,
  }) async {
    final engine = _Engine();
    when(engine.incompleteRestore).thenAnswer((_) async => incompleteRestore);
    debugDefaultTargetPlatformOverride = platform ?? TargetPlatform.android;
    addTearDown(() => debugDefaultTargetPlatformOverride = null);
    tester.view.physicalSize = const Size(390, 2600);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });
    final container = ProviderContainer(
      retry: noProviderRetry,
      overrides: [
        backupPrefsProvider.overrideWith((_) => prefs),
        backupServiceProvider.overrideWithValue(service),
        restoreEngineProvider.overrideWithValue(engine),
        if (storage != null) backupStorageSectionProvider.overrideWithValue(storage),
        if (slots != null) backupCloudSlotsProvider.overrideWithValue(slots),
      ],
    );
    addTearDown(container.dispose);
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: const MaterialApp(home: BackupSettingsScreen()),
      ),
    );
    await tester.pumpAndSettle();
    if (cloud != null) await openCloud(tester, cloud);
    return container;
  }

  testWidgets('backup off, iPhone: says what a backup password is', (tester) async {
    await pump(tester, _Prefs(enabled: false), platform: TargetPlatform.iOS);
    expect(find.textContaining(m().pwWhatBodyIos, findRichText: true), findsOneWidget);
    debugDefaultTargetPlatformOverride = null;
  });

  testWidgets('backup off, Android: says a password will be chosen', (tester) async {
    await pump(tester, _Prefs(enabled: false));
    expect(find.textContaining(m().pwWhatBodyAndroid, findRichText: true), findsOneWidget);
    debugDefaultTargetPlatformOverride = null;
  });

  testWidgets('backup on: the explanation is gone', (tester) async {
    await pump(tester, _Prefs());
    expect(find.textContaining(m().pwWhatTitle, findRichText: true), findsNothing);
    debugDefaultTargetPlatformOverride = null;
  });

  /// Backup on but paused (an account was removed, then a new one made):
  /// "Back up this device instead" tapped.
  Future<void> replacePaused(WidgetTester tester, {DateTime? last}) async {
    final c = await pump(tester, _Prefs(target: BackupTarget.icloud), platform: TargetPlatform.iOS);
    c.read(syncStatusProvider.notifier).set(SyncState.paused, lastSyncedAt: last);
    await tester.pumpAndSettle();
    await tester.tap(find.bySemanticsIdentifier('backup.status.replacePaused'));
    await tester.pumpAndSettle();
  }

  testWidgets('paused, "Back up this device instead": asks before the copy is replaced', (tester) async {
    await replacePaused(tester);
    expect(find.text(m().replaceTitle), findsOneWidget);
    verifyNever(() => service.liftPause());
    debugDefaultTargetPlatformOverride = null;
  });

  testWidgets('paused, no date known: the question has no gap where the date goes', (tester) async {
    await replacePaused(tester);
    expect(find.text(m().replaceBodyNoDate), findsOneWidget);
    debugDefaultTargetPlatformOverride = null;
  });

  testWidgets('paused, Replace: the pause is lifted and the backup runs', (tester) async {
    await replacePaused(tester);
    await tester.tap(find.bySemanticsIdentifier('backup.replaceConfirm'));
    await tester.pumpAndSettle();
    verify(() => service.liftPause()).called(1);
    debugDefaultTargetPlatformOverride = null;
  });

  testWidgets('paused, question closed: still paused', (tester) async {
    await replacePaused(tester);
    await tester.tapAt(const Offset(10, 10));
    await tester.pumpAndSettle();
    verifyNever(() => service.liftPause());
    debugDefaultTargetPlatformOverride = null;
  });

  testWidgets('paused card: contrast, tap targets and labels', (tester) async {
    final handle = tester.ensureSemantics();
    final c = await pump(tester, _Prefs(target: BackupTarget.icloud), platform: TargetPlatform.iOS);
    c.read(syncStatusProvider.notifier).set(SyncState.paused);
    await tester.pumpAndSettle();
    await expectLater(tester, meetsGuideline(textContrastGuideline));
    await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
    await expectLater(tester, meetsGuideline(iOSTapTargetGuideline));
    await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
    handle.dispose();
    debugDefaultTargetPlatformOverride = null;
  });

  /// [f] inside the status card (the backup cloud's row repeats its title).
  Finder inCard(Finder f) => find.descendant(of: find.byType(BackupStatusCard), matching: f);

  /// Types [a] and [b] into the password sheet's two fields.
  Future<void> type(WidgetTester tester, String a, [String? b]) async {
    final fields = find.byType(TextField);
    await tester.enterText(fields.at(0), a);
    await tester.enterText(fields.at(1), b ?? a);
    await tester.pump();
  }

  Future<void> tickSaved(WidgetTester tester) async {
    await tester.tap(find.text(m().pwSavedAck));
    await tester.pump();
  }

  group('password sheet', () {
    testWidgets('Save waits for the rules and the "saved it" tick', (tester) async {
      await pump(tester, _Prefs(), cloud: BackupCloud.drive);
      await tester.tap(find.text(m().passwordAdd));
      await tester.pumpAndSettle();

      await type(tester, 'short');
      await tickSaved(tester);
      await tester.tap(find.text(m().passwordSave));
      await tester.pumpAndSettle();
      verifyNever(() => service.setPassword(any()));

      await type(tester, _pw, 'long enough two');
      await tester.tap(find.text(m().passwordSave));
      await tester.pumpAndSettle();
      verifyNever(() => service.setPassword(any()));
    });

    testWidgets('a met rule is dark enough to read (4.5:1 on white)', (tester) async {
      await pump(tester, _Prefs(), cloud: BackupCloud.drive);
      await tester.tap(find.text(m().passwordAdd));
      await tester.pumpAndSettle();
      await type(tester, _pw);
      final ink = tester.widget<Text>(find.text(m().pwRuleMatch)).style!.color!;
      expect(1.05 / (ink.computeLuminance() + 0.05), greaterThanOrEqualTo(4.5));
    });

    testWidgets('a valid password without the "saved it" tick is not saved', (tester) async {
      await pump(tester, _Prefs(), cloud: BackupCloud.drive);
      await tester.tap(find.text(m().passwordAdd));
      await tester.pumpAndSettle();

      await type(tester, _pw);
      await tester.tap(find.text(m().passwordSave));
      await tester.pumpAndSettle();

      verifyNever(() => service.setPassword(any()));
    });

    testWidgets('a valid, acknowledged password is saved and marked as set', (tester) async {
      final prefs = _Prefs();
      await pump(tester, prefs, cloud: BackupCloud.drive);
      await tester.tap(find.text(m().passwordAdd));
      await tester.pumpAndSettle();

      await type(tester, _pw);
      await tickSaved(tester);
      await tester.tap(find.text(m().passwordSave));
      await tester.pumpAndSettle();

      verify(() => service.setPassword(_pw)).called(1);
      expect(prefs.passwordSet, isTrue);
    });

    testWidgets('the rules tick as they are met', (tester) async {
      await pump(tester, _Prefs(), cloud: BackupCloud.drive);
      await tester.tap(find.text(m().passwordAdd));
      await tester.pumpAndSettle();
      expect(find.byIcon(LucideIcons.circleCheck), findsNothing);

      await type(tester, _pw);

      expect(find.byIcon(LucideIcons.circleCheck), findsNWidgets(2));
    });

    testWidgets('required: no way to continue without a password, only Cancel', (tester) async {
      await pump(tester, _Prefs(), cloud: BackupCloud.drive);
      await tester.tap(find.text(m().passwordAdd));
      await tester.pumpAndSettle();

      expect(find.text(m().passwordSkip), findsNothing);
      expect(find.text(m().passwordCancel), findsOneWidget);
      expect(find.text(m().passwordRequiredBody), findsOneWidget);
    });

    testWidgets('optional on iPhone (the key is in iCloud Keychain): Not now', (tester) async {
      await pump(tester, _Prefs(target: BackupTarget.icloud), platform: TargetPlatform.iOS, cloud: BackupCloud.icloud);
      await tester.tap(find.text(m().passwordAdd));
      await tester.pumpAndSettle();

      expect(find.text(m().passwordSkip), findsOneWidget);
      expect(find.text(m().passwordOptionalBody), findsOneWidget);
    });

    testWidgets('change: worded for a new password and never skippable', (tester) async {
      await pump(
        tester,
        _Prefs(target: BackupTarget.icloud, passwordSet: true),
        platform: TargetPlatform.iOS,
        cloud: BackupCloud.icloud,
      );
      await tester.tap(find.text(m().passwordChange));
      await tester.pumpAndSettle();

      expect(find.text(m().pwChangeTitle), findsOneWidget);
      expect(find.text(m().pwSaveNew), findsOneWidget);
      expect(find.text(m().passwordSkip), findsNothing);
    });

    testWidgets('carries the stable Semantics identifiers', (tester) async {
      final handle = tester.ensureSemantics();
      await pump(tester, _Prefs(), cloud: BackupCloud.drive);
      await tester.tap(find.text(m().passwordAdd));
      await tester.pumpAndSettle();

      for (final id in ['backup.password', 'backup.passwordConfirm', 'backup.passwordSaved', 'backup.passwordSave']) {
        expect(find.bySemanticsIdentifier(id), findsOneWidget, reason: id);
      }
      handle.dispose();
    });
  });

  group('remove password', () {
    testWidgets('is hidden on Android even when a password is set', (tester) async {
      await pump(tester, _Prefs(passwordSet: true), cloud: BackupCloud.drive);
      expect(find.text(m().passwordChange), findsOneWidget);
      expect(find.text(m().passwordRemove), findsNothing);
      expect(find.text(m().pwRequiredAndroid), findsOneWidget);
    });

    testWidgets('on iPhone asks for the current password first, then removes it', (tester) async {
      when(() => service.removePassword(any())).thenAnswer((_) async {});
      final prefs = _Prefs(passwordSet: true, target: BackupTarget.icloud);
      await pump(tester, prefs, platform: TargetPlatform.iOS, cloud: BackupCloud.icloud);
      await tester.tap(find.text(m().passwordRemove));
      await tester.pumpAndSettle();
      expect(find.text(m().rmPwTitle), findsOneWidget);

      await tester.tap(find.text(m().rmPwKeep));
      await tester.pumpAndSettle();
      verifyNever(() => service.removePassword(any()));

      await tester.tap(find.text(m().passwordRemove));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.descendant(
          of: find.bySemanticsIdentifier('backup.removePasswordCurrent'),
          matching: find.byType(EditableText),
        ),
        'the-current-one',
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text(m().passwordRemove).last);
      await tester.pumpAndSettle();

      verify(() => service.removePassword('the-current-one')).called(1);
      verifyNever(() => service.setPassword(any()));
      expect(prefs.passwordSet, isFalse);
    });
  });

  group('no password banner', () {
    testWidgets("iPhone without a password: no nagging banner, the privacy note names the phone's key", (tester) async {
      await pump(tester, _Prefs(target: BackupTarget.icloud), platform: TargetPlatform.iOS);
      expect(find.bySemanticsIdentifier('backup.bannerAdd'), findsNothing);
      expect(find.textContaining(m().privacyKeychain, findRichText: true), findsOneWidget);
    });
  });

  group('status card', () {
    testWidgets('backup off: says so and offers to turn it on', (tester) async {
      await pump(tester, _Prefs(enabled: false));
      expect(find.text(m().stOffTitle), findsOneWidget);
      expect(find.text(m().turnOn), findsOneWidget);
      expect(find.text(m().secStop), findsNothing);
    });

    testWidgets('up to date: the last backup and its size, with Back up now under the card', (tester) async {
      when(() => service.lastBackupBytes()).thenAnswer((_) async => 340 << 20);
      final container = await pump(tester, _Prefs());
      container.read(syncStatusProvider.notifier).set(SyncState.synced, lastSyncedAt: DateTime.now());
      await tester.pumpAndSettle();

      expect(find.text(m().stOkTitle), findsOneWidget);
      expect(inCard(find.textContaining('340 MB')), findsOneWidget);
      expect(find.text(m().backupNow), findsOneWidget);
    });

    testWidgets('while one runs only the card says so', (tester) async {
      final container = await pump(tester, _Prefs());
      container.read(syncStatusProvider.notifier).set(SyncState.syncing);
      await tester.pump();
      expect(find.bySemanticsIdentifier('backup.backUpNow'), findsNothing);
    });

    testWidgets('Back up now carries its Semantics identifier', (tester) async {
      final handle = tester.ensureSemantics();
      await pump(tester, _Prefs());
      expect(find.bySemanticsIdentifier('backup.backUpNow'), findsOneWidget);
      handle.dispose();
    });

    testWidgets('Google Drive full with numbers from Google; the raw status text never shows', (tester) async {
      when(() => service.lastBackupBytes()).thenAnswer((_) async => 3 << 29); // 1.5 GB
      when(() => service.quota()).thenAnswer(
        (_) async => const CloudQuota(usedBytes: 15 << 30, limitBytes: (15 << 30) + (100 << 20)),
      );
      final container = await pump(tester, _Prefs());
      container.read(syncStatusProvider.notifier).set(SyncState.quotaFull, message: 'secret-class');
      await tester.pumpAndSettle();

      expect(inCard(find.text(m().stFullTitle(m().targetDrive))), findsOneWidget);
      expect(find.text(m().stFullDriveBody('1.5 GB', '100 MB')), findsOneWidget);
      expect(find.textContaining('secret-class'), findsNothing);
    });

    testWidgets('iCloud full shows no numbers and never asks for a quota', (tester) async {
      final container = await pump(tester, _Prefs(target: BackupTarget.icloud), platform: TargetPlatform.iOS);
      container.read(syncStatusProvider.notifier).set(SyncState.quotaFull);
      await tester.pumpAndSettle();

      expect(find.text(m().stFullIcloudBody(m().targetIcloud)), findsOneWidget);
      verifyNever(() => service.quota());
    });

    testWidgets('another phone: asks, then backs this one up separately', (tester) async {
      final container = await pump(tester, _Prefs());
      container.read(syncStatusProvider.notifier).set(SyncState.ownedElsewhere);
      await tester.pumpAndSettle();

      expect(inCard(find.text(m().stOtherTitle)), findsOneWidget);
      await tester.tap(find.text(m().backUpSeparately));
      await tester.pumpAndSettle();
      expect(find.text(m().takeTitle), findsOneWidget);
      expect(find.text(m().takeBody(m().targetDrive)), findsOneWidget);
      expect(find.text(m().takeNote), findsOneWidget);
      verifyNever(() => service.backUpSeparately());
      await tester.tap(find.text(m().takeConfirm));
      await tester.pumpAndSettle();
      verify(() => service.backUpSeparately()).called(1);
    });

    testWidgets('another phone: Restore its backup first opens the restore flow and backs nothing up', (tester) async {
      final container = await pump(tester, _Prefs());
      container.read(syncStatusProvider.notifier).set(SyncState.ownedElsewhere);
      await tester.pumpAndSettle();
      await tester.tap(find.text(m().backUpSeparately));
      await tester.pumpAndSettle();
      await tester.tap(find.text(m().takeRestoreFirst));
      await tester.pumpAndSettle();
      expect(find.text(m().takeTitle), findsNothing);
      verifyNever(() => service.backUpSeparately());
    });

    testWidgets('up to date: only new and changed files upload, said under Back up now', (tester) async {
      final container = await pump(tester, _Prefs());
      container.read(syncStatusProvider.notifier).set(SyncState.synced, lastSyncedAt: DateTime.now());
      await tester.pumpAndSettle();
      expect(find.text(m().incrLine), findsOneWidget);
      expect(
        tester.getTopLeft(find.text(m().incrLine)).dy,
        greaterThan(tester.getTopLeft(find.text(m().backupNow)).dy),
      );
    });

    testWidgets('signed out of Google Drive: Sign in to Google connects again', (tester) async {
      final container = await pump(tester, _Prefs());
      container.read(syncStatusProvider.notifier).set(SyncState.error, message: 'unavailable');
      await tester.pumpAndSettle();
      expect(inCard(find.text(m().stDriveTitle(m().targetDrive))), findsOneWidget);
      expect(find.text(m().stDriveBody(m().targetDrive)), findsOneWidget);
      expect(find.text(m().signInGoogle), findsOneWidget);
    });

    testWidgets('signed out of iCloud: says so, and offers to try again', (tester) async {
      final container = await pump(tester, _Prefs(target: BackupTarget.icloud), platform: TargetPlatform.iOS);
      container
          .read(syncStatusProvider.notifier)
          .set(SyncState.error, message: 'unavailable', lastSyncedAt: DateTime.now());
      await tester.pumpAndSettle();
      expect(inCard(find.text(m().stIcloudOutTitle)), findsOneWidget);
      expect(find.text(m().stIcloudOutBody), findsOneWidget);
      expect(inCard(find.text(m().tryAgain)), findsOneWidget);
      expect(find.text(m().backupNow), findsNothing);
    });

    testWidgets('a password is needed: the card opens the password sheet', (tester) async {
      final container = await pump(tester, _Prefs());
      container.read(syncStatusProvider.notifier).set(SyncState.needsPassword);
      await tester.pumpAndSettle();

      await tester.tap(find.text(m().bannerAdd));
      await tester.pumpAndSettle();
      expect(find.text(m().passwordSheetTitle), findsOneWidget);
    });

    testWidgets('phone almost full: "See what\'s using space" only with a storage section', (tester) async {
      final container = await pump(tester, _Prefs());
      container.read(syncStatusProvider.notifier).set(SyncState.lowSpace, message: '${300 << 20}');
      await tester.pumpAndSettle();
      expect(find.text(m().stLowBody('300 MB')), findsOneWidget);
      expect(find.text(m().seeSpace), findsNothing);
    });

    testWidgets('the storage section sits between Your clouds and Restore', (tester) async {
      final container = await pump(tester, _Prefs(), storage: (_) => const Text('storage section'));
      container.read(syncStatusProvider.notifier).set(SyncState.lowSpace, message: '${300 << 20}');
      await tester.pumpAndSettle();

      expect(find.text(m().seeSpace), findsOneWidget);
      final storage = tester.getTopLeft(find.text('storage section')).dy;
      expect(storage, greaterThan(tester.getTopLeft(find.text(m().cloudsHint)).dy));
      expect(storage, lessThan(tester.getTopLeft(find.text(m().secRestore)).dy));
    });
  });

  group('back up now', () {
    testWidgets('does not claim completion when the run ended in an error', (tester) async {
      final container = await pump(tester, _Prefs());
      when(() => service.flush(manual: true)).thenAnswer((_) async {
        container.read(syncStatusProvider.notifier).set(SyncState.error, message: 'platform');
      });

      await tester.tap(find.text(m().backupNow));
      await tester.pumpAndSettle();

      expect(find.text(m().backupComplete), findsNothing);
      expect(find.text(m().statusError), findsOneWidget);
      expect(inCard(find.text(m().stErrorTitle)), findsOneWidget);
      // The error class constant is never shown.
      expect(find.textContaining('platform'), findsNothing);
    });

    testWidgets('says complete only when a run finished', (tester) async {
      final container = await pump(tester, _Prefs());
      when(() => service.flush(manual: true)).thenAnswer((_) async {
        container.read(syncStatusProvider.notifier).set(SyncState.synced, lastSyncedAt: DateTime.now());
      });

      await tester.tap(find.text(m().backupNow));
      await tester.pumpAndSettle();

      expect(find.text(m().backupComplete), findsOneWidget);
    });

    testWidgets('on mobile data: Use it this time backs up now', (tester) async {
      final prefs = _Prefs();
      when(() => service.wouldUseMobileData()).thenAnswer((_) async => true);
      await pump(tester, prefs);
      await tester.tap(find.text(m().backupNow));
      await tester.pumpAndSettle();
      await tester.tap(find.bySemanticsIdentifier('backup.mobileOnce'));
      await tester.pumpAndSettle();
      verify(() => service.flush(manual: true)).called(1);
    });

    testWidgets('on mobile data: Use it this time leaves the setting off', (tester) async {
      final prefs = _Prefs();
      when(() => service.wouldUseMobileData()).thenAnswer((_) async => true);
      await pump(tester, prefs);
      await tester.tap(find.text(m().backupNow));
      await tester.pumpAndSettle();
      await tester.tap(find.bySemanticsIdentifier('backup.mobileOnce'));
      await tester.pumpAndSettle();
      expect(prefs.cellular, isFalse);
    });

    testWidgets('on mobile data: Always allow turns the setting on', (tester) async {
      final prefs = _Prefs();
      when(() => service.wouldUseMobileData()).thenAnswer((_) async => true);
      await pump(tester, prefs);
      await tester.tap(find.text(m().backupNow));
      await tester.pumpAndSettle();
      await tester.tap(find.bySemanticsIdentifier('backup.mobileAlways'));
      await tester.pumpAndSettle();
      expect(prefs.cellular, isTrue);
    });

    testWidgets('on mobile data: Wait for Wi-Fi does not back up now', (tester) async {
      final prefs = _Prefs();
      when(() => service.wouldUseMobileData()).thenAnswer((_) async => true);
      await pump(tester, prefs);
      await tester.tap(find.text(m().backupNow));
      await tester.pumpAndSettle();
      await tester.tap(find.bySemanticsIdentifier('backup.mobileWait'));
      await tester.pumpAndSettle();
      verifyNever(() => service.flush(manual: true));
    });

    testWidgets('waiting for Wi-Fi: the card says so and allowing mobile data runs the waiting backup', (tester) async {
      final container = await pump(tester, _Prefs());
      container.read(syncStatusProvider.notifier).set(SyncState.offline, message: BackupService.waitingForWifi);
      await tester.pumpAndSettle();
      expect(find.text(m().wifiOnlyBody), findsOneWidget);
      await tester.tap(find.bySemanticsIdentifier('backup.allowMobileData'));
      await tester.pumpAndSettle();
      verify(() => service.runIfOwed()).called(1);
    });

    testWidgets('the mobile data question is accessible', (tester) async {
      final handle = tester.ensureSemantics();
      when(() => service.wouldUseMobileData()).thenAnswer((_) async => true);
      await pump(tester, _Prefs());
      await tester.tap(find.text(m().backupNow));
      await tester.pumpAndSettle();
      await expectLater(tester, meetsGuideline(textContrastGuideline));
      await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
      await expectLater(tester, meetsGuideline(iOSTapTargetGuideline));
      await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
      handle.dispose();
    });

    testWidgets('a run that did nothing is reported as not run', (tester) async {
      await pump(tester, _Prefs());

      await tester.tap(find.text(m().backupNow));
      await tester.pumpAndSettle();

      expect(find.text(m().backupComplete), findsNothing);
      expect(find.text(m().backupNotRun), findsOneWidget);
    });
  });

  group('delete backup', () {
    testWidgets('waits for "I understand", then stops backing up, deletes the backup and forgets the password',
        (tester) async {
      final prefs = _Prefs(passwordSet: true);
      await pump(tester, prefs, cloud: BackupCloud.drive);
      await tester.tap(find.text(m().deleteBackup));
      await tester.pumpAndSettle();
      expect(find.text(m().deleteTitle), findsOneWidget);

      await tester.tap(find.text(m().deleteBackup).last);
      await tester.pumpAndSettle();
      verifyNever(() => service.deleteBackup());

      await tester.tap(find.text(m().deleteAck));
      await tester.pump();
      await tester.tap(find.text(m().deleteBackup).last);
      await tester.pumpAndSettle();

      verify(() => service.deleteBackup()).called(1);
      expect(prefs.passwordSet, isFalse);
      expect(prefs.enabled, isFalse);
      expect(find.text(m().deleteBackupDone), findsOneWidget);
    });

    // A real delete takes seconds, and turning backup off first takes the
    // Delete row (whose context started it) off the screen.
    for (final (name, outcome, message) in [
      ('done', () async {}, () => m().deleteBackupDone),
      ('failed', () async => throw StateError('no network'), () => m().deleteBackupFailed(m().targetDrive)),
      (
        'left to the other device',
        () async => throw const BackupLeftToOtherDeviceException(),
        () => m().statusOwnedElsewhere,
      ),
    ]) {
      testWidgets('a delete that takes a while still says it is $name', (tester) async {
        when(() => service.deleteBackup()).thenAnswer((_) => Future.delayed(const Duration(seconds: 2), outcome));
        await pump(tester, _Prefs(), cloud: BackupCloud.drive);
        await tester.tap(find.text(m().deleteBackup));
        await tester.pumpAndSettle();
        await tester.tap(find.text(m().deleteAck));
        await tester.pump();
        await tester.tap(find.text(m().deleteBackup).last);
        await tester.pumpAndSettle();
        await tester.pump(const Duration(seconds: 2));
        await tester.pump();

        expect(find.text(message()), findsOneWidget);
      });
    }

    testWidgets('a backup left to the other device is not kept here either', (tester) async {
      when(() => service.deleteBackup()).thenAnswer((_) async => throw const BackupLeftToOtherDeviceException());
      final prefs = _Prefs(passwordSet: true);
      await pump(tester, prefs, cloud: BackupCloud.drive);
      await tester.tap(find.text(m().deleteBackup));
      await tester.pumpAndSettle();
      await tester.tap(find.text(m().deleteAck));
      await tester.pump();
      await tester.tap(find.text(m().deleteBackup).last);
      await tester.pumpAndSettle();
      expect(prefs.passwordSet, isFalse);
    });

    testWidgets('says the delete also stops backing up and leaves nothing to restore', (tester) async {
      await pump(tester, _Prefs(), cloud: BackupCloud.drive);
      await tester.tap(find.text(m().deleteBackup));
      await tester.pumpAndSettle();
      expect(find.text(m().deleteLineCloud(m().targetDrive)), findsOneWidget);
      expect(find.text(m().deleteLinePhone), findsOneWidget);
      expect(find.text(m().deleteLineNothing), findsOneWidget);
    });

    testWidgets('cancelling deletes nothing', (tester) async {
      await pump(tester, _Prefs(), cloud: BackupCloud.drive);
      await tester.tap(find.text(m().deleteBackup));
      await tester.pumpAndSettle();
      await tester.tap(find.text(m().cancel));
      await tester.pumpAndSettle();
      verifyNever(() => service.deleteBackup());
    });
  });

  group('turning backup on and off', () {
    testWidgets('Turn off backup keeps the copy by default, then turns backup off', (tester) async {
      final prefs = _Prefs();
      await pump(tester, prefs, cloud: BackupCloud.drive);
      await tester.tap(find.text(m().stopConfirm));
      await tester.pumpAndSettle();
      expect(find.text(m().stopTitle), findsOneWidget);
      expect(find.text(m().turnOffKeep(m().targetDrive)), findsOneWidget);
      expect(find.text(m().turnOffKeepSubNoDate), findsOneWidget);
      expect(find.text(m().turnOffDeleteSub(m().targetDrive)), findsOneWidget);
      expect(find.text(m().turnOffNote), findsOneWidget);
      expect(find.text(m().turnOffDeleteConfirm), findsNothing);
      await tester.tap(find.text(m().turnOffKeepConfirm));
      await tester.pumpAndSettle();

      expect(prefs.enabled, isFalse);
      verifyNever(() => service.deleteBackup());
    });

    testWidgets('Turn off backup with Delete it picked deletes the copy too', (tester) async {
      final prefs = _Prefs(passwordSet: true);
      await pump(tester, prefs, cloud: BackupCloud.drive);
      await tester.tap(find.text(m().stopConfirm));
      await tester.pumpAndSettle();
      await tester.tap(find.text(m().turnOffDelete));
      await tester.pumpAndSettle();
      expect(find.text(m().turnOffKeepConfirm), findsNothing);
      await tester.tap(find.text(m().turnOffDeleteConfirm));
      await tester.pumpAndSettle();

      expect(prefs.enabled, isFalse);
      verify(() => service.deleteBackup()).called(1);
      expect(prefs.passwordSet, isFalse);
    });

    testWidgets('Turn off backup names the date of the copy that stays', (tester) async {
      final container = await pump(tester, _Prefs(), cloud: BackupCloud.drive);
      final at = DateTime.now().subtract(const Duration(days: 2));
      container.read(syncStatusProvider.notifier).set(SyncState.synced, lastSyncedAt: at);
      await tester.pumpAndSettle();
      await tester.tap(find.text(m().stopConfirm));
      await tester.pumpAndSettle();
      expect(find.text(m().turnOffKeepSub(formatBackupDate(m(), at))), findsOneWidget);
    });

    testWidgets('Turn off backup carries its Semantics identifiers', (tester) async {
      final handle = tester.ensureSemantics();
      await pump(tester, _Prefs(), cloud: BackupCloud.drive);
      await tester.tap(find.text(m().stopConfirm));
      await tester.pumpAndSettle();
      for (final id in ['backup.stopKeepCopy', 'backup.stopDeleteCopy', 'backup.stopConfirm', 'backup.stopKeep']) {
        expect(find.bySemanticsIdentifier(id), findsOneWidget, reason: id);
      }
      handle.dispose();
    });

    testWidgets('Keep backing up leaves backup on', (tester) async {
      final prefs = _Prefs();
      await pump(tester, prefs, cloud: BackupCloud.drive);
      await tester.tap(find.text(m().stopConfirm));
      await tester.pumpAndSettle();
      await tester.tap(find.text(m().stopKeep));
      await tester.pumpAndSettle();
      expect(prefs.enabled, isTrue);
    });

    testWidgets('Turn on backup asks for the required password, then turns backup on', (tester) async {
      final prefs = _Prefs(enabled: false);
      await pump(tester, prefs);
      await tester.tap(find.text(m().turnOn));
      await tester.pumpAndSettle();
      await type(tester, _pw);
      await tickSaved(tester);
      await tester.tap(find.text(m().passwordSave));
      await tester.pumpAndSettle();

      expect(prefs.enabled, isTrue);
      expect(prefs.passwordSet, isTrue);
      verify(() => service.setPassword(_pw)).called(1);
      verify(() => service.connect(BackupTarget.drive)).called(1);
    });

    testWidgets('Turn on backup makes it this account’s before the password is set', (tester) async {
      await pump(tester, _Prefs(enabled: false));
      await tester.tap(find.text(m().turnOn));
      await tester.pumpAndSettle();
      await type(tester, _pw);
      await tickSaved(tester);
      await tester.tap(find.text(m().passwordSave));
      await tester.pumpAndSettle();
      verifyInOrder([() => service.claim(), () => service.setPassword(_pw)]);
    });

    testWidgets('Turn on backup, left at the password: whose it is stays', (tester) async {
      await pump(tester, _Prefs(enabled: false));
      await tester.tap(find.text(m().turnOn));
      await tester.pumpAndSettle();
      await tester.tap(find.bySemanticsIdentifier('backup.passwordCancel'));
      await tester.pumpAndSettle();
      verifyNever(() => service.claim());
    });

    testWidgets('Turn on backup that cannot be this account’s stays off', (tester) async {
      when(() => service.claim()).thenAnswer((_) async => throw StateError('keychain'));
      final prefs = _Prefs(enabled: false);
      await pump(tester, prefs);
      await tester.tap(find.text(m().turnOn));
      await tester.pumpAndSettle();
      await type(tester, _pw);
      await tickSaved(tester);
      await tester.tap(find.text(m().passwordSave));
      await tester.pumpAndSettle();
      expect(prefs.enabled, isFalse);
    });

    testWidgets('with Google Drive: a cancelled Google prompt saves nothing and asks nothing more', (tester) async {
      when(() => service.connect(BackupTarget.drive)).thenAnswer((_) async => false);
      final prefs = _Prefs(enabled: false);
      await pump(tester, prefs);
      await tester.tap(find.text(m().turnOn));
      await tester.pumpAndSettle();

      expect(find.byType(TextFormField), findsNothing);
      expect(prefs.enabled, isFalse);
      expect(find.text(m().outDriveTitle), findsOneWidget);
      expect(find.text(m().outDriveBody), findsOneWidget);
      verifyNever(() => service.setPassword(any()));
    });
  });

  group('moving the backup', () {
    testWidgets('only iPhone offers to move; Android has Google Drive alone', (tester) async {
      await pump(tester, _Prefs(passwordSet: true));
      expect(find.bySemanticsIdentifier('backup.cloud.icloud'), findsNothing);
      expect(find.text(m().moveHere), findsNothing);
    });

    testWidgets('Move your backup here, on the other cloud, moves and deletes the old copy', (tester) async {
      final prefs = _Prefs(passwordSet: true);
      await pump(tester, prefs, platform: TargetPlatform.iOS, cloud: BackupCloud.icloud);
      expect(find.text(m().moveHereSub(m().targetDrive)), findsOneWidget);
      await tester.tap(find.text(m().moveHere));
      await tester.pumpAndSettle();
      expect(find.text(m().moveTitle(m().targetIcloud)), findsOneWidget);

      await tester.tap(find.text(m().moveConfirm));
      await tester.pumpAndSettle();

      verify(() => service.switchTarget(BackupTarget.icloud, deleteOld: true)).called(1);
      expect(prefs.target, BackupTarget.icloud);
    });

    testWidgets('one place at a time: no keeping the old copy; Cancel moves nothing', (tester) async {
      await pump(
        tester,
        _Prefs(target: BackupTarget.icloud, passwordSet: true),
        platform: TargetPlatform.iOS,
        cloud: BackupCloud.drive,
      );
      await tester.tap(find.text(m().moveHere));
      await tester.pumpAndSettle();
      await tester.tap(find.text(m().cancel));
      await tester.pumpAndSettle();
      verifyNever(() => service.switchTarget(any(), deleteOld: any(named: 'deleteOld')));

      await tester.tap(find.text(m().moveHere));
      await tester.pumpAndSettle();
      expect(find.bySemanticsIdentifier('backup.moveKeepOld'), findsNothing);
      expect(find.text(m().moveLineDeleteOld(m().targetIcloud)), findsOneWidget);
      await tester.tap(find.text(m().moveConfirm));
      await tester.pumpAndSettle();
      verify(() => service.switchTarget(BackupTarget.drive, deleteOld: true)).called(1);
    });

    testWidgets("to Google Drive without a password: none is needed while the phone's key syncs", (tester) async {
      await pump(tester, _Prefs(target: BackupTarget.icloud), platform: TargetPlatform.iOS, cloud: BackupCloud.drive);
      await tester.tap(find.text(m().moveHere));
      await tester.pumpAndSettle();
      expect(find.text(m().moveLinePassword), findsNothing);
    });

    testWidgets('a required password missing: the move says one comes next', (tester) async {
      when(() => service.passwordRequired()).thenAnswer((_) async => true);
      await pump(tester, _Prefs(target: BackupTarget.icloud), platform: TargetPlatform.iOS, cloud: BackupCloud.drive);
      await tester.tap(find.text(m().moveHere));
      await tester.pumpAndSettle();
      expect(find.text(m().moveLinePassword), findsOneWidget);
    });

    testWidgets('Connect on the other cloud is the same move', (tester) async {
      await pump(
        tester,
        _Prefs(target: BackupTarget.icloud, passwordSet: true),
        platform: TargetPlatform.iOS,
        cloud: BackupCloud.drive,
      );
      await tester.tap(find.bySemanticsIdentifier('backup.cloudConnect'));
      await tester.pumpAndSettle();
      expect(find.text(m().moveTitle(m().targetDrive)), findsOneWidget);
    });
  });

  group('Google Drive not connected', () {
    testWidgets('a run Drive refused offers Sign in to Google, which connects and backs up', (tester) async {
      final container = await pump(tester, _Prefs());
      expect(find.text(m().signInGoogle), findsNothing);
      container.read(syncStatusProvider.notifier).set(SyncState.error, message: 'unavailable');
      await tester.pumpAndSettle();

      await tester.tap(find.text(m().signInGoogle));
      await tester.pumpAndSettle();

      verify(() => service.connect(BackupTarget.drive)).called(1);
      verify(() => service.flush(manual: true)).called(1);
    });

    testWidgets('a cancelled prompt says so and does not back up', (tester) async {
      when(() => service.connect(BackupTarget.drive)).thenAnswer((_) async => false);
      final container = await pump(tester, _Prefs());
      container.read(syncStatusProvider.notifier).set(SyncState.error, message: 'unavailable');
      await tester.pumpAndSettle();

      await tester.tap(find.text(m().signInGoogle));
      await tester.pumpAndSettle();

      expect(find.text(m().driveNotConnected), findsOneWidget);
      verifyNever(() => service.flush(manual: any(named: 'manual')));
    });

    testWidgets('not offered for iCloud', (tester) async {
      final container = await pump(tester, _Prefs(target: BackupTarget.icloud), platform: TargetPlatform.iOS);
      container.read(syncStatusProvider.notifier).set(SyncState.error, message: 'unavailable');
      await tester.pumpAndSettle();
      expect(find.text(m().signInGoogle), findsNothing);
    });
  });

  group('flag off', () {
    testWidgets('on Android with no kept backup: Restore from Google Drive is still offered', (tester) async {
      await pump(tester, _Prefs(featureOn: false, enabled: false));
      expect(find.text(m().restoreFromDrive), findsOneWidget);
    });

    testWidgets('on iPhone with no kept backup offers no restore row', (tester) async {
      await pump(
        tester,
        _Prefs(featureOn: false, enabled: false, target: BackupTarget.icloud),
        platform: TargetPlatform.iOS,
      );
      expect(find.text(m().restoreFromDrive), findsNothing);
    });

    testWidgets('nothing can be turned on, a kept backup can be restored', (tester) async {
      await pump(tester, _Prefs(featureOn: false, enabled: false, hasKeptBackup: true));
      expect(find.text(m().turnOn), findsNothing);
      expect(find.byType(BackupSwitch), findsNothing);
      expect(find.text(m().backupKept(m().targetDrive)), findsOneWidget);
      expect(find.text(m().backupRestore), findsOneWidget);
    });

    testWidgets('no storage section', (tester) async {
      await pump(tester, _Prefs(featureOn: false, enabled: false), storage: (_) => const Text('storage section'));
      expect(find.text('storage section'), findsNothing);
    });
  });

  group('restore', () {
    testWidgets('Restore from a backup is offered with the flag on', (tester) async {
      await pump(tester, _Prefs());
      expect(find.text(m().restoreTitle), findsOneWidget);
      expect(find.text(m().finishRestore), findsNothing);
    });

    testWidgets('a restore cut short: Finish restore, even with the flag off', (tester) async {
      await pump(tester, _Prefs(featureOn: false), incompleteRestore: 'b1');
      expect(find.text(m().finishRestore), findsOneWidget);
      expect(find.text(m().finishRestoreSub), findsOneWidget);
    });

    testWidgets('opens the restore route', (tester) async {
      debugDefaultTargetPlatformOverride = TargetPlatform.android;
      addTearDown(() => debugDefaultTargetPlatformOverride = null);
      tester.view.physicalSize = const Size(390, 2600);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);
      final engine = _Engine();
      when(engine.incompleteRestore).thenAnswer((_) async => null);
      final router = GoRouter(
        initialLocation: '/backup',
        routes: [
          GoRoute(path: '/backup', builder: (_, __) => const BackupSettingsScreen()),
          GoRoute(path: '/restore', name: kBackupRestoreRoute, builder: (_, __) => const Text('restore flow')),
        ],
      );
      await tester.pumpWidget(
        ProviderScope(
          retry: noProviderRetry,
          overrides: [
            backupPrefsProvider.overrideWith((_) => _Prefs()),
            backupServiceProvider.overrideWithValue(service),
            restoreEngineProvider.overrideWithValue(engine),
          ],
          child: MaterialApp.router(routerConfig: router),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.text(m().restoreTitle));
      await tester.pumpAndSettle();

      expect(find.text('restore flow'), findsOneWidget);
    });
  });

  testWidgets('"Not now" on the backup prompt leaves a quiet reminder while backup is off', (tester) async {
    await pump(tester, _Prefs(enabled: false, consentDeclined: true));
    expect(find.text(m().consentDeclinedNote), findsOneWidget);
  });

  testWidgets('no reminder once backup is on', (tester) async {
    await pump(tester, _Prefs(consentDeclined: true));
    expect(find.text(m().consentDeclinedNote), findsNothing);
  });

  group('Storage & sync hub', () {
    testWidgets('Cloud backup, Your clouds and its hint, the storage section, then Restore', (tester) async {
      await pump(tester, _Prefs(), storage: (_) => const Text('storage section'));
      double top(Finder f) => tester.getTopLeft(f).dy;
      expect(top(find.text(m().secCloudBackup)), lessThan(top(find.text(m().secClouds))));
      expect(top(find.text(m().secClouds)), lessThan(top(find.text(m().cloudsHint))));
      expect(top(find.text(m().cloudsHint)), lessThan(top(find.text('storage section'))));
      expect(top(find.text('storage section')), lessThan(top(find.text(m().secRestore))));
    });

    testWidgets('moving, mobile data, the password and Stop or delete have left it', (tester) async {
      await pump(tester, _Prefs(passwordSet: true));
      expect(find.text(m().secWhen), findsNothing);
      expect(find.text(m().cellularTitle), findsNothing);
      expect(find.text(m().secLock), findsNothing);
      expect(find.text(m().secStop), findsNothing);
      expect(find.byType(BackupSwitch), findsNothing);
      for (final id in ['backup.move', 'backup.cellular', 'backup.changePassword', 'backup.stop', 'backup.delete']) {
        expect(find.bySemanticsIdentifier(id), findsNothing, reason: id);
      }
    });

    testWidgets('no clouds with the flag off', (tester) async {
      await pump(tester, _Prefs(featureOn: false, enabled: false));
      expect(find.text(m().secClouds), findsNothing);
    });
  });

  group('Your clouds', () {
    testWidgets('Android: Google Drive and Balsm Cloud, no iCloud', (tester) async {
      await pump(tester, _Prefs());
      expect(find.bySemanticsIdentifier('backup.cloud.icloud'), findsNothing);
      expect(find.bySemanticsIdentifier('backup.cloud.gdrive'), findsOneWidget);
      expect(find.bySemanticsIdentifier('backup.cloud.balsm-cloud'), findsOneWidget);
    });

    testWidgets('iPhone lists iCloud, Google Drive, Balsm Cloud in that order', (tester) async {
      await pump(tester, _Prefs(target: BackupTarget.icloud), platform: TargetPlatform.iOS);
      double top(String id) => tester.getTopLeft(find.bySemanticsIdentifier('backup.cloud.$id')).dy;
      expect(top('icloud'), lessThan(top('gdrive')));
      expect(top('gdrive'), lessThan(top('balsm-cloud')));
    });

    testWidgets('the backup cloud: badge, size and date when up to date', (tester) async {
      when(() => service.lastBackupBytes()).thenAnswer((_) async => 340 << 20);
      final at = DateTime.now();
      final container = await pump(
        tester,
        _Prefs(),
      );
      container.read(syncStatusProvider.notifier).set(SyncState.synced, lastSyncedAt: at);
      await tester.pumpAndSettle();

      expect(find.text(m().cloudBadge), findsOneWidget);
      expect(
        find.text('${m().cloudRowBackup} · 340 MB · ${formatBackupDate(m(), at)}'),
        findsOneWidget,
      );
      expect(find.text(m().cloudBalsmSoon), findsOneWidget);
    });

    testWidgets('iPhone: a cloud without the backup is Not connected', (tester) async {
      await pump(tester, _Prefs(target: BackupTarget.icloud), platform: TargetPlatform.iOS);
      expect(find.text(m().cloudNotConnected), findsOneWidget);
    });

    group('with sync', () {
      final slots = BackupCloudSlots(
        syncLine: (_, __, ___, {required hasBackup}) => hasBackup ? 'syncs one' : 'Connected, syncs one',
      );

      testWidgets('a cloud that only syncs is not called unconnected', (tester) async {
        await pump(tester, _Prefs(enabled: false), slots: slots);
        expect(find.text('syncs one'), findsOneWidget);
      });

      testWidgets('the backup cloud also says what syncs', (tester) async {
        await pump(tester, _Prefs(), slots: slots);
        expect(find.textContaining('syncs one'), findsOneWidget);
      });

      testWidgets('its page says that it is connected', (tester) async {
        await pump(tester, _Prefs(enabled: false), slots: slots, cloud: BackupCloud.drive);
        expect(find.text(m().cloudConnected), findsOneWidget);
      });

      testWidgets('and offers no second Connect', (tester) async {
        await pump(tester, _Prefs(enabled: false), slots: slots, cloud: BackupCloud.drive);
        expect(find.bySemanticsIdentifier('backup.cloudConnect'), findsNothing);
      });

      testWidgets('what keeps it from syncing is said instead of "Connected"', (tester) async {
        final stuck = BackupCloudSlots(syncLine: slots.syncLine, syncTrouble: (_, __, ___) => 'Drive is full');
        await pump(tester, _Prefs(enabled: false), slots: stuck, cloud: BackupCloud.drive);
        expect(find.text('Drive is full'), findsOneWidget);
      });

      for (final (name, enabled, asked) in [
        ('alone, asks', false, [false]),
        ('beside the backup, was agreed', true, [true]),
      ]) {
        testWidgets('Disconnect ends sync: $name', (tester) async {
          final calls = <bool>[];
          final ends = BackupCloudSlots(
            syncLine: slots.syncLine,
            disconnectSync: (_, __, ___, {required isAgreed}) async {
              calls.add(isAgreed);
              return true;
            },
          );
          await pump(tester, _Prefs(enabled: enabled), slots: ends, cloud: BackupCloud.drive);
          await tester.tap(find.bySemanticsIdentifier('backup.cloudDisconnect'));
          await tester.pumpAndSettle();
          await Future.forEach(
            find.bySemanticsIdentifier('backup.disconnectConfirm').evaluate().toList(),
            (_) => tester.tap(find.bySemanticsIdentifier('backup.disconnectConfirm')),
          );
          await tester.pumpAndSettle();
          expect(calls, asked);
        });
      }

      testWidgets('a backup kept at the question keeps sync too', (tester) async {
        final calls = <bool>[];
        final ends = BackupCloudSlots(
          syncLine: slots.syncLine,
          disconnectSync: (_, __, ___, {required isAgreed}) async {
            calls.add(isAgreed);
            return true;
          },
        );
        await pump(tester, _Prefs(), slots: ends, cloud: BackupCloud.drive);
        await tester.tap(find.bySemanticsIdentifier('backup.cloudDisconnect'));
        await tester.pumpAndSettle();
        await tester.tap(find.bySemanticsIdentifier('backup.disconnectCancel'));
        await tester.pumpAndSettle();
        expect(calls, isEmpty);
      });
    });

    group('where sync could be set up too', () {
      final slots = BackupCloudSlots(offersSync: (_, __) => true);

      testWidgets('Connect sets up sync, not a backup', (tester) async {
        final prefs = _Prefs(enabled: false);
        final connected = <BackupTarget>[];
        final sync = BackupCloudSlots(
          offersSync: (_, __) => true,
          connectSync: (_, target) async => connected.add(target),
        );
        await pump(tester, prefs, slots: sync, cloud: BackupCloud.drive);
        await tester.tap(find.bySemanticsIdentifier('backup.cloudConnect'));
        await tester.pumpAndSettle();
        expect(connected, [BackupTarget.drive]);
        expect(prefs.enabled, isFalse);
      });

      testWidgets('the row that names the backup does', (tester) async {
        await pump(tester, _Prefs(enabled: false), slots: slots, cloud: BackupCloud.drive);
        expect(find.text(m().backUpTo(m().targetDrive)), findsOneWidget);
      });
    });

    testWidgets('the backup cloud in trouble shows the status title in danger', (tester) async {
      final container = await pump(tester, _Prefs());
      container.read(syncStatusProvider.notifier).set(SyncState.quotaFull);
      await tester.pumpAndSettle();
      final line = find.descendant(
        of: find.bySemanticsIdentifier('backup.cloud.gdrive'),
        matching: find.text(m().stFullTitle(m().targetDrive)),
      );
      expect(line, findsOneWidget);
      expect(tester.widget<Text>(line).style?.color, AppColors.danger);
    });

    testWidgets('backup off: no badge, the clouds Not connected', (tester) async {
      await pump(tester, _Prefs(enabled: false));
      expect(find.text(m().cloudBadge), findsNothing);
      expect(find.text(m().cloudNotConnected), findsOneWidget);
    });
  });

  group('the cloud holding the backup', () {
    testWidgets('Connected with Disconnect, Backup here, mobile data, password, its space, Stop or delete',
        (tester) async {
      await pump(
        tester,
        _Prefs(passwordSet: true),
        slots: BackupCloudSlots(space: (_, t) => Text('space in ${t.name}')),
        cloud: BackupCloud.drive,
      );
      expect(find.text(m().cloudConnected), findsOneWidget);
      expect(find.bySemanticsIdentifier('backup.cloudDisconnect'), findsOneWidget);
      expect(find.bySemanticsIdentifier('backup.cloudConnect'), findsNothing);
      double top(Finder f) => tester.getTopLeft(f).dy;
      expect(top(find.text(m().secBackupHere)), lessThan(top(find.text(m().secYourBackup))));
      expect(top(find.text(m().secYourBackup)), lessThan(top(find.text(m().secWhen))));
      expect(top(find.text(m().secWhen)), lessThan(top(find.text(m().secLock))));
      expect(top(find.text(m().secLock)), lessThan(top(find.text('space in drive'))));
      expect(top(find.text('space in drive')), lessThan(top(find.text(m().secStop))));
      for (final id in ['backup.whatsIn', 'backup.cellular', 'backup.changePassword', 'backup.stop', 'backup.delete']) {
        expect(find.bySemanticsIdentifier(id), findsOneWidget, reason: id);
      }
      expect(find.text(m().pwRequiredAndroid), findsOneWidget);
      expect(find.bySemanticsIdentifier('backup.move'), findsNothing);
    });

    testWidgets("What's in your backup: what goes and what never does", (tester) async {
      await pump(tester, _Prefs(passwordSet: true), cloud: BackupCloud.drive);
      expect(find.text(m().whatsInSub), findsOneWidget);
      await tester.tap(find.text(m().whatsInTitle));
      await tester.pumpAndSettle();
      for (final t in [
        m().whatsInYes,
        m().whatsInProfiles,
        m().whatsInMeds,
        m().whatsInRecords,
        m().whatsInFiles,
        m().whatsInNo,
        m().whatsInPhoneSettings,
        m().whatsInMaps,
        m().whatsInDeleted,
      ]) {
        expect(find.text(t), findsOneWidget, reason: t);
      }
      await tester.tap(find.text(m().gotIt));
      await tester.pumpAndSettle();
      expect(find.text(m().whatsInYes), findsNothing);
    });

    testWidgets('history, frequency, key and health check are there; no overdue reminder', (tester) async {
      await pump(tester, _Prefs(passwordSet: true), cloud: BackupCloud.drive);
      for (final id in ['backup.health', 'backup.history', 'backup.frequency', 'backup.recoveryKey']) {
        expect(find.bySemanticsIdentifier(id), findsOneWidget, reason: id);
      }
      // Only the mobile-data switch: the app cannot send an overdue reminder.
      expect(find.byType(BackupSwitch), findsOneWidget);
      expect(find.textContaining('Remind'), findsNothing);
    });

    testWidgets('mobile data switches from the cloud screen', (tester) async {
      final prefs = _Prefs();
      await pump(tester, prefs, cloud: BackupCloud.drive);
      await tester.tap(find.byType(BackupSwitch));
      await tester.pumpAndSettle();
      expect(prefs.cellular, isTrue);
    });

    testWidgets('Back returns to Storage & sync', (tester) async {
      await pump(tester, _Prefs(), cloud: BackupCloud.drive);
      await tester.tap(find.byIcon(Icons.arrow_back));
      await tester.pumpAndSettle();
      expect(find.byType(BackupCloudScreen), findsNothing);
      expect(find.text(m().secClouds), findsOneWidget);
    });
  });

  group('Profiles and data', () {
    for (final (prefs, cloud, name) in [
      (_Prefs(), BackupCloud.drive, 'the cloud that holds the backup'),
      (_Prefs(target: BackupTarget.icloud), BackupCloud.drive, 'a cloud that does not'),
      (_Prefs(enabled: false), BackupCloud.drive, 'a cloud while backup is off'),
      (_Prefs(), BackupCloud.balsmCloud, 'Balsm Cloud'),
    ]) {
      testWidgets("the app's row is on $name, told which cloud it is", (tester) async {
        await pump(
          tester,
          prefs,
          platform: TargetPlatform.iOS,
          slots: BackupCloudSlots(profilesData: (_, target) => Text('profiles and data: ${target?.name}')),
          cloud: cloud,
        );
        expect(find.text('profiles and data: ${cloud.target?.name}'), findsOneWidget);
        debugDefaultTargetPlatformOverride = null;
      });
    }
  });

  group("a cloud's account", () {
    setUp(() => when(() => service.accountEmail(BackupTarget.drive)).thenAnswer((_) async => 'someone@example.com'));

    testWidgets('is named under "Connected"', (tester) async {
      await pump(tester, _Prefs(), cloud: BackupCloud.drive);
      expect(find.text('someone@example.com'), findsOneWidget);
    });

    testWidgets('is read with it', (tester) async {
      await pump(tester, _Prefs(), cloud: BackupCloud.drive);
      expect(find.bySemanticsLabel('${m().cloudConnected}\nsomeone@example.com'), findsOneWidget);
    });

    testWidgets("is this device's Apple account on iCloud, read with it", (tester) async {
      await pump(tester, _Prefs(target: BackupTarget.icloud), platform: TargetPlatform.iOS, cloud: BackupCloud.icloud);
      expect(find.bySemanticsLabel('${m().cloudConnected}\n${m().cloudAppleAccount}'), findsOneWidget);
    });

    testWidgets('is not named on iCloud where nothing is connected', (tester) async {
      await pump(tester, _Prefs(enabled: false), platform: TargetPlatform.iOS, cloud: BackupCloud.icloud);
      expect(find.text(m().cloudAppleAccount), findsNothing);
    });

    testWidgets('leaves the iCloud page as clear and easy to tap', (tester) async {
      await pump(tester, _Prefs(target: BackupTarget.icloud), platform: TargetPlatform.iOS, cloud: BackupCloud.icloud);
      await expectLater(tester, meetsGuideline(textContrastGuideline));
      await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
      await expectLater(tester, meetsGuideline(iOSTapTargetGuideline));
      await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
    });

    testWidgets('is not asked for where nothing is connected', (tester) async {
      await pump(tester, _Prefs(enabled: false), cloud: BackupCloud.drive);
      verifyNever(() => service.accountEmail(any()));
    });

    testWidgets('leaves the page as clear and easy to tap', (tester) async {
      await pump(tester, _Prefs(), cloud: BackupCloud.drive);
      await expectLater(tester, meetsGuideline(textContrastGuideline));
      await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
      await expectLater(tester, meetsGuideline(iOSTapTargetGuideline));
      await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
    });
  });

  group('a second backup', () {
    final at = DateTime.now();

    Future<ProviderContainer> open(WidgetTester tester, _Prefs prefs, BackupCloud? cloud, {SyncState? state}) async {
      when(() => service.connect(any())).thenAnswer((_) async => true);
      when(service.wouldUseMobileData).thenAnswer((_) async => false);
      when(() => service.flush(manual: any(named: 'manual'))).thenAnswer((_) async {});
      final container = await pump(tester, prefs, platform: TargetPlatform.iOS);
      container.read(syncStatusProvider.notifier).set(SyncState.synced, lastSyncedAt: at);
      if (state != null) container.read(secondBackupStatusProvider.notifier).set(state, lastSyncedAt: at);
      await tester.pumpAndSettle();
      if (cloud != null) await openCloud(tester, cloud);
      return container;
    }

    _Prefs both() => _Prefs(target: BackupTarget.icloud, second: BackupTarget.drive);

    Future<void> tap(WidgetTester tester, String id) async {
      await tester.tap(find.bySemanticsIdentifier(id));
      await tester.pumpAndSettle();
    }

    testWidgets('is offered beside moving', (tester) async {
      final prefs = _Prefs(target: BackupTarget.icloud);
      await open(tester, prefs, BackupCloud.drive);
      await tap(tester, 'backup.also');
      expect(prefs.second, BackupTarget.drive);
      debugDefaultTargetPlatformOverride = null;
    });

    testWidgets('its page has only its own way out', (tester) async {
      await open(tester, both(), BackupCloud.drive, state: SyncState.synced);
      expect(find.bySemanticsIdentifier('backup.delete'), findsNothing);
      debugDefaultTargetPlatformOverride = null;
    });

    testWidgets('stopping it asks, then keeps the main one', (tester) async {
      final prefs = both();
      when(() => service.stopSecond(any()))
          .thenAnswer((i) => (i.positionalArguments.first as Future<void> Function())());
      await open(tester, prefs, BackupCloud.drive, state: SyncState.synced);
      await tap(tester, 'backup.stopHere');
      await tap(tester, 'backup.secondConfirm');
      expect((prefs.second, prefs.enabled), (null, true));
      debugDefaultTargetPlatformOverride = null;
    });

    testWidgets('a copy that could not be deleted is said', (tester) async {
      when(() => service.stopSecond(any())).thenThrow(Exception('down'));
      await open(tester, both(), BackupCloud.drive, state: SyncState.synced);
      await tap(tester, 'backup.stopHere');
      await tap(tester, 'backup.secondConfirm');
      expect(find.text(m().stopHereFailed(m().targetDrive)), findsOneWidget);
      debugDefaultTargetPlatformOverride = null;
    });

    testWidgets('disconnecting the main cloud carries on in the second', (tester) async {
      final prefs = both();
      when(() => service.promoteSecond(any()))
          .thenAnswer((i) => (i.positionalArguments.first as Future<void> Function())());
      await open(tester, prefs, BackupCloud.icloud, state: SyncState.synced);
      await tap(tester, 'backup.cloudDisconnect');
      await tap(tester, 'backup.disconnectConfirm');
      expect((prefs.target, prefs.enabled), (BackupTarget.drive, true));
      debugDefaultTargetPlatformOverride = null;
    });

    testWidgets('both clouds are named while both are backed up', (tester) async {
      await open(tester, both(), null, state: SyncState.synced);
      expect(find.textContaining(m().bothClouds(m().targetIcloud, m().targetDrive)), findsOneWidget);
      debugDefaultTargetPlatformOverride = null;
    });

    testWidgets('only the good one is named when the second is in trouble', (tester) async {
      await open(tester, both(), null, state: SyncState.quotaFull);
      expect(find.textContaining(m().bothClouds(m().targetIcloud, m().targetDrive)), findsNothing);
      debugDefaultTargetPlatformOverride = null;
    });

    testWidgets("an older phone's copy is replaced only once agreed", (tester) async {
      when(service.replaceSecond).thenAnswer((_) async {});
      await open(tester, both(), BackupCloud.drive, state: SyncState.ownedElsewhere);
      await tester.tap(find.text(m().secondReplace));
      await tester.pumpAndSettle();
      verifyNever(service.replaceSecond);
      await tap(tester, 'backup.secondConfirm');
      verify(service.replaceSecond).called(1);
      debugDefaultTargetPlatformOverride = null;
    });

    for (final (name, prefs, cloud) in [
      ('the offer', () => _Prefs(target: BackupTarget.icloud), BackupCloud.drive),
      ('its page', both, BackupCloud.drive),
    ]) {
      testWidgets('$name can be read, tapped and heard', (tester) async {
        await open(tester, prefs(), cloud, state: SyncState.synced);
        await expectLater(tester, meetsGuideline(textContrastGuideline));
        await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
        await expectLater(tester, meetsGuideline(iOSTapTargetGuideline));
        await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
        debugDefaultTargetPlatformOverride = null;
      });
    }
  });

  group('a cloud without the backup', () {
    testWidgets("backup off: Back up to it starts the app's ask with this cloud picked", (tester) async {
      BackupTarget? started;
      await pump(
        tester,
        _Prefs(enabled: false, target: BackupTarget.icloud),
        platform: TargetPlatform.iOS,
        slots: BackupCloudSlots(
          startBackup: (_, __, t) async => started = t,
        ),
        cloud: BackupCloud.drive,
      );
      expect(find.text(m().cloudNotConnected), findsOneWidget);
      expect(find.text(m().secStop), findsNothing);
      expect(find.text(m().secLock), findsNothing);
      await tester.tap(find.bySemanticsIdentifier('backup.backUpHere'));
      await tester.pumpAndSettle();
      expect(started, BackupTarget.drive);
    });

    testWidgets('Connect does the same', (tester) async {
      BackupTarget? started;
      await pump(
        tester,
        _Prefs(enabled: false, target: BackupTarget.icloud),
        platform: TargetPlatform.iOS,
        slots: BackupCloudSlots(startBackup: (_, __, t) async => started = t),
        cloud: BackupCloud.drive,
      );
      await tester.tap(find.bySemanticsIdentifier('backup.cloudConnect'));
      await tester.pumpAndSettle();
      expect(started, BackupTarget.drive);
    });

    testWidgets("without the app's ask, Back up to it turns backup on with it, locked with the phone's key",
        (tester) async {
      final prefs = _Prefs(enabled: false, target: BackupTarget.icloud);
      await pump(tester, prefs, platform: TargetPlatform.iOS, cloud: BackupCloud.drive);
      await tester.tap(find.text(m().backUpTo(m().targetDrive)));
      await tester.pumpAndSettle();
      expect(find.text(m().protectTitle), findsOneWidget, reason: 'iPhone + Google Drive: password optional');
      expect(prefs.enabled, isFalse);
      await tester.tap(find.bySemanticsIdentifier('backup.protectTurnOn'));
      await tester.pumpAndSettle();
      expect(prefs.enabled, isTrue);
      expect(prefs.target, BackupTarget.drive);
      verify(() => service.connect(BackupTarget.drive)).called(1);
      verifyNever(() => service.setPassword(any()));
    });
  });

  group('Balsm Cloud', () {
    testWidgets('coming soon: no Connect, no backup, no sync claim', (tester) async {
      await pump(
        tester,
        _Prefs(),
        cloud: BackupCloud.balsmCloud,
      );
      expect(find.text(m().comingSoon), findsOneWidget);
      expect(find.text(m().balsmSoonNote), findsOneWidget);
      for (final id in ['backup.cloudConnect', 'backup.cloudDisconnect', 'backup.backUpHere', 'backup.move']) {
        expect(find.bySemanticsIdentifier(id), findsNothing, reason: id);
      }
    });
  });

  group('Disconnect', () {
    testWidgets('says what happens; Cancel changes nothing', (tester) async {
      final prefs = _Prefs();
      final container = await pump(tester, prefs, cloud: BackupCloud.drive);
      container.read(syncStatusProvider.notifier).set(SyncState.synced, lastSyncedAt: DateTime.now());
      await tester.pumpAndSettle();
      await tester.tap(find.bySemanticsIdentifier('backup.cloudDisconnect'));
      await tester.pumpAndSettle();
      expect(find.text(m().disconnectTitle(m().targetDrive)), findsOneWidget);
      expect(find.text(m().disconnectLineBackup(m().targetDrive)), findsOneWidget);
      expect(find.text(m().disconnectLineSync), findsOneWidget);
      expect(find.text(m().deleteLinePhone), findsOneWidget);

      await tester.tap(find.bySemanticsIdentifier('backup.disconnectCancel'));
      await tester.pumpAndSettle();
      expect(prefs.enabled, isTrue);
      expect(find.byType(BackupCloudScreen), findsOneWidget);
    });

    testWidgets('stops backing up, keeps the last backup, and returns to Storage & sync', (tester) async {
      final prefs = _Prefs(passwordSet: true);
      await pump(tester, prefs, cloud: BackupCloud.drive);
      await tester.tap(find.bySemanticsIdentifier('backup.cloudDisconnect'));
      await tester.pumpAndSettle();
      await tester.tap(find.bySemanticsIdentifier('backup.disconnectConfirm'));
      await tester.pumpAndSettle();

      expect(prefs.enabled, isFalse);
      expect(prefs.passwordSet, isTrue, reason: 'the backup and its password stay');
      verifyNever(() => service.deleteBackup());
      verifyNever(() => service.setPassword(any()));
      expect(find.byType(BackupCloudScreen), findsNothing);
      expect(find.text(m().stOffTitle), findsOneWidget);
    });
  });
}
