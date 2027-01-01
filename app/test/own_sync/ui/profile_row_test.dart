import 'package:app/balsm_app/own_sync/own_sync.dart';
import 'package:app/balsm_app/widgets/storage_glance_row.dart';
import 'package:core/core.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../support/app_fonts.dart';
import '../support/sync_screen.dart';

/// The backup at a glance, on Profile.
void main() {
  setUpAll(loadSolidFonts);

  SyncStatus ago(Duration since, [SyncState state = SyncState.synced, String? message]) =>
      SyncStatus(state: state, lastSyncedAt: DateTime.now().subtract(since), message: message);

  Future<void> pump(
    WidgetTester tester, {
    SyncStatus? status,
    BackupProgress? progress,
    OwnSync sync = notSetUp,
    BackupTarget? backup = BackupTarget.drive,
    LanguageCode lang = LanguageCode.en,
    double textScale = 1,
    Size size = const Size(390, 800),
    VoidCallback? onTap,
  }) =>
      SyncScreen.pump(
        tester,
        sync,
        backup: backup,
        lang: lang,
        textScale: textScale,
        size: size,
        status: status,
        overrides: [
          backupProgressProvider.overrideWith((_) => progress),
        ],
        home: (_) => Scaffold(body: ListView(children: [StorageGlanceRow(onTap: onTap ?? () {})])),
      );

  for (final (what, status, line) in [
    ('a current backup', ago(const Duration(minutes: 5, seconds: 1)), 'Up to date · 5 min ago'),
    ('one that runs', const SyncStatus(state: SyncState.syncing), 'Backing up…'),
    ('none yet', const SyncStatus(), 'No backup yet'),
    ('one that is late', ago(const Duration(days: 9, hours: 1)), 'No backup for 9 days'),
    ('no internet', const SyncStatus(state: SyncState.offline), 'Waiting for internet'),
    (
      'no Wi-Fi',
      const SyncStatus(state: SyncState.offline, message: BackupService.waitingForWifi),
      'Waiting for Wi-Fi'
    ),
    ('a pause', const SyncStatus(state: SyncState.paused), 'Backup paused'),
    ('a full cloud', const SyncStatus(state: SyncState.quotaFull), 'Cloud is full'),
    ('a password to enter', const SyncStatus(state: SyncState.needsPassword), 'Password needed'),
    ('a full device', const SyncStatus(state: SyncState.lowSpace), 'Device storage is low'),
    ('a failure', const SyncStatus(state: SyncState.error), 'Backup needs attention'),
    ('another device', const SyncStatus(state: SyncState.ownedElsewhere), 'Backup needs attention'),
  ]) {
    testWidgets('says $what', (tester) async {
      await pump(tester, status: status);
      expect(find.text(line), findsOneWidget);
    });
  }

  testWidgets('says how far a backup is', (tester) async {
    await pump(
      tester,
      status: const SyncStatus(state: SyncState.syncing),
      progress: const BackupProgress(3, 4),
    );
    expect(find.text('Backing up… 75%'), findsOneWidget);
  });

  testWidgets('a screen reader hears the cloud, which only an icon shows', (tester) async {
    await pump(tester, status: ago(const Duration(minutes: 5, seconds: 1)));
    expect(
      tester.getSemantics(byId('profile.storage')).label,
      'Storage & cloud, Up to date · 5 min ago, Google Drive',
    );
  });

  group('without a backup', () {
    testWidgets('data is only on this device', (tester) async {
      await pump(tester, backup: null);
      expect(find.text('Only on this device'), findsOneWidget);
    });

    testWidgets('but not when it syncs', (tester) async {
      await pump(tester, backup: null, sync: syncing(careForAll));
      expect(find.text('Not backed up'), findsOneWidget);
    });

    testWidgets('it can be turned on', (tester) async {
      var taps = 0;
      await pump(tester, backup: null, onTap: () => taps++);
      await tester.tap(find.text('Turn on'));
      expect(taps, 1);
    });
  });

  for (final lang in [LanguageCode.en, LanguageCode.ar]) {
    for (final (name, status, backup) in [
      ('up to date', ago(const Duration(hours: 1)), BackupTarget.drive),
      ('late', ago(const Duration(days: 9)), BackupTarget.drive),
      ('full', const SyncStatus(state: SyncState.quotaFull), BackupTarget.drive),
      ('running', const SyncStatus(state: SyncState.syncing), BackupTarget.drive),
      ('off', const SyncStatus(), null),
    ]) {
      for (final guideline in [
        textContrastGuideline,
        androidTapTargetGuideline,
        iOSTapTargetGuideline,
        labeledTapTargetGuideline,
      ]) {
        testWidgets('${lang.value}, $name: ${guideline.description}', (tester) async {
          await pump(tester, status: status, backup: backup, lang: lang);
          await expectLater(tester, meetsGuideline(guideline));
        });
      }

      testWidgets('${lang.value}, $name: fits at the largest text', (tester) async {
        await pump(tester, status: status, backup: backup, lang: lang, textScale: 2, size: const Size(320, 640));
        expect(tester.takeException(), isNull);
      });
    }
  }
}
