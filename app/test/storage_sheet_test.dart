import 'dart:async';

import 'package:account/account.dart' show accountMessagesOf;
import 'package:app/balsm_app/app_state.dart';
import 'package:app/balsm_app/flags.dart';
import 'package:app/balsm_app/i18n/strings.i69n.dart';
import 'package:app/balsm_app/kit.dart';
import 'package:app/balsm_app/screens/storage_sheet.dart';
import 'package:app/balsm_app/storage_target.dart';
import 'package:app/balsm_app/widgets/backup_step.dart' show backupCloudName, backupWhen;
import 'package:app/balsm_app/widgets/data_loc_pill.dart';
import 'package:app/balsm_app/widgets/profiles_data.dart';
import 'package:app/balsm_app/widgets/storage_locations.dart';
import 'package:app/balsm_app/widgets/storage_overview.dart';
import 'package:core/core.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mocktail/mocktail.dart';

import 'support/flag_overrides.dart';

class _Service extends Mock implements BackupService {}

class _Analytics extends NoopAnalyticsLogger {
  final errors = <Object>[];
  @override
  void logError(
    Object error, {
    StackTrace? stackTrace,
    String? message,
    Map<String, Object?>? context,
    bool fatal = false,
  }) =>
      errors.add(error);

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

const _signedOut = SyncStatus(state: SyncState.error, message: 'unavailable');
final DateTime _yesterday = DateTime.now().subtract(const Duration(days: 1));

/// State, whether an earlier backup is in the cloud, then what is said: that
/// the data is in the cloud (or on its way), and the pill.
final List<(String, SyncStatus, bool, DataLoc)> _placesByState = [
  ('idle, never backed up', const SyncStatus(), true, DataLoc.pending),
  ('idle, backed up', SyncStatus(lastSyncedAt: _yesterday), true, DataLoc.backed),
  ('first run', const SyncStatus(state: SyncState.syncing), true, DataLoc.backed),
  ('a later run', SyncStatus(state: SyncState.syncing, lastSyncedAt: _yesterday), true, DataLoc.backed),
  ('synced, no date', const SyncStatus(state: SyncState.synced), true, DataLoc.pending),
  ('synced', SyncStatus(state: SyncState.synced, lastSyncedAt: _yesterday), true, DataLoc.backed),
  ('offline, never backed up', const SyncStatus(state: SyncState.offline), false, DataLoc.pending),
  ('offline', SyncStatus(state: SyncState.offline, lastSyncedAt: _yesterday), true, DataLoc.pending),
  ('error, never backed up', const SyncStatus(state: SyncState.error, message: 'other'), false, DataLoc.pending),
  (
    'error',
    SyncStatus(state: SyncState.error, message: 'other', lastSyncedAt: _yesterday),
    true,
    DataLoc.pending,
  ),
  ('signed out, never backed up', _signedOut, false, DataLoc.phone),
  (
    'signed out',
    SyncStatus(state: SyncState.error, message: 'unavailable', lastSyncedAt: _yesterday),
    false,
    DataLoc.phone,
  ),
  ('cloud full, never backed up', const SyncStatus(state: SyncState.quotaFull), false, DataLoc.pending),
  ('cloud full', SyncStatus(state: SyncState.quotaFull, lastSyncedAt: _yesterday), true, DataLoc.pending),
  ('password needed, never backed up', const SyncStatus(state: SyncState.needsPassword), false, DataLoc.pending),
  ('password needed', SyncStatus(state: SyncState.needsPassword, lastSyncedAt: _yesterday), true, DataLoc.pending),
  ('low space, never backed up', const SyncStatus(state: SyncState.lowSpace), false, DataLoc.pending),
  ('low space', SyncStatus(state: SyncState.lowSpace, lastSyncedAt: _yesterday), true, DataLoc.pending),
  ('paused, never backed up', const SyncStatus(state: SyncState.paused), false, DataLoc.phone),
  ('paused', SyncStatus(state: SyncState.paused, lastSyncedAt: _yesterday), false, DataLoc.phone),
  ('another device, never backed up', const SyncStatus(state: SyncState.ownedElsewhere), false, DataLoc.phone),
  ('another device', SyncStatus(state: SyncState.ownedElsewhere, lastSyncedAt: _yesterday), false, DataLoc.phone),
];

void main() {
  late _Service service;
  late _Analytics analytics;

  /// What the breakdown reads; unset, the sheet has no breakdown (as when the
  /// phone cannot be measured).
  StorageUsage? usage;
  int? backupBytes;
  CloudQuota? quota;

  setUpAll(() {
    registerFallbackValue(BackupTarget.drive);
  });

  setUp(() {
    service = _Service();
    BackupTelemetry.resetForTest();
    analytics = _Analytics();
    usage = null;
    backupBytes = null;
    quota = null;
    when(() => service.lastBackupBytes()).thenAnswer((_) async => backupBytes);
    when(() => service.quota()).thenAnswer((_) async => quota);
    when(() => service.passwordRequired()).thenAnswer((_) async => defaultTargetPlatform == TargetPlatform.android);
    when(() => service.isPaused()).thenAnswer((_) async => false);
    when(() => service.connect(any())).thenAnswer((_) async => true);
    when(() => service.setPassword(any())).thenAnswer((_) async {});
    when(() => service.claim()).thenAnswer((_) async {});
    when(() => service.wouldUseMobileData()).thenAnswer((_) async => false);
    when(() => service.runIfOwed()).thenAnswer((_) async {});
    when(() => service.flush(manual: any(named: 'manual'))).thenAnswer((_) async {});
    when(() => service.liftPause()).thenAnswer((_) async {});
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
        if (usage != null) storageUsageProvider.overrideWith((_) async => usage!),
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
  final m = accountMessagesOf('en');

  /// Taps a cloud's Connect.
  Future<void> connect(WidgetTester tester, StorageTarget t) async {
    await tester.tap(find.bySemanticsIdentifier('storage.connect.${t.id}'));
    await frames(tester);
  }

  /// Types a password twice, ticks that it is saved, and saves it.
  Future<void> savePassword(WidgetTester tester, String password) async {
    final fields = find.byType(TextField);
    await tester.enterText(fields.at(0), password);
    await tester.enterText(fields.at(1), password);
    await tester.tap(find.bySemanticsIdentifier('backup.passwordSaved'));
    await frames(tester);
    await tester.tap(find.bySemanticsIdentifier('backup.passwordSave'));
    await frames(tester);
  }

  group('a backup in both clouds', () {
    Future<PatientAppState> bothOn() async {
      final s = stateWith();
      await s.backup.setTarget(BackupTarget.icloud);
      await s.backup.setEnabled(true);
      await s.backup.setSecond(BackupTarget.drive);
      return s;
    }

    Future<PatientAppState> openWhere(WidgetTester tester, SyncStatus second) async {
      final s = await bothOn();
      final c = await pumpApp(
        tester,
        s,
        const Scaffold(body: Center(child: DataLocPill(category: DataCategory.meds))),
        platform: TargetPlatform.iOS,
      );
      c.read(syncStatusProvider.notifier).set(SyncState.synced, lastSyncedAt: DateTime.now());
      c.read(secondBackupStatusProvider.notifier).current = second;
      await frames(tester);
      await tester.tap(find.byType(DataLocPill));
      await frames(tester);
      return s;
    }

    for (final (name, status, says) in <(String, SyncStatus, String Function(StorageStrings))>[
      ('current', SyncStatus(state: SyncState.synced, lastSyncedAt: _yesterday), (st) => st.store_backed_here),
      ('not made yet', const SyncStatus(), (st) => st.store_pending_here),
      ('signed out', _signedOut, (st) => st.store_stopped_here),
    ]) {
      testWidgets("Where it's stored says how the second one stands: $name", (tester) async {
        final s = await openWhere(tester, status);
        final row = tester.getSemantics(find.bySemanticsIdentifier('storage.in.gdrive'));
        expect(row.label, '${st(s).store_gdrive}, ${says(st(s))}');
        debugDefaultTargetPlatformOverride = null;
      });
    }

    testWidgets("Where it's stored: no Connect on the second one", (tester) async {
      await openWhere(tester, const SyncStatus());
      expect(find.bySemanticsIdentifier('storage.in.gdrive.connect'), findsNothing);
      debugDefaultTargetPlatformOverride = null;
    });

    testWidgets('the storage sheet names the second cloud in its own status', (tester) async {
      final c = await openSheet(tester, await bothOn(), platform: TargetPlatform.iOS);
      c.read(secondBackupStatusProvider.notifier).current = _signedOut;
      await frames(tester);
      expect(find.text(m.statusSignedOut(m.targetDrive)), findsOneWidget);
      debugDefaultTargetPlatformOverride = null;
    });
  });

  testWidgets('Connecting is announced', (tester) async {
    final handle = tester.ensureSemantics();
    final mobileData = Completer<bool>();
    when(() => service.wouldUseMobileData()).thenAnswer((_) => mobileData.future);
    final s = stateWith();
    await openSheet(tester, s, platform: TargetPlatform.iOS);
    await connect(tester, StorageTarget.icloud);
    await tester.tap(find.bySemanticsIdentifier('backup.protectTurnOn'));
    await frames(tester);
    expect(
      tester.getSemantics(find.text(st(s).store_connecting(st(s).store_icloud))),
      isSemantics(isLiveRegion: true),
    );
    mobileData.complete(false);
    await frames(tester);
    debugDefaultTargetPlatformOverride = null;
    handle.dispose();
  });

  testWidgets('Connect is spoken with its cloud', (tester) async {
    final handle = tester.ensureSemantics();
    final s = stateWith();
    await openSheet(tester, s);
    expect(
      tester.getSemantics(find.bySemanticsIdentifier('storage.connect.gdrive')),
      isSemantics(label: '${st(s).store_connect} ${st(s).store_gdrive}', isButton: true, hasTapAction: true),
    );
    debugDefaultTargetPlatformOverride = null;
    handle.dispose();
  });

  test('with backup not offered nothing says it is off', () {
    expect(notBackedUpLine(stateWith(backupFlag: false), const SyncStatus()), isNull);
  });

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
        expect(locSummary(st(s), syncTargetsFor(c, s, const SyncStatus())), st(s).store_device_only_sum, reason: c.id);
      }
    });

