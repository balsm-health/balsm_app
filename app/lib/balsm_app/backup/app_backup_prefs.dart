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
  Future<void> Function(bool enabled, {required bool cellular})? scheduler;

  /// Whether the backup is of another account than the one signed in. Null in
  /// tests and before the app binds it: it is this account's.
  Future<bool> Function()? isOthers;

  /// Told when [refreshOwner] found that this changed.
  void Function()? onOwnerChanged;

  /// The choices saved are then its owner's: none of them shows, or changes,
  /// until this account starts its own backup ([resetForNewOwner]).
  bool _isTheirs = false;

  bool _enabled = false;
  BackupTarget _target = PatientAppPrefs.defaultBackupTarget();
  bool _cellular = false;
  BackupFrequency _frequency = BackupFrequency.daily;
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
  bool get enabled => _enabled && !_isTheirs;
  @override
  BackupTarget get target => _target;
  @override
  bool get cellular => _cellular;
  @override
  BackupFrequency get frequency => _frequency;
  @override
  bool get passwordSet => _passwordSet && !_isTheirs;
  @override
  bool get passwordBannerDismissed => _bannerDismissed;
  @override
  bool get hasKeptBackup => _hasKept && !_isTheirs;
  @override
  bool get consentDeclined => _consentDeclined;

  /// When the patient agreed to cloud backup; null until they did.
  DateTime? get consentAt => _isTheirs ? null : _consentAt;

  /// A restore brought back an account that is not set up on this phone yet
  /// (see `RestoredAccountRecord`).
  bool get restoredAccountPending => _restoredAccountPending;

  /// Reads the saved choices. Before this the defaults stand (off).
  Future<void> load(PatientAppPrefs prefs) async {
    _prefs = prefs;
    _enabled = await prefs.backupEnabled();
    _target = await prefs.backupTarget();
    _second = await prefs.backupSecond();
    _cellular = await prefs.backupCellular();
    _frequency = await prefs.backupFrequency();
    _passwordSet = await prefs.backupPasswordSet();
    _bannerDismissed = await prefs.backupPasswordBannerDismissed();
    _consentAt = await prefs.backupConsentAt();
    _consentDeclined = await prefs.backupConsentDeclined();
    _restoredAccountPending = await prefs.backupRestoredAccountPending();
    _restoreAsked = await prefs.backupRestoreAsked();
    _scheduled = _automatic;
    notifyListeners();
  }

  /// Asks again whose the backup is: at launch, and whenever someone signs in
  /// or out or the backup changes hands.
  Future<void> refreshOwner() async {
    final isTheirs = await isOthers?.call() ?? false;
    if (isTheirs == _isTheirs) return;
    _isTheirs = isTheirs;
    notifyListeners();
    onOwnerChanged?.call();
    if (_scheduled != _automatic) await _reschedule();
  }

  /// This account starts its own backup (`BackupService.claim`): the choices
  /// made for the other one's are forgotten.
  Future<void> resetForNewOwner() async {
    _isTheirs = false;
    _enabled = false;
    _second = null;
    _passwordSet = false;
    _hasKept = false;
    _consentAt = null;
    notifyListeners();
    final prefs = _prefs;
    if (prefs == null) return;
    await prefs.setBackupEnabled(false);
    await prefs.setBackupSecond(null);
    await prefs.setBackupPasswordSet(false);
    await prefs.setBackupConsentAt(null);
  }

  /// [enabled] and [consentAt] as saved, whoever the backup is of.
  bool get isOnForOwner => _enabled;
  DateTime? get ownerConsentAt => _consentAt;

  /// Set by bootstrap once the key vault has been asked, and again whenever
  /// the cloud copy is deleted.
  @override
  void setHasKeptBackup(bool value) {
    if (_hasKept == value) return;
    _hasKept = value;
    notifyListeners();
  }

  /// The flags changed: schedule or cancel the daily task when that flipped
  /// whether backup is allowed.
  void flagsChanged() {
    if (_scheduled == null || _scheduled == _automatic) return;
    unawaited(_reschedule());
  }

  /// Own-cloud sync was turned on or off: it shares the daily task.
  Future<void> syncChanged() => _reschedule();

  /// Automatic backups run: on, allowed, and not "only when I tap".
  bool get _automatic => active && _frequency != BackupFrequency.manual;

  Future<void> _reschedule() {
    _scheduled = _automatic;
    return scheduler?.call(_automatic, cellular: _cellular) ?? Future.value();
  }

  @override
  Future<void> setEnabled(bool value) async {
    if (_enabled == value) return;
    _enabled = value;
    // Turned on again it starts with one cloud.
    if (!value) await setSecond(null);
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
    // Moved to the second one: it is the backup now.
    if (_second == value) await setSecond(null);
    notifyListeners();
    await _prefs?.setBackupTarget(value);
  }

  BackupTarget? _second;

  @override
  BackupTarget? get second => enabled && _second != _target ? _second : null;

  @override
  Future<void> setSecond(BackupTarget? value) async {
    if (_second == value) return;
    _second = value;
    notifyListeners();
    await _prefs?.setBackupSecond(value);
  }

  /// "Only when I tap Back up now" also stops the daily background task;
  /// any other pace keeps it (each run checks whether it is due).
  @override
  Future<void> setFrequency(BackupFrequency value) async {
    if (_frequency == value) return;
    _frequency = value;
    notifyListeners();
    await _prefs?.setBackupFrequency(value);
    await _reschedule();
  }

  @override
  Future<void> setCellular(bool value) async {
    if (_cellular == value) return;
    _cellular = value;
    notifyListeners();
    await _prefs?.setBackupCellular(value);
    await _reschedule();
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
