import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/legacy.dart';

import 'backup_service.dart';

/// The patient's backup choices as the screens see them, so the storage sheet
/// (app) and the backup settings screen (account module) read and change the
/// same state. The app binds it to its preference store; changing
/// [enabled] also schedules or cancels the daily background backup.
///
/// A [Listenable]: both screens and the data-location pill rebuild on change.
abstract class BackupPrefs extends ChangeNotifier {
  /// `AppFlags.cloudBackup`. Off hides the backup UI and stops new backups;
  /// an existing cloud copy is never deleted.
  bool get featureOn;

  /// The patient turned backup on (regardless of the flag).
  bool get enabled;

  /// Where the backup goes when [enabled]; the platform default otherwise.
  BackupTarget get target;

  /// A second cloud that is backed up to as well; never [target], and null
  /// while backup is off.
  BackupTarget? get second => null;

  Future<void> setSecond(BackupTarget? value) async {}

  /// Every cloud that holds a backup, the main one first.
  List<BackupTarget> get targets => [if (enabled) target, if (enabled) second].nonNulls.toList();

  /// Automatic backups may use mobile data.
  bool get cellular;

  /// A backup password was set from this phone.
  bool get passwordSet;

  /// The patient dismissed the "add a password" banner.
  bool get passwordBannerDismissed;

  /// The key vault holds a backup this phone made earlier, so it can be
  /// restored even while the feature is off.
  bool get hasKeptBackup;

  /// The patient said "Not now" to the one-time backup prompt; settings keep
  /// a quiet reminder while backup stays off.
  bool get consentDeclined => false;

  /// How often automatic backups run ("Automatic backup").
  BackupFrequency get frequency => BackupFrequency.daily;

  /// Backup is on and allowed: the one question every screen asks.
  bool get active => featureOn && enabled;

  Future<void> setFrequency(BackupFrequency value) async {}

  /// The key vault's backup changed (e.g. the cloud copy was deleted), so
  /// [hasKeptBackup] is read again; screens rebuild at once.
  void setHasKeptBackup(bool value) {}

  Future<void> setEnabled(bool value);
  Future<void> setTarget(BackupTarget value);
  Future<void> setCellular(bool value);
  Future<void> setPasswordSet(bool value);
  Future<void> dismissPasswordBanner();
}

/// Set in bootstrap; tests override it with a fake.
final backupPrefsProvider = ChangeNotifierProvider<BackupPrefs>(
  (ref) => throw UnimplementedError('BackupPrefs must be initialized in bootstrap()'),
);
