import 'dart:async';
import 'dart:io' show SocketException;

import 'package:account/account.dart';
import 'package:core/core.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mocktail/mocktail.dart';

class _Prefs extends BackupPrefs {
  _Prefs({this.enabled = true, this.target = BackupTarget.icloud});

  @override
  bool get featureOn => true;
  @override
  bool enabled;
  @override
  BackupTarget target;
  @override
  bool get cellular => false;
  @override
  bool passwordSet = false;
  @override
  bool get passwordBannerDismissed => false;
  @override
  bool get hasKeptBackup => false;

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
  Future<void> setCellular(bool value) async {}
  @override
  Future<void> setPasswordSet(bool value) async => passwordSet = value;
  @override
  Future<void> dismissPasswordBanner() async {}
}

class _Service extends Mock implements BackupService {
  @override
  Future<bool> keysOwed() async => false;
}

class _Engine extends Mock implements RestoreEngine {}

final TargetPlatformVariant _iOS = TargetPlatformVariant.only(TargetPlatform.iOS);
final DateTime _lastBackup = DateTime.now().subtract(const Duration(days: 1));

/// A device signed out of the backup's cloud account: what its screens say
/// and what they still let the patient do, in English and Arabic.
void main() {
  late _Service service;

  setUpAll(() async {
    registerFallbackValue(BackupTarget.drive);
    await initializeDateFormatting('en');
    await initializeDateFormatting('ar');
  });

  setUp(() {
    service = _Service();
    when(() => service.passwordRequired()).thenAnswer((_) async => false);
    when(() => service.isPaused()).thenAnswer((_) async => false);
    when(() => service.connect(any())).thenAnswer((_) async => true);
    when(() => service.claim()).thenAnswer((_) async {});
    when(() => service.wouldUseMobileData()).thenAnswer((_) async => false);
    when(() => service.runIfOwed()).thenAnswer((_) async {});
    when(() => service.liftPause()).thenAnswer((_) async {});
    when(() => service.flush(manual: any(named: 'manual'))).thenAnswer((_) async {});
    when(() => service.lastBackupBytes()).thenAnswer((_) async => null);
    when(() => service.quota()).thenAnswer((_) async => null);
    when(() => service.keySyncs()).thenAnswer((_) async => true);
    when(() => service.recoveryKeyStatus()).thenAnswer((_) async => (set: false, savedAt: null));
    when(() => service.lastHealthCheck()).thenAnswer((_) async => null);
  });

  for (final (lang, dir) in [('en', TextDirection.ltr), ('ar', TextDirection.rtl)]) {
    group(lang, () {
      late Messages m;

      setUp(() async {
        await accountStrings.loadFor(Locale(lang));
        LocalizationUtil.setLocale(Locale(lang));
        m = accountMessagesOf(lang);
      });

      tearDown(() => LocalizationUtil.setLocale(const Locale('en')));

      Future<ProviderContainer> pump(
        WidgetTester tester,
        _Prefs prefs,
        Widget home, {
        SyncStatus status = const SyncStatus(),
        double scale = 1,
      }) async {
        final engine = _Engine();
        when(engine.incompleteRestore).thenAnswer((_) async => null);
        tester.view.physicalSize = const Size(390, 2600);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.reset);
        final container = ProviderContainer(
          retry: noProviderRetry,
          overrides: [
            backupPrefsProvider.overrideWith((_) => prefs),
            backupServiceProvider.overrideWithValue(service),
            restoreEngineProvider.overrideWithValue(engine),
          ],
        );
        addTearDown(container.dispose);
        container.read(syncStatusProvider.notifier).current = status;
        await tester.pumpWidget(
          UncontrolledProviderScope(
            container: container,
            child: MaterialApp(
              builder: (context, child) => MediaQuery(
                data: MediaQuery.of(context).copyWith(textScaler: TextScaler.linear(scale)),
                child: Directionality(textDirection: dir, child: child!),
              ),
              home: home,
            ),
          ),
        );
        await tester.pumpAndSettle();
        return container;
      }

      Future<void> tapId(WidgetTester tester, String id) async {
        await tester.ensureVisible(find.bySemanticsIdentifier(id));
        await tester.tap(find.bySemanticsIdentifier(id));
        await tester.pumpAndSettle();
      }

      Finder inside(String id, String text) =>
          find.descendant(of: find.bySemanticsIdentifier(id), matching: find.text(text));

      Future<void> expectAccessible(WidgetTester tester) async {
        await expectLater(tester, meetsGuideline(textContrastGuideline));
        await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
        await expectLater(tester, meetsGuideline(iOSTapTargetGuideline));
        await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
      }

      group("the cloud's screen", () {
        const signedOut = SyncStatus(state: SyncState.error, message: 'unavailable');

        for (final cloud in [BackupCloud.icloud, BackupCloud.drive]) {
          testWidgets(
            '${cloud.id}: the header says signed out, never Connected',
            (tester) async {
              await pump(tester, _Prefs(target: cloud.target!), BackupCloudScreen(cloud: cloud), status: signedOut);
              expect(find.text(m.cloudSignedOut), findsOneWidget);
              expect(find.text(m.cloudConnected), findsNothing);
            },
            variant: _iOS,
          );
        }

        testWidgets(
          'offline is still Connected, with Disconnect',
          (tester) async {
            await pump(
              tester,
              _Prefs(),
              const BackupCloudScreen(cloud: BackupCloud.icloud),
              status: SyncStatus(state: SyncState.offline, lastSyncedAt: _lastBackup),
            );
            expect(find.text(m.cloudConnected), findsOneWidget);
            expect(inside('backup.cloudDisconnect', m.cloudDisconnect), findsOneWidget);
          },
          variant: _iOS,
        );

        testWidgets(
          'its button turns backup off, and says nothing was backed up',
          (tester) async {
            final prefs = _Prefs();
            await pump(tester, prefs, const BackupCloudScreen(cloud: BackupCloud.icloud), status: signedOut);
            expect(inside('backup.cloudDisconnect', m.cloudTurnOff), findsOneWidget);
            await tapId(tester, 'backup.cloudDisconnect');
            expect(find.text(m.disconnectLineNothing(m.targetIcloud)), findsOneWidget);
            expect(find.text(m.disconnectLineBackup(m.targetIcloud)), findsNothing);
            await tapId(tester, 'backup.disconnectConfirm');
            expect(prefs.enabled, isFalse);
          },
          variant: _iOS,
        );

        testWidgets(
          'with an earlier backup, turning off says that backup stays',
          (tester) async {
            await pump(
              tester,
              _Prefs(),
              const BackupCloudScreen(cloud: BackupCloud.icloud),
              status: signedOut.copyWith(message: 'unavailable', lastSyncedAt: _lastBackup),
            );
            await tapId(tester, 'backup.cloudDisconnect');
            expect(find.text(m.disconnectLineBackup(m.targetIcloud)), findsOneWidget);
          },
          variant: _iOS,
        );

        testWidgets(
          '"Turn off backup" lower down works too, and offers no delete it cannot do',
          (tester) async {
            final prefs = _Prefs();
            await pump(tester, prefs, const BackupCloudScreen(cloud: BackupCloud.icloud), status: signedOut);
            await tapId(tester, 'backup.stop');
            expect(find.bySemanticsIdentifier('backup.stopDeleteCopy'), findsNothing);
            await tapId(tester, 'backup.disconnectConfirm');
            expect(prefs.enabled, isFalse);
          },
          variant: _iOS,
        );

        testWidgets(
          'is accessible',
          (tester) async {
            final handle = tester.ensureSemantics();
            await pump(tester, _Prefs(), const BackupCloudScreen(cloud: BackupCloud.icloud), status: signedOut);
            await expectAccessible(tester);
            handle.dispose();
          },
          variant: _iOS,
        );

        testWidgets(
          'lays out at 200% text',
          (tester) async {
            await pump(
              tester,
              _Prefs(),
              const BackupCloudScreen(cloud: BackupCloud.icloud),
              status: signedOut,
              scale: 2,
            );
            expect(tester.takeException(), isNull);
          },
          variant: _iOS,
        );
      });

      group('turning backup on', () {
        Widget turnOn(BackupTarget target) => Scaffold(
              body: Consumer(
                builder: (context, ref, _) => TextButton(
                  onPressed: () => unawaited(BackupActions(context, ref, m).turnOn(target)),
                  child: const Text('turn on'),
                ),
              ),
            );

        void signedOutOf(BackupTarget target) => when(() => service.connect(target)).thenAnswer((_) async => false);

        Future<_Prefs> open(WidgetTester tester, BackupTarget target, {double scale = 1}) async {
          final prefs = _Prefs(enabled: false);
          await pump(tester, prefs, turnOn(target), scale: scale);
          await tester.tap(find.text('turn on'));
          await tester.pumpAndSettle();
          return prefs;
        }

        testWidgets(
          'signed out of iCloud: says so, that nothing was backed up and that backup stays off',
          (tester) async {
            signedOutOf(BackupTarget.icloud);
            final prefs = await open(tester, BackupTarget.icloud);
            expect(find.text(m.stIcloudOutTitle), findsOneWidget);
            expect(find.text(m.outIcloudBody), findsOneWidget);
            expect(prefs.enabled, isFalse);
            verifyNever(() => service.flush(manual: any(named: 'manual')));
          },
          variant: _iOS,
        );

        testWidgets(
          'Google Drive not allowed: says so the same way',
          (tester) async {
            signedOutOf(BackupTarget.drive);
            final prefs = await open(tester, BackupTarget.drive);
            expect(find.text(m.outDriveTitle), findsOneWidget);
            expect(find.text(m.outDriveBody), findsOneWidget);
            expect(prefs.enabled, isFalse);
          },
          variant: _iOS,
        );

        testWidgets(
          'Try again while still signed out says so',
          (tester) async {
            signedOutOf(BackupTarget.icloud);
            await open(tester, BackupTarget.icloud);
            await tapId(tester, 'backup.outRetry');
            expect(find.text(m.outIcloudStill), findsOneWidget);
          },
          variant: _iOS,
        );

        testWidgets(
          'Try again once signed in goes on to how it is locked, then turns on',
          (tester) async {
            signedOutOf(BackupTarget.icloud);
            final prefs = await open(tester, BackupTarget.icloud);
            when(() => service.connect(BackupTarget.icloud)).thenAnswer((_) async => true);
            await tapId(tester, 'backup.outRetry');
            expect(find.text(m.protectTitle), findsOneWidget);
            await tapId(tester, 'backup.protectTurnOn');
            expect((prefs.enabled, prefs.target), (true, BackupTarget.icloud));
            verify(() => service.flush(manual: true)).called(1);
          },
          variant: _iOS,
        );

        group('with a password that cannot be saved', () {
          Future<_Prefs> turnOnWithPassword(WidgetTester tester) async {
            when(() => service.connect(BackupTarget.icloud)).thenAnswer((_) async => true);
            when(() => service.setPassword(any())).thenThrow(StateError('not saved'));
            final prefs = await open(tester, BackupTarget.icloud);
            await tapId(tester, 'backup.protectAddPassword');
            await tester.enterText(find.byType(TextField).at(0), 'Invented-password-1');
            await tester.enterText(find.byType(TextField).at(1), 'Invented-password-1');
            await tester.pumpAndSettle();
            await tapId(tester, 'backup.passwordSaved');
            await tapId(tester, 'backup.passwordSave');
            verify(() => service.setPassword('Invented-password-1')).called(1);
            return prefs;
          }

          testWidgets('backup stays off', variant: _iOS, (tester) async {
            expect((await turnOnWithPassword(tester)).enabled, isFalse);
          });

          testWidgets('it says so', variant: _iOS, (tester) async {
            await turnOnWithPassword(tester);
            expect(find.text(m.firstPasswordFailed), findsOneWidget);
          });

          testWidgets('nothing is backed up', variant: _iOS, (tester) async {
            await turnOnWithPassword(tester);
            verifyNever(() => service.flush(manual: any(named: 'manual')));
          });
        });

        testWidgets(
          'the other cloud: asks Google Drive, then turns on there',
          (tester) async {
            signedOutOf(BackupTarget.icloud);
            final prefs = await open(tester, BackupTarget.icloud);
            expect(inside('backup.outUseOther', m.outUse(m.targetDrive)), findsOneWidget);
            await tapId(tester, 'backup.outUseOther');
            verify(() => service.connect(BackupTarget.drive)).called(1);
            await tapId(tester, 'backup.protectTurnOn');
            expect((prefs.enabled, prefs.target), (true, BackupTarget.drive));
          },
          variant: _iOS,
        );

        testWidgets(
          'Not now changes nothing',
          (tester) async {
            signedOutOf(BackupTarget.icloud);
            final prefs = await open(tester, BackupTarget.icloud);
            await tapId(tester, 'backup.outNotNow');
            expect(find.text(m.stIcloudOutTitle), findsNothing);
            expect(prefs.enabled, isFalse);
          },
          variant: _iOS,
        );

        testWidgets(
          'Android has no other cloud to offer',
          (tester) async {
            signedOutOf(BackupTarget.drive);
            await open(tester, BackupTarget.drive);
            expect(find.bySemanticsIdentifier('backup.outUseOther'), findsNothing);
          },
          variant: TargetPlatformVariant.only(TargetPlatform.android),
        );

        testWidgets(
          'moving the backup to an iCloud that is signed out changes nothing, and says why',
          (tester) async {
            signedOutOf(BackupTarget.icloud);
            final prefs = _Prefs(target: BackupTarget.drive);
            await pump(tester, prefs, const BackupCloudScreen(cloud: BackupCloud.icloud));
            await tapId(tester, 'backup.move');
            await tapId(tester, 'backup.moveConfirm');
            expect(find.text(m.outIcloudUnchanged), findsOneWidget);
            expect(prefs.target, BackupTarget.drive);
          },
          variant: _iOS,
        );

        testWidgets(
          'the sheet is accessible, after a failed retry too',
          (tester) async {
            final handle = tester.ensureSemantics();
            signedOutOf(BackupTarget.icloud);
            await open(tester, BackupTarget.icloud);
            await tapId(tester, 'backup.outRetry');
            await expectAccessible(tester);
            handle.dispose();
          },
          variant: _iOS,
        );

        testWidgets(
          'the sheet lays out at 200% text',
          (tester) async {
            signedOutOf(BackupTarget.icloud);
            await open(tester, BackupTarget.icloud, scale: 2);
            expect(tester.takeException(), isNull);
          },
          variant: _iOS,
        );
      });

      group('Backup history', () {
        Future<void> open(
          WidgetTester tester,
          Exception error, {
          BackupTarget target = BackupTarget.icloud,
          DateTime? at,
        }) {
          when(() => service.history()).thenAnswer((_) async => throw error);
          return pump(
            tester,
            _Prefs(target: target),
            const BackupHistoryScreen(),
            status: SyncStatus(lastSyncedAt: at),
          );
        }

        const noAccount = BackupUnavailableException('no account');

        testWidgets(
          'signed out of iCloud, never backed up: says both, not "check your connection"',
          (tester) async {
            await open(tester, noAccount);
            expect(find.textContaining(m.stIcloudOutTitle), findsOneWidget);
            expect(find.textContaining(m.stIcloudOutNeverBody), findsOneWidget);
            expect(find.text(m.historyError), findsNothing);
          },
          variant: _iOS,
        );

        testWidgets(
          'signed out of iCloud with a backup there: out of reach, not gone',
          (tester) async {
            await open(tester, noAccount, at: _lastBackup);
            expect(find.textContaining(m.stIcloudOutBody), findsOneWidget);
          },
          variant: _iOS,
        );

        testWidgets(
          'signed out of Google Drive: offers to sign in, then shows the history',
          (tester) async {
            await open(tester, noAccount, target: BackupTarget.drive, at: _lastBackup);
            expect(find.textContaining(m.stDriveTitle(m.targetDrive)), findsOneWidget);
            when(() => service.history()).thenAnswer((_) async => []);
            await tapId(tester, 'backup.historyConnectDrive');
            expect(find.text(m.historyEmpty), findsOneWidget);
          },
          variant: _iOS,
        );

        for (final (name, error) in [
          ('no connection', const SocketException('offline') as Exception),
          ('a timeout', TimeoutException('slow')),
        ]) {
          testWidgets(
            '$name: check your connection',
            (tester) async {
              await open(tester, error);
              expect(find.text(m.historyError), findsOneWidget);
            },
            variant: _iOS,
          );
        }

        testWidgets(
          'any other failure does not blame the connection',
          (tester) async {
            await open(tester, const FormatException('damaged'));
            expect(find.text(m.historyFailed), findsOneWidget);
          },
          variant: _iOS,
        );

        testWidgets(
          'no backup made yet: says so',
          (tester) async {
            when(() => service.history()).thenAnswer((_) async => []);
            await pump(tester, _Prefs(), const BackupHistoryScreen());
            expect(find.text(m.historyEmpty), findsOneWidget);
          },
          variant: _iOS,
        );

        testWidgets(
          'signed out: is accessible',
          (tester) async {
            final handle = tester.ensureSemantics();
            await open(tester, noAccount);
            await expectAccessible(tester);
            handle.dispose();
          },
          variant: _iOS,
        );
      });

      test('the one-line status says that iCloud is not answering', () {
        const status = SyncStatus(state: SyncState.error, message: 'not_answering');
        expect(backupStatusLine(m, status, targetName: m.targetIcloud), m.statusNotAnswering);
      });

      test('the one-line status names the sign-out, not an unfinished backup', () {
        const status = SyncStatus(state: SyncState.error, message: 'unavailable');
        expect(backupStatusLine(m, status, targetName: m.targetIcloud), m.statusSignedOut(m.targetIcloud));
      });
    });
  }
}