    test('backup on with Drive: meds and records alike read Device + Google Drive', () async {
      final s = stateWith();
      await s.backup.setTarget(BackupTarget.drive);
      await s.backup.setEnabled(true);
      for (final c in const <DataScope>[DataCategory.meds, DataGroup.records]) {
        expect(
          locSummary(st(s), syncTargetsFor(c, s, const SyncStatus())),
          st(s).store_device_plus(st(s).store_gdrive),
          reason: c.id,
        );
      }
    });

    test('a flag turned off after enabling claims no cloud', () async {
      final s = stateWith();
      await s.backup.setEnabled(true);
      s.attachFlags(flagsWith({AppFlags.cloudBackup: false}));
      expect(syncTargetsFor(DataCategory.meds, s, const SyncStatus()), isEmpty);
    });

    testWidgets('the pill says Backed up while the last backup is current; its sheet says when', (tester) async {
      final s = stateWith();
      await s.backup.setTarget(BackupTarget.drive);
      await s.backup.setEnabled(true);
      final c = await pumpApp(
        tester,
        s,
        const Scaffold(body: Center(child: DataLocPill(category: DataGroup.records))),
      );
      final at = DateTime.now();
      c.read(syncStatusProvider.notifier).set(SyncState.synced, lastSyncedAt: at);
      await frames(tester);
      expect(find.bySemanticsLabel(st(s).loc_a11y(st(s).loc_backed)), findsOneWidget);

      await tester.tap(find.byType(DataLocPill));
      await frames(tester);
      expect(find.text(st(s).store_where), findsOneWidget);
      expect(find.text(st(s).store_this_device), findsOneWidget);
      expect(find.bySemanticsIdentifier('storage.in.gdrive'), findsOneWidget);
      expect(find.textContaining(st(s).store_backed_when(backupWhen(s, at))), findsOneWidget);
      expect(find.text(st(s).store_backed_here), findsOneWidget);
      expect(find.bySemanticsIdentifier('storage.in.backUpNow'), findsOneWidget);
      expect(find.byType(PSwitch), findsNothing);
    });

    Future<PatientAppState> openWhere(WidgetTester tester, {required bool on, bool ar = false}) async {
      final s = stateWith()..lang = [LanguageCode.en, LanguageCode.ar][ar ? 1 : 0];
      await s.backup.setTarget(BackupTarget.icloud);
      await s.backup.setEnabled(on);
      final c = await pumpApp(
        tester,
        s,
        const Scaffold(body: Center(child: DataLocPill(category: DataCategory.meds, compact: true))),
        platform: TargetPlatform.iOS,
      );
      c.read(syncStatusProvider.notifier).set(SyncState.synced, lastSyncedAt: DateTime.now());
      await frames(tester);
      await tester.tap(find.byType(DataLocPill));
      await frames(tester);
      return s;
    }

