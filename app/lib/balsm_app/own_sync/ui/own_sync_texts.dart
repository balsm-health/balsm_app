import '../../app_state.dart';
import '../../flags.dart';

/// Privacy texts that say where health data is. With own-cloud sync allowed
/// they mention the patient's own cloud; drafts until the user approves them.
/// With cloud backup alone they mention only the patient's own encrypted
/// backup, the one way health data then leaves the device. With both flags
/// off every text is what it was.
extension OwnSyncTexts on PatientAppState {
  /// [withBackup] is left out where [today] is still true with backup on.
  T _pick<T>(T today, T withSync, {T? withBackup}) => switch (withBackup) {
        _ when ownSyncOn(flags) => withSync,
        final text? when cloudBackupAllowed(flags) => text,
        _ => today,
      };

  /// For texts about the patient's own cloud, true with sync as without it.
  T _pickCloud<T>(T today, T withCloud) => cloudBackupAllowed(flags) ? withCloud : today;

  String get introPrivacyText => _pick(
        strings.privacy.pv_intro_body,
        strings.own_sync.pv_intro_body,
        withBackup: strings.privacy.pv_intro_body_backup,
      );
  String get collectPrivacyText => _pick(
        strings.privacy.pv_collect_body,
        strings.own_sync.pv_collect_body,
        withBackup: strings.privacy.pv_collect_body_backup,
      );
  String get deletionPrivacyText => _pick(strings.privacy.pv_deletion_body, strings.own_sync.pv_deletion_body);
  String get detailsStayText => _pick(
        strings.onboarding.pf_secure,
        strings.own_sync.pf_secure,
        withBackup: strings.onboarding.pf_secure_backup,
      );
  String get goOnlineText =>
      _pick(strings.offline.go_help, strings.own_sync.go_help, withBackup: strings.offline.go_help_backup);
  String get wentOnlineText => _pick(
        strings.offline.go_done_help,
        strings.own_sync.go_done_help,
        withBackup: strings.offline.go_done_help_backup,
      );
  String get adultStaysText => _pick(
        strings.family.consent_stays,
        strings.own_sync.consent_stays,
        withBackup: strings.family.consent_stays_backup,
      );
  String get familyStaysText =>
      _pick(strings.family.stays_local, strings.own_sync.stays_local, withBackup: strings.family.stays_local_backup);
  String get careTeamText => _pick(
        strings.care.care_add_help(gender),
        strings.own_sync.care_add_help(gender),
        withBackup: strings.care.care_add_help_backup(gender),
      );
  String get careAddText =>
      _pick(strings.care.care_add_note, strings.own_sync.care_add_note, withBackup: strings.care.care_add_note_backup);
  String get careImportText => _pick(
        strings.care.care_import_note(gender),
        strings.own_sync.care_import_note(gender),
        withBackup: strings.care.care_import_note_backup(gender),
      );
  String get backupPlaceText => _pick(strings.restore.where_body, strings.own_sync.where_body);
  String get journalBackupText => _pick(strings.storage.store_whole_journal, strings.own_sync.store_whole_journal);
  String get savedHereText =>
      _pick(strings.common.saved_local, strings.own_sync.saved_local, withBackup: strings.common.saved_local_backup);
  String get shareText => _pick(
        strings.ecosystem.eco_share_text,
        strings.own_sync.eco_share_text,
        withBackup: strings.ecosystem.eco_share_text_backup,
      );

  String get deviceAccountText => _pickCloud(strings.auth.device_help, strings.auth.device_help_backup);
  String get feedbackPrivacyText => _pickCloud(strings.feedback.fb_privacy, strings.feedback.fb_privacy_backup);
  String get pregnancyFileText => _pickCloud(strings.pregnancy.file_local, strings.pregnancy.file_local_backup);

  /// [today] is the disclosure module's own text (`dataCollected.body`).
  String dataCollectedText(String today) => _pickCloud(today, strings.privacy.pv_notice_collect_backup);
}
