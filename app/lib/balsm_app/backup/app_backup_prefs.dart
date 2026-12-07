import 'dart:async';

import 'package:core/core.dart';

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
  bool _consentDeclined = false;
  bool _restoredAccountPending = false;
  Set<String> _restoreAsked = const {};
  DateTime? _consentAt;
  bool? _scheduled;

  @override
  bool get featureOn => cloudBackupAllowed(_flags());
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
  @override
  bool get consentDeclined => _consentDeclined;

  /// When the patient agreed to cloud backup; null until they did.
  DateTime? get consentAt => _consentAt;

  /// A restore brought back an account that is not set up on this phone yet
  /// (see `RestoredAccountRecord`).
  bool get restoredAccountPending => _restoredAccountPending;

  /// Reads the saved choices. Before this the defaults stand (off).
  Future<void> load(PatientAppPrefs prefs) async {
    _prefs = prefs;
    _enabled = await prefs.backupEnabled();
    _target = await prefs.backupTarget();
    _cellular = await prefs.backupCellular();
    _passwordSet = await prefs.backupPasswordSet();
    _bannerDismissed = await prefs.backupPasswordBannerDismissed();
    _consentAt = await prefs.backupConsentAt();
    _consentDeclined = await prefs.backupConsentDeclined();
    _restoredAccountPending = await prefs.backupRestoredAccountPending();
    _restoreAsked = await prefs.backupRestoreAsked();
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
    // The PDPL consent record: the moment the patient turned backup on.
    final consentAt = value ? DateTime.now() : null;
    if (consentAt != null) _consentAt = consentAt;
    notifyListeners();
    final prefs = _prefs;
    if (prefs != null) {
      await prefs.setBackupEnabled(value);
      if (consentAt != null) await prefs.setBackupConsentAt(consentAt);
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

  Future<void> setRestoredAccountPending(bool value) async {
    if (_restoredAccountPending == value) return;
    _restoredAccountPending = value;
    notifyListeners();
    await _prefs?.setBackupRestoredAccountPending(value);
  }

  /// Whether the account whose backup owner tag is [ownerTag] was already
  /// asked, after signing in on this install, whether to restore its backup
  /// (or no backup of it was found then).
  bool restoreAsked(String ownerTag) => _restoreAsked.contains(ownerTag);

  /// Records that [ownerTag]'s account was asked (Restore, Start fresh, or
  /// nothing to offer), so signing in again does not ask again.
  Future<void> setRestoreAsked(String ownerTag) async {
    if (_restoreAsked.contains(ownerTag)) return;
    _restoreAsked = {..._restoreAsked, ownerTag};
    await _prefs?.setBackupRestoreAsked(_restoreAsked);
  }

  /// "Not now" on the backup prompt: it is not asked again.
  Future<void> declineConsent() async {
    if (_consentDeclined) return;
    _consentDeclined = true;
    notifyListeners();
    await _prefs?.setBackupConsentDeclined(true);
  }

  @override
  Future<void> dismissPasswordBanner() async {
    if (_bannerDismissed) return;
    _bannerDismissed = true;
    notifyListeners();
    await _prefs?.setBackupPasswordBannerDismissed(true);
  }
}