    Future<void> expectAccessible(WidgetTester tester) async {
      await expectLater(tester, meetsGuideline(textContrastGuideline));
      await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
      await expectLater(tester, meetsGuideline(iOSTapTargetGuideline));
      await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
    }

    testWidgets("Where it's stored names each place and its state as one node", (tester) async {
      final handle = tester.ensureSemantics();
      final s = await openWhere(tester, on: true);
      final labels = tester.semantics.simulatedAccessibilityTraversal().map((n) => n.label).toList();
      expect(
        labels,
        containsAllInOrder([
          '${st(s).store_this_device}, ${st(s).store_this_device_sub}',
          '${st(s).store_icloud}, ${st(s).store_backed_here}',
          '${st(s).store_gdrive}, ${st(s).store_not_connected}',
          '${st(s).store_connect} ${st(s).store_gdrive}',
          '${st(s).store_balsm_cloud}, ${st(s).store_coming_soon}',
        ]),
      );
      debugDefaultTargetPlatformOverride = null;
      handle.dispose();
    });

    testWidgets("Where it's stored: Back up now runs a backup", (tester) async {
      await openWhere(tester, on: true);
      await tester.tap(find.bySemanticsIdentifier('storage.in.backUpNow'));
      await frames(tester);
      verify(() => service.flush(manual: true)).called(1);
      debugDefaultTargetPlatformOverride = null;
    });

    testWidgets("Where it's stored: Back up now is in Arabic in the Arabic app", (tester) async {
      await openWhere(tester, on: true, ar: true);
      expect(find.text('نسخ احتياطي الآن'), findsOneWidget);
      debugDefaultTargetPlatformOverride = null;
    });

    testWidgets("Where it's stored: Balsm Cloud is greyed out", (tester) async {
      final s = await openWhere(tester, on: true);
      expect(tester.widget<Text>(find.text(st(s).store_balsm_cloud)).style?.color, AppColors.textHint);
      debugDefaultTargetPlatformOverride = null;
    });

    testWidgets("Where it's stored: Balsm Cloud is spoken as unavailable", (tester) async {
      final handle = tester.ensureSemantics();
      await openWhere(tester, on: true);
      expect(
        tester.getSemantics(find.bySemanticsIdentifier('storage.in.balsm-cloud')),
        isSemantics(hasEnabledState: true, isEnabled: false),
      );
      debugDefaultTargetPlatformOverride = null;
      handle.dispose();
    });

    testWidgets("Where it's stored: no Back up now while backup is off", (tester) async {
      await openWhere(tester, on: false);
      expect(find.bySemanticsIdentifier('storage.in.backUpNow'), findsNothing);
      debugDefaultTargetPlatformOverride = null;
    });

    testWidgets("Where it's stored is accessible: backed up", (tester) async {
      final handle = tester.ensureSemantics();
      await openWhere(tester, on: true);
      await expectAccessible(tester);
      debugDefaultTargetPlatformOverride = null;
      handle.dispose();
    });

    testWidgets("Where it's stored is accessible: backup off", (tester) async {
      final handle = tester.ensureSemantics();
      await openWhere(tester, on: false);
      await expectAccessible(tester);
      debugDefaultTargetPlatformOverride = null;
      handle.dispose();
    });

    testWidgets("Where it's stored is accessible: Arabic", (tester) async {
      final handle = tester.ensureSemantics();
      await openWhere(tester, on: true, ar: true);
      await expectAccessible(tester);
      debugDefaultTargetPlatformOverride = null;
      handle.dispose();
    });

    testWidgets('backup on but not yet current: In the next backup', (tester) async {
      final s = stateWith();
      await s.backup.setTarget(BackupTarget.drive);
      await s.backup.setEnabled(true);
      await pumpApp(
        tester,
        s,
        const Scaffold(body: Center(child: DataLocPill(category: DataGroup.records))),
      );
      expect(find.text(st(s).loc_pending), findsOneWidget);
      await tester.tap(find.byType(DataLocPill));
      await frames(tester);
      expect(find.text(st(s).store_pending_here), findsOneWidget);
    });

    test('paused: every category is on this device only, the care team too', () async {
      final s = stateWith(care: true);
      await s.backup.setTarget(BackupTarget.icloud);
      await s.backup.setEnabled(true);
      const paused = SyncStatus(state: SyncState.paused);
      for (final c in DataCategory.values.where((c) => c != DataCategory.care)) {
        expect(locSummary(st(s), syncTargetsFor(c, s, paused)), st(s).store_device_only_sum, reason: c.id);
      }
      expect(syncTargetsFor(DataCategory.care, s, paused), isEmpty);
    });

    testWidgets('paused: Only on this phone, and the sheet says backups are paused', (tester) async {
      final s = stateWith();
      await s.backup.setTarget(BackupTarget.icloud);
      await s.backup.setEnabled(true);
      final c = await pumpApp(
        tester,
        s,
        const Scaffold(body: Center(child: DataLocPill(category: DataCategory.meds))),
        platform: TargetPlatform.iOS,
      );
      // An older copy's date may be known; it is not this phone's backup.
      c.read(syncStatusProvider.notifier).set(SyncState.paused, lastSyncedAt: DateTime.now());
      await frames(tester);
      expect(find.text(st(s).loc_phone), findsOneWidget);
      expect(find.text(st(s).loc_pending), findsNothing);
      await tester.tap(find.byType(DataLocPill));
      await frames(tester);
      expect(find.text(st(s).loc_paused_sub), findsOneWidget);
      expect(find.text(st(s).store_pending_here), findsNothing);
    });

    test('another phone holds the backup: every category is on this device only', () async {
      final s = stateWith(care: true);
      await s.backup.setTarget(BackupTarget.drive);
      await s.backup.setEnabled(true);
      const other = SyncStatus(state: SyncState.ownedElsewhere, message: 'Pixel 9');
      for (final c in DataCategory.values.where((c) => c != DataCategory.care)) {
        expect(locSummary(st(s), syncTargetsFor(c, s, other)), st(s).store_device_only_sum, reason: c.id);
      }
      expect(syncTargetsFor(DataCategory.care, s, other), isEmpty);
    });

    testWidgets('another phone holds the backup: Only on this phone, and the sheet says why', (tester) async {
      final s = stateWith();
      await s.backup.setTarget(BackupTarget.drive);
      await s.backup.setEnabled(true);
      final c = await pumpApp(
        tester,
        s,
        const Scaffold(body: Center(child: DataLocPill(category: DataCategory.meds))),
      );
      c.read(syncStatusProvider.notifier).set(SyncState.ownedElsewhere, lastSyncedAt: DateTime.now());
      await frames(tester);
      expect(find.text(st(s).loc_phone), findsOneWidget);
      expect(find.text(st(s).loc_backed), findsNothing);
      await tester.tap(find.byType(DataLocPill));
      await frames(tester);
      expect(find.text(st(s).loc_other_sub), findsOneWidget);
      expect(find.text(st(s).loc_paused_sub), findsNothing);
    });

