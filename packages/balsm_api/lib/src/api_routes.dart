/// Single source of truth for every Balsm API path.
///
/// Keep this 1:1 with the .NET controllers so the wire contract stays
/// diffable in one place. Fixed paths are `static const` (snake_case); paths
/// carrying a path parameter are `static String` builders (lowerCamelCase —
/// they are methods, not constants). Never write a `'/…'` route literal at a
/// call site — reference a member here.
///
/// Grouped per backend module; each group builds its leaves from one base
/// constant so the prefix lives in exactly one spot.
class ApiRoutes {
  ApiRoutes._();

  // ── Auth ──────────────────────────────────────────────────────────────────
  static const _auth = '/auth';
  static const auth_otp_request = '$_auth/otp/request';
  static const auth_otp_verify = '$_auth/otp/verify';
  static const auth_otp_verify_link = '$_auth/otp/verify-link';
  static const auth_google = '$_auth/google';
  static const auth_apple = '$_auth/apple';
  static const auth_sign_out = '$_auth/sign-out';
  static const auth_refresh = '$_auth/refresh';
  static const auth_recovery_claim = '$_auth/recovery/claim';
  static const auth_password_sign_in = '$_auth/password/sign-in';
  static const auth_password = '$_auth/password';
  static const auth_password_reset = '$_auth/password/reset';
  // Which social providers this server accepts (anonymous; 404 on servers
  // older than the route).
  static const auth_providers = '$_auth/providers';
  // Link Apple/Google to an existing account at sign-in (after a 409
  // AccountLinkRequired from /auth/google or /auth/apple): email a code, redeem
  // it, or create a separate account instead.
  static const _auth_social_link = '$_auth/social/link';
  static const auth_social_link_code = '$_auth_social_link/code';
  static const auth_social_link_verify = '$_auth_social_link/verify';
  static const auth_social_link_separate = '$_auth_social_link/separate';

  // ── Account ───────────────────────────────────────────────────────────────
  static const _account = '/account';
  static const account_self = '$_account/self';
  static const account_handle_claim = '$_account/handle/claim';
  // Availability probe is a POST with a `{handle}` body (server: handle/check).
  static const account_handle_check = '$_account/handle/check';
  static const account_language = '$_account/language';
  static const account_country = '$_account/country';
  static const account_profile = '$_account/profile';
  // Sign-in methods (server module: Auth). GET lists, POST {provider} links,
  // DELETE {provider} unlinks.
  static const account_identities = '$_account/identities';
  static const account_identities_google = '$account_identities/google';
  static const account_identities_apple = '$account_identities/apple';
  static String accountIdentity(String provider) => '$account_identities/$provider';
  // Add email + password: start emails a code, complete redeems it.
  static const account_identities_email_start = '$account_identities/email/start';
  static const account_identities_email_complete = '$account_identities/email/complete';
  static const account_deletion_status = '$_account/deletion/status';
  static const account_deletion_resend = '$_account/deletion/resend';
  static const account_deletion_cancel_pending = '$_account/deletion/cancel-pending';
  static const account_deletion_reauth_code = '$_account/deletion/reauth-code';

  // ── Emergency QR ──────────────────────────────────────────────────────────
  static const _emergency_qr = '/emergency-qr';
  static const emergency_qr_mint = '$_emergency_qr/mint';
  static const emergency_qr_active = '$_emergency_qr/active';
  static const emergency_qr_scans = '$_emergency_qr/scans';
  static String emergencyQrRevoke(String tokenId) => '$_emergency_qr/$tokenId/revoke';
  static String emergencyQrCiphertext(String tokenId) => '$_emergency_qr/$tokenId/ciphertext';
  static String emergencyQrResolve(String tokenId) => '$_emergency_qr/resolve/$tokenId';

  // ── Sessions ──────────────────────────────────────────────────────────────
  static const _sessions = '/sessions';
  static const String sessions = _sessions;
  static const sessions_revoke_all = '$_sessions/revoke-all';
  static String session(String sessionId) => '$_sessions/$sessionId';

  // ── Deletion ──────────────────────────────────────────────────────────────
  static const _deletion = '/deletion';
  static const deletion_intake = '$_deletion/intake';
  static const deletion_cancel = '$_deletion/cancel';
  static const deletion_immediate = '$_deletion/immediate';
  // Public: the emailed confirmation link's token is the proof, no session.
  static const deletion_confirm = '$_deletion/confirm';

  // ── Disclosure ────────────────────────────────────────────────────────────
  static const disclosure_accept = '/disclosure/accept';

  // ── Geofence ──────────────────────────────────────────────────────────────
  static const geofence_denied_countries = '/geofence/denied-countries';

  // ── Care directory ────────────────────────────────────────────────────────
  static const _care = '/care';
  static const care_entities = '$_care/entities';

  /// Map pins — the same search projected to id/type/lat/lng. ~99 bytes a pin
  /// against ~340 a full row, so the viewport can be covered instead of a knot
  /// around its centre.
  static const care_pins = '$_care/pins';

  /// One place by id — what a tapped pin fetches, since pins carry no details.
  static String careEntity(String id) => '$care_entities/$id';

  /// Offline map packs catalogue (basemap + places per governorate).
  static const care_packs = '$_care/packs';

  // ── Care team (the patient's own providers, cloud-mirrored) ───────────────
  // Distinct from the care directory above: that is Balsm-owned NON-PHI
  // reference data, this is the patient's own PHI.
  static const _care_team = '/care-team';
  static const care_team_providers = '$_care_team/providers';

  /// One provider by id — DELETE tombstones it server-side so the removal
  /// propagates to the patient's other devices.
  static String careTeamProvider(String id) => '$care_team_providers/$id';

  // ── Family links (Identity & Access) ──────────────────────────────────────
  // Linking two Balsm accounts by profile QR, and the sealed emergency card
  // each side may share with the other. The server stores ciphertext only.
  static const _family_links = '/api/v1/family-links';
  static const String family_links = _family_links;
  static const family_links_incoming = '$_family_links/incoming';
  static const family_links_outgoing = '$_family_links/outgoing';
  static String familyLink(String id) => '$_family_links/$id';
  static String familyLinkApprove(String id) => '$_family_links/$id/approve';
  static String familyLinkDecline(String id) => '$_family_links/$id/decline';
  static String familyLinkKeys(String id) => '$_family_links/$id/keys';
  static String familyLinkCard(String id) => '$_family_links/$id/card';

  // ── Content (platform reference copy) ─────────────────────────────────────
  // General information served by the host, the same for every caller.
  static const _content = '/api/v1/content';
  static const content_pregnancy_weeks = '$_content/pregnancy-weeks';

  // ── Platform ──────────────────────────────────────────────────────────────
  /// Host readiness probe. Anonymous, and the only endpoint safe to call
  /// against a server the app is not signed in to — which is what the Dev
  /// Config connection check does.
  static const health = '/api/v1/health';

  /// Maintenance flag (`off` / `readonly` / `block`). Anonymous, no PHI —
  /// polled before sign-in and while sign-in itself is paused.
  static const maintenance = '/api/v1/maintenance';
}
