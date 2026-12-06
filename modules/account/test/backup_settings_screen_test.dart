import 'package:account/account.dart';
import 'package:core/core.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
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

void main() {
  late _Service service;

  setUpAll(() => registerFallbackValue(BackupTarget.drive));

  setUp(() {
    service = _Service();
    when(() => service.passwordRequiredFor(any())).thenAnswer(
      (i) => defaultTargetPlatform == TargetPlatform.android || i.positionalArguments.first == BackupTarget.drive,
    );
    when(() => service.isPaused()).thenAnswer((_) async => false);
    when(() => service.connect(any())).thenAnswer((_) async => true);
    when(() => service.setPassword(any())).thenAnswer((_) async {});
    when(() => service.flush(manual: any(named: 'manual'))).thenAnswer((_) async {});
  });

  Future<ProviderContainer> pump(
    WidgetTester tester,
    _Prefs prefs, {
    TargetPlatform? platform,
    String? incompleteRestore,
  }) async {
    final engine = _Engine();
    when(engine.incompleteRestore).thenAnswer((_) async => incompleteRestore);
    debugDefaultTargetPlatformOverride = platform ?? TargetPlatform.android;
    addTearDown(() => debugDefaultTargetPlatformOverride = null);
    tester.view.physicalSize = const Size(390, 1200);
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

  testWidgets('a password shorter than the minimum shows an error and is not saved', (tester) async {
    await pump(tester, _Prefs());
    await tester.tap(find.text('Add a password'));
    await tester.pumpAndSettle();

    final fields = find.byType(TextFormField);
    await tester.enterText(fields.at(0), 'short');
    await tester.enterText(fields.at(1), 'short');
    await tester.tap(find.text('Save password'));
    await tester.pumpAndSettle();

    expect(find.text('Use at least $kMinBackupPasswordLength characters.'), findsOneWidget);
    verifyNever(() => service.setPassword(any()));
  });

  testWidgets('mismatching passwords are not saved', (tester) async {
    await pump(tester, _Prefs());
    await tester.tap(find.text('Add a password'));
    await tester.pumpAndSettle();

    final fields = find.byType(TextFormField);
    await tester.enterText(fields.at(0), 'long enough one');
    await tester.enterText(fields.at(1), 'long enough two');
    await tester.tap(find.text('Save password'));
    await tester.pumpAndSettle();

    expect(find.text("The passwords don't match."), findsOneWidget);
    verifyNever(() => service.setPassword(any()));
  });

  testWidgets('a valid password is saved and marked as set', (tester) async {
    final prefs = _Prefs();
    await pump(tester, prefs);
    await tester.tap(find.text('Add a password'));
    await tester.pumpAndSettle();

    final fields = find.byType(TextFormField);
    await tester.enterText(fields.at(0), 'long enough one');
    await tester.enterText(fields.at(1), 'long enough one');
    await tester.tap(find.text('Save password'));
    await tester.pumpAndSettle();

    verify(() => service.setPassword('long enough one')).called(1);
    expect(prefs.passwordSet, isTrue);
  });

  testWidgets('remove password is hidden on Android even when a password is set', (tester) async {
    await pump(tester, _Prefs(passwordSet: true));
    expect(find.text('Change password'), findsOneWidget);
    expect(find.text('Remove password'), findsNothing);
  });

  testWidgets('remove password is offered on iPhone with iCloud', (tester) async {
    await pump(tester, _Prefs(passwordSet: true, target: BackupTarget.icloud), platform: TargetPlatform.iOS);
    expect(find.text('Remove password'), findsOneWidget);
  });

  group('password banner', () {
    testWidgets('shows on iPhone with iCloud and no password, and stays gone once dismissed', (tester) async {
      final prefs = _Prefs(target: BackupTarget.icloud);
      await pump(tester, prefs, platform: TargetPlatform.iOS);
      expect(find.textContaining('Add a password so you can restore'), findsOneWidget);

      await tester.tap(find.text('Dismiss'));
      await tester.pumpAndSettle();

      expect(find.textContaining('Add a password so you can restore'), findsNothing);
      expect(prefs.passwordBannerDismissed, isTrue);
    });

    testWidgets('is not shown on Android', (tester) async {
      await pump(tester, _Prefs());
      expect(find.textContaining('Add a password so you can restore'), findsNothing);
    });

    testWidgets('is not shown once a password is set', (tester) async {
      await pump(tester, _Prefs(target: BackupTarget.icloud, passwordSet: true), platform: TargetPlatform.iOS);
      expect(find.textContaining('Add a password so you can restore'), findsNothing);
    });
  });

  group('back up now', () {
    testWidgets('does not claim completion when the run ended in an error', (tester) async {
      final container = await pump(tester, _Prefs());
      when(() => service.flush(manual: true)).thenAnswer((_) async {
        container.read(syncStatusProvider.notifier).set(SyncState.error, message: 'platform');
      });

      await tester.tap(find.text('Back up now'));
      await tester.pumpAndSettle();

      expect(find.text('Backup complete'), findsNothing);
      expect(find.text("The last backup didn't finish. It will try again."), findsWidgets);
      // The error class constant is never shown.
      expect(find.textContaining('platform'), findsNothing);
    });

    testWidgets('says complete only when a run finished', (tester) async {
      final container = await pump(tester, _Prefs());
      when(() => service.flush(manual: true)).thenAnswer((_) async {
        container.read(syncStatusProvider.notifier).set(SyncState.synced, lastSyncedAt: DateTime.now());
      });

      await tester.tap(find.text('Back up now'));
      await tester.pumpAndSettle();

      expect(find.text('Backup complete'), findsOneWidget);
    });

    testWidgets('a run that did nothing is reported as not run', (tester) async {
      await pump(tester, _Prefs());

      await tester.tap(find.text('Back up now'));
      await tester.pumpAndSettle();

      expect(find.text('Backup complete'), findsNothing);
      expect(find.text("The backup didn't run."), findsOneWidget);
    });
  });

  group('delete backup', () {
    setUp(() => when(() => service.deleteBackup()).thenAnswer((_) async {}));

    testWidgets('asks first, then deletes the backup and forgets the password', (tester) async {
      final prefs = _Prefs(passwordSet: true);
      await pump(tester, prefs);
      await tester.tap(find.text('Delete backup'));
      await tester.pumpAndSettle();
      expect(find.text('Delete the backup in Google Drive?'), findsOneWidget);
      verifyNever(() => service.deleteBackup());

      await tester.tap(find.text('Delete'));
      await tester.pumpAndSettle();

      verify(() => service.deleteBackup()).called(1);
      expect(prefs.passwordSet, isFalse);
      expect(find.text('Backup deleted'), findsOneWidget);
    });

    testWidgets('cancelling deletes nothing', (tester) async {
      await pump(tester, _Prefs());
      await tester.tap(find.text('Delete backup'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();
      verifyNever(() => service.deleteBackup());
    });
  });

  group('on/off switch', () {
    testWidgets('off asks to stop, offers to delete, then turns backup off', (tester) async {
      final prefs = _Prefs();
      await pump(tester, prefs);
      await tester.tap(find.byType(Switch).first);
      await tester.pumpAndSettle();
      expect(find.text('Stop backing up?'), findsOneWidget);
      await tester.tap(find.text('Stop backing up'));
      await tester.pumpAndSettle();
      expect(find.text('Delete the copy in Google Drive too? Your data stays on this phone.'), findsOneWidget);
      await tester.tap(find.text('Keep'));
      await tester.pumpAndSettle();

      expect(prefs.enabled, isFalse);
      verifyNever(() => service.deleteBackup());
    });

    testWidgets('cancelling the stop prompt leaves backup on', (tester) async {
      final prefs = _Prefs();
      await pump(tester, prefs);
      await tester.tap(find.byType(Switch).first);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();
      expect(prefs.enabled, isTrue);
    });

    testWidgets('on asks for the required password, then turns backup on', (tester) async {
      final prefs = _Prefs(enabled: false);
      await pump(tester, prefs);
      await tester.tap(find.byType(Switch).first);
      await tester.pumpAndSettle();
      final fields = find.byType(TextFormField);
      await tester.enterText(fields.at(0), 'long enough one');
      await tester.enterText(fields.at(1), 'long enough one');
      await tester.tap(find.text('Save password'));
      await tester.pumpAndSettle();

      expect(prefs.enabled, isTrue);
      expect(prefs.passwordSet, isTrue);
      verify(() => service.setPassword('long enough one')).called(1);
      verify(() => service.connect(BackupTarget.drive)).called(1);
    });

    testWidgets('on with Google Drive: a cancelled Google prompt saves nothing and asks nothing more', (tester) async {
      when(() => service.connect(BackupTarget.drive)).thenAnswer((_) async => false);
      final prefs = _Prefs(enabled: false);
      await pump(tester, prefs);
      await tester.tap(find.byType(Switch).first);
      await tester.pumpAndSettle();

      expect(find.byType(TextFormField), findsNothing);
      expect(prefs.enabled, isFalse);
      expect(find.text(accountStrings.current.driveNotConnected), findsOneWidget);
      verifyNever(() => service.setPassword(any()));
    });
  });

  group('Google Drive not connected', () {
    testWidgets('a run Drive refused offers Connect Google Drive, which connects and backs up', (tester) async {
      when(() => service.connect(BackupTarget.drive)).thenAnswer((_) async => true);
      final container = await pump(tester, _Prefs());
      expect(find.text(accountStrings.current.connectDrive), findsNothing);
      container.read(syncStatusProvider.notifier).set(SyncState.error, message: 'unavailable');
      await tester.pumpAndSettle();

      await tester.tap(find.text(accountStrings.current.connectDrive));
      await tester.pumpAndSettle();

      verify(() => service.connect(BackupTarget.drive)).called(1);
      verify(() => service.flush(manual: true)).called(1);
    });

    testWidgets('a cancelled prompt says so and does not back up', (tester) async {
      when(() => service.connect(BackupTarget.drive)).thenAnswer((_) async => false);
      final container = await pump(tester, _Prefs());
      container.read(syncStatusProvider.notifier).set(SyncState.error, message: 'unavailable');
      await tester.pumpAndSettle();

      await tester.tap(find.text(accountStrings.current.connectDrive));
      await tester.pumpAndSettle();

      expect(find.text(accountStrings.current.driveNotConnected), findsOneWidget);
      verifyNever(() => service.flush(manual: any(named: 'manual')));
    });

    testWidgets('not offered for iCloud', (tester) async {
      final container = await pump(tester, _Prefs(target: BackupTarget.icloud), platform: TargetPlatform.iOS);
      container.read(syncStatusProvider.notifier).set(SyncState.error, message: 'unavailable');
      await tester.pumpAndSettle();
      expect(find.text(accountStrings.current.connectDrive), findsNothing);
    });
  });

  testWidgets('flag off on Android with no kept backup: Restore from Google Drive is still offered', (tester) async {
    await pump(tester, _Prefs(featureOn: false, enabled: false));
    expect(find.text(accountStrings.current.restoreFromDrive), findsOneWidget);
  });

  testWidgets('flag off on iPhone with no kept backup offers no restore row', (tester) async {
    await pump(
      tester,
      _Prefs(featureOn: false, enabled: false, target: BackupTarget.icloud),
      platform: TargetPlatform.iOS,
    );
    expect(find.text(accountStrings.current.restoreFromDrive), findsNothing);
  });

  testWidgets('quota full renders the storage-full message, not raw status text', (tester) async {
    final container = await pump(tester, _Prefs());
    container.read(syncStatusProvider.notifier).set(SyncState.quotaFull, message: 'secret-class');
    await tester.pumpAndSettle();

    expect(find.text('Your Google Drive storage is full. Free up space, then back up again.'), findsOneWidget);
    expect(find.textContaining('secret-class'), findsNothing);
  });

  testWidgets('flag off: nothing can be turned on, a kept backup can be restored', (tester) async {
    await pump(tester, _Prefs(featureOn: false, enabled: false, hasKeptBackup: true));
    expect(find.byType(Switch), findsNothing);
    expect(find.text('Your backup in Google Drive is kept'), findsOneWidget);
    expect(find.text('Restore'), findsOneWidget);
  });

  group('restore', () {
    Messages m() => accountStrings.current;

    testWidgets('Restore from backup is offered with the flag on', (tester) async {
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
      tester.view.physicalSize = const Size(390, 1200);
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
    expect(find.text(accountStrings.current.consentDeclinedNote), findsOneWidget);
  });

  testWidgets('no reminder once backup is on', (tester) async {
    await pump(tester, _Prefs(consentDeclined: true));
    expect(find.text(accountStrings.current.consentDeclinedNote), findsNothing);
  });
}
