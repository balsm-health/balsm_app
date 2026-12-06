import 'package:account/account.dart' show accountMessagesOf;
import 'package:app/balsm_app/app_state.dart';
import 'package:app/balsm_app/flags.dart';
import 'package:app/balsm_app/i18n/strings.i69n.dart';
import 'package:app/balsm_app/kit.dart';
import 'package:app/balsm_app/screens/storage_sheet.dart';
import 'package:app/balsm_app/storage_target.dart';
import 'package:app/balsm_app/widgets/data_loc_pill.dart';
import 'package:core/core.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mocktail/mocktail.dart';

import 'support/flag_overrides.dart';

class _Service extends Mock implements BackupService {}

class _Analytics extends NoopAnalyticsLogger {
  final events = <(String, Map<String, Object?>?)>[];
  @override
  void logEvent(String name, {Map<String, Object?>? props, bool key = false}) => events.add((name, props));
}

/// The storage sheet as a patient meets it: the provider cards over the real
/// backup choices, with the backup service mocked at its boundary.
/// Pumps a second of frames. While a backup flow waits on a dialog the sheet
/// shows a spinner, which never lets `pumpAndSettle` finish.
Future<void> frames(WidgetTester tester) async {
  for (var i = 0; i < 10; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

void main() {
  late _Service service;
  late _Analytics analytics;

  setUpAll(() {
    registerFallbackValue(BackupTarget.drive);
  });

  setUp(() {
    service = _Service();
    analytics = _Analytics();
    when(() => service.passwordRequiredFor(any())).thenAnswer(
      (i) => defaultTargetPlatform == TargetPlatform.android || i.positionalArguments.first == BackupTarget.drive,
    );
    when(() => service.isPaused()).thenAnswer((_) async => false);
    when(() => service.setPassword(any())).thenAnswer((_) async {});
    when(() => service.flush(manual: any(named: 'manual'))).thenAnswer((_) async {});
    when(() => service.resume()).thenAnswer((_) async {});
    when(() => service.backUpSeparately()).thenAnswer((_) async {});
    when(() => service.deleteBackup()).thenAnswer((_) async {});
    when(() => service.switchTarget(any(), deleteOld: any(named: 'deleteOld')))
        .thenAnswer((_) async => const TargetSwitch(switched: true));
  });

  PatientAppState stateWith({bool backupFlag = true, bool care = false}) => PatientAppState()
    ..attachFlags(
      flagsWith({
        AppFlags.cloudBackup: backupFlag,
        if (care) ...{AppFlags.sync: true, AppFlags.syncFor(DataCategory.care): true},
      }),
    );

  void useScreen(WidgetTester tester) {
    tester.view.physicalSize = const Size(390, 1400);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });
  }

  Future<ProviderContainer> pumpApp(
    WidgetTester tester,
    PatientAppState state,
    Widget home, {
    TargetPlatform platform = TargetPlatform.android,
  }) async {
    debugDefaultTargetPlatformOverride = platform;
    addTearDown(() => debugDefaultTargetPlatformOverride = null);
    useScreen(tester);
    final container = ProviderContainer(
      retry: noProviderRetry,
      overrides: [
        backupPrefsProvider.overrideWith((_) => state.backup),
        backupServiceProvider.overrideWithValue(service),
        analyticsLoggerProvider.overrideWithValue(analytics),
      ],
    );
    addTearDown(container.dispose);
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: AppScope(state: state, child: MaterialApp(home: home)),
      ),
    );
    return container;
  }

  Future<ProviderContainer> openSheet(
    WidgetTester tester,
    PatientAppState state, {
    TargetPlatform platform = TargetPlatform.android,
  }) async {
    final container = await pumpApp(
      tester,
      state,
      Builder(
        builder: (context) => Scaffold(
          body: Center(child: TextButton(onPressed: () => showStorageSync(context), child: const Text('open'))),
        ),
      ),
      platform: platform,
    );
    await tester.tap(find.text('open'));
    await frames(tester);
    return container;
  }

  StorageStrings st(PatientAppState s) => s.strings.storage;

  group('availability', () {
    test('the device always can; iCloud needs the flag and an iPhone; Drive needs the flag', () {
      final on = flagsWith({AppFlags.cloudBackup: true});
      final off = flagsWith({AppFlags.cloudBackup: false});
      expect(StorageTarget.local.isAvailable(off), isTrue);
      expect(StorageTarget.gdrive.isAvailable(off), isFalse);
      expect(StorageTarget.gdrive.isAvailable(on), isTrue);
      expect(StorageTarget.balsmCloud.isAvailable(on), isFalse, reason: 'no backup adapter yet');
      debugDefaultTargetPlatformOverride = TargetPlatform.android;
      expect(StorageTarget.icloud.isAvailable(on), isFalse);
      debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
      expect(StorageTarget.icloud.isAvailable(on), isTrue);
      expect(StorageTarget.icloud.isAvailable(off), isFalse);
      debugDefaultTargetPlatformOverride = null;
    });

    test('maps to the engine target; the device and Balsm Cloud are not backup targets', () {
      expect(StorageTarget.icloud.toBackupTarget(), BackupTarget.icloud);
      expect(StorageTarget.gdrive.toBackupTarget(), BackupTarget.drive);
      expect(StorageTarget.local.toBackupTarget(), isNull);
      expect(StorageTarget.balsmCloud.toBackupTarget(), isNull);
    });
  });

  group('data location pill', () {
    test('backup off: every category is on this device only', () {
      final s = stateWith();
      for (final c in DataCategory.values.where((c) => c != DataCategory.care)) {
        expect(locSummary(st(s), syncTargetsFor(c, s)), st(s).store_device_only_sum, reason: c.id);
      }
    });

    test('backup on with Drive: meds and records alike read Device + Google Drive', () async {
      final s = stateWith();
      await s.backup.setTarget(BackupTarget.drive);
      await s.backup.setEnabled(true);
      for (final c in [DataCategory.meds, DataCategory.records]) {
        expect(locSummary(st(s), syncTargetsFor(c, s)), st(s).store_device_plus(st(s).store_gdrive), reason: c.id);
      }
    });

    test('a flag turned off after enabling claims no cloud', () async {
      final s = stateWith();
      await s.backup.setEnabled(true);
      s.attachFlags(flagsWith({AppFlags.cloudBackup: false}));
      expect(syncTargetsFor(DataCategory.meds, s), isEmpty);
    });

    testWidgets('its sheet is read-only, says where, and offers Open storage', (tester) async {
      final s = stateWith();
      await s.backup.setTarget(BackupTarget.drive);
      await s.backup.setEnabled(true);
      await pumpApp(
        tester,
        s,
        const Scaffold(body: Center(child: DataLocPill(category: DataCategory.meds))),
      );
      await tester.tap(find.byType(DataLocPill));
      await frames(tester);

      expect(find.text(st(s).store_cat_backed(st(s).store_gdrive)), findsOneWidget);
      expect(find.text(st(s).store_open_storage), findsOneWidget);
      expect(find.byType(PSwitch), findsNothing);
    });

    testWidgets('with backup off the sheet says only on this phone', (tester) async {
      final s = stateWith();
      await pumpApp(
        tester,
        s,
        const Scaffold(body: Center(child: DataLocPill(category: DataCategory.records))),
      );
      await tester.tap(find.byType(DataLocPill));
      await frames(tester);
      expect(find.text(st(s).store_cat_local), findsOneWidget);
    });
  });

  group('provider cards', () {
    testWidgets('Android has no iCloud card; Balsm Cloud is Coming soon and not tappable', (tester) async {
      final s = stateWith();
      await openSheet(tester, s);

      expect(find.text(st(s).store_icloud), findsNothing);
      expect(find.text(st(s).store_gdrive), findsOneWidget);
      expect(find.text(st(s).store_balsm_cloud), findsOneWidget);
      expect(find.text(st(s).store_coming_soon), findsOneWidget);

      await tester.tap(find.text(st(s).store_balsm_cloud));
      await frames(tester);
      expect(find.text('Backup password'), findsNothing);
      expect(s.backup.enabled, isFalse);
      verifyNever(() => service.flush(manual: any(named: 'manual')));
    });

    testWidgets('flag off: only This device, and nothing to connect to', (tester) async {
      final s = stateWith(backupFlag: false);
      await openSheet(tester, s);

      expect(find.text(st(s).store_local), findsOneWidget);
      expect(find.text(st(s).store_gdrive), findsNothing);
      expect(find.text(st(s).store_icloud), findsNothing);
      expect(find.text(st(s).store_balsm_cloud), findsNothing);
      expect(find.text(st(s).store_settings_row), findsNothing);
    });

    testWidgets('flag off with a kept backup: Restore row and no cloud cards', (tester) async {
      final s = stateWith(backupFlag: false);
      s.backup.setHasKeptBackup(true);
      await openSheet(tester, s);

      expect(find.text(st(s).store_kept(st(s).store_gdrive)), findsOneWidget);
      expect(find.text(st(s).store_restore), findsOneWidget);
      expect(find.text(st(s).store_icloud), findsNothing);
    });

    testWidgets('picking Drive on Android asks for a required password; cancelling keeps This device', (tester) async {
      final s = stateWith();
      await openSheet(tester, s);

      await tester.tap(find.text(st(s).store_gdrive));
      await frames(tester);
      expect(find.text('Backup password'), findsOneWidget);
      expect(find.text('Skip'), findsNothing, reason: 'a required password cannot be skipped');

      await tester.tap(find.text('Cancel'));
      await frames(tester);

      expect(s.backup.enabled, isFalse);
      expect(find.text(st(s).store_active_local), findsOneWidget);
      verifyNever(() => service.flush(manual: any(named: 'manual')));
      expect(analytics.events, isEmpty);
    });

    testWidgets('a password turns backup on with Drive, starts a run and logs backup_enabled', (tester) async {
      final s = stateWith();
      await openSheet(tester, s);

      await tester.tap(find.text(st(s).store_gdrive));
      await frames(tester);
      final fields = find.byType(TextFormField);
      await tester.enterText(fields.at(0), 'correct horse');
      await tester.enterText(fields.at(1), 'correct horse');
      await tester.tap(find.text('Save password'));
      await frames(tester);

      expect(s.backup.enabled, isTrue);
      expect(s.backup.target, BackupTarget.drive);
      verify(() => service.setPassword('correct horse')).called(1);
      expect(analytics.events.single.$1, 'backup_enabled');
      expect(analytics.events.single.$2, {'target': 'drive'});
    });

    testWidgets('picking iCloud on iPhone offers an optional password with Skip', (tester) async {
      final s = stateWith();
      await openSheet(tester, s, platform: TargetPlatform.iOS);

      await tester.tap(find.text(st(s).store_icloud));
      await frames(tester);
      expect(find.text('Backup password'), findsOneWidget);
      expect(find.text('Skip'), findsOneWidget);

      await tester.tap(find.text('Skip'));
      await frames(tester);

      expect(s.backup.enabled, isTrue);
      expect(s.backup.target, BackupTarget.icloud);
      verifyNever(() => service.setPassword(any()));
      verify(() => service.flush(manual: true)).called(1);
      expect(analytics.events.single.$1, 'backup_enabled');
      expect(analytics.events.single.$2, {'target': 'icloud'});
    });

    testWidgets('switching iCloud to Drive asks to delete the old backup and moves it', (tester) async {
      final s = stateWith();
      await s.backup.setTarget(BackupTarget.icloud);
      await s.backup.setEnabled(true);
      await s.backup.setPasswordSet(true);
      await openSheet(tester, s, platform: TargetPlatform.iOS);

      await tester.tap(find.text(st(s).store_gdrive));
      await frames(tester);
      expect(find.text('Delete the backup in iCloud?'), findsOneWidget);

      await tester.tap(find.text('Delete'));
      await frames(tester);

      verify(() => service.switchTarget(BackupTarget.drive, deleteOld: true)).called(1);
      expect(s.backup.target, BackupTarget.drive);
    });

    testWidgets('keeping the old backup moves without deleting it', (tester) async {
      final s = stateWith();
      await s.backup.setTarget(BackupTarget.icloud);
      await s.backup.setEnabled(true);
      await s.backup.setPasswordSet(true);
      await openSheet(tester, s, platform: TargetPlatform.iOS);

      await tester.tap(find.text(st(s).store_gdrive));
      await frames(tester);
      await tester.tap(find.text('Keep'));
      await frames(tester);

      verify(() => service.switchTarget(BackupTarget.drive, deleteOld: false)).called(1);
    });

    testWidgets('a switch that did not complete keeps the old target', (tester) async {
      when(() => service.switchTarget(any(), deleteOld: any(named: 'deleteOld')))
          .thenAnswer((_) async => const TargetSwitch());
      final s = stateWith();
      await s.backup.setTarget(BackupTarget.icloud);
      await s.backup.setEnabled(true);
      await s.backup.setPasswordSet(true);
      await openSheet(tester, s, platform: TargetPlatform.iOS);

      await tester.tap(find.text(st(s).store_gdrive));
      await frames(tester);
      await tester.tap(find.text('Keep'));
      await frames(tester);

      expect(s.backup.target, BackupTarget.icloud);
    });

    testWidgets('picking This device while on confirms, stops backup and offers to delete', (tester) async {
      final s = stateWith();
      await s.backup.setTarget(BackupTarget.drive);
      await s.backup.setEnabled(true);
      await openSheet(tester, s);

      await tester.tap(find.text(st(s).store_local));
      await frames(tester);
      expect(find.text('Stop backing up?'), findsOneWidget);
      await tester.tap(find.text('Stop backing up'));
      await frames(tester);
      expect(find.text('Delete the backup in Google Drive?'), findsOneWidget);
      await tester.tap(find.text('Delete'));
      await frames(tester);

      expect(s.backup.enabled, isFalse);
      verify(() => service.deleteBackup()).called(1);
    });

    testWidgets('turning on while paused warns that the backup will be replaced', (tester) async {
      when(() => service.isPaused()).thenAnswer((_) async => true);
      final s = stateWith();
      await openSheet(tester, s);

      await tester.tap(find.text(st(s).store_gdrive));
      await frames(tester);

      expect(find.text('Replace your backup?'), findsOneWidget);
      expect(find.text('Restore'), findsOneWidget);
      expect(find.text('Replace'), findsOneWidget);
      expect(s.backup.enabled, isFalse, reason: 'nothing changes until the user chooses');
    });

    testWidgets('Replace while paused resumes the backup', (tester) async {
      when(() => service.isPaused()).thenAnswer((_) async => true);
      final s = stateWith();
      await openSheet(tester, s);

      await tester.tap(find.text(st(s).store_gdrive));
      await frames(tester);
      await tester.tap(find.text('Replace'));
      await frames(tester);
      final fields = find.byType(TextFormField);
      await tester.enterText(fields.at(0), 'correct horse');
      await tester.enterText(fields.at(1), 'correct horse');
      await tester.tap(find.text('Save password'));
      await frames(tester);

      verify(() => service.resume()).called(1);
    });
  });

  group('password sheet language', () {
    testWidgets('an Arabic app gets the password sheet in Arabic, like the dialogs around it', (tester) async {
      final s = stateWith()..setLang(LanguageCode.ar);
      await openSheet(tester, s);

      await tester.tap(find.text(st(s).store_gdrive));
      await frames(tester);

      final ar = accountMessagesOf('ar');
      expect(find.text(ar.passwordSheetTitle), findsOneWidget);
      expect(find.text(ar.passwordRequiredBody), findsOneWidget);
      expect(find.text('Backup password'), findsNothing);
    });

    testWidgets('the busy view waits until the password sheet is answered', (tester) async {
      final s = stateWith();
      await openSheet(tester, s);

      await tester.tap(find.text(st(s).store_gdrive));
      await frames(tester);

      expect(find.text('Backup password'), findsOneWidget);
      expect(find.text(st(s).store_connecting(st(s).store_gdrive)), findsNothing);
      expect(find.byType(CircularProgressIndicator), findsNothing);
    });
  });

  testWidgets('says so when the old backup was deleted because an erasure was owed', (tester) async {
    when(() => service.switchTarget(any(), deleteOld: any(named: 'deleteOld')))
        .thenAnswer((_) async => const TargetSwitch(switched: true, oldDeleted: true, oldDeletedForErasure: true));
    final s = stateWith();
    await s.backup.setTarget(BackupTarget.icloud);
    await s.backup.setEnabled(true);
    await s.backup.setPasswordSet(true);
    await openSheet(tester, s, platform: TargetPlatform.iOS);

    await tester.tap(find.text(st(s).store_gdrive));
    await frames(tester);
    await tester.tap(find.text('Keep'));
    await frames(tester);

    final m = accountMessagesOf('en');
    expect(find.text(m.erasedOld(m.targetIcloud)), findsOneWidget);
    expect(s.backup.target, BackupTarget.drive);
  });

  group('status on the active card', () {
    final m = accountMessagesOf('en');

    Future<(PatientAppState, ProviderContainer)> onDrive(WidgetTester tester) async {
      final s = stateWith();
      await s.backup.setTarget(BackupTarget.drive);
      await s.backup.setEnabled(true);
      final c = await openSheet(tester, s);
      return (s, c);
    }

    testWidgets('never backed up says so', (tester) async {
      await onDrive(tester);
      expect(find.text(m.statusNever), findsOneWidget);
    });

    testWidgets('a recent backup says when', (tester) async {
      final (s, c) = await onDrive(tester);
      c.read(syncStatusProvider.notifier).set(SyncState.synced, lastSyncedAt: DateTime.now());
      await frames(tester);
      expect(find.text(m.statusSynced(m.agoNow)), findsOneWidget);
    });

    testWidgets('a backup over a week old warns', (tester) async {
      final (s, c) = await onDrive(tester);
      c
          .read(syncStatusProvider.notifier)
          .set(SyncState.synced, lastSyncedAt: DateTime.now().subtract(const Duration(days: 9)));
      await frames(tester);
      expect(find.textContaining('over a week'), findsOneWidget);
    });

    testWidgets('quota full renders the storage-full message', (tester) async {
      final (s, c) = await onDrive(tester);
      c.read(syncStatusProvider.notifier).set(SyncState.quotaFull);
      await frames(tester);
      expect(find.text(m.statusQuotaFull(m.targetDrive)), findsOneWidget);
    });

    testWidgets('an error shows localized copy, never the error class', (tester) async {
      final (s, c) = await onDrive(tester);
      c.read(syncStatusProvider.notifier).set(SyncState.error, message: 'filesystem');
      await frames(tester);
      expect(find.text(m.statusError), findsOneWidget);
      expect(find.textContaining('filesystem'), findsNothing);
    });

    testWidgets('progress shows the files done of total', (tester) async {
      final (s, c) = await onDrive(tester);
      c.read(backupProgressProvider.notifier).state = const BackupProgress(120, 450);
      await frames(tester);
      expect(find.text(m.statusProgress('120', '450')), findsOneWidget);
      expect(find.textContaining('120 of 450'), findsOneWidget);
    });

    testWidgets('low space asks to free up the bytes needed', (tester) async {
      final (s, c) = await onDrive(tester);
      c.read(syncStatusProvider.notifier).set(SyncState.lowSpace, message: '${3 << 30}');
      await frames(tester);
      expect(find.text(m.statusLowSpace('3.0 GB')), findsOneWidget);
    });

    testWidgets('paused says so', (tester) async {
      final (s, c) = await onDrive(tester);
      c.read(syncStatusProvider.notifier).set(SyncState.paused);
      await frames(tester);
      expect(find.text(m.statusPaused), findsOneWidget);
    });

    testWidgets('owned elsewhere offers to back up this phone separately', (tester) async {
      final (s, c) = await onDrive(tester);
      c.read(syncStatusProvider.notifier).set(SyncState.ownedElsewhere, message: 'Pixel 9');
      await frames(tester);
      expect(find.text(m.statusOwnedElsewhere), findsOneWidget);
      expect(find.textContaining('Pixel 9'), findsNothing);

      await tester.tap(find.text(m.backUpSeparately));
      await frames(tester);
      verify(() => service.backUpSeparately()).called(1);
    });
  });

  group('care team', () {
    testWidgets('keeps its own Balsm Cloud switch, which toggles the mirror', (tester) async {
      final s = stateWith(care: true);
      await openSheet(tester, s);
      expect(s.careCloudSync, isTrue);

      expect(find.text(st(s).store_care_cloud_title), findsOneWidget);
      await tester.tap(find.byType(PSwitch));
      await frames(tester);

      expect(s.careCloudSync, isFalse);
      expect(find.text(st(s).store_care_cloud_off), findsOneWidget);
    });

    testWidgets('a device-only account gets no switch', (tester) async {
      final s = stateWith(care: true)..setAccountMode(AccountMode.deviceOnly);
      await openSheet(tester, s);
      expect(find.byType(PSwitch), findsNothing);
    });

    test('the care team shows Balsm Cloud on top of the backup target', () async {
      final s = stateWith(care: true);
      await s.backup.setTarget(BackupTarget.drive);
      await s.backup.setEnabled(true);
      expect(syncTargetsFor(DataCategory.care, s), [StorageTarget.gdrive, StorageTarget.balsmCloud]);
    });
  });

  testWidgets('lays out in Arabic on a phone without overflowing', (tester) async {
    final s = stateWith()..setLang(LanguageCode.ar);
    await openSheet(tester, s);
    expect(find.text(st(s).store_gdrive), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('has a Backup settings row and a slot for the breakdown', (tester) async {
    final s = stateWith();
    await openSheet(tester, s);
    expect(find.text(st(s).store_settings_row), findsOneWidget);
    expect(storageBreakdownSlot(tester.element(find.byType(MaterialApp))), isA<SizedBox>());
  });
}
