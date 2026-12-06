import 'package:account/account.dart';
import 'package:core/core.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/date_symbol_data_local.dart';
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
  });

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

class _Service extends Mock implements BackupService {}

class _Engine extends Mock implements RestoreEngine {}

const _pw = 'long enough one';

void main() {
  late _Service service;
  Messages m() => accountStrings.current;

  setUpAll(() async {
    registerFallbackValue(BackupTarget.drive);
    await initializeDateFormatting('en');
  });

  setUp(() {
    service = _Service();
    when(() => service.passwordRequiredFor(any())).thenAnswer(
      (i) => defaultTargetPlatform == TargetPlatform.android || i.positionalArguments.first == BackupTarget.drive,
    );
    when(() => service.isPaused()).thenAnswer((_) async => false);
    when(() => service.connect(any())).thenAnswer((_) async => true);
    when(() => service.setPassword(any())).thenAnswer((_) async {});
    when(() => service.flush(manual: any(named: 'manual'))).thenAnswer((_) async {});
    when(() => service.lastBackupBytes()).thenAnswer((_) async => null);
    when(() => service.quota()).thenAnswer((_) async => null);
    when(() => service.deleteBackup()).thenAnswer((_) async {});
    when(() => service.backUpSeparately()).thenAnswer((_) async {});
    when(() => service.switchTarget(any(), deleteOld: any(named: 'deleteOld')))
        .thenAnswer((_) async => const TargetSwitch(switched: true));
  });

  Future<ProviderContainer> pump(
    WidgetTester tester,
    _Prefs prefs, {
    TargetPlatform? platform,
    String? incompleteRestore,
    WidgetBuilder? storage,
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
    return container;
  }

  /// Types [a] and [b] into the password sheet's two fields.
  Future<void> type(WidgetTester tester, String a, [String? b]) async {
    final fields = find.byType(TextFormField);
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
      await pump(tester, _Prefs());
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

    testWidgets('a valid password without the "saved it" tick is not saved', (tester) async {
      await pump(tester, _Prefs());
      await tester.tap(find.text(m().passwordAdd));
      await tester.pumpAndSettle();

      await type(tester, _pw);
      await tester.tap(find.text(m().passwordSave));
      await tester.pumpAndSettle();

      verifyNever(() => service.setPassword(any()));
    });

    testWidgets('a valid, acknowledged password is saved and marked as set', (tester) async {
      final prefs = _Prefs();
      await pump(tester, prefs);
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
      await pump(tester, _Prefs());
      await tester.tap(find.text(m().passwordAdd));
      await tester.pumpAndSettle();
      expect(find.byIcon(Icons.check_circle), findsNothing);

      await type(tester, _pw);

      expect(find.byIcon(Icons.check_circle), findsNWidgets(2));
    });

    testWidgets('required: no way to continue without a password, only Cancel', (tester) async {
      await pump(tester, _Prefs());
      await tester.tap(find.text(m().passwordAdd));
      await tester.pumpAndSettle();

      expect(find.text(m().passwordSkip), findsNothing);
      expect(find.text(m().passwordCancel), findsOneWidget);
      expect(find.text(m().passwordRequiredBody), findsOneWidget);
    });

    testWidgets('optional on iPhone with iCloud: Continue without a password', (tester) async {
      await pump(tester, _Prefs(target: BackupTarget.icloud), platform: TargetPlatform.iOS);
      await tester.tap(find.text(m().passwordAdd));
      await tester.pumpAndSettle();

      expect(find.text(m().passwordSkip), findsOneWidget);
      expect(find.text(m().passwordOptionalBody), findsOneWidget);
    });

    testWidgets('change: worded for a new password and never skippable', (tester) async {
      await pump(tester, _Prefs(target: BackupTarget.icloud, passwordSet: true), platform: TargetPlatform.iOS);
      await tester.tap(find.text(m().passwordChange));
      await tester.pumpAndSettle();

      expect(find.text(m().pwChangeTitle), findsOneWidget);
      expect(find.text(m().pwSaveNew), findsOneWidget);
      expect(find.text(m().passwordSkip), findsNothing);
    });

    testWidgets('carries the stable Semantics identifiers', (tester) async {
      final handle = tester.ensureSemantics();
      await pump(tester, _Prefs());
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
      await pump(tester, _Prefs(passwordSet: true));
      expect(find.text(m().passwordChange), findsOneWidget);
      expect(find.text(m().passwordRemove), findsNothing);
      expect(find.text(m().pwRequiredAndroid), findsOneWidget);
    });

    testWidgets('on iPhone with iCloud asks first, then removes it', (tester) async {
      final prefs = _Prefs(passwordSet: true, target: BackupTarget.icloud);
      await pump(tester, prefs, platform: TargetPlatform.iOS);
      await tester.tap(find.text(m().passwordRemove));
      await tester.pumpAndSettle();
      expect(find.text(m().rmPwTitle), findsOneWidget);

      await tester.tap(find.text(m().rmPwKeep));
      await tester.pumpAndSettle();
      verifyNever(() => service.setPassword(any()));

      await tester.tap(find.text(m().passwordRemove));
      await tester.pumpAndSettle();
      await tester.tap(find.text(m().passwordRemove).last);
      await tester.pumpAndSettle();

      verify(() => service.setPassword(null)).called(1);
      expect(prefs.passwordSet, isFalse);
    });
  });

  group('password banner', () {
    testWidgets('shows on iPhone with iCloud and no password, and stays gone once dismissed', (tester) async {
      final prefs = _Prefs(target: BackupTarget.icloud);
      await pump(tester, prefs, platform: TargetPlatform.iOS);
      expect(find.text(m().bannerPassword), findsOneWidget);

      await tester.tap(find.text(m().bannerDismiss));
      await tester.pumpAndSettle();

      expect(find.text(m().bannerPassword), findsNothing);
      expect(prefs.passwordBannerDismissed, isTrue);
    });

    testWidgets('is not shown on Android', (tester) async {
      await pump(tester, _Prefs());
      expect(find.text(m().bannerPassword), findsNothing);
    });

    testWidgets('is not shown once a password is set', (tester) async {
      await pump(tester, _Prefs(target: BackupTarget.icloud, passwordSet: true), platform: TargetPlatform.iOS);
      expect(find.text(m().bannerPassword), findsNothing);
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
      expect(find.textContaining('340 MB'), findsOneWidget);
      expect(find.text(m().backupNow), findsOneWidget);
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

      expect(find.text(m().stFullTitle(m().targetDrive)), findsOneWidget);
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

    testWidgets('another phone: backs this one up separately', (tester) async {
      final container = await pump(tester, _Prefs());
      container.read(syncStatusProvider.notifier).set(SyncState.ownedElsewhere);
      await tester.pumpAndSettle();

      expect(find.text(m().stOtherTitle), findsOneWidget);
      await tester.tap(find.text(m().backUpSeparately));
      await tester.pumpAndSettle();
      verify(() => service.backUpSeparately()).called(1);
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

    testWidgets('the storage section sits between the password and Restore', (tester) async {
      final container = await pump(tester, _Prefs(), storage: (_) => const Text('storage section'));
      container.read(syncStatusProvider.notifier).set(SyncState.lowSpace, message: '${300 << 20}');
      await tester.pumpAndSettle();

      expect(find.text(m().seeSpace), findsOneWidget);
      final storage = tester.getTopLeft(find.text('storage section')).dy;
      expect(storage, greaterThan(tester.getTopLeft(find.text(m().secPassword)).dy));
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
      expect(find.text(m().stErrorTitle), findsOneWidget);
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

    testWidgets('a run that did nothing is reported as not run', (tester) async {
      await pump(tester, _Prefs());

      await tester.tap(find.text(m().backupNow));
      await tester.pumpAndSettle();

      expect(find.text(m().backupComplete), findsNothing);
      expect(find.text(m().backupNotRun), findsOneWidget);
    });
  });

  group('delete backup', () {
    testWidgets('waits for "I understand", then deletes the backup and forgets the password', (tester) async {
      final prefs = _Prefs(passwordSet: true);
      await pump(tester, prefs);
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
      expect(find.text(m().deleteBackupDone), findsOneWidget);
    });

    testWidgets('cancelling deletes nothing', (tester) async {
      await pump(tester, _Prefs());
      await tester.tap(find.text(m().deleteBackup));
      await tester.pumpAndSettle();
      await tester.tap(find.text(m().cancel));
      await tester.pumpAndSettle();
      verifyNever(() => service.deleteBackup());
    });
  });

  group('turning backup on and off', () {
    testWidgets('Stop backing up asks, offers to delete, then turns backup off', (tester) async {
      final prefs = _Prefs();
      await pump(tester, prefs);
      await tester.tap(find.text(m().stopConfirm));
      await tester.pumpAndSettle();
      expect(find.text(m().stopTitle), findsOneWidget);
      expect(find.text(m().stopNote), findsOneWidget);
      await tester.tap(find.text(m().stopConfirm).last);
      await tester.pumpAndSettle();
      expect(find.text(m().stopDeleteBody(m().targetDrive)), findsOneWidget);
      await tester.tap(find.text(m().keep));
      await tester.pumpAndSettle();

      expect(prefs.enabled, isFalse);
      verifyNever(() => service.deleteBackup());
    });

    testWidgets('Keep backing up leaves backup on', (tester) async {
      final prefs = _Prefs();
      await pump(tester, prefs);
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

    testWidgets('with Google Drive: a cancelled Google prompt saves nothing and asks nothing more', (tester) async {
      when(() => service.connect(BackupTarget.drive)).thenAnswer((_) async => false);
      final prefs = _Prefs(enabled: false);
      await pump(tester, prefs);
      await tester.tap(find.text(m().turnOn));
      await tester.pumpAndSettle();

      expect(find.byType(TextFormField), findsNothing);
      expect(prefs.enabled, isFalse);
      expect(find.text(m().driveNotConnected), findsOneWidget);
      verifyNever(() => service.setPassword(any()));
    });
  });

  group('moving the backup', () {
    testWidgets('only iPhone offers to move; Android has Google Drive alone', (tester) async {
      await pump(tester, _Prefs(passwordSet: true));
      expect(find.text(m().moveTo(m().targetIcloud)), findsNothing);
    });

    testWidgets('Move backup moves and deletes the old copy', (tester) async {
      final prefs = _Prefs(passwordSet: true);
      await pump(tester, prefs, platform: TargetPlatform.iOS);
      await tester.tap(find.text(m().moveTo(m().targetIcloud)));
      await tester.pumpAndSettle();
      expect(find.text(m().moveTitle(m().targetIcloud)), findsOneWidget);

      await tester.tap(find.text(m().moveConfirm));
      await tester.pumpAndSettle();

      verify(() => service.switchTarget(BackupTarget.icloud, deleteOld: true)).called(1);
      expect(prefs.target, BackupTarget.icloud);
    });

    testWidgets('Move and keep the old copy keeps it; Cancel moves nothing', (tester) async {
      await pump(tester, _Prefs(target: BackupTarget.icloud, passwordSet: true), platform: TargetPlatform.iOS);
      await tester.tap(find.text(m().moveTo(m().targetDrive)));
      await tester.pumpAndSettle();
      await tester.tap(find.text(m().cancel));
      await tester.pumpAndSettle();
      verifyNever(() => service.switchTarget(any(), deleteOld: any(named: 'deleteOld')));

      await tester.tap(find.text(m().moveTo(m().targetDrive)));
      await tester.pumpAndSettle();
      await tester.tap(find.text(m().moveKeepOld));
      await tester.pumpAndSettle();
      verify(() => service.switchTarget(BackupTarget.drive, deleteOld: false)).called(1);
    });

    testWidgets('to Google Drive without a password says one comes next', (tester) async {
      await pump(tester, _Prefs(target: BackupTarget.icloud), platform: TargetPlatform.iOS);
      await tester.tap(find.text(m().moveTo(m().targetDrive)));
      await tester.pumpAndSettle();
      expect(find.text(m().moveLinePassword(m().targetDrive)), findsOneWidget);
    });
  });

  group('Google Drive not connected', () {
    testWidgets('a run Drive refused offers Connect Google Drive, which connects and backs up', (tester) async {
      final container = await pump(tester, _Prefs());
      expect(find.text(m().connectDrive), findsNothing);
      container.read(syncStatusProvider.notifier).set(SyncState.error, message: 'unavailable');
      await tester.pumpAndSettle();

      await tester.tap(find.text(m().connectDrive));
      await tester.pumpAndSettle();

      verify(() => service.connect(BackupTarget.drive)).called(1);
      verify(() => service.flush(manual: true)).called(1);
    });

    testWidgets('a cancelled prompt says so and does not back up', (tester) async {
      when(() => service.connect(BackupTarget.drive)).thenAnswer((_) async => false);
      final container = await pump(tester, _Prefs());
      container.read(syncStatusProvider.notifier).set(SyncState.error, message: 'unavailable');
      await tester.pumpAndSettle();

      await tester.tap(find.text(m().connectDrive));
      await tester.pumpAndSettle();

      expect(find.text(m().driveNotConnected), findsOneWidget);
      verifyNever(() => service.flush(manual: any(named: 'manual')));
    });

    testWidgets('not offered for iCloud', (tester) async {
      final container = await pump(tester, _Prefs(target: BackupTarget.icloud), platform: TargetPlatform.iOS);
      container.read(syncStatusProvider.notifier).set(SyncState.error, message: 'unavailable');
      await tester.pumpAndSettle();
      expect(find.text(m().connectDrive), findsNothing);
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
      expect(find.byType(Switch), findsNothing);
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
}
