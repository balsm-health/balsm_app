import '../../app_state.dart';
import '../../flags.dart';

/// Privacy texts that say where health data is. With own-cloud sync allowed
/// they mention the patient's own cloud; drafts until the user approves them.
/// With the flag off every text is what it was.
extension OwnSyncTexts on PatientAppState {
  T _pick<T>(T today, T withSync) => ownSyncOn(flags) ? withSync : today;

  String get introPrivacyText => _pick(strings.privacy.pv_intro_body, strings.own_sync.pv_intro_body);
  String get collectPrivacyText => _pick(strings.privacy.pv_collect_body, strings.own_sync.pv_collect_body);
  String get deletionPrivacyText => _pick(strings.privacy.pv_deletion_body, strings.own_sync.pv_deletion_body);
  String get detailsStayText => _pick(strings.onboarding.pf_secure, strings.own_sync.pf_secure);
  String get goOnlineText => _pick(strings.offline.go_help, strings.own_sync.go_help);
  String get wentOnlineText => _pick(strings.offline.go_done_help, strings.own_sync.go_done_help);
  String get adultStaysText => _pick(strings.family.consent_stays, strings.own_sync.consent_stays);
  String get familyStaysText => _pick(strings.family.stays_local, strings.own_sync.stays_local);
  String get careTeamText => _pick(strings.care.care_add_help(gender), strings.own_sync.care_add_help(gender));
  String get careAddText => _pick(strings.care.care_add_note, strings.own_sync.care_add_note);
  String get careImportText => _pick(strings.care.care_import_note(gender), strings.own_sync.care_import_note(gender));
  String get backupPlaceText => _pick(strings.restore.where_body, strings.own_sync.where_body);
  String get journalBackupText => _pick(strings.storage.store_whole_journal, strings.own_sync.store_whole_journal);
  String get savedHereText => _pick(strings.common.saved_local, strings.own_sync.saved_local);
  String get shareText => _pick(strings.ecosystem.eco_share_text, strings.own_sync.eco_share_text);
}