    testWidgets('another phone holds the backup: a category sheet says only on this phone', (tester) async {
      final s = stateWith();
      await s.backup.setTarget(BackupTarget.drive);
      await s.backup.setEnabled(true);
      final c = await pumpApp(
        tester,
        s,
        Builder(
          builder: (context) => Scaffold(
            body: Center(
              child: TextButton(
                onPressed: () => showCategoryStorage(context, s, DataCategory.meds),
                child: const Text('open'),
              ),
            ),
          ),
        ),
      );
      c.read(syncStatusProvider.notifier).set(SyncState.ownedElsewhere, lastSyncedAt: DateTime.now());
      await tester.tap(find.text('open'));
      await frames(tester);
      expect(find.text(st(s).store_stopped_here), findsOneWidget);
      expect(find.text(st(s).store_device_only_sum), findsOneWidget);
      expect(find.text(st(s).store_backed_here), findsNothing);
    });

    // One decision for every state, with and without an earlier backup: which
    // places "The list of kinds" names, and what the pill says.
    for (final (name, status, inCloud, loc) in _placesByState) {
      test('$name: the cloud is named: $inCloud; the pill: ${loc.name}', () async {
        final s = stateWith();
        await s.backup.setTarget(BackupTarget.icloud);
        await s.backup.setEnabled(true);
        expect(syncTargetsFor(DataCategory.meds, s, status).contains(StorageTarget.icloud), inCloud);
        expect(dataLocFor(s, status), loc);
      });
    }

    test('every sync state is decided, both ways', () {
      final decided = _placesByState.map((p) => (p.$2.state, p.$2.lastSyncedAt != null)).toSet();
      expect(decided, SyncState.values.expand((s) => [(s, true), (s, false)]).toSet());
    });

    test('signed out: the care team is on this device only', () async {
      final s = stateWith(care: true);
      await s.backup.setTarget(BackupTarget.icloud);
      await s.backup.setEnabled(true);
      expect(syncTargetsFor(DataCategory.care, s, _signedOut), isEmpty);
    });

    for (final (lang, target) in [
      (LanguageCode.en, BackupTarget.icloud),
      (LanguageCode.en, BackupTarget.drive),
      (LanguageCode.ar, BackupTarget.icloud),
      (LanguageCode.ar, BackupTarget.drive),
    ]) {
      group('signed out of ${target.name}, ${lang.name}', () {
        Future<(PatientAppState, ProviderContainer)> open(WidgetTester tester, SyncStatus status, Widget home) async {
          final s = stateWith()..setLang(lang);
          await s.backup.setTarget(target);
          await s.backup.setEnabled(true);
          final c = await pumpApp(tester, s, home, platform: TargetPlatform.iOS);
          c.read(syncStatusProvider.notifier).current = status;
          await frames(tester);
          return (s, c);
        }

        const pill = Scaffold(body: Center(child: DataLocPill(category: DataCategory.meds)));
        final list = Builder(
          builder: (context) => Scaffold(
            body: SingleChildScrollView(child: DataKindList(s: AppScope.of(context))),
          ),
        );

        testWidgets('The list of kinds names no cloud for any category', (tester) async {
          final (s, _) = await open(tester, _signedOut, list);
          expect(find.text(st(s).store_device_only_sum), findsNWidgets(DataCategory.values.length));
          expect(find.text(st(s).store_device_plus(backupCloudName(s, target))), findsNothing);
        });

        testWidgets("a category's sheet says why it is only here", (tester) async {
          final (s, _) = await open(tester, _signedOut, list);
          await tester.tap(find.bySemanticsIdentifier('storage.category.meds'));
          await frames(tester);
          expect(find.text(st(s).loc_signedout_sub(backupCloudName(s, target))), findsOneWidget);
          expect(find.text(st(s).store_pending_here), findsNothing);
        });

        testWidgets('the pill says only on this device, and its sheet says why', (tester) async {
          final (s, _) = await open(tester, _signedOut, pill);
          expect(find.text(st(s).loc_phone), findsOneWidget);
          await tester.tap(find.byType(DataLocPill));
          await frames(tester);
          expect(find.text(st(s).loc_signedout_sub(backupCloudName(s, target))), findsOneWidget);
        });

        testWidgets('with an earlier backup, the sheet says it stays in the account', (tester) async {
          final at = DateTime.now().subtract(const Duration(days: 1));
          final (s, _) = await open(tester, _signedOut.copyWith(message: 'unavailable', lastSyncedAt: at), pill);
          await tester.tap(find.byType(DataLocPill));
          await frames(tester);
          expect(
            find.text(st(s).loc_signedout_kept_sub(backupCloudName(s, target), backupWhen(s, at))),
            findsOneWidget,
          );
        });
      });
    }

    testWidgets('with backup off: Only on this phone, and the sheet says it goes with a lost phone', (tester) async {
      final s = stateWith();
      await pumpApp(
        tester,
        s,
        const Scaffold(body: Center(child: DataLocPill(category: DataGroup.records))),
      );
      expect(find.text(st(s).loc_phone), findsOneWidget);
      await tester.tap(find.byType(DataLocPill));
      await frames(tester);
      expect(find.text(st(s).loc_off_sub), findsOneWidget);
    });

    testWidgets('compact: the icon alone, the words only in its label', (tester) async {
      final semantics = tester.ensureSemantics();
      final s = stateWith();
      await pumpApp(
        tester,
        s,
        const Scaffold(body: Center(child: DataLocPill(category: DataCategory.meds, compact: true))),
      );
      expect(find.text(st(s).loc_phone), findsNothing);
      expect(find.bySemanticsLabel(st(s).loc_a11y(st(s).loc_phone)), findsOneWidget);
      semantics.dispose();
    });

