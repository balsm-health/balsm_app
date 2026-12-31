import 'dart:ui' show PlatformDispatcher;

import 'package:core/core.dart';
import 'package:flutter/foundation.dart' show TargetPlatform, defaultTargetPlatform;
import 'storage_target.dart';

/// App-shell preference group (`pa.*` namespace) — language, accent, country,
/// backup target, signed-in flag. All storage goes through the injected
/// [KeyValueDataSource]; nothing here (or in callers) touches
/// `SharedPreferences` directly.
class PatientAppPrefs extends ModulePreferences {
  const PatientAppPrefs(super.kv, {this.deviceLanguages = systemLanguages}) : super(namespace: 'pa');

  /// The phone's languages as BCP-47 tags, most preferred first. Injected so a
  /// test can pretend to be an Arabic phone; the default asks the platform.
  final Iterable<String> Function() deviceLanguages;

  /// The platform's own answer. Reads `PlatformDispatcher.instance` directly
  /// rather than a binding, so it works before any binding exists (the boot
  /// tests build the state without one).
  static Iterable<String> systemLanguages() => PlatformDispatcher.instance.locales.map((l) => l.toLanguageTag());

  /// The UI language: the saved choice, else the device's, else Arabic (see
  /// [LanguageCode.resolveUi]). Never null, and always one the app can render.
  Future<String> lang() async =>
      LanguageCode.resolveUi(saved: await read<String>('lang'), deviceTags: deviceLanguages()).value;
  Future<void> setLang(String v) => write('lang', v);

  /// The language was chosen while no account could keep it.
  Future<bool> hasUnsavedLang() async => await read<bool>('langUnsaved') ?? false;
  Future<void> setHasUnsavedLang(bool v) => write('langUnsaved', v);

  Future<String?> accent() => read<String>('accent');
  Future<void> setAccent(String v) => write('accent', v);

  Future<String> country() async => await read<String>('country') ?? 'EG';
  Future<void> setCountry(String v) => write('country', v);

  Future<StorageTarget> storage() async =>
      StorageTarget.tryFromId(await read<String>('storage') ?? '') ?? StorageTarget.local;
  Future<void> setStorage(StorageTarget v) => write('storage', v.id);

  Future<bool> signedIn() async => await read<bool>('signedIn') ?? false;
  Future<void> setSignedIn(bool v) => write('signedIn', v);

  /// First-run onboarding walkthrough (Vision → "day with Balsm" → Data) —
  /// shown once ever, before a never-signed-in device reaches Welcome.
  Future<bool> walkthroughSeen() async => await read<bool>('walkthroughSeen') ?? false;
  Future<void> setWalkthroughSeen(bool v) => write('walkthroughSeen', v);

  /// True when neither [signedIn] nor [walkthroughSeen] has ever been
  /// written — a first launch since install. Anyone who reached an account
  /// left the walkthrough (which writes [walkthroughSeen]), so an account in
  /// the keychain with this true is a leftover from an uninstalled copy (iOS
  /// keeps keychain items across uninstall; prefs go with the app).
  Future<bool> isFreshInstall() async => !await contains('signedIn') && !await contains('walkthroughSeen');

  /// Last device timezone marker seen on app foreground (FR-023 / gap G9).
  /// Null until first recorded. Non-PHI — a coarse zone name/abbreviation only.

  /// Last in-app feedback rating (1–5) and when it was sent. App feedback, not
  /// PHI — it stays in the KV group rather than the encrypted PHI database.
  Future<int?> feedbackRating() => read<int>('fbRating');
  Future<void> setFeedbackRating(int v) => write('fbRating', v);

  Future<DateTime?> feedbackSentAt() async {
    final raw = await read<String>('fbSentAt');
    return raw == null ? null : DateTime.tryParse(raw);
  }

  Future<void> setFeedbackSentAt(DateTime v) => write('fbSentAt', v.toUtc().toIso8601String());

  /// Whether the care team is mirrored to Balsm Cloud. On unless the patient
  /// turned it off in Storage & sync.
  Future<bool> careCloudSync() async => await read<bool>('careCloudSync') ?? true;
  Future<void> setCareCloudSync(bool v) => write('careCloudSync', v);

