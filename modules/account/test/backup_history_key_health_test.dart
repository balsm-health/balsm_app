import 'dart:async';
import 'dart:io' show SocketException;
import 'dart:math';

import 'package:account/account.dart';
import 'package:core/core.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mocktail/mocktail.dart';

class _Prefs extends BackupPrefs {
  _Prefs({this.enabled = true, this.target = BackupTarget.drive, this.hasKeptBackup = false});

  @override
  bool featureOn = true;
  @override
  bool enabled;
  @override
  BackupTarget target;
  @override
  bool cellular = false;
  @override
  bool passwordSet = true;
  @override
  bool passwordBannerDismissed = true;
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
  Future<void> dismissPasswordBanner() async {}
}

class _Service extends Mock implements BackupService {
  @override
  Future<bool> keysOwed() async => false;
}

class _Engine extends Mock implements RestoreEngine {}

class _Routes extends NavigatorObserver {
  final names = <String?>[];

  @override
  void didPush(Route<dynamic> route, Route<dynamic>? previousRoute) => names.add(route.settings.name);
}

void main() {
  late _Service service;
  late _Routes routes;
  Messages m() => accountStrings.current;

  // What the fake service reports; each test sets what it needs.
  BackupHealthCheck? storedCheck;
  ({bool set, DateTime? savedAt}) keyStatus = (set: false, savedAt: null);
  bool? keySyncs = true;

  setUpAll(() async {
    registerFallbackValue(BackupTarget.drive);
    await initializeDateFormatting('en');
  });

  setUp(() {
    service = _Service();
    routes = _Routes();
    storedCheck = null;
    keyStatus = (set: false, savedAt: null);
    keySyncs = true;
    when(() => service.passwordRequired())
        .thenAnswer((_) async => defaultTargetPlatform == TargetPlatform.android || keySyncs != true);
    when(() => service.isPaused()).thenAnswer((_) async => false);
    when(() => service.connect(any())).thenAnswer((_) async => true);
    when(() => service.wouldUseMobileData()).thenAnswer((_) async => false);
    when(() => service.runIfOwed()).thenAnswer((_) async {});
    when(() => service.liftPause()).thenAnswer((_) async {});
    when(() => service.flush(manual: any(named: 'manual'))).thenAnswer((_) async {});
    when(() => service.lastBackupBytes()).thenAnswer((_) async => null);
    when(() => service.quota()).thenAnswer((_) async => null);
    when(() => service.deleteBackup()).thenAnswer((_) async {});
    when(() => service.switchTarget(any(), deleteOld: any(named: 'deleteOld')))
        .thenAnswer((_) async => const TargetSwitch(switched: true));
    when(() => service.keySyncs()).thenAnswer((_) async => keySyncs);
    when(() => service.recoveryKeyStatus()).thenAnswer((_) async => keyStatus);
    when(() => service.lastHealthCheck()).thenAnswer((_) async => storedCheck);
    when(() => service.revokeRecoveryKey()).thenAnswer((_) async => keyStatus = (set: false, savedAt: null));
    when(() => service.markRecoveryKeySaved()).thenAnswer((_) async {
      final at = DateTime(2026, 12, 3);
      keyStatus = (set: true, savedAt: at);
      return at;
    });
  });

  Future<ProviderContainer> pump(
    WidgetTester tester,
    _Prefs prefs, {
    TargetPlatform platform = TargetPlatform.android,
    BackupCloudSlots? slots,
    BackupCloud? cloud,
  }) async {
    final engine = _Engine();
    when(engine.incompleteRestore).thenAnswer((_) async => null);
    debugDefaultTargetPlatformOverride = platform;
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
        if (slots != null) backupCloudSlotsProvider.overrideWithValue(slots),
      ],
    );
    addTearDown(container.dispose);
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: MaterialApp(home: const BackupSettingsScreen(), navigatorObservers: [routes]),
      ),
    );
    await tester.pumpAndSettle();
    if (cloud != null) {
      await tester.tap(find.bySemanticsIdentifier('backup.cloud.${cloud.id}'));
      await tester.pumpAndSettle();
    }
    return container;
  }

  Finder id(String id) => find.bySemanticsIdentifier(id);

  Future<void> tapId(WidgetTester tester, String i) async {
    await tester.ensureVisible(id(i));
    await tester.tap(id(i));
    await tester.pumpAndSettle();
  }

  group('health card', () {
    /// This phone has made a backup (the status the app hydrates at launch).
    void backedUp(ProviderContainer c) =>
        c.read(syncStatusProvider.notifier).set(SyncState.synced, lastSyncedAt: DateTime.now());

    testWidgets('never checked: Not checked yet, and Check now records a check', (tester) async {
      when(() => service.checkHealth()).thenAnswer((_) async {
        return storedCheck = BackupHealthCheck(at: DateTime.now(), restorable: true);
      });
      backedUp(await pump(tester, _Prefs(), cloud: BackupCloud.drive));
      await tester.pumpAndSettle();
      expect(id('backup.health'), findsOneWidget);
      expect(find.text(m().healthNeverTitle), findsOneWidget);

      await tapId(tester, 'backup.healthCheck');
      verify(() => service.checkHealth()).called(1);
      expect(find.text(m().healthOkTitle), findsOneWidget);
      expect(find.text(m().healthOkNow), findsOneWidget);
    });

    testWidgets('only on the cloud that holds the backup', (tester) async {
      await pump(tester, _Prefs(), cloud: BackupCloud.balsmCloud);
      expect(id('backup.health'), findsNothing);
    });

    testWidgets('restorable: the date of the last check', (tester) async {
      final at = DateTime(2026, 12, 6, 10);
      storedCheck = BackupHealthCheck(at: at, restorable: true);
      await pump(tester, _Prefs(), cloud: BackupCloud.drive);
      expect(find.text(m().healthOkOn(formatBackupDay(m(), at))), findsOneWidget);
      expect(id('backup.healthCheck'), findsOneWidget);
    });

    testWidgets('while checking: says so, offers no button', (tester) async {
      final done = Completer<BackupHealthCheck?>();
      when(() => service.checkHealth()).thenAnswer((_) => done.future);
      backedUp(await pump(tester, _Prefs(), cloud: BackupCloud.drive));
      await tester.pumpAndSettle();
      await tester.tap(id('backup.healthCheck'));
      await tester.pump();
      expect(find.text(m().healthCheckingTitle), findsOneWidget);
      expect(find.text(m().healthCheckingBody), findsOneWidget);
      expect(id('backup.healthCheck'), findsNothing);
      done.complete(null);
      await tester.pumpAndSettle();
    });

    testWidgets('a problem: Back up now makes a fresh copy, then checks it', (tester) async {
      final at = DateTime(2026, 12, 6, 10);
      storedCheck = BackupHealthCheck(at: at, restorable: false);
      when(() => service.checkHealth()).thenAnswer((_) async {
        return storedCheck = BackupHealthCheck(at: DateTime.now(), restorable: true);
      });
      await pump(tester, _Prefs(), cloud: BackupCloud.drive);
      expect(find.text(m().healthBadTitle), findsOneWidget);
      expect(find.text(m().healthBadBody(formatBackupDay(m(), at))), findsOneWidget);
      expect(id('backup.healthCheck'), findsNothing);

      await tapId(tester, 'backup.healthBackUpNow');
      verify(() => service.flush(manual: true)).called(1);
      verify(() => service.checkHealth()).called(1);
      expect(find.text(m().healthOkTitle), findsOneWidget);
    });

    testWidgets('a check that cannot be made keeps the last result and shows no error class', (tester) async {
      final at = DateTime(2026, 12, 6, 10);
      storedCheck = BackupHealthCheck(at: at, restorable: true);
      when(() => service.checkHealth()).thenThrow(const SocketExceptionLike());
      await pump(tester, _Prefs(), cloud: BackupCloud.drive);
      await tapId(tester, 'backup.healthCheck');
      expect(find.text(m().healthOkTitle), findsOneWidget);
      expect(find.text(m().healthOkOn(formatBackupDay(m(), at))), findsOneWidget);
      expect(find.text(m().healthCouldNotCheck), findsOneWidget);
      expect(find.textContaining('SocketExceptionLike'), findsNothing);
    });
    testWidgets('never backed up: nothing to check yet, and no Check now', (tester) async {
      await pump(tester, _Prefs(), cloud: BackupCloud.drive);
      expect(find.text(m().healthNeverTitle), findsOneWidget);
      expect(find.text(m().healthNothingYet), findsOneWidget);
      expect(id('backup.healthCheck'), findsNothing);
      verifyNever(() => service.checkHealth());
    });

    testWidgets('paused: says why, offers no Check now, even with an earlier result', (tester) async {
      storedCheck = BackupHealthCheck(at: DateTime(2026, 12, 6, 10), restorable: true);
      final c = await pump(tester, _Prefs(), cloud: BackupCloud.drive);
      c.read(syncStatusProvider.notifier).set(SyncState.paused, lastSyncedAt: DateTime.now());
      await tester.pumpAndSettle();
      expect(find.text(m().healthNothingPaused), findsOneWidget);
      expect(find.text(m().healthOkTitle), findsNothing);
      expect(id('backup.healthCheck'), findsNothing);
      expect(id('backup.healthBackUpNow'), findsNothing);
      verifyNever(() => service.checkHealth());
    });

    testWidgets('another phone holds the backup: says why, offers no Check now', (tester) async {
      storedCheck = BackupHealthCheck(at: DateTime(2026, 12, 6, 10), restorable: false);
      final c = await pump(tester, _Prefs(), cloud: BackupCloud.drive);
      c.read(syncStatusProvider.notifier).set(SyncState.ownedElsewhere, lastSyncedAt: DateTime.now());
      await tester.pumpAndSettle();
      expect(find.text(m().healthNothingOther), findsOneWidget);
      expect(find.text(m().healthBadTitle), findsNothing);
      expect(id('backup.healthCheck'), findsNothing);
      expect(id('backup.healthBackUpNow'), findsNothing);
      verifyNever(() => service.checkHealth());
    });

    testWidgets('Check now that finds no backup says so instead of going back silently', (tester) async {
      when(() => service.checkHealth()).thenAnswer((_) async => null);
      backedUp(await pump(tester, _Prefs(), cloud: BackupCloud.drive));
      await tester.pumpAndSettle();
      expect(find.text(m().healthNeverBody), findsOneWidget);

      await tapId(tester, 'backup.healthCheck');
      verify(() => service.checkHealth()).called(1);
      expect(find.text(m().healthNeverTitle), findsOneWidget);
      expect(find.text(m().healthNothingYet), findsOneWidget);
      expect(find.text(m().healthNeverBody), findsNothing);
    });

    testWidgets('Check now that finds no backup under an earlier result says so', (tester) async {
      final at = DateTime(2026, 12, 6, 10);
      storedCheck = BackupHealthCheck(at: at, restorable: true);
      when(() => service.checkHealth()).thenAnswer((_) async => null);
      await pump(tester, _Prefs(), cloud: BackupCloud.drive);
      await tapId(tester, 'backup.healthCheck');
      expect(find.text(m().healthOkOn(formatBackupDay(m(), at))), findsOneWidget);
      expect(find.text(m().healthNothingYet), findsOneWidget);
    });
  });

  group('backup history', () {
    final now = DateTime.now();
    final versions = [
      BackupVersion(generation: 9, sizeBytes: 1620 << 20, latest: true, createdAt: now, deviceModel: 'Phone A'),
      BackupVersion(
        generation: 8,
        sizeBytes: 1612 << 20,
        latest: false,
        createdAt: now.subtract(const Duration(days: 2)),
        deviceModel: 'Phone A',
      ),
      BackupVersion(
        generation: 5,
        sizeBytes: 1500 << 20,
        latest: false,
        createdAt: now.subtract(const Duration(days: 12)),
        beforeRestore: true,
      ),
    ];

    testWidgets('lists the last 7 days, then weekly; Latest is not tappable', (tester) async {
      when(() => service.history()).thenAnswer((_) async => versions);
      await pump(
        tester,
        _Prefs(),
        cloud: BackupCloud.drive,
        slots: BackupCloudSlots(restoreVersion: (_, __, ___) async {}),
      );
      await tapId(tester, 'backup.history');
      expect(find.byType(BackupHistoryScreen), findsOneWidget);
      expect(routes.names, contains('backup/history'));
      expect(find.text(m().historyNote(m().targetDrive)), findsOneWidget);
      double top(Finder f) => tester.getTopLeft(f).dy;
      expect(top(find.text(m().historyDays)), lessThan(top(id('backup.history.version.8'))));
      expect(top(id('backup.history.version.8')), lessThan(top(find.text(m().historyWeekly))));
      expect(top(find.text(m().historyWeekly)), lessThan(top(id('backup.history.version.5'))));
      expect(find.text(m().historyLatest), findsOneWidget);
      expect(find.textContaining('Phone A'), findsNWidgets(2));
      expect(find.textContaining(m().historyBeforeRestore), findsOneWidget);
      expect(find.text(m().historyFooter), findsOneWidget);

      await tapId(tester, 'backup.history.version.9');
      expect(id('backup.historyRestore'), findsNothing);
    });

    testWidgets('an older copy asks first; Continue opens the restore flow for it', (tester) async {
      when(() => service.history()).thenAnswer((_) async => versions);
      final picked = <int>[];
      await pump(
        tester,
        _Prefs(),
        cloud: BackupCloud.drive,
        slots: BackupCloudSlots(restoreVersion: (_, __, v) async => picked.add(v.generation)),
      );
      await tapId(tester, 'backup.history');

      await tapId(tester, 'backup.history.version.8');
      expect(find.text(m().historyRestoreTitle(formatBackupDay(m(), versions[1].createdAt!))), findsOneWidget);
      expect(find.text(m().historyRestoreNote), findsOneWidget);
      await tapId(tester, 'backup.historyCancel');
      expect(picked, isEmpty);

      await tapId(tester, 'backup.history.version.8');
      await tapId(tester, 'backup.historyRestore');
      expect(picked, [8]);
    });

    testWidgets('without the restore flow, copies are listed but cannot be picked', (tester) async {
      when(() => service.history()).thenAnswer((_) async => versions);
      await pump(tester, _Prefs(), cloud: BackupCloud.drive);
      await tapId(tester, 'backup.history');
      await tapId(tester, 'backup.history.version.8');
      expect(id('backup.historyRestore'), findsNothing);
    });

    testWidgets('a history that cannot be read offers Try again', (tester) async {
      when(() => service.history()).thenThrow(const SocketException('offline'));
      await pump(tester, _Prefs(), cloud: BackupCloud.drive);
      await tapId(tester, 'backup.history');
      expect(find.text(m().historyError), findsOneWidget);
      expect(find.textContaining('offline'), findsNothing);

      when(() => service.history()).thenAnswer((_) async => []);
      await tapId(tester, 'backup.historyRetry');
      expect(find.text(m().historyEmpty), findsOneWidget);
    });
  });

  group('automatic backup', () {
    testWidgets('the sheet sets how often backups run', (tester) async {
      final prefs = _Prefs();
      await pump(tester, prefs, cloud: BackupCloud.drive);
      expect(find.text(m().freqDaily), findsOneWidget);
      await tapId(tester, 'backup.frequency');
      for (final f in BackupFrequency.values) {
        expect(id('backup.frequency.${f.name}'), findsOneWidget, reason: f.name);
      }
      expect(find.text(m().freqNote(kWifiToken)), findsOneWidget);
      await tapId(tester, 'backup.frequency.weekly');
      expect(prefs.frequency, BackupFrequency.weekly);
      expect(find.text(m().freqWeekly), findsOneWidget);

      await tapId(tester, 'backup.frequency');
      await tapId(tester, 'backup.frequency.manual');
      expect(prefs.frequency, BackupFrequency.manual);
      expect(find.text(m().freqManual), findsOneWidget);
    });
  });

  group("how it's locked", () {
    testWidgets("Android: the phone's key is on, the password is required and can't be removed", (tester) async {
      await pump(tester, _Prefs(), cloud: BackupCloud.drive);
      expect(find.text(m().secLock), findsOneWidget);
      expect(id('backup.phoneKey'), findsOneWidget);
      expect(find.text(m().phoneKeyOnAndroid), findsOneWidget);
      expect(find.text(m().phoneKeyOn), findsOneWidget);
      expect(id('backup.changePassword'), findsOneWidget);
      expect(id('backup.removePassword'), findsNothing, reason: 'required on Android');
      expect(find.text(m().pwRequiredAndroid), findsOneWidget);
      // The recovery key is optional everywhere.
      expect(id('backup.recoveryKey'), findsOneWidget);
      expect(find.text(m().recoveryKeyOptional), findsOneWidget);
      expect(id('backup.recoveryKeyRemove'), findsNothing);
    });

    testWidgets('Android without a screen lock: the key is Off', (tester) async {
      keySyncs = false;
      await pump(tester, _Prefs(), cloud: BackupCloud.drive);
      expect(find.text(m().phoneKeyOffAndroid), findsOneWidget);
      expect(find.text(m().phoneKeyOff), findsOneWidget);
    });

    testWidgets('iPhone with the key in iCloud Keychain: the password is optional and can be removed', (tester) async {
      await pump(tester, _Prefs(target: BackupTarget.icloud), platform: TargetPlatform.iOS, cloud: BackupCloud.icloud);
      expect(find.text(m().phoneKeyOnIos), findsOneWidget);
      expect(id('backup.removePassword'), findsOneWidget);
      expect(find.text(m().passwordRemoveSub), findsOneWidget);
      expect(find.text(m().pwRequiredIos), findsNothing);
    });

    testWidgets('iPhone + Google Drive, no password: Add a password is optional', (tester) async {
      await pump(
        tester,
        _Prefs()..passwordSet = false,
        platform: TargetPlatform.iOS,
        cloud: BackupCloud.drive,
      );
      expect(id('backup.addPassword'), findsOneWidget);
      expect(find.text(m().passwordAddSub), findsOneWidget);
    });

    testWidgets('iPhone whose key does not sync: Off, and the password is required until it does', (tester) async {
      keySyncs = false;
      await pump(tester, _Prefs(target: BackupTarget.icloud), platform: TargetPlatform.iOS, cloud: BackupCloud.icloud);
      expect(find.text(m().phoneKeyOffIos), findsOneWidget);
      expect(id('backup.removePassword'), findsNothing);
      expect(find.text(m().pwRequiredIos), findsOneWidget);
    });

    testWidgets('unknown whether the key syncs: no key row, and the password counts as required', (tester) async {
      keySyncs = null;
      await pump(tester, _Prefs(target: BackupTarget.icloud), platform: TargetPlatform.iOS, cloud: BackupCloud.icloud);
      expect(id('backup.phoneKey'), findsNothing);
      expect(id('backup.removePassword'), findsNothing);
      expect(id('backup.recoveryKey'), findsOneWidget);
    });

    testWidgets('Remove password asks for the current one; a wrong one changes nothing', (tester) async {
      final prefs = _Prefs(target: BackupTarget.icloud);
      when(() => service.removePassword('wrong-password')).thenThrow(const BackupDecryptException('wrong'));
      when(() => service.removePassword('right-password')).thenAnswer((_) async {});
      await pump(tester, prefs, platform: TargetPlatform.iOS, cloud: BackupCloud.icloud);
      await tapId(tester, 'backup.removePassword');
      expect(find.text(m().rmPwTitle), findsOneWidget);
      expect(find.text(m().rmPwBody), findsOneWidget);
      expect(find.text(m().rmPwCurrent), findsWidgets);

      bool removeEnabled() =>
          tester
              .widget<PButton>(find.descendant(of: id('backup.removePasswordConfirm'), matching: find.byType(PButton)))
              .onTap !=
          null;
      expect(removeEnabled(), isFalse, reason: 'nothing typed yet');

      final field = find.descendant(of: id('backup.removePasswordCurrent'), matching: find.byType(EditableText));
      await tester.enterText(field, 'wrong-password');
      await tester.pumpAndSettle();
      expect(removeEnabled(), isTrue);
      await tapId(tester, 'backup.removePasswordConfirm');
      expect(find.text(m().rmPwWrong), findsOneWidget);
      expect(prefs.passwordSet, isTrue);

      await tester.enterText(field, 'right-password');
      await tester.pumpAndSettle();
      await tapId(tester, 'backup.removePasswordConfirm');
      verify(() => service.removePassword('right-password')).called(1);
      expect(prefs.passwordSet, isFalse);
      expect(find.text(m().rmPwTitle), findsNothing);
    });

    testWidgets('Keep it on Remove password changes nothing', (tester) async {
      final prefs = _Prefs(target: BackupTarget.icloud);
      await pump(tester, prefs, platform: TargetPlatform.iOS, cloud: BackupCloud.icloud);
      await tapId(tester, 'backup.removePassword');
      await tapId(tester, 'backup.removePasswordKeep');
      verifyNever(() => service.removePassword(any()));
      expect(prefs.passwordSet, isTrue);
    });

    testWidgets('a saved recovery key: when, and Remove asks first', (tester) async {
      final at = DateTime(2026, 12, 3);
      keyStatus = (set: true, savedAt: at);
      await pump(tester, _Prefs(), cloud: BackupCloud.drive);
      expect(find.text(m().recoveryKeySaved(formatBackupDay(m(), at))), findsOneWidget);

      await tapId(tester, 'backup.recoveryKeyRemove');
      expect(find.text(m().recoveryKeyRemoveBody), findsOneWidget);
      await tapId(tester, 'backup.recoveryKeyRemoveKeep');
      verifyNever(() => service.revokeRecoveryKey());

      await tapId(tester, 'backup.recoveryKeyRemove');
      await tapId(tester, 'backup.recoveryKeyRemoveConfirm');
      verify(() => service.revokeRecoveryKey()).called(1);
      expect(id('backup.recoveryKeyRemove'), findsNothing);
      expect(find.text(m().recoveryKeyOptional), findsOneWidget);
    });
  });

  group('recovery key screen', () {
    final key = RecoveryKey.generate(Random(7));

    testWidgets('shows six groups, Done waits for the tick, then marks it saved', (tester) async {
      keySyncs = false;
      when(() => service.makeRecoveryKey()).thenAnswer((_) async => NewRecoveryKey(key));
      await pump(tester, _Prefs(), cloud: BackupCloud.drive);
      await tapId(tester, 'backup.recoveryKey');
      expect(find.byType(RecoveryKeyScreen), findsOneWidget);
      expect(routes.names, contains('backup/recovery_key'));
      verify(() => service.makeRecoveryKey()).called(1);
      final lines = [key.groups.take(3).join(' - '), key.groups.skip(3).join(' - ')];
      for (final l in lines) {
        expect(find.text(l), findsOneWidget);
      }
      expect(find.text(m().rkWarn), findsOneWidget);

      await tapId(tester, 'recoveryKey.done');
      verifyNever(() => service.markRecoveryKeySaved());
      expect(find.byType(RecoveryKeyScreen), findsOneWidget);

      await tapId(tester, 'recoveryKey.ack');
      await tapId(tester, 'recoveryKey.done');
      verify(() => service.markRecoveryKeySaved()).called(1);
      expect(find.byType(RecoveryKeyScreen), findsNothing);
      for (final l in lines) {
        expect(find.text(l), findsNothing);
      }
      expect(find.textContaining(key.groups.first), findsNothing);
      expect(find.text(m().recoveryKeySaved(formatBackupDay(m(), DateTime(2026, 12, 3)))), findsOneWidget);
    });

    testWidgets('Copy puts the grouped key on the clipboard and says Copied', (tester) async {
      String? copied;
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
        if (call.method == 'Clipboard.setData') copied = (call.arguments as Map)['text'] as String?;
        return null;
      });
      addTearDown(() => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform, null));
      keySyncs = false;
      when(() => service.makeRecoveryKey()).thenAnswer((_) async => NewRecoveryKey(key));
      await pump(tester, _Prefs(), cloud: BackupCloud.drive);
      await tapId(tester, 'backup.recoveryKey');
      await tapId(tester, 'recoveryKey.copy');
      expect(copied, key.grouped);
      expect(find.text(m().rkCopied), findsOneWidget);
    });

    for (final (name, platform, howTo) in <(String, TargetPlatform, String Function())>[
      ('a screen lock', TargetPlatform.android, () => m().rkScreenLockHowTo),
      ('iCloud Keychain', TargetPlatform.iOS, () => m().rkKeychainHowTo),
    ]) {
      testWidgets('$name instead says where to turn it on', (tester) async {
        final handle = tester.ensureSemantics();
        keySyncs = false;
        when(() => service.makeRecoveryKey()).thenAnswer((_) async => NewRecoveryKey(key));
        await pump(tester, _Prefs(), cloud: BackupCloud.drive, platform: platform);
        await tapId(tester, 'backup.recoveryKey');
        await tapId(tester, 'recoveryKey.instead');
        expect(find.text(howTo()), findsOneWidget);
        await expectLater(tester, meetsGuideline(textContrastGuideline));
        await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
        await expectLater(tester, meetsGuideline(iOSTapTargetGuideline));
        await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
        debugDefaultTargetPlatformOverride = null;
        handle.dispose();
      });
    }

    testWidgets('the screen-lock way out keeps the key on screen and saves nothing', (tester) async {
      keySyncs = false;
      when(() => service.makeRecoveryKey()).thenAnswer((_) async => NewRecoveryKey(key));
      await pump(tester, _Prefs(), cloud: BackupCloud.drive);
      await tapId(tester, 'backup.recoveryKey');
      expect(find.text(m().rkInsteadAndroid), findsOneWidget);
      await tapId(tester, 'recoveryKey.instead');
      await tapId(tester, 'recoveryKey.insteadDone');
      expect(find.byType(RecoveryKeyScreen), findsOneWidget);
      verifyNever(() => service.markRecoveryKeySaved());
    });

    testWidgets('a key that cannot be made offers Try again', (tester) async {
      keySyncs = false;
      when(() => service.makeRecoveryKey()).thenThrow(StateError('offline'));
      await pump(tester, _Prefs(), cloud: BackupCloud.drive);
      await tapId(tester, 'backup.recoveryKey');
      expect(find.text(m().rkError), findsOneWidget);
      expect(id('recoveryKey.done'), findsNothing);

      when(() => service.makeRecoveryKey()).thenAnswer((_) async => NewRecoveryKey(key));
      await tapId(tester, 'recoveryKey.retry');
      expect(find.text(key.groups.take(3).join(' - ')), findsOneWidget);
    });
  });

  group('"Your backup needs a lock" on Storage & sync', () {
    testWidgets('iPhone, the key does not sync and no password: turn on iCloud Keychain or a password', (tester) async {
      keySyncs = false;
      when(() => service.passwordRequired()).thenAnswer((_) async => true);
      await pump(tester, _Prefs(target: BackupTarget.icloud)..passwordSet = false, platform: TargetPlatform.iOS);
      expect(find.text(m().keyCardTitle), findsOneWidget);
      expect(find.text(m().keyCardIos), findsOneWidget);

      await tapId(tester, 'backup.keyCardTurnOn');
      expect(find.text(m().keychainHowTo), findsOneWidget);

      await tapId(tester, 'backup.keyCardPassword');
      expect(find.text(m().passwordRequiredBodyIos), findsOneWidget);
    });

    testWidgets('not shown on Android: the status card asks for the password there', (tester) async {
      keySyncs = false;
      await pump(tester, _Prefs()..passwordSet = false);
      expect(id('backup.keyCardTurnOn'), findsNothing);
    });

    testWidgets('not shown when the key syncs, or once a password is set', (tester) async {
      await pump(tester, _Prefs(target: BackupTarget.icloud)..passwordSet = false, platform: TargetPlatform.iOS);
      expect(id('backup.keyCardTurnOn'), findsNothing);
      keySyncs = false;
      await pump(tester, _Prefs(target: BackupTarget.icloud), platform: TargetPlatform.iOS);
      expect(id('backup.keyCardTurnOn'), findsNothing);
    });

    testWidgets('not shown while backup is off', (tester) async {
      keySyncs = false;
      await pump(
        tester,
        _Prefs(enabled: false, target: BackupTarget.icloud)..passwordSet = false,
        platform: TargetPlatform.iOS,
      );
      expect(id('backup.keyCardTurnOn'), findsNothing);
    });
  });

  group('deleting the cloud copy', () {
    testWidgets('Delete backup: the hub stops offering the kept backup at once', (tester) async {
      final prefs = _Prefs(hasKeptBackup: true);
      await pump(tester, prefs, cloud: BackupCloud.drive);
      await tapId(tester, 'backup.delete');
      await tapId(tester, 'backup.deleteUnderstood');
      await tapId(tester, 'backup.deleteConfirm');
      verify(() => service.deleteBackup()).called(1);
      expect(prefs.hasKeptBackup, isFalse);

      await tester.tap(find.byIcon(Icons.arrow_back));
      await tester.pumpAndSettle();
      expect(find.byType(BackupCloudScreen), findsNothing);
      expect(id('backup.keptRestore'), findsNothing);
    });

    testWidgets('Turn off and delete does the same; keeping the copy keeps it offered', (tester) async {
      final prefs = _Prefs(hasKeptBackup: true);
      await pump(tester, prefs, cloud: BackupCloud.drive);
      await tapId(tester, 'backup.stop');
      await tapId(tester, 'backup.stopDeleteCopy');
      await tapId(tester, 'backup.stopConfirm');
      expect(prefs.hasKeptBackup, isFalse);
      await tester.tap(find.byIcon(Icons.arrow_back));
      await tester.pumpAndSettle();
      expect(id('backup.keptRestore'), findsNothing);
    });

    testWidgets('turning off and keeping the copy still offers it', (tester) async {
      final prefs = _Prefs(hasKeptBackup: true);
      await pump(tester, prefs, cloud: BackupCloud.drive);
      await tapId(tester, 'backup.stop');
      await tapId(tester, 'backup.stopConfirm');
      await tester.tap(find.byIcon(Icons.arrow_back));
      await tester.pumpAndSettle();
      expect(id('backup.keptRestore'), findsOneWidget);
    });
  });

  group('used by another phone', () {
    testWidgets('iPhone: Use another account moves the backup to the other cloud', (tester) async {
      final prefs = _Prefs(target: BackupTarget.icloud);
      final container = await pump(tester, prefs, platform: TargetPlatform.iOS);
      container.read(syncStatusProvider.notifier).set(SyncState.ownedElsewhere);
      await tester.pumpAndSettle();
      expect(find.text(m().useAnotherAccount), findsOneWidget);
      await tapId(tester, 'backup.useAnotherAccount');
      expect(find.text(m().moveTitle(m().targetDrive)), findsOneWidget);
      await tapId(tester, 'backup.moveConfirm');
      verify(() => service.switchTarget(BackupTarget.drive, deleteOld: true)).called(1);
      expect(prefs.target, BackupTarget.drive);
    });

    testWidgets('Android has no other cloud: not offered', (tester) async {
      final container = await pump(tester, _Prefs());
      container.read(syncStatusProvider.notifier).set(SyncState.ownedElsewhere);
      await tester.pumpAndSettle();
      expect(id('backup.backUpSeparately'), findsOneWidget);
      expect(id('backup.useAnotherAccount'), findsNothing);
    });
  });
}

/// A failure whose class name must never reach the screen.
class SocketExceptionLike implements Exception {
  const SocketExceptionLike();
}
