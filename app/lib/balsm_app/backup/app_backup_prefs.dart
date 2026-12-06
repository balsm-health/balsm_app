import 'dart:async';

import 'package:core/core.dart';
import 'package:flutter/foundation.dart';

import '../flags.dart';
import '../prefs.dart';

/// [BackupPrefs] over the app's preference store and feature flags.
///
/// Owned by `PatientAppState` so the data-location pills (which read the app
/// state) and the backup screens (which read [backupPrefsProvider]) see one
/// copy. Changing [enabled], or the flag, schedules or cancels the daily
/// background backup through [scheduler].
class AppBackupPrefs extends BackupPrefs {
  AppBackupPrefs({required FeatureFlags Function() flags}) : _flags = flags;

  final FeatureFlags Function() _flags;
  PatientAppPrefs? _prefs;

  /// Schedules (true) or cancels (false) the daily backup task. Null in tests
  /// and before the app binds it.
  Future<void> Function(bool enabled)? scheduler;

  bool _enabled = false;
  BackupTarget _target = PatientAppPrefs.defaultBackupTarget();
  bool _cellular = false;
  bool _passwordSet = false;
  bool _bannerDismissed = false;
  bool _hasKept = false;
  bool? _scheduled;

  @override
  bool get featureOn => !kIsWeb && _flags().isOn(AppFlags.cloudBackup);
  @override
  bool get enabled => _enabled;
  @override
  BackupTarget get target => _target;
  @override
  bool get cellular => _cellular;
  @override
  bool get passwordSet => _passwordSet;
  @override
  bool get passwordBannerDismissed => _bannerDismissed;
  @override
  bool get hasKeptBackup => _hasKept;

  /// Reads the saved choices. Before this the defaults stand (off).
  Future<void> load(PatientAppPrefs prefs) async {
    _prefs = prefs;
    _enabled = await prefs.backupEnabled();
    _target = await prefs.backupTarget();
    _cellular = await prefs.backupCellular();
    _passwordSet = await prefs.backupPasswordSet();
    _bannerDismissed = await prefs.backupPasswordBannerDismissed();
    _scheduled = active;
    notifyListeners();
  }

  /// Set by bootstrap once the key vault has been asked.
  void setHasKeptBackup(bool value) {
    if (_hasKept == value) return;
    _hasKept = value;
    notifyListeners();
  }

  /// The flags changed: schedule or cancel the daily task when that flipped
  /// whether backup is allowed.
  void flagsChanged() {
    if (_scheduled == null || _scheduled == active) return;
    unawaited(_reschedule());
  }

  Future<void> _reschedule() {
    _scheduled = active;
    return scheduler?.call(active) ?? Future.value();
  }

  @override
  Future<void> setEnabled(bool value) async {
    if (_enabled == value) return;
    _enabled = value;
    notifyListeners();
    final prefs = _prefs;
    if (prefs != null) {
      await prefs.setBackupEnabled(value);
      // The PDPL consent record: the moment the patient turned backup on.
      if (value) await prefs.setBackupConsentAt(DateTime.now());
    }
    await _reschedule();
  }

  @override
  Future<void> setTarget(BackupTarget value) async {
    if (_target == value) return;
    _target = value;
    notifyListeners();
    await _prefs?.setBackupTarget(value);
  }

  @override
  Future<void> setCellular(bool value) async {
    if (_cellular == value) return;
    _cellular = value;
    notifyListeners();
    await _prefs?.setBackupCellular(value);
  }

  @override
  Future<void> setPasswordSet(bool value) async {
    if (_passwordSet == value) return;
    _passwordSet = value;
    notifyListeners();
    await _prefs?.setBackupPasswordSet(value);
  }

  @override
  Future<void> dismissPasswordBanner() async {
    if (_bannerDismissed) return;
    _bannerDismissed = true;
    notifyListeners();
    await _prefs?.setBackupPasswordBannerDismissed(true);
  }
}
