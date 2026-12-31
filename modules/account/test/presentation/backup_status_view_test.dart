import 'dart:ui' show Locale;

import 'package:account/account.dart';
import 'package:core/core.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';

void main() {
  late Messages en;
  late Messages ar;
  final now = DateTime(2026, 12, 6, 18);

  setUpAll(() async {
    await initializeDateFormatting('en');
    await initializeDateFormatting('ar');
    await accountStrings.loadFor(const Locale('ar'));
    en = accountMessagesOf('en');
    ar = accountMessagesOf('ar');
  });

  BackupStatusView view(
    SyncState state, {
    Messages? m,
    bool enabled = true,
    BackupTarget target = BackupTarget.drive,
    DateTime? last,
    String? message,
    BackupProgress? progress,
    int? bytes,
    CloudQuota? quota,
    bool canShowSpace = false,
  }) =>
      backupStatusView(
        m ?? en,
        enabled: enabled,
        status: SyncStatus(state: state, lastSyncedAt: last, message: message),
        target: target,
        progress: progress,
        backupBytes: bytes,
        quota: quota,
        canShowSpace: canShowSpace,
        now: now,
      );

  group("every sync state maps to the design's card", () {
    test('backup off, whatever the last state, offers to turn it on', () {
      final v = view(SyncState.synced, enabled: false, last: now);
      expect(v.kind, 'off');
      expect(v.action, BackupStatusAction.turnOn);
    });

    test('a run with a known size shows its share', () {
      final v = view(SyncState.syncing, progress: const BackupProgress(31, 50));
      expect(v.kind, 'running');
      expect(v.running, isTrue);
      expect(v.progress, closeTo(0.62, 0.001));
      expect(v.title, en.stRunningPct('62'));
      expect(v.action, isNull);
    });

    test('a run without a size: indeterminate', () {
      final v = view(SyncState.syncing);
      expect((v.kind, v.progress, v.running), ('running', null, true));
    });

    test('synced recently: up to date, with the size when known', () {
      final v = view(SyncState.synced, last: now.subtract(const Duration(hours: 2)), bytes: 340 << 20);
      expect(v.kind, 'ok');
      expect(v.tone, BackupTone.ok);
      expect(v.body, contains('340 MB'));
      expect(v.body, contains(en.targetDrive));
      expect(v.action, isNull, reason: 'Back up now sits under the card');
    });

    test('never backed up: Back up now on the card', () {
      final v = view(SyncState.idle);
      expect((v.kind, v.action), ('never', BackupStatusAction.backUpNow));
    });

    test('over a week old: stale with the day count', () {
      final v = view(SyncState.synced, last: now.subtract(const Duration(days: 9)));
      expect(v.kind, 'stale');
      expect(v.tone, BackupTone.warn);
      expect(v.title, en.stStaleTitleFew('9'));
      expect(
        v.body,
        en.stStaleBody(
          en.targetDrive,
          formatBackupDay(en, now.subtract(const Duration(days: 9)), now: now),
          kWifiToken,
        ),
      );
      expect(v.body, contains('Nov 27'));
      expect(v.action, BackupStatusAction.backUpNow);
    });

    test('stale in Arabic: the day in Arabic with Western digits', () {
      final v = view(SyncState.synced, m: ar, last: now.subtract(const Duration(days: 9)));
      expect(v.body, contains('27'));
      expect(v.body, contains('نوفمبر'));
      expect(v.body, isNot(contains('٢٧')));
    });

    test('offline: can be tried again', () {
      final v = view(SyncState.offline);
      expect((v.kind, v.action), ('offline', BackupStatusAction.backUpNow));
    });

    test('an error offers Back up now; Drive refusing offers Connect', () {
      expect(view(SyncState.error, message: 'platform').action, BackupStatusAction.backUpNow);
      final drive = view(SyncState.error, message: 'unavailable');
      expect((drive.kind, drive.action), ('drive', BackupStatusAction.connectDrive));
      expect(drive.title, en.stDriveTitle(en.targetDrive));
      expect(drive.actionLabel, en.signInGoogle);
      expect(view(SyncState.error, message: 'platform', target: BackupTarget.icloud).kind, 'error');
    });

    test('iCloud with no account, never backed up: signed out, nothing there yet, Try again', () {
      final v = view(SyncState.error, message: 'unavailable', target: BackupTarget.icloud);
      expect((v.kind, v.tone, v.action), ('signedout', BackupTone.warn, BackupStatusAction.backUpNow));
      expect(v.title, en.stIcloudOutTitle);
      expect(v.body, en.stIcloudOutNeverBody);
      expect(v.actionLabel, en.tryAgain);
    });

    test('iCloud with no account, backed up before: that backup is out of reach, not gone', () {
      final v = view(
        SyncState.error,
        message: 'unavailable',
        target: BackupTarget.icloud,
        last: now.subtract(const Duration(days: 1)),
      );
      expect(v.kind, 'signedout');
      expect(v.body, en.stIcloudOutBody);
    });

    test('Drive full: real numbers when Google gave them, else none', () {
      final v = view(
        SyncState.quotaFull,
        bytes: 3 << 29,
        quota: const CloudQuota(usedBytes: 15 << 30, limitBytes: (15 << 30) + (120 << 20)),
      );
      expect(v.kind, 'full');
      expect(v.tone, BackupTone.danger);
      expect(v.body, en.stFullDriveBody('1.5 GB', '120 MB'));
      expect(view(SyncState.quotaFull).body, en.stFullBody(en.targetDrive));
    });

    test('iCloud full: no numbers, even with a size', () {
      final v = view(SyncState.quotaFull, target: BackupTarget.icloud, bytes: 3 << 29);
      expect(v.body, en.stFullIcloudBody(en.targetIcloud));
    });

    test("phone almost full: the space needed; See what's using space only with a storage section", () {
      final v = view(SyncState.lowSpace, message: '${300 << 20}');
      expect(v.kind, 'lowphone');
      expect(v.body, en.stLowBody('300 MB'));
      expect(v.action, isNull);
      expect(view(SyncState.lowSpace, canShowSpace: true).action, BackupStatusAction.seeSpace);
      expect(view(SyncState.lowSpace).body, en.stLowBodyUnknown);
    });

    test('needs a password: Add password', () {
      final v = view(SyncState.needsPassword);
      expect((v.kind, v.action), ('needpw', BackupStatusAction.addPassword));
    });

    test('paused: offers the restore', () {
      final v = view(SyncState.paused);
      expect((v.kind, v.action), ('paused', BackupStatusAction.restore));
    });

    test('paused: also offers to back up this device instead', () {
      final v = view(SyncState.paused);
      expect((v.secondAction, v.secondActionLabel), (BackupStatusAction.replacePaused, 'Back up this device instead'));
    });

    test('another phone: named only when the service names it; never a made-up name', () {
      final named = view(SyncState.ownedElsewhere, message: 'Model X');
      expect(named.kind, 'other');
      expect(named.body, contains('Model X'));
      expect(named.action, BackupStatusAction.backUpSeparately);
      expect(view(SyncState.ownedElsewhere).body, en.stOtherBody(en.targetDrive));
    });
  });

  group('Arabic', () {
    test('dates use Arabic month names and Western digits, as the design', () {
      final text = formatBackupDate(ar, DateTime(2026, 12, 2, 9, 14), now: now);
      expect(text, contains('ديسمبر'));
      expect(text, contains('2026'));
      expect(text, isNot(matches(RegExp('[٠-٩]'))));
    });

    test('today reads "Today, <time>"', () {
      final today = formatBackupDate(en, DateTime(2026, 12, 6, 9, 14), now: now);
      expect(today, allOf(startsWith('Today, 9:14'), endsWith('AM')));
      expect(formatBackupDate(ar, DateTime(2026, 12, 6, 9, 14), now: now), startsWith('اليوم، 9:14'));
    });

    test('sizes use Arabic units and Western digits', () {
      expect(formatBackupBytes(340 << 20, m: ar), '340 ميجابايت');
      expect(formatBackupBytes(3 << 29, m: ar), '1.5 جيجابايت');
      expect(formatBackupBytes(3 << 29), '1.5 GB');
      expect(formatBackupBytes(null, m: ar), isEmpty);
    });

    test('the card counts in Western digits, as the design', () {
      final v = view(SyncState.syncing, m: ar, progress: const BackupProgress(1, 4));
      expect(v.title, ar.stRunningPct('25'));
      final stale = view(SyncState.synced, m: ar, last: now.subtract(const Duration(days: 12)));
      expect(stale.title, ar.stStaleTitleMany('12'));
    });

    test('Wi-Fi stays one isolated, unbreakable token', () {
      final line = ar.cellularSub(kWifiToken);
      expect(line, contains('\u2068Wi\u2011Fi\u2069'));
      expect(line, isNot(contains('Wi-Fi')));
    });

    test('relative times in the status line use Western digits', () {
      final s = SyncStatus(state: SyncState.synced, lastSyncedAt: DateTime.now().subtract(const Duration(hours: 3)));
      expect(backupStatusText(ar, s, targetName: ar.targetDrive), contains('3'));
    });
  });
}
