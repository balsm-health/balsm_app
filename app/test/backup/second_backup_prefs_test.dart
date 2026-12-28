import 'package:app/balsm_app/backup/app_backup_prefs.dart';
import 'package:app/balsm_app/flags.dart';
import 'package:core/core.dart';
import 'package:flutter_test/flutter_test.dart';
import '../support/flag_overrides.dart';

/// "Also back up here", as the choice is kept.
void main() {
  late AppBackupPrefs prefs;

  setUp(() async {
    prefs = AppBackupPrefs(flags: () => flagsWith({AppFlags.cloudBackup: true}));
    await prefs.setTarget(BackupTarget.icloud);
    await prefs.setEnabled(true);
    await prefs.setSecond(BackupTarget.drive);
  });

  test('both clouds hold a backup, the main one first', () {
    expect(prefs.targets, [BackupTarget.icloud, BackupTarget.drive]);
  });

  test('moving the backup to the second leaves one', () async {
    await prefs.setTarget(BackupTarget.drive);
    expect(prefs.targets, [BackupTarget.drive]);
  });

  test('turned off and on again, it starts with one', () async {
    await prefs.setEnabled(false);
    await prefs.setEnabled(true);
    expect(prefs.second, isNull);
  });
}
