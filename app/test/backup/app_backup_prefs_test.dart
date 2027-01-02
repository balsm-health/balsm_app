import 'package:app/balsm_app/backup/app_backup_prefs.dart';
import 'package:app/balsm_app/flags.dart';
import 'package:app/balsm_app/prefs.dart';
import 'package:core/core.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/flag_overrides.dart';

class _MemoryKV implements KeyValueDataSource {
  final store = <String, Object?>{};
  @override
  Future<T?> get<T>(String key) async => store[key] as T?;
  @override
  Future<void> put<T>(String key, T value) async => store[key] = value;
  @override
  Future<bool> exists(String key) async => store.containsKey(key);
  @override
  Future<void> delete(String key) async => store.remove(key);
  @override
  Future<void> clear() async => store.clear();
}

void main() {
  late _MemoryKV kv;
  late PatientAppPrefs prefs;
  late FeatureFlags flags;
  late List<bool> scheduled;
  late AppBackupPrefs backup;

  setUp(() {
    kv = _MemoryKV();
    prefs = PatientAppPrefs(kv);
    flags = flagsWith({AppFlags.cloudBackup: true});
    scheduled = [];
    backup = AppBackupPrefs(flags: () => flags)
      ..scheduler = (on, {required cellular}) async {
        scheduled.add(on);
      };
  });

  test('starts off, with the flag as the only gate', () async {
    await backup.load(prefs);
    expect(backup.enabled, isFalse);
    expect(backup.active, isFalse);
    expect(backup.featureOn, isTrue);
  });

  test('loads the saved choices', () async {
    await prefs.setBackupEnabled(true);
    await prefs.setBackupTarget(BackupTarget.icloud);
    await prefs.setBackupCellular(true);
    await prefs.setBackupPasswordSet(true);
    await prefs.setBackupPasswordBannerDismissed(true);
    await backup.load(prefs);
    expect(
      (backup.enabled, backup.target, backup.cellular, backup.passwordSet, backup.passwordBannerDismissed),
      (true, BackupTarget.icloud, true, true, true),
    );
  });

  group('setEnabled', () {
    setUp(() => backup.load(prefs));

    test('persists, schedules the daily task and records the consent time', () async {
      expect(await prefs.backupConsentAt(), isNull);
      await backup.setEnabled(true);

      expect(await prefs.backupEnabled(), isTrue);
      expect(scheduled, [true]);
      expect(await prefs.backupConsentAt(), isNotNull);
    });

    test('off cancels the task and keeps the consent record', () async {
      await backup.setEnabled(true);
      final consent = await prefs.backupConsentAt();
      await backup.setEnabled(false);

      expect(await prefs.backupEnabled(), isFalse);
      expect(scheduled, [true, false]);
      expect(await prefs.backupConsentAt(), consent);
    });

    test('setting the same value does nothing', () async {
      await backup.setEnabled(false);
      expect(scheduled, isEmpty);
    });

    test('notifies listeners', () async {
      var n = 0;
      backup.addListener(() => n++);
      await backup.setEnabled(true);
      expect(n, greaterThan(0));
    });

    test('with the flag off, enabling does not schedule the task', () async {
      flags = flagsWith({AppFlags.cloudBackup: false});
      await backup.setEnabled(true);
      expect(backup.active, isFalse);
      expect(scheduled, [false]);
    });
  });

  group('flagsChanged', () {
    test('does nothing before the choices are loaded', () {
      backup.flagsChanged();
      expect(scheduled, isEmpty);
    });

    test('schedules when the flag flips on and cancels when it flips off, once each', () async {
      flags = flagsWith({AppFlags.cloudBackup: false});
      await prefs.setBackupEnabled(true);
      await backup.load(prefs);
      expect(backup.active, isFalse);

      backup.flagsChanged();
      expect(scheduled, isEmpty, reason: 'nothing changed since load');

      flags = flagsWith({AppFlags.cloudBackup: true});
      backup
        ..flagsChanged()
        ..flagsChanged();
      expect(scheduled, [true], reason: 'repeated calls are de-duplicated');

      flags = flagsWith({AppFlags.cloudBackup: false});
      backup.flagsChanged();
      expect(scheduled, [true, false]);
    });

    test('a flag flip while backup is off in prefs changes nothing', () async {
      flags = flagsWith({AppFlags.cloudBackup: false});
      await backup.load(prefs);
      flags = flagsWith({AppFlags.cloudBackup: true});
      backup.flagsChanged();
      expect(scheduled, isEmpty);
    });
  });

  test('the password and banner choices persist', () async {
    await backup.load(prefs);
    await backup.setPasswordSet(true);
    await backup.dismissPasswordBanner();
    await backup.setCellular(true);
    await backup.setTarget(BackupTarget.icloud);
    expect(await prefs.backupPasswordSet(), isTrue);
    expect(await prefs.backupPasswordBannerDismissed(), isTrue);
    expect(await prefs.backupCellular(), isTrue);
    expect(await prefs.backupTarget(), BackupTarget.icloud);
  });

  test('a kept backup can be flagged, and notifies', () {
    var n = 0;
    backup
      ..addListener(() => n++)
      ..setHasKeptBackup(true);
    expect(backup.hasKeptBackup, isTrue);
    expect(n, 1);
  });

  test('"Not now" on the backup prompt is saved and loads back', () async {
    await backup.load(prefs);
    expect(backup.consentDeclined, isFalse);

    await backup.declineConsent();

    expect(backup.consentDeclined, isTrue);
    expect(await prefs.backupConsentDeclined(), isTrue);
    final reloaded = AppBackupPrefs(flags: () => flags);
    await reloaded.load(prefs);
    expect(reloaded.consentDeclined, isTrue);
    expect(reloaded.consentAt, isNull);
  });

  test('turning backup on records the consent time in memory too', () async {
    await backup.load(prefs);
    expect(backup.consentAt, isNull);

    await backup.setEnabled(true);

    expect(backup.consentAt, isNotNull);
  });

  test('a restored account waiting to be set up is saved and loads back', () async {
    await backup.load(prefs);
    await backup.setRestoredAccountPending(true);

    final reloaded = AppBackupPrefs(flags: () => flags);
    await reloaded.load(prefs);
    expect(reloaded.restoredAccountPending, isTrue);

    await reloaded.setRestoredAccountPending(false);
    expect(await prefs.backupRestoredAccountPending(), isFalse);
  });

  group('frequency', () {
    test('daily by default; a choice persists and loads back', () async {
      await backup.load(prefs);
      expect(backup.frequency, BackupFrequency.daily);

      await backup.setFrequency(BackupFrequency.weekly);

      expect(await prefs.backupFrequency(), BackupFrequency.weekly);
      final reloaded = AppBackupPrefs(flags: () => flags);
      await reloaded.load(prefs);
      expect(reloaded.frequency, BackupFrequency.weekly);
    });

    test('"only when I tap" cancels the background task; another pace brings it back', () async {
      await prefs.setBackupEnabled(true);
      await backup.load(prefs);

      await backup.setFrequency(BackupFrequency.manual);
      expect(scheduled, [false]);

      await backup.setFrequency(BackupFrequency.monthly);
      expect(scheduled, [false, true]);
    });

    test('loaded as manual: turning backup on does not schedule the task', () async {
      await prefs.setBackupFrequency(BackupFrequency.manual);
      await backup.load(prefs);

      await backup.setEnabled(true);

      expect(backup.active, isTrue);
      expect(scheduled, isNot(contains(true)));
    });

    test('the same pace again does nothing', () async {
      await backup.load(prefs);
      var n = 0;
      backup.addListener(() => n++);
      await backup.setFrequency(BackupFrequency.daily);
      expect(n, 0);
      expect(scheduled, isEmpty);
    });
  });

  group('someone else signs in on the device', () {
    late bool isOthers;
    late int changes;

    setUp(() async {
      isOthers = false;
      changes = 0;
      await prefs.setBackupEnabled(true);
      await prefs.setBackupTarget(BackupTarget.icloud);
      await prefs.setBackupSecond(BackupTarget.drive);
      await prefs.setBackupPasswordSet(true);
      await prefs.setBackupConsentAt(DateTime.utc(2026));
      backup
        ..isOthers = (() async => isOthers)
        ..onOwnerChanged = () => changes++;
      await backup.load(prefs);
      backup.setHasKeptBackup(true);
      isOthers = true;
      await backup.refreshOwner();
    });

    test('backup shows as off', () => expect((backup.enabled, backup.active), (false, false)));

    test('nothing of the other backup shows', () {
      expect((backup.second, backup.passwordSet, backup.hasKeptBackup, backup.consentAt), (null, false, false, null));
    });

    test('the status is read again', () => expect(changes, 1));

    test('the daily backup stops', () => expect(scheduled, [false]));

    test('the saved choices stay the owner’s', () async => expect(await prefs.backupEnabled(), isTrue));

    group('and the owner is back', () {
      setUp(() async {
        isOthers = false;
        await backup.refreshOwner();
      });

      test('backup is on again', () {
        expect((backup.enabled, backup.second, backup.passwordSet), (true, BackupTarget.drive, true));
      });

      test('the daily backup too', () => expect(scheduled, [false, true]));
    });

    group('and starts their own', () {
      setUp(() async {
        await backup.resetForNewOwner();
        isOthers = false;
      });

      test('the other choices are forgotten', () async {
        expect(
          [
            await prefs.backupEnabled(),
            await prefs.backupSecond(),
            await prefs.backupPasswordSet(),
            await prefs.backupConsentAt(),
          ],
          [false, null, false, null],
        );
      });

      test('turning it on is saved', () async {
        await backup.setEnabled(true);
        expect(await prefs.backupEnabled(), isTrue);
      });

      test('turning it on shows', () async {
        await backup.setEnabled(true);
        expect(backup.enabled, isTrue);
      });

      test('the consent is theirs', () async {
        await backup.setEnabled(true);
        expect((await prefs.backupConsentAt())!.isAfter(DateTime.utc(2026)), isTrue);
      });
    });
  });

  test('setHasKeptBackup notifies only on a change', () {
    var n = 0;
    backup
      ..addListener(() => n++)
      ..setHasKeptBackup(true)
      ..setHasKeptBackup(true);
    expect(backup.hasKeptBackup, isTrue);
    expect(n, 1);
    backup.setHasKeptBackup(false);
    expect(n, 2);
  });
}