  /// Cloud backup (behind `AppFlags.cloudBackup`). Off until the patient
  /// turns it on.
  Future<bool> backupEnabled() async => await read<bool>('backupEnabled') ?? false;
  Future<void> setBackupEnabled(bool v) => write('backupEnabled', v);

  /// Where the backup goes: the saved choice, else iCloud on iPhone and
  /// Google Drive elsewhere.
  Future<BackupTarget> backupTarget() async =>
      BackupTarget.values.asNameMap()[await read<String>('backupTarget')] ?? defaultBackupTarget();
  Future<void> setBackupTarget(BackupTarget v) => write('backupTarget', v.name);

  /// "Also back up here"; an iPhone only, as no other phone has two clouds.
  Future<BackupTarget?> backupSecond() async => BackupTarget.values.asNameMap()[await read<String>('backupSecond')];
  Future<void> setBackupSecond(BackupTarget? v) => write('backupSecond', v?.name ?? '');

  static BackupTarget defaultBackupTarget() =>
      defaultTargetPlatform == TargetPlatform.iOS ? BackupTarget.icloud : BackupTarget.drive;

  /// Automatic backups may use mobile data. Off: Wi-Fi only.
  Future<bool> backupCellular() async => await read<bool>('backupCellular') ?? false;
  Future<void> setBackupCellular(bool v) => write('backupCellular', v);

  /// How often automatic backups run; daily by default.
  Future<BackupFrequency> backupFrequency() async =>
      BackupFrequency.values.asNameMap()[await read<String>('backupFrequency')] ?? BackupFrequency.daily;
  Future<void> setBackupFrequency(BackupFrequency v) => write('backupFrequency', v.name);

  /// When the patient agreed to cloud backup (the PDPL consent record).
  Future<DateTime?> backupConsentAt() async {
    final raw = await read<String>('backupConsentAt');
    return raw == null ? null : DateTime.tryParse(raw);
  }

  Future<void> setBackupConsentAt(DateTime? v) => write('backupConsentAt', v?.toUtc().toIso8601String() ?? '');

  /// The patient said "Not now" to the one-time backup prompt; it is not
  /// asked again.
  Future<bool> backupConsentDeclined() async => await read<bool>('backupConsentDeclined') ?? false;
  Future<void> setBackupConsentDeclined(bool v) => write('backupConsentDeclined', v);

  /// Accounts already asked, after signing in on this install, whether to
  /// restore their backup: their backup owner tags (keyed hashes, never the
  /// account id), space-separated. Asked once per account per install.
  Future<Set<String>> backupRestoreAsked() async =>
      (await read<String>('backupRestoreAsked') ?? '').split(' ').where((t) => t.isNotEmpty).toSet();
  Future<void> setBackupRestoreAsked(Set<String> tags) => write('backupRestoreAsked', tags.join(' '));

  /// A restore brought back an account that is not set up yet (the account
  /// itself is kept in the keychain; this only says whether to look).
  Future<bool> backupRestoredAccountPending() async => await read<bool>('backupRestoredAccountPending') ?? false;
  Future<void> setBackupRestoredAccountPending(bool v) => write('backupRestoredAccountPending', v);

  /// A backup password was set from this phone (the key itself is never
  /// stored here), so settings can offer "change" rather than "add".
  Future<bool> backupPasswordSet() async => await read<bool>('backupPasswordSet') ?? false;
  Future<void> setBackupPasswordSet(bool v) => write('backupPasswordSet', v);

  /// The patient dismissed the "add a password" banner (iPhone + iCloud).
  Future<bool> backupPasswordBannerDismissed() async => await read<bool>('backupPasswordBannerDismissed') ?? false;
  Future<void> setBackupPasswordBannerDismissed(bool v) => write('backupPasswordBannerDismissed', v);

  /// A random id for this installation, written into the backup so a phone
  /// can tell its own backup from another phone's. Kept in prefs, not the
  /// keychain: iOS keeps keychain items across a reinstall (and may sync
  /// them), and the id must differ per install.
  Future<String> backupInstallId() async {
    final existing = await read<String>('backupInstallId');
    if (existing != null && existing.isNotEmpty) return existing;
    final id = UuidV7.generate().toString();
    await write('backupInstallId', id);
    return id;
  }

  Future<String?> lastTimezone() => read<String>('lastTz');
  Future<void> setLastTimezone(String v) => write('lastTz', v);
}