    testWidgets("a row of The list of kinds still opens that category's sheet", (tester) async {
      final s = stateWith();
      await s.backup.setTarget(BackupTarget.drive);
      await s.backup.setEnabled(true);
      final c = await pumpApp(
        tester,
        s,
        Builder(
          builder: (context) => Scaffold(
            body: Center(
              child: TextButton(
                onPressed: () => showCategoryStorage(context, s, DataCategory.meds),
                child: const Text('open'),
              ),
            ),
          ),
        ),
      );
      c.read(syncStatusProvider.notifier).set(SyncState.synced, lastSyncedAt: DateTime.now());
      await tester.tap(find.text('open'));
      await frames(tester);
      expect(find.text(st(s).store_backed_here), findsOneWidget);
      expect(find.bySemanticsIdentifier('storage.in.backUpNow'), findsOneWidget);
    });
  });

  group('cloud accounts', () {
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

      expect(find.text(st(s).store_device_only_sum), findsWidgets, reason: 'every category is on this phone only');
      expect(find.text(st(s).store_accounts.toUpperCase()), findsNothing);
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

      await connect(tester, StorageTarget.gdrive);
      expect(find.text(m.passwordSheetTitle), findsOneWidget);
      expect(find.text(m.passwordSkip), findsNothing, reason: 'a required password cannot be skipped');

      await tester.tap(find.bySemanticsIdentifier('backup.passwordCancel'));
      await frames(tester);

      expect(s.backup.enabled, isFalse);
      expect(find.bySemanticsIdentifier('storage.connect.gdrive'), findsOneWidget, reason: 'still not connected');
      verifyNever(() => service.flush(manual: any(named: 'manual')));
      expect(analytics.events, isEmpty);
    });

    testWidgets('a password turns backup on with Drive, starts a run and logs backup_enabled', (tester) async {
      final s = stateWith();
      await openSheet(tester, s);

      await connect(tester, StorageTarget.gdrive);
      // Save waits for the "I've saved my password" tick.
      final fields = find.byType(TextField);
      await tester.enterText(fields.at(0), 'correct horse');
      await tester.enterText(fields.at(1), 'correct horse');
      await tester.tap(find.bySemanticsIdentifier('backup.passwordSave'));
      await frames(tester);
      expect(s.backup.enabled, isFalse, reason: 'not saved without the tick');
      await tester.tap(find.bySemanticsIdentifier('backup.passwordSaved'));
      await frames(tester);
      await tester.tap(find.bySemanticsIdentifier('backup.passwordSave'));
      await frames(tester);

      expect(s.backup.enabled, isTrue);
      expect(s.backup.target, BackupTarget.drive);
      verify(() => service.setPassword('correct horse')).called(1);
      expect(analytics.events.single.$1, 'backup_enabled');
      expect(analytics.events.single.$2, {'target': 'drive'});
    });

    testWidgets("picking iCloud on iPhone locks it with the phone's key, password optional", (tester) async {
      final s = stateWith();
      await openSheet(tester, s, platform: TargetPlatform.iOS);

      await connect(tester, StorageTarget.icloud);
      expect(find.text(m.protectTitle), findsOneWidget);
      expect(find.bySemanticsIdentifier('backup.protectAddPassword'), findsOneWidget);

      await tester.tap(find.bySemanticsIdentifier('backup.protectTurnOn'));
      await frames(tester);

      expect(s.backup.enabled, isTrue);
      expect(s.backup.target, BackupTarget.icloud);
      verifyNever(() => service.setPassword(any()));
      verify(() => service.flush(manual: true)).called(1);
      expect(analytics.events.single.$1, 'backup_enabled');
      expect(analytics.events.single.$2, {'target': 'icloud'});
    });

    testWidgets('moving iCloud to Drive asks first, then moves and deletes the old backup', (tester) async {
      final s = stateWith();
      await s.backup.setTarget(BackupTarget.icloud);
      await s.backup.setEnabled(true);
      await s.backup.setPasswordSet(true);
      await openSheet(tester, s, platform: TargetPlatform.iOS);

      await connect(tester, StorageTarget.gdrive);
      expect(find.text(m.moveTitle(m.targetDrive)), findsOneWidget);

      await tester.tap(find.bySemanticsIdentifier('backup.moveConfirm'));
      await frames(tester);

      verify(() => service.switchTarget(BackupTarget.drive, deleteOld: true)).called(1);
      expect(s.backup.target, BackupTarget.drive);
    });

    testWidgets('one place at a time: there is no keeping the old backup', (tester) async {
      final s = stateWith();
      await s.backup.setTarget(BackupTarget.icloud);
      await s.backup.setEnabled(true);
      await s.backup.setPasswordSet(true);
      await openSheet(tester, s, platform: TargetPlatform.iOS);

      await connect(tester, StorageTarget.gdrive);
      expect(find.bySemanticsIdentifier('backup.moveKeepOld'), findsNothing);
      expect(find.bySemanticsIdentifier('backup.moveConfirm'), findsOneWidget);
    });

    testWidgets('a switch that did not complete keeps the old target', (tester) async {
      when(() => service.switchTarget(any(), deleteOld: any(named: 'deleteOld')))
          .thenAnswer((_) async => const TargetSwitch());
      final s = stateWith();
      await s.backup.setTarget(BackupTarget.icloud);
      await s.backup.setEnabled(true);
      await s.backup.setPasswordSet(true);
      await openSheet(tester, s, platform: TargetPlatform.iOS);

      await connect(tester, StorageTarget.gdrive);
      await tester.tap(find.bySemanticsIdentifier('backup.moveConfirm'));
      await frames(tester);

      expect(s.backup.target, BackupTarget.icloud);
    });

    testWidgets('Disconnect asks what happens to the copy, then stops backup and deletes it when chosen',
        (tester) async {
      final s = stateWith();
      await s.backup.setTarget(BackupTarget.drive);
      await s.backup.setEnabled(true);
      await openSheet(tester, s);

      await tester.tap(find.bySemanticsIdentifier('storage.disconnect'));
      await frames(tester);
      expect(find.text(m.stopTitle), findsOneWidget);
      expect(find.text(m.turnOffKeep(m.targetDrive)), findsOneWidget);
      await tester.tap(find.bySemanticsIdentifier('backup.stopDeleteCopy'));
      await frames(tester);
      expect(find.text(m.turnOffDeleteConfirm), findsOneWidget);
      await tester.tap(find.bySemanticsIdentifier('backup.stopConfirm'));
      await frames(tester);

      expect(s.backup.enabled, isFalse);
      verify(() => service.deleteBackup()).called(1);
    });

    group('telemetry', () {
      Future<void> move(WidgetTester tester) async {
        final s = stateWith();
        await s.backup.setTarget(BackupTarget.icloud);
        await s.backup.setEnabled(true);
        await s.backup.setPasswordSet(true);
        await openSheet(tester, s, platform: TargetPlatform.iOS);
        await connect(tester, StorageTarget.gdrive);
        await tester.tap(find.bySemanticsIdentifier('backup.moveConfirm'));
        await frames(tester);
      }

      Future<void> stopAndDelete(WidgetTester tester) async {
        final s = stateWith();
        await s.backup.setTarget(BackupTarget.drive);
        await s.backup.setEnabled(true);
        await openSheet(tester, s);
        await tester.tap(find.bySemanticsIdentifier('storage.disconnect'));
        await frames(tester);
        await tester.tap(find.bySemanticsIdentifier('backup.stopDeleteCopy'));
        await frames(tester);
        await tester.tap(find.bySemanticsIdentifier('backup.stopConfirm'));
        await frames(tester);
      }

      testWidgets('a completed move names the new cloud', (tester) async {
        await move(tester);
        expect(analytics.events.single.$1, 'backup_cloud_switched');
        expect(analytics.events.single.$2, {'target': 'drive'});
      });

      testWidgets('a move that throws is an error', (tester) async {
        when(() => service.switchTarget(any(), deleteOld: any(named: 'deleteOld')))
            .thenThrow(StateError('fake-private-text'));
        await move(tester);
        expect('${analytics.errors.single}', 'BackupFailure(switch, other, StateError)');
      });

      testWidgets('turning off says how', (tester) async {
        await stopAndDelete(tester);
        expect(analytics.events.single.$1, 'backup_disabled');
        expect(analytics.events.single.$2, {'target': 'drive', 'action': 'delete'});
      });

      testWidgets('a delete that fails is an error', (tester) async {
        when(() => service.deleteBackup()).thenThrow(StateError('fake-private-text'));
        await stopAndDelete(tester);
        expect('${analytics.errors.single}', 'BackupFailure(erase, other, StateError)');
      });

      testWidgets('a delete without a connection is not an error', (tester) async {
        when(() => service.deleteBackup()).thenThrow(const BackupUnavailableException('fake-private-text'));
        await stopAndDelete(tester);
        expect(analytics.errors, isEmpty);
      });
    });

    testWidgets('turning on while paused warns that the backup will be replaced', (tester) async {
      when(() => service.isPaused()).thenAnswer((_) async => true);
      final s = stateWith();
      await openSheet(tester, s);

      await connect(tester, StorageTarget.gdrive);

      expect(find.text(m.replaceTitle), findsOneWidget);
      expect(find.bySemanticsIdentifier('backup.replaceRestore'), findsOneWidget);
      expect(find.bySemanticsIdentifier('backup.replaceConfirm'), findsOneWidget);
      expect(s.backup.enabled, isFalse, reason: 'nothing changes until the user chooses');
    });

    testWidgets('Replace while paused resumes the backup', (tester) async {
      when(() => service.isPaused()).thenAnswer((_) async => true);
      final s = stateWith();
      await openSheet(tester, s);

      await connect(tester, StorageTarget.gdrive);
      await tester.tap(find.bySemanticsIdentifier('backup.replaceConfirm'));
      await frames(tester);
      await savePassword(tester, 'correct horse');

      verify(() => service.liftPause()).called(1);
    });
  });

  group('password sheet language', () {
    testWidgets('an Arabic app gets the password sheet in Arabic, like the dialogs around it', (tester) async {
      final s = stateWith()..setLang(LanguageCode.ar);
      await openSheet(tester, s);

      await connect(tester, StorageTarget.gdrive);

      final ar = accountMessagesOf('ar');
      expect(find.text(ar.passwordSheetTitle), findsOneWidget);
      expect(find.text(ar.passwordRequiredBody), findsOneWidget);
      expect(find.text(m.passwordSheetTitle), findsNothing);
    });

    testWidgets('the busy view waits until the password sheet is answered', (tester) async {
      final s = stateWith();
      await openSheet(tester, s);

      await connect(tester, StorageTarget.gdrive);

      expect(find.text(m.passwordSheetTitle), findsOneWidget);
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

    await connect(tester, StorageTarget.gdrive);
    await tester.tap(find.bySemanticsIdentifier('backup.moveConfirm'));
    await frames(tester);

    expect(find.text(m.erasedOld(m.targetIcloud)), findsOneWidget);
    expect(s.backup.target, BackupTarget.drive);
  });

  group('status on the active card', () {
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

    testWidgets('owned elsewhere asks, then backs this phone up separately', (tester) async {
      final (s, c) = await onDrive(tester);
      c.read(syncStatusProvider.notifier).set(SyncState.ownedElsewhere, message: 'Pixel 9');
      await frames(tester);
      expect(find.text(m.statusOwnedElsewhere), findsOneWidget);
      expect(find.textContaining('Pixel 9'), findsNothing);

      await tester.tap(find.text(m.backUpSeparately));
      await frames(tester);
      expect(find.text(m.takeTitle), findsOneWidget);
      verifyNever(() => service.backUpSeparately());
      await tester.tap(find.bySemanticsIdentifier('backup.takeConfirm'));
      await frames(tester);
      verify(() => service.backUpSeparately()).called(1);
    });

    testWidgets('Google Drive refusing the run offers to connect it, then backs up', (tester) async {
      final (s, c) = await onDrive(tester);
      expect(find.text(m.connectDrive), findsNothing);
      c.read(syncStatusProvider.notifier).set(SyncState.error, message: 'unavailable');
      await frames(tester);

      await tester.tap(find.text(m.connectDrive));
      await frames(tester);
      verify(() => service.connect(BackupTarget.drive)).called(1);
      verify(() => service.flush(manual: true)).called(1);
    });
  });

  group('care team', () {
    testWidgets('has no Balsm Cloud switch, even with the sync flags on', (tester) async {
      await openSheet(tester, stateWith(care: true));
      expect(find.byType(PSwitch), findsNothing);
    });

    testWidgets('a device-only account gets no switch', (tester) async {
      final s = stateWith(care: true)..setAccountMode(AccountMode.deviceOnly);
      await openSheet(tester, s);
      expect(find.byType(PSwitch), findsNothing);
    });

    test('the care team goes to the backup target, and not to Balsm Cloud', () async {
      final s = stateWith(care: true);
      await s.backup.setTarget(BackupTarget.drive);
      await s.backup.setEnabled(true);
      expect(
        syncTargetsFor(DataCategory.care, s, const SyncStatus()),
        [StorageTarget.gdrive],
      );
    });
  });

  testWidgets('lays out in Arabic on a phone without overflowing', (tester) async {
    final s = stateWith()..setLang(LanguageCode.ar);
    await openSheet(tester, s);
    expect(find.text(st(s).store_gdrive), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('has a Backup settings row', (tester) async {
    final s = stateWith();
    await openSheet(tester, s);
    expect(find.text(st(s).store_settings_row), findsOneWidget);
  });

  group('storage overview', () {
    const kb = 1024;
    const mb = 1024 * kb;
    const gb = 1024 * mb;

    StorageUsage measured(Map<UsageCategory, int> some) =>
        StorageUsage({for (final c in UsageCategory.values) c: some[c] ?? 0});

    Future<void> backedUp(PatientAppState s, BackupTarget target) async {
      await s.backup.setTarget(target);
      await s.backup.setEnabled(true);
    }

    testWidgets('space on this phone: only the kinds with data, largest first, under the total', (tester) async {
      usage = measured({
        UsageCategory.labTests: 3 * mb,
        UsageCategory.checkInPhotos: (12.4 * mb).round(),
        UsageCategory.healthData: 900 * kb,
      });
      final s = stateWith();
      await openSheet(tester, s);
      final t = st(s);

      expect(find.text(t.ov_phone.toUpperCase()), findsOneWidget);
      expect(find.text(t.ov_used_by_balsm), findsOneWidget);
      expect(find.text('16.3 MB'), findsOneWidget, reason: 'the total');
      expect(find.text('12.4 MB'), findsOneWidget);
      expect(find.text('3.0 MB'), findsOneWidget);
      expect(find.text('900.0 KB'), findsOneWidget);
      expect(find.text(t.usage_scans), findsNothing, reason: 'zero-byte rows are hidden');
      expect(find.text(t.usage_other), findsNothing);
      final photos = tester.getTopLeft(find.text(t.usage_checkin)).dy;
      // "Lab tests" is a kind of data in the list below too.
      final labRow = find.descendant(of: find.byType(StorageOverview), matching: find.text(t.usage_lab));
      final labs = tester.getTopLeft(labRow).dy;
      final health = tester.getTopLeft(find.text(t.usage_health)).dy;
      expect(photos, lessThan(labs));
      expect(labs, lessThan(health));
    });

    testWidgets('the category meter draws each kind as an 8-high segment, never a blank gap', (tester) async {
      usage = measured({UsageCategory.labTests: 3 * mb, UsageCategory.healthData: 900 * kb});
      final s = stateWith();
      await openSheet(tester, s);

      final segments = find.byWidgetPredicate(
        (w) => w is ColoredBox && (w.color == AppColors.hueBlue || w.color == AppColors.ink500),
      );
      expect(segments, findsNWidgets(2));
      for (final e in segments.evaluate()) {
        final size = tester.getSize(find.byWidget(e.widget));
        expect(size.height, 8, reason: 'a childless ColoredBox in a loose Row was 0 tall');
        expect(size.width, greaterThan(0));
      }
    });

    testWidgets('gigabytes read in GB', (tester) async {
      usage = measured({UsageCategory.other: (1.5 * gb).round()});
      final s = stateWith();
      await openSheet(tester, s);
      expect(find.text('1.5 GB'), findsWidgets);
    });

    testWidgets('with backup off there is no cloud part and no quota', (tester) async {
      usage = measured({UsageCategory.scans: mb});
      backupBytes = 5 * mb;
      final s = stateWith();
      await openSheet(tester, s);
      expect(find.text(st(s).ov_backup_caption), findsNothing);
      expect(find.text(st(s).ov_in(st(s).store_gdrive).toUpperCase()), findsNothing);
      verifyNever(() => service.quota());
    });

    testWidgets('Google Drive: the backup, then the real quota split into backup, other and free', (tester) async {
      usage = measured({UsageCategory.scans: mb});
      backupBytes = (2.5 * mb).round();
      quota = const CloudQuota(usedBytes: 3 * gb, limitBytes: 15 * gb);
      final s = stateWith();
      await backedUp(s, BackupTarget.drive);
      await openSheet(tester, s);
      final t = st(s);

      expect(find.text(t.ov_in(t.store_gdrive).toUpperCase()), findsOneWidget);
      expect(find.text(t.ov_backup_caption), findsOneWidget);
      expect(find.text('2.5 MB'), findsOneWidget, reason: "the backup's own size");
      expect(find.text(t.ov_quota_of(t.store_gdrive, '3.0', '15 GB')), findsOneWidget);
      expect(find.text(t.ov_legend_backup('2.5 MB')), findsOneWidget);
      expect(find.text(t.ov_legend_other), findsOneWidget);
      expect(find.text(t.ov_legend_free('12.0 GB')), findsOneWidget);
      expect(find.text(t.ov_from_google), findsOneWidget);
      expect(find.textContaining(RegExp('(^|[^0-9.])5 GB')), findsNothing, reason: 'never a fixed allowance');
    });

    testWidgets('an unlimited Drive account says only what is used, with no free share', (tester) async {
      usage = measured({UsageCategory.scans: mb});
      backupBytes = mb;
      quota = const CloudQuota(usedBytes: 3 * gb);
      final s = stateWith();
      await backedUp(s, BackupTarget.drive);
      await openSheet(tester, s);
      final t = st(s);
      expect(find.text(t.ov_quota_used(t.store_gdrive, '3.0 GB')), findsOneWidget);
      expect(find.textContaining(t.ov_legend_free('').trim()), findsNothing);
    });

    testWidgets('iCloud: the backup size and a note, never a quota number', (tester) async {
      usage = measured({UsageCategory.scans: mb});
      backupBytes = 2 * mb;
      final s = stateWith();
      await backedUp(s, BackupTarget.icloud);
      await openSheet(tester, s, platform: TargetPlatform.iOS);
      final t = st(s);
      expect(find.text('2.0 MB'), findsOneWidget);
      expect(find.text(t.ov_icloud_note), findsOneWidget);
      expect(find.text(t.ov_from_google), findsNothing);
      expect(find.textContaining(' GB'), findsNothing);
    });

    testWidgets('the backup card says when the last backup ran, in a full date', (tester) async {
      usage = measured({UsageCategory.scans: mb});
      backupBytes = mb;
      final s = stateWith();
      await backedUp(s, BackupTarget.icloud);
      final c = await openSheet(tester, s, platform: TargetPlatform.iOS);
      final at = DateTime(2026, 11, 29, 23, 40);
      c.read(syncStatusProvider.notifier).set(SyncState.synced, lastSyncedAt: at);
      await frames(tester);
      expect(find.textContaining('Nov 29, 2026'), findsOneWidget);
    });

    testWidgets('no backup yet: the phone only', (tester) async {
      usage = measured({UsageCategory.scans: mb});
      final s = stateWith();
      await backedUp(s, BackupTarget.drive);
      await openSheet(tester, s);
      expect(find.text(st(s).ov_used_by_balsm), findsOneWidget);
      expect(find.text(st(s).ov_backup_caption), findsNothing);
    });

    testWidgets('a figure that cannot be read hides itself, never errors', (tester) async {
      usage = measured({UsageCategory.scans: mb});
      when(() => service.lastBackupBytes()).thenThrow(StateError('boom'));
      final s = stateWith();
      await backedUp(s, BackupTarget.drive);
      await openSheet(tester, s);
      expect(find.text(st(s).ov_used_by_balsm), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('lays out in Arabic with Arabic units and Western digits, as the design', (tester) async {
      usage = measured({UsageCategory.checkInPhotos: (12.4 * mb).round(), UsageCategory.scans: 2 * mb});
      final s = stateWith()..setLang(LanguageCode.ar);
      await openSheet(tester, s);
      final t = st(s);
      expect(find.text(t.usage_checkin), findsOneWidget);
      expect(find.text(t.ov_phone), findsOneWidget, reason: 'Arabic eyebrows are not upper-cased');
      expect(find.text('12.4 م.ب'), findsOneWidget);
      expect(find.text('14.4 م.ب'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('The list of kinds: every category, and its own sheet on tap', (tester) async {
      final s = stateWith();
      await backedUp(s, BackupTarget.drive);
      final c = await openSheet(tester, s);
      c.read(syncStatusProvider.notifier).set(SyncState.synced, lastSyncedAt: DateTime.now());
      await frames(tester);
      for (final c in DataCategory.values) {
        expect(find.bySemanticsIdentifier('storage.category.${c.id}'), findsOneWidget, reason: c.id);
      }
      await tester.ensureVisible(find.bySemanticsIdentifier('storage.category.meds'));
      await tester.tap(find.bySemanticsIdentifier('storage.category.meds'));
      await frames(tester);
      expect(find.text(st(s).store_backed_here), findsOneWidget);
    });

    testWidgets('before the first backup a category goes in the next one; it is not "Backed up" yet', (tester) async {
      final s = stateWith();
      await backedUp(s, BackupTarget.drive);
      await openSheet(tester, s);
      await tester.ensureVisible(find.bySemanticsIdentifier('storage.category.meds'));
      await tester.tap(find.bySemanticsIdentifier('storage.category.meds'));
      await frames(tester);
      expect(find.text(st(s).store_pending_here), findsOneWidget);
      expect(find.text(st(s).store_backed_here), findsNothing);
    });

    testWidgets('paused: The list of kinds claims no cloud for any category', (tester) async {
      final s = stateWith();
      await backedUp(s, BackupTarget.drive);
      final c = await openSheet(tester, s);
      c.read(syncStatusProvider.notifier).set(SyncState.paused);
      await frames(tester);
      final t = st(s);
      for (final cat in DataCategory.values) {
        final row = find.bySemanticsIdentifier('storage.category.${cat.id}');
        expect(
          find.descendant(of: row, matching: find.text(t.store_device_only_sum)),
          findsOneWidget,
          reason: cat.id,
        );
      }
      expect(find.text(t.store_device_plus(t.store_gdrive)), findsNothing);
      await tester.ensureVisible(find.bySemanticsIdentifier('storage.category.meds'));
      await tester.tap(find.bySemanticsIdentifier('storage.category.meds'));
      await frames(tester);
      expect(find.text(t.store_stopped_here), findsOneWidget);
      expect(find.text(t.store_backed_here), findsNothing);
    });

    testWidgets('fills the Storage & sync screen slot with the Profiles and data row and the phone part',
        (tester) async {
      usage = measured({UsageCategory.scans: mb});
      backupBytes = 2 * mb;
      final s = stateWith();
      await backedUp(s, BackupTarget.drive);
      await pumpApp(tester, s, const Scaffold(body: SingleChildScrollView(child: StorageSyncSection())));
      await frames(tester);
      final t = st(s);
      expect(find.text(t.ov_phone), findsOneWidget, reason: 'a settings section header, not an eyebrow');
      expect(find.text(t.sync_what), findsOneWidget);
      expect(find.bySemanticsIdentifier('storage.profilesData'), findsOneWidget);
      expect(find.bySemanticsIdentifier('storage.category.meds'), findsNothing, reason: 'the kinds are in the sheet');
      expect(find.text(t.ov_in(t.store_gdrive)), findsNothing, reason: "the cloud's part is on its own screen");
      expect(find.text(t.ov_backup_caption), findsNothing);
      expect(find.bySemanticsIdentifier('storage.connect.gdrive'), findsNothing, reason: 'clouds are rows there');
      expect(find.text(t.store_accounts), findsNothing);
    });

    testWidgets("a cloud's screen gets its own part only: the backup and Drive's real quota", (tester) async {
      usage = measured({UsageCategory.scans: mb});
      backupBytes = 2 * mb;
      quota = const CloudQuota(usedBytes: 3 * gb, limitBytes: 15 * gb);
      final s = stateWith();
      await backedUp(s, BackupTarget.drive);
      await pumpApp(tester, s, const Scaffold(body: SingleChildScrollView(child: StorageCloudSpace())));
      await frames(tester);
      final t = st(s);
      expect(find.text(t.ov_in(t.store_gdrive)), findsOneWidget);
      expect(find.text(t.ov_backup_caption), findsOneWidget);
      expect(find.text(t.ov_quota_of(t.store_gdrive, '3.0', '15 GB')), findsOneWidget);
      expect(find.text(t.ov_phone), findsNothing);
      expect(find.text(t.ov_used_by_balsm), findsNothing);
    });

    testWidgets("iCloud's screen: the backup's size and the note, no numbers from a quota", (tester) async {
      backupBytes = 2 * mb;
      final s = stateWith();
      await backedUp(s, BackupTarget.icloud);
      await pumpApp(
        tester,
        s,
        const Scaffold(body: SingleChildScrollView(child: StorageCloudSpace())),
        platform: TargetPlatform.iOS,
      );
      await frames(tester);
      expect(find.text(st(s).ov_icloud_note), findsOneWidget);
      expect(find.textContaining(' GB'), findsNothing);
    });

    test('sizes: KB under a megabyte, MB under a gigabyte, else GB', () {
      final t = PatientAppState().strings.storage;
      expect(formatBytes(t, 0), '0.0 KB');
      expect(formatBytes(t, 1536), '1.5 KB');
      expect(formatBytes(t, mb - 1), '1.0 MB');
      expect(formatBytes(t, mb), '1.0 MB');
      expect(formatBytes(t, gb - 1), '1.0 GB');
      expect(formatBytes(t, gb), '1.0 GB');
    });
  });
}
